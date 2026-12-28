import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/image_provider_helper.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/base64_helper.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_adaptive_image.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../../travel/models/trip_memory_models.dart';
import '../../travel/services/memory_downloader.dart';
import '../../travel/travel_error_messages.dart';
import '../models/stories_models.dart';
import '../services/stories_service.dart';
import '../services/story_canvas_exporter.dart';
import '../widgets/story_insights_sheet.dart';
import '../widgets/story_pinch_zoom.dart';

/// Callback zum Senden einer Inline-Antwort auf eine Story (standardmäßig über
/// `ChatService`).
typedef StoryInlineReplySender =
    Future<void> Function(String authorId, String storyId, String text);

/// Vollbild-Story-Viewer mit zweistufiger Navigation (Personen-`PageView` +
/// chronologische Story-Reihe `alt -> neu` je Person).
///
/// - Rein manuell ohne Timer (Tap links/rechts, Wisch zwischen Personen,
///   Pfeiltasten & Escape).
/// - Jede Person startet bei ihrer ältesten ungelesenen Story (bzw. bei Index 0,
///   sobald alle Stories gelesen wurden) oder exakt bei [initialStoryId].
/// - Am Ende einer Person springt der Viewer bei [autoAdvanceUnreadOnly]
///   automatisch zur nächsten Person mit ungelesenen Stories und schließt,
///   sobald keine ungelesene Person mehr folgt.
/// - Nutzt ausschließlich die dunklen Media-Overlay-Tokens aus `DesignTokens`
///   sowie Katalog-Widgets (`DesignAvatar`, `DesignText`, `DesignTextField`,
///   `DesignAdaptiveImage`, `PressScale`, `showDesignSheet`, `showDesignDialog`,
///   `showDesignToast`).
class StoryViewerScreen extends StatefulWidget {
  const StoryViewerScreen({
    required this.groups,
    required this.initialGroupIndex,
    required this.service,
    this.initialStoryId,
    this.autoAdvanceUnreadOnly = true,
    this.onClose,
    this.onAddStory,
    this.currentUserId,
    this.isAdmin,
    this.onSendReply,
    this.onMarkNotificationRead,
    this.onNavigateToRoute,
    super.key,
  });

  /// Stabile Gruppen-Warteschlange für diese Viewer-Sitzung.
  final List<StoryFeedGroup> groups;

  /// Start-Gruppenindex innerhalb von [groups].
  final int initialGroupIndex;

  /// Konkrete Ziel-Story (z. B. Deep-Link); überschreibt den Unread-Einstieg
  /// für die Startgruppe.
  final String? initialStoryId;

  /// Wenn `true`, springt der Viewer nach der letzten Story einer Person zur
  /// nächsten Person mit ungelesenen Stories und schließt, sobald keine
  /// ungelesene Person mehr folgt.
  final bool autoAdvanceUnreadOnly;

  final StoriesService service;

  /// Optionaler Schließen-Callback (z. B. Deep-Link-Screen). Ohne Angabe wird
  /// die aktuelle Route per `Navigator.pop` geschlossen.
  final VoidCallback? onClose;

  /// Optionaler Callback zum Hinzufügen einer weiteren eigenen Story.
  final Future<void> Function()? onAddStory;

