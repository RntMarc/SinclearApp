// ignore_for_file: prefer_initializing_formals

import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart' as app_date;
import '../../announcements/models/announcement.dart';
import '../../on_fire/models/on_fire_models.dart';
import '../../auth/services/auth_service.dart';
import '../../explore/models/explore_models.dart';
import '../../moderation/models/moderation_models.dart';
import '../models/admin_models.dart';

/// Lese- und Schreibzugriffe der Admin-JSON-API (`/admin-api/*`).
///
/// Lesen nutzt den normalen Access-Token (isAdmin), Schreiben verlangt den
/// Step-up-Token aus [AdminSessionService].
class AdminService {
  AdminService({required ApiClient api, required AuthService auth})
    : _api = api,
      _auth = auth;

  final ApiClient _api;
  final AuthService _auth;

  /// Letzte Arbeitszahlen für Hub, Home-Widget und PulseDot.
  final ValueNotifier<AdminWorkCounts?> workCounts =
      ValueNotifier<AdminWorkCounts?>(null);

  Future<void>? _countsRefresh;

  Future<String> _token() => _auth.getAccessToken();

  // -------------------------------------------------------------------------
  // Arbeit / Kennzahlen
  // -------------------------------------------------------------------------

  /// Aktualisiert offene Moderation und ausstehende Einreichungen.
  ///
  /// Beide Listen liefern ihre Zähler bereits mit; `limit=1` hält die Antwort
  /// klein. Nicht-Admins erhalten leere Zahlen ohne Netzwerkzugriff.
  Future<void> refreshWorkCounts() {
    return _countsRefresh ??= _doRefreshWorkCounts().whenComplete(() {
      _countsRefresh = null;
    });
  }

  /// Wie [refreshWorkCounts], aber ohne Fehler nach außen (für Hintergrund-
  /// Aktualisierungen nach Schreibaktionen oder beim Öffnen von Screens).
  Future<void> refreshWorkCountsSilently() async {
    try {
      await refreshWorkCounts();
    } catch (_) {
      // Der nächste Öffnen-/Refresh-Zyklus holt den Stand erneut.
    }
  }

  Future<void> _doRefreshWorkCounts() async {
    if (!_auth.isAdmin) {
      workCounts.value = AdminWorkCounts.empty;
      return;
    }
    final token = await _token();
    final responses = await Future.wait([
      _api.get(
        '/admin-api/moderation-requests',
        queryParams: const {'page': '1', 'limit': '1'},
        token: token,
      ),
      _api.get(
        '/admin-api/explore/submissions',
        queryParams: const {'page': '1', 'limit': '1'},
        token: token,
      ),
    ]);
    final moderationCounts = parseAdminCounts(responses[0]['counts']);
    final submissionCounts = parseAdminCounts(responses[1]['counts']);
    workCounts.value = AdminWorkCounts(
      openModeration: AdminWorkCounts.openModerationFrom(moderationCounts),
      pendingSubmissions: submissionCounts['pending'] ?? 0,
    );
  }

  // -------------------------------------------------------------------------
  // Moderation
  // -------------------------------------------------------------------------

  Future<AdminModerationListResponse> moderationRequests({
    String? status,
    int page = 1,
    int limit = 20,
  }) async {
    final data = await _api.get(
      '/admin-api/moderation-requests',
      queryParams: {
        if (status != null && status.isNotEmpty) 'status': status,
        'page': '$page',
        'limit': '$limit',
      },
      token: await _token(),
    );
    return AdminModerationListResponse.fromJson(data);
  }

