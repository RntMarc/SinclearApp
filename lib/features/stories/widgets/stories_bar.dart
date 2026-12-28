import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_pulse_dot.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../home/dashboard_controller.dart';
import '../models/stories_models.dart';
import '../screens/story_composer_screen.dart';
import '../screens/story_viewer_screen.dart';
import '../services/stories_service.dart';

const double _avatarSize = 56;
const double _ringPadding = 3;
const double _ringWidth = 2;
const double _circleOuter = _avatarSize + 2 * _ringPadding + 2 * _ringWidth;
const double _labelWidth = 72;

/// Horizontale Story-Kreisreihe oberhalb des Dashboards.
///
/// Anordnung (wie Instagram/WhatsApp):
/// 1. Ganz links immer **„Deine Story“** (eigener Avatar mit `+`-Badge).
/// 2. Danach Personen mit **ungelesenen** Stories (zuletzt aktiv zuerst).
/// 3. Ganz rechts Personen mit **komplett gesehenen** Stories.
///
/// Registriert sich als [DashboardRefreshable] und rendert aus dem
/// sessionweiten Zustand des [StoriesService].
class StoriesBar extends StatefulWidget {
  const StoriesBar({
    required this.controller,
    required this.service,
    this.ownUserId,
    this.onCreateStory,
    super.key,
  });

  final DashboardController controller;
  final StoriesService service;

  /// Optionaler Override für Tests (Standard: `AppScope.auth.userId`).
  final String? ownUserId;

  /// Optionaler Override für die Story-Erstellung (Standard: [startStoryCreation]).
  final Future<bool> Function(BuildContext context)? onCreateStory;

  @override
  State<StoriesBar> createState() => _StoriesBarState();
}

class _StoriesBarState extends State<StoriesBar>
    with AutomaticKeepAliveClientMixin
    implements DashboardRefreshable {
  @override
  bool get wantKeepAlive => true;

  bool _profileRequested = false;

  @override
  void initState() {
    super.initState();
    widget.controller.register(this);
    widget.service.addListener(_onServiceChanged);
    if (widget.service.groups == null) unawaited(refresh());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_profileRequested) {
      _profileRequested = true;
      final scope = AppScope.maybeOf(context);
      if (scope != null && widget.service.ownProfile == null) {
        unawaited(widget.service.ensureOwnProfile(scope.user));
      }
    }
  }

  @override
  void dispose() {
    widget.service.removeListener(_onServiceChanged);
    widget.controller.unregister(this);
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  @override
  Future<void> refresh() {
    final mayFetch =
        widget.controller.inRefreshPass ||
        widget.controller.claimRefreshPass() ||
        widget.service.groups == null;
    if (!mayFetch) return Future.value();
    return widget.service.refreshFeed();
  }

  String? get _ownUserId =>
      widget.ownUserId ?? AppScope.maybeOf(context)?.auth.userId;

  double _barHeight(BuildContext context, DesignTokens tokens) {
    final scaledLabel = MediaQuery.textScalerOf(context).scale(13) * 1.4;
    return tokens.spaceMd +
        _circleOuter +
        tokens.spaceSm +
        scaledLabel +
        tokens.spaceSm;
  }

  Future<void> _createStory() async {
    final runner = widget.onCreateStory ?? startStoryCreation;
    final created = await runner(context);
    if (!created || !mounted) return;
    await widget.service.refreshFeed();
    if (!mounted) return;
    showDesignToast(
      context,
      'Story veröffentlicht.',
      tone: DesignToastTone.success,
    );
  }

  Future<void> _openViewer(
    List<StoryFeedGroup> queue,
    int initialGroupIndex, {
    required bool autoAdvanceUnreadOnly,
    bool allowAddStory = false,
  }) async {
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => StoryViewerScreen(
          groups: queue,
          initialGroupIndex: initialGroupIndex,
          autoAdvanceUnreadOnly: autoAdvanceUnreadOnly,
          service: widget.service,
          onAddStory: allowAddStory ? _createStory : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tokens = DesignTheme.of(context);
    final height = _barHeight(context, tokens);
    final groups = widget.service.groups;
    final error = widget.service.error;

    if (groups == null) {
      return error == null
          ? _StoriesSkeleton(height: height)
          : _StoriesError(height: height, onRetry: refresh);
    }

    final partition = widget.service.partitionForBar(_ownUserId);
    final ownGroup = partition.ownGroup;
    final otherGroups = partition.otherGroups;
    final ownProfile = widget.service.ownProfile;
    final ownName = ownGroup?.displayName ?? ownProfile?.displayName ?? 'Ich';
    final ownAvatar = ownGroup?.avatar ?? ownProfile?.avatar;
    final notification = AppScope.maybeOf(context)?.notification;

    Widget buildList(Set<String> mentionAuthorIds) {
      return SizedBox(
        height: height,
        child: ListView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            tokens.spaceMd,
            tokens.spaceLg,
            tokens.spaceSm,
          ),
          children: [
            _OwnStoryCircle(
              name: ownName,
              avatar: ownAvatar,
              hasStories: ownGroup != null,
              hasUnviewed:
                  ownGroup != null && widget.service.hasUnviewed(ownGroup),
              onTap: ownGroup == null
                  ? _createStory
                  : () => _openViewer(
                      [ownGroup],
                      0,
                      autoAdvanceUnreadOnly: false,
                      allowAddStory: true,
                    ),
              onAddTap: ownGroup != null ? _createStory : null,
            ),
            for (var i = 0; i < otherGroups.length; i++)
              _ContactStoryCircle(
                group: otherGroups[i],
                unviewed: widget.service.hasUnviewed(otherGroups[i]),
                hasUnreadMention: mentionAuthorIds.contains(
                  otherGroups[i].userId,
                ),
                onTap: () =>
                    _openViewer(otherGroups, i, autoAdvanceUnreadOnly: true),
              ),
          ],
        ),
      );
    }

    if (notification == null) {
      return buildList(const <String>{});
    }
    return ListenableBuilder(
      listenable: notification,
      builder: (context, _) => buildList(notification.unreadMentionAuthorIds),
    );
  }
}