  /// Optionale Overrides für Tests (Standard: aus `AppScope.auth`).
  final String? currentUserId;
  final bool? isAdmin;
  final StoryInlineReplySender? onSendReply;
  final ValueChanged<String>? onMarkNotificationRead;
  final ValueChanged<String>? onNavigateToRoute;

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen> {
  late List<StoryFeedGroup> _groups;
  late final PageController _pageController;
  late int _groupIndex;

  /// Aktueller Story-Index je Autor-ID innerhalb der laufenden Sitzung.
  final Map<String, int> _storyIndexByUser = {};

  /// Geladene Reaktionen je Story-ID.
  final Map<String, List<StoryReaction>> _reactionsByStory = {};

  /// Geladene Ansichten-Zähler je Story-ID (für Ersteller & Admins).
  final Map<String, int> _viewCountByStory = {};

  /// Nachgeladene Original-Bildbytes je Story-ID (Low-Data → HD on demand).
  final Map<String, Uint8List> _fullImageBytesByStory = {};

  /// Story-IDs, deren Originalbild gerade nachgeladen wird.
  final Set<String> _loadingFullImageIds = {};

  /// Ermitteltes Seitenverhältnis (`width / height`) je Story-ID für die
  /// pixelgenaue Positionierung interaktiver Hitboxen unter `BoxFit.contain`.
  final Map<String, double> _aspectRatioByStory = {};
  final Set<String> _resolvingAspectStoryIds = {};

  /// Aktuell per erstem Tap ausgewählte interaktive Overlay-Hitbox (zeigt die
  /// schwebende Bestätigungs-Pill).
  StoryOverlay? _activeOverlay;

  final TextEditingController _replyController = TextEditingController();
  final FocusNode _replyFocusNode = FocusNode();
  final FocusNode _keyboardFocusNode = FocusNode();

  bool _reactionPickerOpen = false;
  bool _reactionBusy = false;
  bool _sendingReply = false;
  bool _busy = false;
  bool _downloading = false;
  double _verticalDrag = 0;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    _groups = [
      for (final group in widget.groups)
        if (group.stories.isNotEmpty)
          group.copyWith(
            stories: StoriesService.sortChronologically(group.stories),
          ),
    ];

    _groupIndex = _groups.isEmpty
        ? 0
        : widget.initialGroupIndex.clamp(0, _groups.length - 1);

    for (var i = 0; i < _groups.length; i++) {
      final group = _groups[i];
      _storyIndexByUser[group.userId] = widget.service.initialStoryIndex(
        group,
        targetStoryId: i == _groupIndex ? widget.initialStoryId : null,
      );
    }

    _pageController = PageController(initialPage: _groupIndex);
    _replyFocusNode.addListener(_onReplyFocusChanged);
    _replyController.addListener(_onReplyTextChanged);

    if (_groups.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _activateCurrentStory();
      });
    }
  }

  @override
  void dispose() {
    _replyFocusNode
      ..removeListener(_onReplyFocusChanged)
      ..dispose();
    _replyController
      ..removeListener(_onReplyTextChanged)
      ..dispose();
    _keyboardFocusNode.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _onReplyFocusChanged() {
    if (mounted) {
      setState(() {
        if (_replyFocusNode.hasFocus) _reactionPickerOpen = false;
      });
    }
  }

  void _onReplyTextChanged() {
    if (mounted) setState(() {});
  }

  String? get _ownUserId =>
      widget.currentUserId ?? AppScope.maybeOf(context)?.auth.userId;

  bool get _isAdmin =>
      widget.isAdmin ?? (AppScope.maybeOf(context)?.auth.isAdmin ?? false);

  StoryFeedGroup get _currentGroup => _groups[_groupIndex];

  int _storyIndexFor(StoryFeedGroup group) {
    final stored = _storyIndexByUser[group.userId] ?? 0;
    return stored.clamp(0, group.stories.length - 1);
  }

  Story get _currentStory =>
      _currentGroup.stories[_storyIndexFor(_currentGroup)];

  bool _isOwnGroup(StoryFeedGroup group) =>
      _ownUserId != null && group.userId == _ownUserId;

  // ---------------------------------------------------------------------------
  // Active story synchronization
  // ---------------------------------------------------------------------------

  void _activateCurrentStory() {
    if (_groups.isEmpty) return;
    final group = _currentGroup;
    final story = _currentStory;
    if (_activeOverlay != null) {
      setState(() => _activeOverlay = null);
    }
    _resolveStoryAspectRatio(story);
    unawaited(widget.service.markViewed(story.id));
    _markNotificationRead(story.id);
    unawaited(_loadReactions(story.id));
    if (_isOwnGroup(group) || _isAdmin) {
      unawaited(_loadViewCount(story.id));
    }
  }

  void _resolveStoryAspectRatio(Story story) {
    if (story.overlays.isEmpty ||
        _aspectRatioByStory.containsKey(story.id) ||
        _resolvingAspectStoryIds.contains(story.id)) {
      return;
    }
    final fullBytes = _fullImageBytesByStory[story.id];
    final ImageProvider? provider = fullBytes != null
        ? MemoryImage(fullBytes)
        : resolveImageProvider(story.image);
    if (provider == null) return;

    _resolvingAspectStoryIds.add(story.id);
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        _resolvingAspectStoryIds.remove(story.id);
        final w = info.image.width;
        final h = info.image.height;
        if (mounted && w > 0 && h > 0) {
          setState(() => _aspectRatioByStory[story.id] = w / h);
        }
      },
      onError: (_, _) {
        stream.removeListener(listener);
        _resolvingAspectStoryIds.remove(story.id);
      },
    );
    stream.addListener(listener);
  }

  void _openOverlayTarget(StoryOverlay overlay) {
    final route = overlay.route;
    if (route == null) return;
    setState(() => _activeOverlay = null);
    final customNav = widget.onNavigateToRoute;
    if (customNav != null) {
      customNav(route);
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (widget.onClose == null && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      router.go(route);
      return;
    }
    _dismiss();
  }

  void _markNotificationRead(String storyId) {
    final custom = widget.onMarkNotificationRead;
    if (custom != null) {
      custom(storyId);
      return;
    }
    final scope = AppScope.maybeOf(context);
    if (scope == null) return;
    unawaited(() async {
      try {
        final ids = scope.notification.unreadIdsForStory(storyId);
        if (ids.isEmpty) return;
        final token = await scope.auth.getAccessToken();
        await scope.notification.markRead(ids, token: token);
      } catch (_) {
        // Idempotent; der nächste Sync holt den Stand erneut ab.
      }
    }());
  }

  Future<void> _loadReactions(String storyId) async {
    try {
      final reactions = await widget.service.getReactions(storyId);
      if (!mounted) return;
      setState(() => _reactionsByStory[storyId] = reactions);
    } catch (_) {
      // Unkritisch; bestehende Daten bleiben sichtbar.
    }
  }

  Future<void> _loadViewCount(String storyId) async {
    try {
      final detail = await widget.service.getStory(storyId);
      if (!mounted) return;
      setState(() => _viewCountByStory[storyId] = detail.viewCount);
    } catch (_) {
      // Unkritisch; Anzeige bleibt ohne Zähler funktionsfähig.
    }
  }

  Future<void> _loadFullQuality(Story story) async {
    final hash = parseImageSource(story.image).fullQualityHash;
    if (hash == null ||
        _fullImageBytesByStory.containsKey(story.id) ||
        _loadingFullImageIds.contains(story.id)) {
      return;
    }
    final loader =
        DesignScope.mediaLoaderOf(context) ??
        AppScope.maybeOf(context)?.media.loadFullQuality;
    if (loader == null) return;

    setState(() => _loadingFullImageIds.add(story.id));
    try {
      final bytes = await loader(hash);
      if (!mounted) return;
      if (bytes != null && bytes.isNotEmpty) {
        setState(() => _fullImageBytesByStory[story.id] = bytes);
      } else {
        showDesignToast(
          context,
          'Volle Qualität konnte nicht geladen werden.',
          tone: DesignToastTone.danger,
        );
      }
    } catch (_) {
      if (!mounted) return;
      showDesignToast(
        context,
        'Volle Qualität konnte nicht geladen werden.',
        tone: DesignToastTone.danger,
      );
    } finally {
      if (mounted) {
        setState(() => _loadingFullImageIds.remove(story.id));
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Navigation (manual only — no timer)
  // ---------------------------------------------------------------------------

  void _dismiss() {
    final onClose = widget.onClose;
    if (onClose != null) {
      onClose();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _goToGroup(int targetIndex) async {
    if (targetIndex < 0 || targetIndex >= _groups.length) return;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = DesignTheme.of(context).durationNormal;
    if (disableAnimations) {
      _pageController.jumpToPage(targetIndex);
    } else {
      await _pageController.animateToPage(
        targetIndex,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _goBack() {
    if (_groups.isEmpty || _replyFocusNode.hasFocus) return;
    final group = _currentGroup;
    final currentIndex = _storyIndexFor(group);
    if (currentIndex > 0) {
      setState(() {
        _storyIndexByUser[group.userId] = currentIndex - 1;
        _reactionPickerOpen = false;
      });
      _activateCurrentStory();
      return;
    }
    if (_groupIndex > 0) {
      unawaited(_goToGroup(_groupIndex - 1));
    }
  }

  void _goForward() {
    if (_groups.isEmpty || _replyFocusNode.hasFocus) return;
    final group = _currentGroup;
    final currentIndex = _storyIndexFor(group);
    if (currentIndex < group.stories.length - 1) {
      setState(() {
        _storyIndexByUser[group.userId] = currentIndex + 1;
        _reactionPickerOpen = false;
      });
      _activateCurrentStory();
      return;
    }

    if (widget.autoAdvanceUnreadOnly) {
      for (var i = _groupIndex + 1; i < _groups.length; i++) {
        if (widget.service.hasUnviewed(_groups[i])) {
          final nextGroup = _groups[i];
          _storyIndexByUser[nextGroup.userId] = widget.service
              .initialStoryIndex(nextGroup);
          unawaited(_goToGroup(i));
          return;
        }
      }
    }

    _dismiss();
  }

  void _onGroupPageChanged(int newIndex) {
    if (newIndex < 0 || newIndex >= _groups.length) return;
    if (_replyFocusNode.hasFocus) _replyFocusNode.unfocus();
    setState(() {
      _groupIndex = newIndex;
      _reactionPickerOpen = false;
    });
    _activateCurrentStory();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (_replyFocusNode.hasFocus) {
        _replyFocusNode.unfocus();
      } else if (_activeOverlay != null) {
        setState(() => _activeOverlay = null);
      } else if (_reactionPickerOpen) {
        setState(() => _reactionPickerOpen = false);
      } else {
        _dismiss();
      }
      return KeyEventResult.handled;
    }
    if (_replyFocusNode.hasFocus) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _goForward();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _goBack();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_replyFocusNode.hasFocus) return;
    _verticalDrag += details.delta.dy;
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final dragged = _verticalDrag > 100;
    final flung = (details.primaryVelocity ?? 0) > 400;
    _verticalDrag = 0;
    if (!_replyFocusNode.hasFocus && (dragged || flung)) {
      _dismiss();
    }
  }

  // ---------------------------------------------------------------------------
  // Actions: Reactions, Inline Reply, Insights, Options, Memory, Delete, Report
  // ---------------------------------------------------------------------------

  Future<void> _toggleReaction(Story story, String emoji) async {
    if (_reactionBusy) return;
    final userId = _ownUserId;
    final current = _reactionsByStory[story.id] ?? const <StoryReaction>[];
    StoryReaction? mine;
    for (final reaction in current) {
      if (reaction.isMine(userId)) {
        mine = reaction;
        break;
      }
    }

    setState(() => _reactionBusy = true);
    try {
      final updated = mine?.emoji == emoji
          ? await widget.service.removeReaction(story.id)
          : await widget.service.react(story.id, emoji);
      if (!mounted) return;
      setState(() {
        _reactionsByStory[story.id] = updated;
        _reactionPickerOpen = false;
        _reactionBusy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _reactionBusy = false);
      showDesignToast(
        context,
        'Reaktion fehlgeschlagen. Bitte erneut versuchen.',
        tone: DesignToastTone.danger,
      );
    }
  }

  Future<void> _sendInlineReply(StoryFeedGroup group, Story story) async {
    final text = _replyController.text.trim();
    if (text.isEmpty || _sendingReply) return;
    setState(() => _sendingReply = true);
    try {
      final customSender = widget.onSendReply;
      if (customSender != null) {
        await customSender(group.userId, story.id, text);
      } else {
        final chat = AppScope.of(context).chat;
        final conversation = await chat.openConversation(group.userId);
        await chat.sendMessage(conversation.id, text, replyToStoryId: story.id);
      }
      if (!mounted) return;
      _replyController.clear();
      _replyFocusNode.unfocus();
      setState(() => _sendingReply = false);
      showDesignToast(
        context,
        'Antwort gesendet.',
        tone: DesignToastTone.success,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _sendingReply = false);
      final msg =
          e.errorCode == 'story_expired' || e.errorCode == 'story_not_found'
          ? 'Diese Story ist nicht mehr verfügbar.'
          : 'Antwort konnte nicht gesendet werden.';
      showDesignToast(context, msg, tone: DesignToastTone.danger);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sendingReply = false);
      showDesignToast(
        context,
        'Antwort konnte nicht gesendet werden.',
        tone: DesignToastTone.danger,
      );
    }
  }

  Future<void> _openInsights(StoryFeedGroup group, Story story) async {
    final isOwn = _isOwnGroup(group);
    final canViewViewers = isOwn || _isAdmin;
    await showStoryInsightsSheet(
      context,
      storyId: story.id,
      service: widget.service,
      canViewViewers: canViewViewers,
      isAdminForeign: !isOwn && _isAdmin,
    );
  }

  Future<void> _reportStory(StoryFeedGroup group, Story story) async {
    if (_busy) return;
    final isOwn = _isOwnGroup(group);
    final submitted = await showModerationRequestSheet(
      context,
      objectType: ModerationObjectType.story,
      objectId: story.id,
      objectName: 'Story',
      isOwn: isOwn,
      supportedTypes: isOwn
          ? [ModerationRequestType.other]
          : [ModerationRequestType.report, ModerationRequestType.other],
    );
    if (submitted && mounted) {
      showDesignToast(
        context,
        'Meldung gesendet.',
        tone: DesignToastTone.success,
      );
    }
  }

  Future<void> _openOptionsSheet(StoryFeedGroup group, Story story) async {
    final isOwn = _isOwnGroup(group);
    final isAdminForeign = !isOwn && _isAdmin;
    final hasTrip = story.tripId != null && story.tripId!.isNotEmpty;

    final action = await showDesignSheet<_StoryOptionAction>(
      context: context,
      child: _StoryOptionsSheetContent(
        isOwn: isOwn,
        isAdminForeign: isAdminForeign,
        hasTrip: hasTrip,
        canAddStory: isOwn && widget.onAddStory != null,
        canDownload: isOwn && story.image.isNotEmpty,
      ),
    );
    if (action == null || !mounted) return;

    switch (action) {
      case _StoryOptionAction.addStory:
        await _triggerAddStory();
      case _StoryOptionAction.manageMemory:
        await _manageMemory(group, story);
      case _StoryOptionAction.download:
        await _downloadStory(story);
      case _StoryOptionAction.delete:
        await _confirmDelete(group, story);
    }
  }

  Future<void> _triggerAddStory() async {
    final onAdd = widget.onAddStory;
    if (onAdd == null) return;
    _dismiss();
    await onAdd();
  }

  Future<void> _manageMemory(StoryFeedGroup group, Story story) async {
    final isOwn = _isOwnGroup(group);
    final isAdminForeign = !isOwn && _isAdmin;
    final hasTrip = story.tripId != null && story.tripId!.isNotEmpty;

    if (hasTrip) {
      final remove = await showDesignDialog<bool>(
        context: context,
        title: isAdminForeign
            ? '👑 Aus Reise-Erinnerungen entfernen?'
            : 'Aus Reise-Erinnerungen entfernen?',
        message:
            'Die Story bleibt weiterhin regulär sichtbar, wird aber nicht '
            'mehr dauerhaft in den Erinnerungen der Reise gespeichert.',
        cancelLabel: 'Abbrechen',
        confirmLabel: 'Entfernen',
      );
      if (remove != true || !mounted) return;
      setState(() => _busy = true);
      try {
        await widget.service.removeMemoryTrip(story.id);
        if (!mounted) return;
        _updateStoryTripLocally(group.userId, story.id, null);
        setState(() => _busy = false);
        showDesignToast(
          context,
          'Aus Erinnerungen entfernt.',
          tone: DesignToastTone.success,
        );
      } on ApiException catch (e) {
        if (!mounted) return;
        setState(() => _busy = false);
        showDesignToast(
          context,
          travelErrorMessage(e),
          tone: DesignToastTone.danger,
        );
      } catch (_) {
        if (!mounted) return;
        setState(() => _busy = false);
        showDesignToast(
          context,
          'Konnte nicht entfernt werden.',
          tone: DesignToastTone.danger,
        );
      }
      return;
    }

    if (!isOwn) return;
    final scope = AppScope.maybeOf(context);
    if (scope == null) return;

    setState(() => _busy = true);
    List<OngoingTripSummary> trips;
    try {
      trips = await scope.travel.getOngoingTrips(at: story.createdAt);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showDesignToast(
        context,
        'Reisen konnten nicht geladen werden.',
        tone: DesignToastTone.danger,
      );
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    if (trips.isEmpty) {
      showDesignToast(
        context,
        'Keine passende aktive Reise für diese Story gefunden.',
      );
      return;
    }

    final selectedTripId = await showDesignSheet<String>(
      context: context,
      child: _TripPickerSheetContent(trips: trips),
    );
    if (selectedTripId == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.service.setMemoryTrip(story.id, selectedTripId);
      if (!mounted) return;
      _updateStoryTripLocally(group.userId, story.id, selectedTripId);
      setState(() => _busy = false);
      showDesignToast(
        context,
        'In Reise-Erinnerungen gespeichert.',
        tone: DesignToastTone.success,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showDesignToast(
        context,
        travelErrorMessage(e),
        tone: DesignToastTone.danger,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showDesignToast(
        context,
        'Konnte nicht gespeichert werden.',
        tone: DesignToastTone.danger,
      );
    }
  }

  void _updateStoryTripLocally(String userId, String storyId, String? tripId) {
    _groups = [
      for (final g in _groups)
        if (g.userId == userId)
          g.copyWith(
            stories: [
              for (final s in g.stories)
                if (s.id == storyId)
                  s.copyWith(tripId: tripId, clearTripId: tripId == null)
                else
                  s,
            ],
          )
        else
          g,
    ];
  }

  Future<void> _downloadStory(Story story) async {
    if (_downloading || story.image.isEmpty) return;
    setState(() => _downloading = true);
    try {
      final parsed = parseImageSource(story.image);
      final Uint8List? bytes;
      if (parsed.isPreview && parsed.fullQualityHash != null) {
        bytes = await AppScope.of(
          context,
        ).media.loadFullQuality(parsed.fullQualityHash!);
      } else {
        bytes = decodeBase64Image(story.image);
      }
      if (bytes == null || bytes.isEmpty) {
        throw StateError('Bilddaten konnten nicht geladen werden.');
      }
      final format = detectImageFormat(bytes);
      final shortId = story.id.length > 8 ? story.id.substring(0, 8) : story.id;
      final datePart = RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(story.createdAt)
          ? '${story.createdAt.substring(0, 10)}_'
          : '';
      await saveMemoryImageToDevice(
        bytes: bytes,
        filename: 'story_$datePart$shortId.${format.extension}',
        mimeType: format.mimeType,
      );
      if (!mounted) return;
      showDesignToast(
        context,
        'Story gespeichert.',
        tone: DesignToastTone.success,
      );
    } catch (_) {
      if (!mounted) return;
      showDesignToast(
        context,
        'Speichern fehlgeschlagen.',
        tone: DesignToastTone.danger,
      );
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _confirmDelete(StoryFeedGroup group, Story story) async {
    final isOwn = _isOwnGroup(group);
    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: !isOwn && _isAdmin ? '👑 Story löschen?' : 'Story löschen?',
      message: 'Die Story wird dauerhaft entfernt.',
      cancelLabel: 'Abbrechen',
      confirmLabel: 'Löschen',
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.service.delete(story.id);
      if (!mounted) return;
      showDesignToast(
        context,
        'Story gelöscht.',
        tone: DesignToastTone.success,
      );
      _removeDeletedStoryFromSession(group.userId, story.id);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showDesignToast(
        context,
        'Story konnte nicht gelöscht werden.',
        tone: DesignToastTone.danger,
      );
    }
  }

  void _removeDeletedStoryFromSession(String userId, String storyId) {
    final updated = <StoryFeedGroup>[];
    for (final group in _groups) {
      if (group.userId == userId) {
        final remaining = group.stories.where((s) => s.id != storyId).toList();
        if (remaining.isNotEmpty) {
          updated.add(group.copyWith(stories: remaining));
          final prevIdx = _storyIndexByUser[userId] ?? 0;
          _storyIndexByUser[userId] = prevIdx.clamp(0, remaining.length - 1);
        } else {
          _storyIndexByUser.remove(userId);
        }
      } else {
        updated.add(group);
      }
    }

    if (updated.isEmpty) {
      _dismiss();
      return;
    }

    final nextGroupIndex = _groupIndex.clamp(0, updated.length - 1);
    setState(() {
      _groups = updated;
      _groupIndex = nextGroupIndex;
      _busy = false;
      _reactionPickerOpen = false;
    });
    if (_pageController.hasClients &&
        _pageController.page?.round() != nextGroupIndex) {
      _pageController.jumpToPage(nextGroupIndex);
    }
    _activateCurrentStory();
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (_groups.isEmpty) {
      return Scaffold(
        backgroundColor: tokens.mediaBackdrop,
        body: const SizedBox.expand(),
      );
    }

    final group = _currentGroup;
    final storyIndex = _storyIndexFor(group);
    final story = group.stories[storyIndex];
    final isOwn = _isOwnGroup(group);
    final hasOverflowOptions = isOwn || _isAdmin;
    final reactions = _reactionsByStory[story.id] ?? const <StoryReaction>[];
    final viewCount = _viewCountByStory[story.id];
    final isExpired = story.isExpiredAt(DateTime.now().toUtc());
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final parsedImage = parseImageSource(story.image);
    final showHdButton =
        parsedImage.isPreview &&
        parsedImage.fullQualityHash != null &&
        !_fullImageBytesByStory.containsKey(story.id);
    final loadingHd = _loadingFullImageIds.contains(story.id);

    String? myReactionEmoji;
    for (final reaction in reactions) {
      if (reaction.isMine(_ownUserId)) {
        myReactionEmoji = reaction.emoji;
        break;
      }
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0x00000000),
        systemNavigationBarColor: Color(0x00000000),
        systemNavigationBarContrastEnforced: false,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Focus(
        focusNode: _keyboardFocusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          backgroundColor: tokens.mediaBackdrop,
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: _onVerticalDragUpdate,
            onVerticalDragEnd: _onVerticalDragEnd,
            onVerticalDragCancel: () => _verticalDrag = 0,
            child: StoryPinchZoom(
              overlay: Stack(
                fit: StackFit.expand,
                children: [
                  // Tap-Zonen & interaktive Overlay-Hitboxen
                  Positioned.fill(
                    child: _replyFocusNode.hasFocus
                        ? GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _replyFocusNode.unfocus,
                          )
                        : _ViewerTapAndOverlayStage(
                            overlays: story.overlays,
                            imageAspectRatio: _aspectRatioByStory[story.id],
                            activeOverlay: _activeOverlay,
                            onSelectOverlay: (overlay) =>
                                setState(() => _activeOverlay = overlay),
                            onOpenOverlay: _openOverlayTarget,
                            onTapBack: _goBack,
                            onTapForward: _goForward,
                          ),
                  ),

                  // Kopfzeile: Fortschrittssegmente + Autor + Aktionen
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: _ViewerHeader(
                      group: group,
                      story: story,
                      storyIndex: storyIndex,
                      hasOverflowOptions: hasOverflowOptions,
                      busy: _busy || _downloading,
                      onReport: () => _reportStory(group, story),
                      onMore: hasOverflowOptions
                          ? () => _openOptionsSheet(group, story)
                          : null,
                      onClose: _dismiss,
                    ),
                  ),

                  // Fußbereich: Bildunterschrift + Insights bzw. Inline-Reply & Reaktionen
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _ViewerFooter(
                      story: story,
                      isOwn: isOwn,
                      isAdmin: _isAdmin,
                      isExpired: isExpired,
                      reactions: reactions,
                      myReactionEmoji: myReactionEmoji,
                      viewCount: viewCount,
                      pickerOpen: _reactionPickerOpen,
                      reactionBusy: _reactionBusy,
                      sendingReply: _sendingReply,
                      showHdButton: showHdButton,
                      loadingHd: loadingHd,
                      canAddStory: isOwn && widget.onAddStory != null,
                      bottomInset: bottomInset,
                      replyController: _replyController,
                      replyFocusNode: _replyFocusNode,
                      onLoadHd: () => _loadFullQuality(story),
                      onTogglePicker: () => setState(
                        () => _reactionPickerOpen = !_reactionPickerOpen,
                      ),
                      onSelectEmoji: (emoji) => _toggleReaction(story, emoji),
                      onSendReply: () => _sendInlineReply(group, story),
                      onOpenInsights: () => _openInsights(group, story),
                      onAddStory: widget.onAddStory != null
                          ? _triggerAddStory
                          : null,
                    ),
                  ),
                ],
              ),
              child: PageView.builder(
                controller: _pageController,
                physics: _replyFocusNode.hasFocus
                    ? const NeverScrollableScrollPhysics()
                    : null,
                itemCount: _groups.length,
                onPageChanged: _onGroupPageChanged,
                itemBuilder: (context, groupIdx) {
                  final pageGroup = _groups[groupIdx];
                  final activeStory =
                      pageGroup.stories[_storyIndexFor(pageGroup)];
                  return _StoryImageStage(
                    story: activeStory,
                    fullBytes: _fullImageBytesByStory[activeStory.id],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Interactive tap & overlay hitbox stage
// =============================================================================

class _ViewerTapAndOverlayStage extends StatelessWidget {
  const _ViewerTapAndOverlayStage({
    required this.overlays,
    required this.imageAspectRatio,
    required this.activeOverlay,
    required this.onSelectOverlay,
    required this.onOpenOverlay,
    required this.onTapBack,
    required this.onTapForward,
  });

  final List<StoryOverlay> overlays;
  final double? imageAspectRatio;
  final StoryOverlay? activeOverlay;
  final ValueChanged<StoryOverlay?> onSelectOverlay;
  final ValueChanged<StoryOverlay> onOpenOverlay;
  final VoidCallback onTapBack;
  final VoidCallback onTapForward;

  static Rect _computeContainedImageRect(Size viewport, double? aspect) {
    if (viewport.isEmpty) return Rect.zero;
    if (aspect == null || aspect <= 0 || !aspect.isFinite) {
      return Offset.zero & viewport;
    }
    final src = Size(aspect * 1000.0, 1000.0);
    final fitted = applyBoxFit(BoxFit.contain, src, viewport);
    return Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & viewport,
    );
  }

  void _handleStageTap(TapUpDetails details, Size viewport, Rect imageRect) {
    final pos = details.localPosition;

    if (overlays.isNotEmpty && imageRect.contains(pos)) {
      final localInImage = pos - imageRect.topLeft;
      for (var i = overlays.length - 1; i >= 0; i--) {
        final candidate = overlays[i];
        if (hitTestStoryOverlay(
          overlay: candidate,
          stageSize: imageRect.size,
          localPoint: localInImage,
        )) {
          if (activeOverlay?.id == candidate.id) {
            onSelectOverlay(null);
          } else {
            onSelectOverlay(candidate);
          }
          return;
        }
      }
    }

    if (activeOverlay != null) {
      onSelectOverlay(null);
      return;
    }

    if (pos.dx < viewport.width / 3) {
      onTapBack();
    } else {
      onTapForward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        final imageRect = _computeContainedImageRect(
          viewport,
          imageAspectRatio,
        );
        final current = activeOverlay;

        Widget? pill;
        if (current != null && !imageRect.isEmpty) {
          final anchorX = imageRect.left + current.x * imageRect.width;
          final anchorY = imageRect.top + current.y * imageRect.height;
          final halfOverlayH = (current.height * imageRect.height) / 2;
          final showBelow = anchorY < 130;
          final rawTop = showBelow
              ? (anchorY + halfOverlayH + tokens.spaceSm)
              : (anchorY - halfOverlayH - 52);
          final clampedTop = rawTop.clamp(
            84.0,
            (viewport.height - 136.0).clamp(84.0, viewport.height),
          );
          final clampedCenterX = anchorX.clamp(
            tokens.spaceLg,
            (viewport.width - tokens.spaceLg).clamp(
              tokens.spaceLg,
              viewport.width,
            ),
          );

          pill = Positioned(
            top: clampedTop,
            left: tokens.spaceLg,
            right: tokens.spaceLg,
            child: Align(
              alignment: Alignment(
                viewport.width > 0
                    ? ((clampedCenterX / viewport.width) * 2 - 1).clamp(
                        -1.0,
                        1.0,
                      )
                    : 0.0,
                0.0,
              ),
              child: _OverlayActionPill(
                overlay: current,
                onTap: current.route != null
                    ? () => onOpenOverlay(current)
                    : null,
              ),
            ),
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _handleStageTap(d, viewport, imageRect),
            ),
            // Semantisch zugängliche Ziele für Screenreader & Tests
            for (final overlay in overlays)
              if (!imageRect.isEmpty)
                Positioned(
                  left:
                      imageRect.left +
                      (overlay.x - overlay.width / 2) * imageRect.width,
                  top:
                      imageRect.top +
                      (overlay.y - overlay.height / 2) * imageRect.height,
                  width: (overlay.width * imageRect.width).clamp(
                    44.0,
                    viewport.width,
                  ),
                  height: (overlay.height * imageRect.height).clamp(
                    44.0,
                    viewport.height,
                  ),
                  child: IgnorePointer(
                    child: Semantics(button: true, label: overlay.actionLabel),
                  ),
                ),
            ?pill,
          ],
        );
      },
    );
  }
}

class _OverlayActionPill extends StatelessWidget {
  const _OverlayActionPill({required this.overlay, required this.onTap});

  final StoryOverlay overlay;
  final VoidCallback? onTap;

  IconData get _icon => switch (overlay.type) {
    StoryOverlayType.mention => Icons.alternate_email_rounded,
    StoryOverlayType.forumPost => Icons.forum_rounded,
    StoryOverlayType.explorePlace => Icons.place_rounded,
    StoryOverlayType.recipe => Icons.restaurant_menu_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final available = onTap != null;
    final bg = available ? tokens.surface : tokens.mediaScrim;
    final fg = available ? tokens.textHigh : tokens.mediaForegroundMuted;

    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      semanticLabel: overlay.actionLabel,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44, maxWidth: 280),
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spaceMd,
          vertical: tokens.spaceSm,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          border: Border.all(
            color: available ? tokens.primary : tokens.mediaForegroundSubtle,
            width: available ? 1.5 : 1.0,
          ),
          boxShadow: tokens.surfaceShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_icon, size: 18, color: available ? tokens.primary : fg),
            SizedBox(width: tokens.spaceXs),
            Flexible(
              child: DesignText(
                overlay.actionLabel,
                style: DesignTextStyle.label,
                color: fg,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                linkify: false,
              ),
            ),
            if (available) ...[
              SizedBox(width: tokens.spaceXs),
              Icon(Icons.chevron_right_rounded, size: 18, color: fg),
            ],
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Media stage
// =============================================================================

class _StoryImageStage extends StatelessWidget {
  const _StoryImageStage({required this.story, this.fullBytes});

  final Story story;
  final Uint8List? fullBytes;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final placeholder = Center(
      child: Icon(
        Icons.image_rounded,
        color: tokens.mediaForegroundSubtle,
        size: 48,
      ),
    );
    final bytes = fullBytes;
    return ColoredBox(
      color: tokens.mediaBackdrop,
      child: bytes != null
          ? Image.memory(
              bytes,
              key: ValueKey('${story.id}_full'),
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => placeholder,
            )
          : DesignAdaptiveImage(
              key: ValueKey(story.id),
              source: story.image,
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.contain,
              // HD-Button liegt im Viewer-Overlay oberhalb von Tap-Zonen und
              // Footer, damit Taps nicht abgefangen oder verdeckt werden.
              enableHd: false,
              placeholder: placeholder,
            ),
    );
  }
}

// =============================================================================
// Top header (static segmented timeline + author + actions)
// =============================================================================

class _ViewerHeader extends StatelessWidget {
  const _ViewerHeader({
    required this.group,
    required this.story,
    required this.storyIndex,
    required this.hasOverflowOptions,
    required this.busy,
    required this.onReport,
    required this.onMore,
    required this.onClose,
  });

  final StoryFeedGroup group;
  final Story story;
  final int storyIndex;
  final bool hasOverflowOptions;
  final bool busy;
  final VoidCallback onReport;
  final VoidCallback? onMore;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final hasTrip = story.tripId != null && story.tripId!.isNotEmpty;
    final metaLabel = hasTrip
        ? '${formatRelativeDayTime(story.createdAt)} · Erinnerung'
        : formatRelativeDayTime(story.createdAt);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            tokens.mediaScrim,
            tokens.mediaBackdrop.withValues(alpha: 0),
          ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            tokens.spaceSm,
            tokens.spaceLg,
            tokens.spaceMd,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SegmentTimeline(
                total: group.stories.length,
                activeIndex: storyIndex,
              ),
              SizedBox(height: tokens.spaceSm),
              Row(
                children: [
                  DesignAvatar(
                    imageUrl: group.avatar,
                    name: group.displayName,
                    userId: group.userId,
                    size: 36,
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DesignText(
                          group.displayName.trim().isEmpty
                              ? 'Unbekannt'
                              : group.displayName,
                          style: DesignTextStyle.label,
                          color: tokens.mediaForeground,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        DesignText(
                          metaLabel,
                          style: DesignTextStyle.label,
                          color: tokens.mediaForegroundMuted,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: tokens.spaceXs),
                  _MediaCircleButton(
                    icon: Icons.flag_rounded,
                    semanticLabel: 'Story melden',
                    onTap: busy ? null : onReport,
                  ),
                  if (hasOverflowOptions) ...[
                    SizedBox(width: tokens.spaceXs),
                    _MediaCircleButton(
                      icon: Icons.more_horiz_rounded,
                      semanticLabel: 'Weitere Optionen',
                      busy: busy,
                      onTap: busy ? null : onMore,
                    ),
                  ],
                  SizedBox(width: tokens.spaceXs),
                  _MediaCircleButton(
                    icon: Icons.close_rounded,
                    semanticLabel: 'Story schließen',
                    onTap: onClose,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentTimeline extends StatelessWidget {
  const _SegmentTimeline({required this.total, required this.activeIndex});

  final int total;
  final int activeIndex;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Semantics(
      label: 'Story ${activeIndex + 1} von $total',
      child: Row(
        children: [
          for (var i = 0; i < total; i++) ...[
            if (i > 0) SizedBox(width: tokens.spaceXs),
            Expanded(
              child: Container(
                height: tokens.spaceXs * 0.75,
                decoration: BoxDecoration(
                  color: i <= activeIndex
                      ? tokens.mediaForeground
                      : tokens.mediaForegroundSubtle,
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// Bottom footer (caption + own insights OR foreign inline reply & reactions)
// =============================================================================

class _ViewerFooter extends StatelessWidget {
  const _ViewerFooter({
    required this.story,
    required this.isOwn,
    required this.isAdmin,
    required this.isExpired,
    required this.reactions,
    required this.myReactionEmoji,
    required this.viewCount,
    required this.pickerOpen,
    required this.reactionBusy,
    required this.sendingReply,
    required this.showHdButton,
    required this.loadingHd,
    required this.canAddStory,
    required this.bottomInset,
    required this.replyController,
    required this.replyFocusNode,
    required this.onLoadHd,
    required this.onTogglePicker,
    required this.onSelectEmoji,
    required this.onSendReply,
    required this.onOpenInsights,
    required this.onAddStory,
  });

  final Story story;
  final bool isOwn;
  final bool isAdmin;
  final bool isExpired;
  final List<StoryReaction> reactions;
  final String? myReactionEmoji;
  final int? viewCount;
  final bool pickerOpen;
  final bool reactionBusy;
  final bool sendingReply;
  final bool showHdButton;
  final bool loadingHd;
  final bool canAddStory;
  final double bottomInset;
  final TextEditingController replyController;
  final FocusNode replyFocusNode;
  final VoidCallback onLoadHd;
  final VoidCallback onTogglePicker;
  final ValueChanged<String> onSelectEmoji;
  final VoidCallback onSendReply;
  final VoidCallback onOpenInsights;
  final VoidCallback? onAddStory;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final caption = story.caption?.trim();
    final hasCaption = caption != null && caption.isNotEmpty;
    final maxCaptionHeight = MediaQuery.sizeOf(context).height * 0.24;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            tokens.mediaScrim,
            tokens.mediaBackdrop.withValues(alpha: 0),
          ],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            tokens.spaceXl,
            tokens.spaceLg,
            tokens.spaceLg + bottomInset,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showHdButton) ...[
                Align(
                  alignment: Alignment.centerRight,
                  child: _MediaCircleButton(
                    icon: Icons.hd_rounded,
                    semanticLabel: 'Volle Qualität laden',
                    busy: loadingHd,
                    onTap: loadingHd ? null : onLoadHd,
                  ),
                ),
                SizedBox(height: tokens.spaceSm),
              ],
              if (hasCaption) ...[
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxCaptionHeight),
                  child: SingleChildScrollView(
                    child: DesignText(
                      caption,
                      style: DesignTextStyle.body,
                      color: tokens.mediaForeground,
                      linkColor: tokens.mediaForeground,
                    ),
                  ),
                ),
                SizedBox(height: tokens.spaceMd),
              ],
              if (isOwn)
                _OwnFooterBar(
                  viewCount: viewCount,
                  reactions: reactions,
                  canAddStory: canAddStory,
                  onOpenInsights: onOpenInsights,
                  onAddStory: onAddStory,
                )
              else
                _ForeignFooterBar(
                  isAdmin: isAdmin,
                  isExpired: isExpired,
                  reactions: reactions,
                  myReactionEmoji: myReactionEmoji,
                  viewCount: viewCount,
                  pickerOpen: pickerOpen,
                  reactionBusy: reactionBusy,
                  sendingReply: sendingReply,
                  replyController: replyController,
                  replyFocusNode: replyFocusNode,
                  onTogglePicker: onTogglePicker,
                  onSelectEmoji: onSelectEmoji,
                  onSendReply: onSendReply,
                  onOpenInsights: onOpenInsights,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OwnFooterBar extends StatelessWidget {
  const _OwnFooterBar({
    required this.viewCount,
    required this.reactions,
    required this.canAddStory,
    required this.onOpenInsights,
    required this.onAddStory,
  });

  final int? viewCount;
  final List<StoryReaction> reactions;
  final bool canAddStory;
  final VoidCallback onOpenInsights;
  final VoidCallback? onAddStory;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Row(
      children: [
        _ViewCountTrigger(
          viewCount: viewCount,
          isAdminForeign: false,
          onTap: onOpenInsights,
        ),
        if (reactions.isNotEmpty) ...[
          SizedBox(width: tokens.spaceSm),
          Expanded(child: _ReactionAvatarsStrip(reactions: reactions)),
        ] else
          const Spacer(),
        if (canAddStory && onAddStory != null) ...[
          SizedBox(width: tokens.spaceSm),
          _MediaCircleButton(
            icon: Icons.add_rounded,
            semanticLabel: 'Weitere Story hinzufügen',
            onTap: onAddStory,
          ),
        ],
      ],
    );
  }
}

class _ForeignFooterBar extends StatelessWidget {
  const _ForeignFooterBar({
    required this.isAdmin,
    required this.isExpired,
    required this.reactions,
    required this.myReactionEmoji,
    required this.viewCount,
    required this.pickerOpen,
    required this.reactionBusy,
    required this.sendingReply,
    required this.replyController,
    required this.replyFocusNode,
    required this.onTogglePicker,
    required this.onSelectEmoji,
    required this.onSendReply,
    required this.onOpenInsights,
  });

  final bool isAdmin;
  final bool isExpired;
  final List<StoryReaction> reactions;
  final String? myReactionEmoji;
  final int? viewCount;
  final bool pickerOpen;
  final bool reactionBusy;
  final bool sendingReply;
  final TextEditingController replyController;
  final FocusNode replyFocusNode;
  final VoidCallback onTogglePicker;
  final ValueChanged<String> onSelectEmoji;
  final VoidCallback onSendReply;
  final VoidCallback onOpenInsights;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final hasText = replyController.text.trim().isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (reactions.isNotEmpty || isAdmin) ...[
          Row(
            children: [
              if (reactions.isNotEmpty)
                Expanded(child: _ReactionAvatarsStrip(reactions: reactions))
              else
                const Spacer(),
              if (isAdmin) ...[
                if (reactions.isNotEmpty) SizedBox(width: tokens.spaceSm),
                _ViewCountTrigger(
                  viewCount: viewCount,
                  isAdminForeign: true,
                  onTap: onOpenInsights,
                ),
              ],
            ],
          ),
          SizedBox(height: tokens.spaceSm),
        ],
        if (pickerOpen) ...[
          Align(
            alignment: Alignment.centerRight,
            child: _QuickReactionBar(
              selectedEmoji: myReactionEmoji,
              busy: reactionBusy,
              onSelect: onSelectEmoji,
            ),
          ),
          SizedBox(height: tokens.spaceSm),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (!isExpired) ...[
              Expanded(
                child: DesignTextField(
                  controller: replyController,
                  focusNode: replyFocusNode,
                  hint: 'Antworten…',
                  minLines: 1,
                  maxLines: 3,
                  enabled: !sendingReply,
                  onSubmitted: (_) => onSendReply(),
                  semanticLabel: 'Auf Story antworten',
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              if (sendingReply)
                SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: DesignSpinner(
                      size: 20,
                      strokeWidth: 2,
                      color: tokens.mediaForeground,
                    ),
                  ),
                )
              else if (hasText)
                DesignIconButton(
                  icon: Icons.send_rounded,
                  tinted: true,
                  semanticLabel: 'Antwort senden',
                  onPressed: onSendReply,
                ),
              if (hasText || sendingReply) SizedBox(width: tokens.spaceXs),
            ] else
              Expanded(
                child: DesignText(
                  'Abgelaufene Story',
                  style: DesignTextStyle.label,
                  color: tokens.mediaForegroundMuted,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            _ReactionToggleButton(
              emoji: myReactionEmoji,
              active: pickerOpen,
              busy: reactionBusy,
              onTap: reactionBusy ? null : onTogglePicker,
            ),
          ],
        ),
      ],
    );
  }
}

class _QuickReactionBar extends StatelessWidget {
  const _QuickReactionBar({
    required this.selectedEmoji,
    required this.busy,
    required this.onSelect,
  });

  final String? selectedEmoji;
  final bool busy;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceSm,
        vertical: tokens.spaceXs,
      ),
      decoration: BoxDecoration(
        color: tokens.mediaScrim,
        borderRadius: BorderRadius.circular(tokens.radiusPill),
        border: Border.all(color: tokens.mediaForegroundSubtle),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final emoji in kStoryReactionEmojis)
              PressScale(
                onTap: busy ? null : () => onSelect(emoji),
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                semanticLabel: 'Mit $emoji reagieren',
                semanticSelected: emoji == selectedEmoji,
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: emoji == selectedEmoji
                        ? tokens.mediaForegroundSubtle
                        : null,
                  ),
                  child: DesignText(emoji, style: DesignTextStyle.subtitle),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Reusable dark-overlay controls (>= 44x44 touch targets)
// =============================================================================

class _MediaCircleButton extends StatelessWidget {
  const _MediaCircleButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      semanticLabel: semanticLabel,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: tokens.mediaScrim,
          shape: BoxShape.circle,
          border: Border.all(color: tokens.mediaForegroundSubtle),
        ),
        alignment: Alignment.center,
        child: busy
            ? DesignSpinner(
                size: 18,
                strokeWidth: 2,
                color: tokens.mediaForeground,
              )
            : Icon(icon, color: tokens.mediaForeground, size: 20),
      ),
    );
  }
}

class _ReactionToggleButton extends StatelessWidget {
  const _ReactionToggleButton({
    required this.emoji,
    required this.active,
    required this.busy,
    required this.onTap,
  });

  final String? emoji;
  final bool active;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      semanticLabel: emoji == null
          ? 'Reaktion auswählen'
          : 'Reaktion ändern (aktuell $emoji)',
      semanticSelected: active,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: active ? tokens.mediaForegroundSubtle : tokens.mediaScrim,
          shape: BoxShape.circle,
          border: Border.all(color: tokens.mediaForegroundSubtle),
        ),
        alignment: Alignment.center,
        child: busy
            ? DesignSpinner(
                size: 18,
                strokeWidth: 2,
                color: tokens.mediaForeground,
              )
            : emoji != null
            ? DesignText(emoji!, style: DesignTextStyle.subtitle)
            : Icon(
                Icons.add_reaction_outlined,
                color: tokens.mediaForeground,
                size: 20,
              ),
      ),
    );
  }
}

/// Dezenter Ansichten-Indikator (Augen-Symbol + Zahl) mit 44×44-Hit-Target.
///
/// Bleibt optisch kompakt und öffnet beim Antippen das Zuschauer-/Reaktions-
/// Sheet.
class _ViewCountTrigger extends StatelessWidget {
  const _ViewCountTrigger({
    required this.viewCount,
    required this.isAdminForeign,
    required this.onTap,
  });

  final int? viewCount;
  final bool isAdminForeign;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final countText = viewCount == null ? '–' : '$viewCount';
    final prefix = isAdminForeign ? '👑 ' : '';
    final semanticLabel = isAdminForeign
        ? '👑 Zuschauer und Reaktionen anzeigen (${viewCount ?? 0} Ansichten)'
        : 'Zuschauer und Reaktionen anzeigen (${viewCount ?? 0} Ansichten)';

    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      semanticLabel: semanticLabel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Center(
          widthFactor: 1,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.spaceSm,
              vertical: tokens.spaceXs,
            ),
            decoration: BoxDecoration(
              color: tokens.mediaScrim,
              borderRadius: BorderRadius.circular(tokens.radiusPill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (prefix.isNotEmpty)
                  DesignText(
                    prefix,
                    style: DesignTextStyle.label,
                    color: tokens.mediaForeground,
                    maxLines: 1,
                  ),
                Icon(
                  Icons.visibility_rounded,
                  color: tokens.mediaForeground,
                  size: 16,
                ),
                SizedBox(width: tokens.spaceXs),
                DesignText(
                  countText,
                  style: DesignTextStyle.label,
                  color: tokens.mediaForeground,
                  maxLines: 1,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Horizontale, bei Bedarf scrollbare Leiste der Reaktionen: Profilbild mit
/// leicht gekipptem Emoji am unteren rechten Rand.
class _ReactionAvatarsStrip extends StatelessWidget {
  const _ReactionAvatarsStrip({required this.reactions});

  final List<StoryReaction> reactions;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: reactions.length,
        separatorBuilder: (_, _) => SizedBox(width: tokens.spaceSm),
        itemBuilder: (context, index) {
          final reaction = reactions[index];
          final name = reaction.displayName.trim().isEmpty
              ? 'Unbekannt'
              : reaction.displayName.trim();
          return Semantics(
            label: '${reaction.emoji} von $name',
            child: Center(
              child: SizedBox(
                width: 34,
                height: 34,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    DesignAvatar(
                      imageUrl: reaction.avatar,
                      name: name,
                      size: 30,
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Transform.rotate(
                        angle: -0.35,
                        child: DesignText(
                          reaction.emoji,
                          style: DesignTextStyle.label,
                          color: tokens.mediaForeground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// =============================================================================
// Options & Trip-Memory sheets
// =============================================================================

enum _StoryOptionAction { addStory, manageMemory, download, delete }

class _StoryOptionsSheetContent extends StatelessWidget {
  const _StoryOptionsSheetContent({
    required this.isOwn,
    required this.isAdminForeign,
    required this.hasTrip,
    required this.canAddStory,
    required this.canDownload,
  });

  final bool isOwn;
  final bool isAdminForeign;
  final bool hasTrip;
  final bool canAddStory;
  final bool canDownload;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DesignText('Story-Optionen', style: DesignTextStyle.subtitle),
        SizedBox(height: tokens.spaceLg),
        if (canAddStory)
          DesignListTile(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            leading: Icon(
              Icons.add_circle_outline_rounded,
              color: tokens.primary,
            ),
            title: 'Weitere Story hinzufügen',
            onTap: () => Navigator.of(context).pop(_StoryOptionAction.addStory),
          ),
        if (isOwn || (isAdminForeign && hasTrip))
          DesignListTile(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            leading: Icon(
              hasTrip ? Icons.photo_album_rounded : Icons.photo_album_outlined,
              color: hasTrip ? tokens.accentA : tokens.textHigh,
            ),
            title: hasTrip
                ? (isAdminForeign
                      ? '👑 Aus Reise-Erinnerungen entfernen'
                      : 'Aus Reise-Erinnerungen entfernen')
                : 'Als Reise-Erinnerung speichern',
            onTap: () =>
                Navigator.of(context).pop(_StoryOptionAction.manageMemory),
          ),
        if (canDownload)
          DesignListTile(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            leading: Icon(Icons.download_rounded, color: tokens.textHigh),
            title: 'Auf Gerät speichern',
            onTap: () => Navigator.of(context).pop(_StoryOptionAction.download),
          ),
        if (isOwn || isAdminForeign) ...[
          SizedBox(height: tokens.spaceSm),
          const DesignDivider(),
          SizedBox(height: tokens.spaceSm),
          DesignListTile(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            leading: Icon(Icons.delete_outline_rounded, color: tokens.danger),
            title: isAdminForeign ? '👑 Story löschen' : 'Story löschen',
            onTap: () => Navigator.of(context).pop(_StoryOptionAction.delete),
          ),
        ],
      ],
    );
  }
}

class _TripPickerSheetContent extends StatelessWidget {
  const _TripPickerSheetContent({required this.trips});

  final List<OngoingTripSummary> trips;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DesignText(
          'Als Reise-Erinnerung speichern',
          style: DesignTextStyle.subtitle,
        ),
        SizedBox(height: tokens.spaceLg),
        for (final trip in trips)
          DesignListTile(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            leading: Icon(Icons.photo_album_rounded, color: tokens.primary),
            title: trip.name,
            onTap: () => Navigator.of(context).pop(trip.id),
          ),
      ],
    );
  }
}
