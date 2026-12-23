import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/image_provider_helper.dart';
import '../models/stories_models.dart';
import '../services/stories_service.dart';
import '../widgets/story_page.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../widgets/story_viewer.dart';

/// Öffnet den Story-Viewer für eine bestimmte Story-ID, wie sie aus
/// Benachrichtigungs-Tiefenlinks kommt.
///
/// Die Seite lädt den Feed, findet die zugehörige Story-Gruppe und zeigt den
/// [StoryViewer] direkt als Seiteninhalt an — ohne zusätzlich gepushte Route.
/// Schließen (Story durchgespielt, X, Wisch nach unten, Löschen, Melden oder
/// System-Zurück) führt immer zurück auf das Dashboard.
class StoryDeepLinkScreen extends StatefulWidget {
  const StoryDeepLinkScreen({required this.storyId, super.key});

  final String storyId;

  @override
  State<StoryDeepLinkScreen> createState() => _StoryDeepLinkScreenState();
}

class _StoryDeepLinkScreenState extends State<StoryDeepLinkScreen> {
  bool _started = false;
  bool _loading = true;
  String? _error;
  StoriesService? _service;

  /// Aufgebauter Viewer-Inhalt; `null`, solange geladen oder fehlerhaft.
  List<StoryItem>? _items;
  int _initialIndex = 0;
  Map<String, bool> _deletableById = const <String, bool>{};
  Map<String, bool> _reportableById = const <String, bool>{};
  Map<String, String> _createdAtById = const <String, String>{};
  Map<String, String> _imageById = const <String, String>{};
  List<String> _storyIds = const <String>[];

  /// ID der im geöffneten Viewer aktuell sichtbaren Story (für die
  /// Löschen-/Melden-Buttons im Viewer).
  final ValueNotifier<String?> _currentStory = ValueNotifier<String?>(null);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _openStory();
  }

  @override
  void dispose() {
    _currentStory.dispose();
    super.dispose();
  }

  Future<void> _openStory() async {
    final scope = AppScope.of(context);
    final service = scope.stories;
    _service = service;
    final ownId = scope.auth.userId;
    final isAdmin = scope.auth.isAdmin;

    List<StoryFeedGroup> groups;
    try {
      groups = (await service.feed()).data;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Story konnte nicht geladen werden.';
      });
      return;
    }

    // Gruppe finden, die die gesuchte Story enthält. Der Viewer startet —
    // wie beim manuellen Antippen — am Anfang der Gruppe.
    int groupIndex = -1;
    for (var g = 0; g < groups.length; g++) {
      if (groups[g].stories.any((s) => s.id == widget.storyId)) {
        groupIndex = g;
        break;
      }
    }

    if (!mounted) return;

    if (groupIndex < 0) {
      setState(() {
        _loading = false;
        _error = 'Story nicht gefunden.';
      });
      return;
    }

    final items = _toStoryItems(groups);
    final deletableById = <String, bool>{
      for (final group in groups)
        for (final story in group.stories)
          story.id: isAdmin || group.userId == ownId,
    };
    final reportableById = <String, bool>{
      for (final group in groups)
        for (final story in group.stories) story.id: group.userId != ownId,
    };
    final createdAtById = <String, String>{
      for (final group in groups)
        for (final story in group.stories) story.id: story.createdAt,
    };
    final imageById = <String, String>{
      for (final group in groups)
        for (final story in group.stories) story.id: story.image,
    };
    final storyIds = [
      for (final group in groups)
        for (final story in group.stories) story.id,
    ];

    setState(() {
      _items = items;
      _initialIndex = groupIndex;
      _deletableById = deletableById;
      _reportableById = reportableById;
      _createdAtById = createdAtById;
      _imageById = imageById;
      _storyIds = storyIds;
      _loading = false;
    });
  }

  void _goHome() {
    if (!mounted) return;
    context.go('/home');
  }

  List<StoryItem> _toStoryItems(List<StoryFeedGroup> groups) {
    return [
      for (final group in groups)
        StoryItem(
          userId: group.userId,
          name: group.displayName,
          thumbnail:
              resolveImageProvider(group.avatar) ??
              const AssetImage('assets/logo.png'),
          stories: [
            for (final story in group.stories)
              buildStoryPage(
                story: story,
                onShown: _onStoryShown,
                service: _service,
              ),
          ],
        ),
    ];
  }

  void _onStoryShown(String id) {
    unawaited(_service?.markViewed(id));
    _markStoryNotificationRead(id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _currentStory.value = id;
    });
  }

  /// Markiert `story_post`-Benachrichtigungen der angesehenen Story als
  /// gelesen (analog zu `stories_bar.dart`).
  void _markStoryNotificationRead(String id) {
    final scope = AppScope.of(context);
    unawaited(() async {
      try {
        final ids = scope.notification.unreadIdsForStory(id);
        if (ids.isEmpty) return;
        final token = await scope.auth.getAccessToken();
        await scope.notification.markRead(ids, token: token);
      } catch (_) {
        // Idempotent; der nächste Abruf liefert den Stand erneut.
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final service = _service;

    if (items != null && service != null) {
      // Der Viewer ist der Seiteninhalt selbst: genau eine Route, ein
      // definierter Schließ-Pfad. Die System-Zurück-Geste würde sonst die
      // einzige Seite poppen und die App verlassen.
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _goHome();
        },
        child: StoryViewer(
          items: items,
          initialIndex: _initialIndex,
          initialStoryId: widget.storyId,
          service: service,
          currentStoryId: _currentStory,
          deletableById: _deletableById,
          reportableById: _reportableById,
          createdAtById: _createdAtById,
          imageById: _imageById,
          storyIds: _storyIds,
          onClose: _goHome,
          onDeleted: () {},
          onReported: () {},
        ),
      );
    }

    final tokens = DesignTheme.of(context);
    if (_loading) {
      return Scaffold(
        backgroundColor: tokens.mediaBackdrop,
        body: Center(child: DesignSpinner(color: tokens.mediaForeground)),
      );
    }
    return Scaffold(
      backgroundColor: tokens.mediaBackdrop,
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceXl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.error_outline,
                color: tokens.mediaForegroundMuted,
                size: 48,
              ),
              SizedBox(height: tokens.spaceLg),
              DesignText(
                _error ?? 'Unbekannter Fehler',
                style: DesignTextStyle.body,
                color: tokens.mediaForeground,
                textAlign: TextAlign.center,
              ),
              SizedBox(height: tokens.spaceXl),
              DesignButton(
                label: 'Zum Dashboard',
                variant: DesignButtonVariant.outlined,
                onPressed: _goHome,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
