import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../auth/services/auth_service.dart';
import '../../user/services/user_service.dart';
import '../models/stories_models.dart';

/// API-Zugriff auf Stories plus sessionweiter Feed-Zustand.
///
/// Der Feed und die Gesehen-Markierungen leben hier (und damit länger als
/// die Stories-Leiste), damit die Leiste beim Scrollen aus dem Sichtfeld
/// oder beim Zurückkehren zum Dashboard nicht neu lädt, sondern sofort aus
/// dem Zustand rendert. Aktualisiert wird nur über den Dashboard-Zyklus:
/// App-Start, 5-Minuten-Timer, Pull-to-Refresh und App-Resume
/// (`DashboardController.refreshAll` → [refreshFeed]).
class StoriesService extends ChangeNotifier {
  final ApiClient _api;
  final AuthService _auth;

  List<StoryFeedGroup>? _groups;
  Object? _error;

  /// Session-Cache für das eigene Kurzprofil (Avatar/Name), damit „Deine Story“
  /// auch ohne eigene aktive Story das Profilbild zeigen kann.
  ({String displayName, String? avatar})? _ownProfile;
  bool _loadingOwnProfile = false;

  /// In dieser Session gesehene Story-IDs (lokal markiert oder vom Server
  /// als gesehen geliefert). Wird nie geleert, damit Ringe nicht
  /// zurückblinken, wenn der Server eine lokale Markierung noch nicht kennt.
  final Set<String> _viewedIds = {};

  StoriesService({required this._api, required this._auth});

  /// Zuletzt geladener Feed (Stories je Gruppe chronologisch `alt -> neu`);
  /// `null` vor dem ersten erfolgreichen Abruf.
  List<StoryFeedGroup>? get groups => _groups;

  /// Fehler des letzten Abrufs; `null` bei Erfolg.
  Object? get error => _error;

  /// Gecachtes eigenes Profil für den „Deine Story“-Kreis, falls vorhanden.
  ({String displayName, String? avatar})? get ownProfile => _ownProfile;

  Future<String> _token() => _auth.getAccessToken();

  /// Sortiert Stories einer Gruppe defensiv chronologisch (`alt -> neu`).
  static List<Story> sortChronologically(List<Story> stories) {
    final sorted = List<Story>.of(stories);
    sorted.sort((a, b) {
      final byTime = a.createdAt.compareTo(b.createdAt);
      if (byTime != 0) return byTime;
      return a.id.compareTo(b.id);
    });
    return sorted;
  }

  static List<StoryFeedGroup> _normalizeGroups(List<StoryFeedGroup> groups) {
    return [
      for (final group in groups)
        if (group.stories.isNotEmpty)
          group.copyWith(stories: sortChronologically(group.stories)),
    ];
  }

  /// Roher Feed-Abruf mit chronologisch normalisierten Gruppen (`alt -> neu`).
  Future<StoryFeedResponse> feed() async {
    final data = await _api.get('/stories', token: await _token());
    final parsed = StoryFeedResponse.fromJson(data);
    return StoryFeedResponse(data: _normalizeGroups(parsed.data));
  }

  /// Lädt den Feed in den sessionweiten Zustand. Wirft nicht — Fehler
  /// landen in [error], die letzten Daten bleiben sichtbar.
  Future<void> refreshFeed() async {
    try {
      final response = await feed();
      _groups = response.data;
      _error = null;
      final ownId = _auth.userId;
      for (final group in response.data) {
        if (ownId != null && group.userId == ownId) {
          _ownProfile = (displayName: group.displayName, avatar: group.avatar);
        }
        for (final story in group.stories) {
          if (story.viewed) _viewedIds.add(story.id);
        }
      }
    } catch (e) {
      _error = e;
    }
    notifyListeners();
  }

  /// Lädt das eigene Kurzprofil einmalig für den „Deine Story“-Kreis, wenn
  /// noch kein eigener Avatar aus dem Feed bekannt ist.
  Future<void> ensureOwnProfile(UserService userService) async {
    if (_ownProfile != null || _loadingOwnProfile) return;
    _loadingOwnProfile = true;
    try {
      final base = await userService.getMeBase();
      _ownProfile = (displayName: base.displayName, avatar: base.image);
      notifyListeners();
    } catch (_) {
      // Unkritisch; der Kreis fällt auf Initialen zurück.
    } finally {
      _loadingOwnProfile = false;
    }
  }

  /// Wurde die Story in dieser Session oder laut Server bereits gesehen?
  bool isViewed(String storyId) => _viewedIds.contains(storyId);

  /// Ob [group] mindestens eine noch ungesehene Story enthält.
  bool hasUnviewed(StoryFeedGroup group) =>
      group.stories.any((story) => !isViewed(story.id));

  /// Index der ältesten ungelesenen Story innerhalb von [group], oder `null`,
  /// wenn alle Stories bereits gesehen wurden.
  int? firstUnreadIndex(StoryFeedGroup group) {
    final index = group.stories.indexWhere((story) => !isViewed(story.id));
    return index >= 0 ? index : null;
  }