  Future<ModerationRequest> moderationRequest(String id) async {
    final data = await _api.get(
      '/admin-api/moderation-requests/$id',
      token: await _token(),
    );
    return ModerationRequest.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<ModerationRequest> updateModerationRequest(
    String id, {
    required ModerationRequestStatus status,
    String? adminComment,
    required String stepUpToken,
  }) async {
    final comment = adminComment?.trim();
    final data = await _api.post(
      '/admin-api/moderation-requests/$id/update',
      body: {
        'status': status.apiValue,
        if (comment != null && comment.isNotEmpty) 'adminComment': comment,
      },
      token: stepUpToken,
    );
    return ModerationRequest.fromJson(data['data'] as Map<String, dynamic>);
  }

  /// Löscht das gemeldete Objekt über den von der API gelieferten Pfad
  /// (`deleteTarget.path`). Idempotent: Fehlt das Objekt bereits, antwortet
  /// die API mit `204`.
  Future<void> deleteModerationTarget(
    String path, {
    required String stepUpToken,
  }) async {
    await _api.delete(path, token: stepUpToken);
  }

  // -------------------------------------------------------------------------
  // Nutzer
  // -------------------------------------------------------------------------

  Future<AdminUserListResponse> users({
    String? query,
    bool? isAdmin,
    int page = 1,
    int limit = 20,
  }) async {
    final q = query?.trim();
    final data = await _api.get(
      '/admin-api/users',
      queryParams: {
        if (q != null && q.isNotEmpty) 'q': q,
        if (isAdmin != null) 'isAdmin': isAdmin ? 'true' : 'false',
        'page': '$page',
        'limit': '$limit',
      },
      token: await _token(),
    );
    return AdminUserListResponse.fromJson(data);
  }

  Future<AdminUserDetail> userDetail(String id) async {
    final data = await _api.get('/admin-api/users/$id', token: await _token());
    return AdminUserDetail.fromJson(data['data'] as Map<String, dynamic>);
  }

  /// Legt einen neuen Nutzer mit Pflicht-E-Mail und optionaler Discord-ID an.
  Future<AdminUser> createUser({
    required String email,
    String? discordId,
    required String stepUpToken,
  }) async {
    final trimmedDiscordId = discordId?.trim();
    final data = await _api.post(
      '/admin-api/users',
      body: {
        'email': email.trim(),
        if (trimmedDiscordId != null && trimmedDiscordId.isNotEmpty)
          'discordId': trimmedDiscordId,
      },
      token: stepUpToken,
    );
    return AdminUser.fromJson(data['data'] as Map<String, dynamic>);
  }

  // -------------------------------------------------------------------------
  // Ankündigungen
  // -------------------------------------------------------------------------

  /// Alle Ankündigungen inkl. inaktiver/abgelaufener (neueste zuerst).
  Future<List<Announcement>> adminAnnouncements() async {
    final data = await _api.get(
      '/admin-api/announcements',
      token: await _token(),
    );
    return (data['data'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Announcement.fromJson)
        .toList();
  }

  Future<Announcement> createAnnouncement({
    required String title,
    required String text,
    required AnnouncementSeverity severity,
    required bool isActive,
    required String timezone,
    String? linkUrl,
    String? linkLabel,
    DateTime? validFrom,
    DateTime? validUntil,
    required String stepUpToken,
  }) async {
    final data = await _api.post(
      '/admin-api/announcements',
      body: _announcementBody(
        title: title,
        text: text,
        severity: severity,
        isActive: isActive,
        timezone: timezone,
        linkUrl: linkUrl,
        linkLabel: linkLabel,
        validFrom: validFrom,
        validUntil: validUntil,
      ),
      token: stepUpToken,
    );
    return Announcement.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<Announcement> updateAnnouncement(
    String id, {
    required String title,
    required String text,
    required AnnouncementSeverity severity,
    required bool isActive,
    required String timezone,
    String? linkUrl,
    String? linkLabel,
    DateTime? validFrom,
    DateTime? validUntil,
    required String stepUpToken,
  }) async {
    final data = await _api.put(
      '/admin-api/announcements/$id',
      body: _announcementBody(
        title: title,
        text: text,
        severity: severity,
        isActive: isActive,
        timezone: timezone,
        linkUrl: linkUrl,
        linkLabel: linkLabel,
        validFrom: validFrom,
        validUntil: validUntil,
      ),
      token: stepUpToken,
    );
    return Announcement.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<void> deleteAnnouncement(
    String id, {
    required String stepUpToken,
  }) async {
    await _api.delete('/admin-api/announcements/$id', token: stepUpToken);
  }

  /// Baut den Ankündigungs-Body. Zeitfenster werden als RFC 3339 mit Offset
  /// gesendet; leere optionale Felder als `null` (explizites Entfernen).
  Map<String, dynamic> _announcementBody({
    required String title,
    required String text,
    required AnnouncementSeverity severity,
    required bool isActive,
    required String timezone,
    required String? linkUrl,
    required String? linkLabel,
    required DateTime? validFrom,
    required DateTime? validUntil,
  }) {
    final url = linkUrl?.trim();
    final label = linkLabel?.trim();
    return {
      'title': title.trim(),
      'text': text.trim(),
      'severity': severity.name,
      'isActive': isActive,
      'linkUrl': url == null || url.isEmpty ? null : url,
      'linkLabel': label == null || label.isEmpty || url == null || url.isEmpty
          ? null
          : label,
      'validFrom': validFrom == null
          ? null
          : app_date.toApiInstant(
              app_date.wallTimeToInstant(validFrom, timezone),
              timezone,
            ),
      'validUntil': validUntil == null
          ? null
          : app_date.toApiInstant(
              app_date.wallTimeToInstant(validUntil, timezone),
              timezone,
            ),
    };
  }

  // -------------------------------------------------------------------------
  // Orte-Einreichungen
  // -------------------------------------------------------------------------

  Future<AdminSubmissionListResponse> submissions({
    String? status,
    int page = 1,
    int limit = 20,
  }) async {
    final data = await _api.get(
      '/admin-api/explore/submissions',
      queryParams: {
        if (status != null && status.isNotEmpty) 'status': status,
        'page': '$page',
        'limit': '$limit',
      },
      token: await _token(),
    );
    return AdminSubmissionListResponse.fromJson(data);
  }

  Future<ExploreSubmission> submission(String id) async {
    final data = await _api.get(
      '/admin-api/explore/submissions/$id',
      token: await _token(),
    );
    return ExploreSubmission.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<ExploreSubmission> approveSubmission(
    String id, {
    required int osmId,
    required String osmType,
    String? adminNote,
    required String stepUpToken,
  }) async {
    final note = adminNote?.trim();
    final data = await _api.post(
      '/admin-api/explore/submissions/$id/approve',
      body: {
        'osmId': osmId,
        'osmType': osmType,
        if (note != null && note.isNotEmpty) 'adminNote': note,
      },
      token: stepUpToken,
    );
    return ExploreSubmission.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<ExploreSubmission> rejectSubmission(
    String id, {
    required String adminNote,
    required String stepUpToken,
  }) async {
    final data = await _api.post(
      '/admin-api/explore/submissions/$id/reject',
      body: {'adminNote': adminNote.trim()},
      token: stepUpToken,
    );
    return ExploreSubmission.fromJson(data['data'] as Map<String, dynamic>);
  }

  // -------------------------------------------------------------------------
  // Foren
  // -------------------------------------------------------------------------

  /// Alle Foren inkl. Reise-Foren und Mitgliederzahl.
  Future<List<AdminForum>> forums() async {
    final data = await _api.get('/admin-api/forums', token: await _token());
    return (data['data'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AdminForum.fromJson)
        .toList();
  }

  /// Vollständige Admin-Ansicht eines Forums inkl. Mitgliederliste.
  Future<AdminForumDetail> forumDetail(String id) async {
    final data = await _api.get('/admin-api/forums/$id', token: await _token());
    return AdminForumDetail.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<AdminForum> createForum({
    required String name,
    String? description,
    String? image,
    required String stepUpToken,
  }) async {
    final desc = description?.trim();
    final data = await _api.post(
      '/admin-api/forums',
      body: {
        'name': name.trim(),
        'description': desc == null || desc.isEmpty ? null : desc,
        if (image != null && image.isNotEmpty) 'image': image,
      },
      token: stepUpToken,
    );
    return AdminForum.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<AdminForum> updateForum(
    String id, {
    String? name,
    String? description,
    bool clearDescription = false,
    String? image,
    bool clearImage = false,
    required String stepUpToken,
  }) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name.trim();
    if (clearDescription) {
      body['description'] = null;
    } else if (description != null) {
      final trimmed = description.trim();
      body['description'] = trimmed.isEmpty ? null : trimmed;
    }
    if (clearImage) {
      body['image'] = null;
    } else if (image != null) {
      body['image'] = image;
    }
    final data = await _api.put(
      '/admin-api/forums/$id',
      body: body,
      token: stepUpToken,
    );
    return AdminForum.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<void> deleteForum(String id, {required String stepUpToken}) async {
    await _api.delete('/admin-api/forums/$id', token: stepUpToken);
  }

  Future<AdminForumMember> addForumMember(
    String forumId, {
    required String userId,
    required String stepUpToken,
  }) async {
    final data = await _api.post(
      '/admin-api/forums/$forumId/members',
      body: {'userId': userId},
      token: stepUpToken,
    );
    return AdminForumMember.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<void> removeForumMember(
    String forumId,
    String userId, {
    required String stepUpToken,
  }) async {
    await _api.delete(
      '/admin-api/forums/$forumId/members/$userId',
      token: stepUpToken,
    );
  }

  Future<OnFireAdminOverview> onFireOverview() async {
    final data = await _api.get('/admin-api/on-fire', token: await _token());
    return OnFireAdminOverview.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<OnFireConfig> updateOnFireConfig(
    OnFireConfig config, {
    required String stepUpToken,
  }) async {
    final data = await _api.put(
      '/admin-api/on-fire/config',
      body: config.toJson(),
      token: stepUpToken,
    );
    return OnFireConfig.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<OnFireRule> updateOnFireRule(
    OnFireRule rule, {
    required String stepUpToken,
  }) async {
    final data = await _api.put(
      '/admin-api/on-fire/rules/${Uri.encodeComponent(rule.actionKey)}',
      body: rule.toAdminUpdateJson(),
      token: stepUpToken,
    );
    return OnFireRule.fromJson(data['data'] as Map<String, dynamic>);
  }
}