class _OwnStoryCircle extends StatelessWidget {
  const _OwnStoryCircle({
    required this.name,
    required this.avatar,
    required this.hasStories,
    required this.hasUnviewed,
    required this.onTap,
    this.onAddTap,
  });

  final String name;
  final String? avatar;
  final bool hasStories;
  final bool hasUnviewed;
  final VoidCallback onTap;
  final VoidCallback? onAddTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final ringColor = hasUnviewed ? tokens.primary : tokens.border;

    final badgeVisual = Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: tokens.primary,
        border: Border.all(color: tokens.surface, width: _ringWidth),
      ),
      alignment: Alignment.center,
      child: Icon(Icons.add_rounded, color: tokens.onPrimary, size: 15),
    );

    return Padding(
      padding: EdgeInsets.only(right: tokens.spaceLg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: _circleOuter,
            height: _circleOuter,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                PressScale(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  semanticLabel: hasStories
                      ? 'Deine Story ansehen'
                      : 'Neue Story erstellen',
                  child: Container(
                    padding: const EdgeInsets.all(_ringPadding),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: ringColor, width: _ringWidth),
                      boxShadow: hasUnviewed ? tokens.glowShadow : null,
                    ),
                    child: DesignAvatar(
                      imageUrl: avatar,
                      name: name,
                      size: _avatarSize,
                    ),
                  ),
                ),
                if (onAddTap != null)
                  Positioned(
                    right: -10,
                    bottom: -10,
                    child: PressScale(
                      onTap: onAddTap,
                      borderRadius: BorderRadius.circular(tokens.radiusPill),
                      semanticLabel: 'Weitere Story hinzufügen',
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(child: badgeVisual),
                      ),
                    ),
                  )
                else
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: IgnorePointer(child: badgeVisual),
                  ),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          SizedBox(
            width: _labelWidth,
            child: DesignText(
              'Deine Story',
              style: DesignTextStyle.label,
              color: tokens.textHigh,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactStoryCircle extends StatelessWidget {
  const _ContactStoryCircle({
    required this.group,
    required this.unviewed,
    required this.onTap,
    this.hasUnreadMention = false,
  });

  final StoryFeedGroup group;
  final bool unviewed;
  final bool hasUnreadMention;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final ringColor = unviewed ? tokens.primary : tokens.border;
    final label = group.displayName.trim().isEmpty
        ? 'Unbekannt'
        : group.displayName;

    return Padding(
      padding: EdgeInsets.only(right: tokens.spaceLg),
      child: PressScale(
        onTap: onTap,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        semanticLabel: unviewed
            ? 'Ungelesene Story von $label öffnen'
            : 'Story von $label erneut ansehen',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(_ringPadding),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: ringColor, width: _ringWidth),
                    boxShadow: unviewed ? tokens.glowShadow : null,
                  ),
                  child: DesignAvatar(
                    imageUrl: group.avatar,
                    name: label,
                    userId: group.userId,
                    size: _avatarSize,
                  ),
                ),
                if (hasUnreadMention)
                  const Positioned(
                    top: 0,
                    right: 0,
                    child: DesignPulseDot(
                      size: 10,
                      semanticLabel: 'Du wurdest erwähnt',
                    ),
                  ),
              ],
            ),
            SizedBox(height: tokens.spaceSm),
            SizedBox(
              width: _labelWidth,
              child: DesignText(
                label,
                style: DesignTextStyle.label,
                color: unviewed ? tokens.textHigh : tokens.textLow,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoriesSkeleton extends StatelessWidget {
  const _StoriesSkeleton({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return SizedBox(
      height: height,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceMd,
          tokens.spaceLg,
          tokens.spaceSm,
        ),
        children: [
          for (var i = 0; i < 4; i++)
            Padding(
              padding: EdgeInsets.only(right: tokens.spaceLg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: _circleOuter,
                    height: _circleOuter,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.surfaceVariant,
                    ),
                  ),
                  SizedBox(height: tokens.spaceSm),
                  Container(
                    width: _labelWidth,
                    height: tokens.spaceMd,
                    decoration: BoxDecoration(
                      color: tokens.surfaceVariant,
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _StoriesError extends StatelessWidget {
  const _StoriesError({required this.height, required this.onRetry});

  final double height;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return SizedBox(
      height: height,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 18, color: tokens.danger),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: DesignText(
                'Stories konnten nicht geladen werden.',
                style: DesignTextStyle.label,
                color: tokens.textLow,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            DesignButton(
              variant: DesignButtonVariant.text,
              label: 'Erneut versuchen',
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}