  /// Ermittelt den Einstiegsindex für [group]:
  /// 1. Exakter Treffer für [targetStoryId] (z. B. Deep-Link),
  /// 2. sonst älteste ungelesene Story,
  /// 3. sonst Index `0` (älteste Story, wenn alle gelesen sind).
  int initialStoryIndex(StoryFeedGroup group, {String? targetStoryId}) {
    if (group.stories.isEmpty) return 0;
    if (targetStoryId != null) {
      final target = group.stories.indexWhere((s) => s.id == targetStoryId);
      if (target >= 0) return target;
    }
    return firstUnreadIndex(group) ?? 0;
  }

  /// Partitioniert den geladenen Feed für die horizontale Leiste:
  /// eigene Gruppe separat, danach Kontakte mit ungelesenen Stories und
  /// dahinter komplett gesehene Kontakte.
  StoryBarPartition partitionForBar(String? ownUserId) {
    final all = _groups ?? const <StoryFeedGroup>[];
    StoryFeedGroup? own;
    final unread = <StoryFeedGroup>[];
    final read = <StoryFeedGroup>[];
    for (final group in all) {
      if (ownUserId != null && group.userId == ownUserId) {
        own = group;
      } else if (hasUnviewed(group)) {
        unread.add(group);
      } else {
        read.add(group);
      }
    }
    return StoryBarPartition(
      ownGroup: own,
      unreadGroups: unread,
      readGroups: read,
    );
  }

  /// Markiert die Story als gesehen und meldet es idempotent an die API.
  Future<void> markViewed(String id) async {
    if (!_viewedIds.add(id)) return;
    notifyListeners();
    try {
      await _api.post('/stories/$id/view', token: await _token());
    } catch (_) {
      // Idempotent; der nächste Abruf liefert den Stand erneut.
    }
  }

  Future<void> create({
    required String image,
    String? caption,
    String? tripId,
    List<StoryOverlayInput> overlays = const [],
  }) async {
    await _api.post(
      '/stories',
      body: StoryCreateRequest(
        image: image,
        caption: caption,
        tripId: tripId,
        overlays: overlays,
      ).toJson(),
      token: await _token(),
    );
  }

  Future<void> delete(String id) async {
    await _api.delete('/stories/$id', token: await _token());
    _removeStoryLocally(id);
  }

  void _removeStoryLocally(String storyId) {
    final current = _groups;
    if (current == null) return;
    final updated = <StoryFeedGroup>[];
    for (final group in current) {
      final remaining = group.stories.where((s) => s.id != storyId).toList();
      if (remaining.isNotEmpty) {
        updated.add(group.copyWith(stories: remaining));
      }
    }
    _groups = updated;
    notifyListeners();
  }

  void _updateTripIdLocally(String storyId, String? tripId) {
    final current = _groups;
    if (current == null) return;
    _groups = [
      for (final group in current)
        group.copyWith(
          stories: [
            for (final story in group.stories)
              if (story.id == storyId)
                story.copyWith(tripId: tripId, clearTripId: tripId == null)
              else
                story,
          ],
        ),
    ];
    notifyListeners();
  }

  /// Ordnet eine eigene Story einer laufenden/passenden Reise als Erinnerung zu.
  Future<StoryDetail> setMemoryTrip(String storyId, String tripId) async {
    final data = await _api.put(
      '/stories/$storyId/memory',
      body: {'tripId': tripId},
      token: await _token(),
    );
    _updateTripIdLocally(storyId, tripId);
    return StoryDetailResponse.fromJson(data).data;
  }

  /// Löst die Verknüpfung zu einer Reise-Erinnerung (Story bleibt bestehen).
  Future<void> removeMemoryTrip(String storyId) async {
    await _api.delete('/stories/$storyId/memory', token: await _token());
    _updateTripIdLocally(storyId, null);
  }

  /// Einzelne Story mit viewCount und Autor-Info laden.
  Future<StoryDetail> getStory(String id) async {
    final data = await _api.get('/stories/$id', token: await _token());
    return StoryDetailResponse.fromJson(data).data;
  }

  /// Viewer-Liste einer Story laden (nur für Ersteller oder Admin).
  /// Wirft bei 403 wenn der Nutzer nicht berechtigt ist.
  Future<List<StoryViewerItem>> getViewers(String id) async {
    final data = await _api.get('/stories/$id/viewers', token: await _token());
    return StoryViewersResponse.fromJson(data).data;
  }

  /// Reaktionen einer Story laden (leichtgewichtig, ohne Story-Bild).
  Future<List<StoryReaction>> getReactions(String id) async {
    final data = await _api.get(
      '/stories/$id/reactions',
      token: await _token(),
    );
    return StoryReactionsResponse.fromJson(data).data;
  }

  /// Eigene Reaktion setzen oder ersetzen; liefert die aktualisierte Liste.
  Future<List<StoryReaction>> react(String id, String emoji) async {
    final data = await _api.put(
      '/stories/$id/reaction',
      body: {'emoji': emoji},
      token: await _token(),
    );
    return StoryReactionsResponse.fromJson(data).data;
  }

  /// Eigene Reaktion entfernen; liefert die aktualisierte Liste.
  Future<List<StoryReaction>> removeReaction(String id) async {
    final data = await _api.delete(
      '/stories/$id/reaction',
      token: await _token(),
    );
    return StoryReactionsResponse.fromJson(data).data;
  }
}
