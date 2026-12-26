import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/stories_models.dart';
import '../services/stories_service.dart';
import 'story_viewer_screen.dart';

/// Öffnet den Story-Viewer für eine konkrete Story-ID (`/stories/:id`),
/// z. B. aus Benachrichtigungen, Chat-Story-Zitaten oder dem Admin-Bereich.
///
/// Lädt zunächst den aktiven Feed. Ist die Story abgelaufen (z. B. innerhalb
/// der 30-Tage-Moderationsfrist oder als dauerhafte Reise-Erinnerung), fällt
/// der Screen automatisch auf `GET /stories/{id}` zurück.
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
  List<StoryFeedGroup>? _groups;
  int _initialGroupIndex = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    final service = AppScope.of(context).stories;
    _service = service;

    try {
      final response = await service.feed();
      final groups = response.data;
      final groupIndex = groups.indexWhere(
        (g) => g.stories.any((s) => s.id == widget.storyId),
      );
      if (groupIndex >= 0) {
        if (!mounted) return;
        setState(() {
          _groups = groups;
          _initialGroupIndex = groupIndex;
          _loading = false;
        });
        return;
      }
    } catch (_) {
      // Fallback über Einzeltreffer `GET /stories/{id}` versuchen.
    }

    try {
      final detail = await service.getStory(widget.storyId);
      if (!mounted) return;
      setState(() {
        _groups = [StoryFeedGroup.fromDetail(detail)];
        _initialGroupIndex = 0;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Story nicht gefunden oder nicht mehr verfügbar.';
      });
    }
  }

  void _close() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    final service = _service;
    if (groups != null && service != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _close();
        },
        child: StoryViewerScreen(
          groups: groups,
          initialGroupIndex: _initialGroupIndex,
          initialStoryId: widget.storyId,
          autoAdvanceUnreadOnly: false,
          service: service,
          onClose: _close,
        ),
      );
    }

    final tokens = DesignTheme.of(context);
    return Scaffold(
      backgroundColor: tokens.mediaBackdrop,
      body: Center(
        child: _loading
            ? DesignSpinner(color: tokens.mediaForeground)
            : Padding(
                padding: EdgeInsets.all(tokens.spaceXl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_stories_rounded,
                      color: tokens.mediaForegroundMuted,
                      size: 48,
                    ),
                    SizedBox(height: tokens.spaceLg),
                    DesignText(
                      _error ?? 'Story konnte nicht geladen werden.',
                      style: DesignTextStyle.body,
                      color: tokens.mediaForeground,
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: tokens.spaceXl),
                    DesignButton(
                      label: 'Zurück',
                      variant: DesignButtonVariant.outlined,
                      onPressed: _close,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
