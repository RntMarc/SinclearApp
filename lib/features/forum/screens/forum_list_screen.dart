import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../../design/widgets/primitives/design_pulse_dot.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/forum_models.dart';
import '../widgets/forum_manage_sheet.dart';
import '../widgets/post_card.dart';

/// Foren, in denen der eingeloggte Nutzer Mitglied ist („Meine Foren").
List<Forum> joinedForums(Iterable<Forum> forums) =>
    forums.where((forum) => forum.isMember).toList(growable: false);

class ForumListScreen extends StatefulWidget {
  const ForumListScreen({super.key});

  @override
  State<ForumListScreen> createState() => _ForumListScreenState();
}

class _ForumListScreenState extends State<ForumListScreen> {
  final _pageController = PageController();
  final _allKey = GlobalKey<_ForumFeedTabState>();
  final _forYouKey = GlobalKey<_ForumFeedTabState>();

  int _tabIndex = 0;
  ForumFeedFilter _filter = const ForumFeedFilter();
  bool _unreadRefreshed = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_unreadRefreshed) {
      _unreadRefreshed = true;
      _refreshUnread();
    }
  }

  Future<void> _refreshUnread() async {
    try {
      final scope = AppScope.of(context);
      final token = await scope.auth.getAccessToken();
      await scope.notification.refreshUnread(token: token);
    } catch (e) {
      developer.log('refreshUnread failed', error: e);
    }
  }

  Future<void> _openFilterSheet() async {
    final next = await showForumFeedFilterSheet(context, current: _filter);
    if (next == null || !mounted) return;
    setState(() => _filter = next);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _allKey.currentState?.reload();
      _forYouKey.currentState?.reload();
    });
  }

  void _openManageSheet() {
    showForumManageSheet(
      context,
      onMembershipChanged: () {
        _allKey.currentState?.reload();
        _forYouKey.currentState?.reload();
      },
    );
  }

  void _openCreatePostPicker() {
    showForumPickerSheet(context, onManageTap: _openManageSheet);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return DesignSurface(
      child: Stack(
        children: [
          Column(
            children: [
              DesignTabBar(
                index: _tabIndex,
                onChanged: (index) {
                  setState(() => _tabIndex = index);
                  _pageController.animateToPage(
                    index,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                  );
                },
                items: const <DesignTabBarItem>[
                  DesignTabBarItem(
                    icon: Icons.public_rounded,
                    label: 'Alle Beiträge',
                  ),
                  DesignTabBarItem(
                    icon: Icons.bookmark_rounded,
                    label: 'Für Dich',
                  ),
                ],
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  tokens.spaceLg,
                  0,
                  tokens.spaceLg,
                  tokens.spaceSm,
                ),
                child: Row(
                  children: [
                    DesignChip(
                      label: _filter.chipLabel,
                      selected: !_filter.isDefault,
                      onTap: _openFilterSheet,
                      semanticLabel: 'Sortierung und Filter öffnen',
                    ),
                    const Spacer(),
                    ListenableBuilder(
                      listenable: AppScope.of(context).notification,
                      builder: (context, _) {
                        final hasUnread = AppScope.of(context)
                            .notification
                            .unreadForumIds
                            .isNotEmpty;
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (hasUnread) ...[
                              const DesignPulseDot(size: 8),
                              SizedBox(width: tokens.spaceXs),
                            ],
                            DesignButton(
                              variant: DesignButtonVariant.outlined,
                              icon: Icons.forum_rounded,
                              label: 'Foren',
                              onPressed: _openManageSheet,
                              semanticLabel:
                                  'Alle Foren anzeigen und verwalten',
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (index) => setState(() => _tabIndex = index),
                  children: [
                    _ForumFeedTab(
                      key: _allKey,
                      membersOnly: false,
                      filter: _filter,
                      emptyText: 'Noch keine Beiträge vorhanden.',
                      onManageTap: _openManageSheet,
                    ),
                    _ForumFeedTab(
                      key: _forYouKey,
                      membersOnly: true,
                      filter: _filter,
                      emptyText:
                          'Keine Beiträge aus abonnierten Foren. Abonniere '
                          'Foren, um hier deinen persönlichen Feed zu sehen.',
                      showDiscoverButton: true,
                      onManageTap: _openManageSheet,
                    ),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            right: tokens.spaceLg,
            bottom: tokens.spaceLg,
            child: DesignFab(
              icon: Icons.add_rounded,
              onPressed: _openCreatePostPicker,
              tooltip: 'Neuer Beitrag',
            ),
          ),
        ],
      ),
    );
  }
}

class _ForumFeedTab extends StatefulWidget {
  final bool membersOnly;
  final ForumFeedFilter filter;
  final String emptyText;
  final bool showDiscoverButton;
  final VoidCallback onManageTap;

  const _ForumFeedTab({
    super.key,
    required this.membersOnly,
    required this.filter,
    required this.emptyText,
    this.showDiscoverButton = false,
    required this.onManageTap,
  });

  @override
  State<_ForumFeedTab> createState() => _ForumFeedTabState();
}

class _ForumFeedTabState extends State<_ForumFeedTab>
    with AutomaticKeepAliveClientMixin {
  final _scrollController = ScrollController();
  List<FeedPost> _posts = [];
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _page = 1;
  bool _hasMore = true;
  bool _initialized = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      reload();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        !_loading &&
        !_loadingMore &&
        _hasMore) {
      _loadMore();
    }
  }

  Future<void> reload() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
      _hasMore = true;
    });
    try {
      final response = await AppScope.of(context).forum.getFeed(
        page: 1,
        limit: 20,
        membersOnly: widget.membersOnly,
        sort: widget.filter.sort,
        interactionDays: widget.filter.interactionDays,
        onlyWithInteractions: widget.filter.onlyWithInteractions,
      );
      if (!mounted) return;
      setState(() {
        _posts = response.data;
        _hasMore = response.meta.hasMore;
        _loading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load forum feed', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Beiträge konnten nicht geladen werden.';
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() {
      _loadingMore = true;
      _page++;
    });
    try {
      final response = await AppScope.of(context).forum.getFeed(
        page: _page,
        limit: 20,
        membersOnly: widget.membersOnly,
        sort: widget.filter.sort,
        interactionDays: widget.filter.interactionDays,
        onlyWithInteractions: widget.filter.onlyWithInteractions,
      );
      if (!mounted) return;
      setState(() {
        _posts = [..._posts, ...response.data];
        _hasMore = response.meta.hasMore;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _page = _page > 1 ? _page - 1 : 1;
        _loadingMore = false;
      });
    }
  }

  Future<void> _votePost(FeedPost post) async {
    final prev = post;
    setState(() {
      _posts = _posts
          .map(
            (p) => p.id == post.id
                ? p.copyWith(
                    hasVoted: !p.hasVoted,
                    upvoteCount: p.hasVoted
                        ? (p.upvoteCount > 0 ? p.upvoteCount - 1 : 0)
                        : p.upvoteCount + 1,
                  )
                : p,
          )
          .toList();
    });
    try {
      final service = AppScope.of(context).forum;
      if (prev.hasVoted) {
        await service.removeVotePost(prev.forumId, prev.id);
      } else {
        await service.votePost(prev.forumId, prev.id);
      }
    } catch (e) {
      developer.log('Vote failed', error: e);
      if (!mounted) return;
      setState(() {
        _posts = _posts.map((p) => p.id == prev.id ? prev : p).toList();
      });
      showDesignToast(context, 'Bewertung konnte nicht gespeichert werden.');
    }
  }

  Future<void> _deletePost(FeedPost post) async {
    final tokens = DesignTheme.of(context);
    final auth = AppScope.of(context).auth;
    final adminOnly = auth.isAdmin && post.userId != auth.userId;
    final confirmed = await showDesignSheet<bool>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            adminOnly ? '👑 Post löschen' : 'Post löschen',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignText(
            'Möchtest du diesen Post wirklich löschen?',
            style: DesignTextStyle.body,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceXl),
          Row(
            children: [
              Expanded(
                child: DesignButton(
                  variant: DesignButtonVariant.outlined,
                  label: 'Abbrechen',
                  onPressed: () => Navigator.pop(context, false),
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignButton(
                  label: 'Löschen',
                  onPressed: () => Navigator.pop(context, true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await AppScope.of(context).forum.deletePost(post.forumId, post.id);
      if (!mounted) return;
      setState(() => _posts = _posts.where((p) => p.id != post.id).toList());
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.errorCode == 'edit_window_expired') {
        await showModerationRequestSheet(
          context,
          objectType: ModerationObjectType.forumPost,
          objectId: post.id,
          objectName: post.title ?? post.text ?? 'Beitrag',
          isOwn: true,
        );
      } else {
        showDesignToast(context, 'Post konnte nicht gelöscht werden.');
      }
    } catch (e) {
      developer.log('Delete post failed', error: e);
      if (!mounted) return;
      showDesignToast(context, 'Post konnte nicht gelöscht werden.');
    }
  }

  Future<void> _toggleKeepForever(FeedPost post) async {
    final next = !post.keepForever;
    setState(() {
      _posts = _posts
          .map((p) => p.id == post.id ? p.copyWith(keepForever: next) : p)
          .toList();
    });
    try {
      final updated = await AppScope.of(context).forum
          .setPostKeepForever(post.forumId, post.id, keepForever: next);
      if (!mounted) return;
      setState(() {
        _posts = _posts.map((p) => p.id == post.id ? updated : p).toList();
      });
      showDesignToast(
        context,
        updated.keepForever
            ? 'Beitrag wird dauerhaft behalten.'
            : 'Löschschutz aufgehoben.',
      );
    } catch (e) {
      developer.log('Toggle keepForever failed', error: e);
      if (!mounted) return;
      setState(() {
        _posts = _posts
            .map(
              (p) => p.id == post.id
                  ? p.copyWith(keepForever: post.keepForever)
                  : p,
            )
            .toList();
      });
      showDesignToast(context, 'Aufbewahrung konnte nicht geändert werden.');
    }
  }

  void _reportPost(FeedPost post) {
    showModerationRequestSheet(
      context,
      objectType: ModerationObjectType.forumPost,
      objectId: post.id,
      objectName: post.title ?? post.text ?? 'Beitrag',
      isOwn: post.userId == AppScope.of(context).auth.userId,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tokens = DesignTheme.of(context);
    final auth = AppScope.of(context).auth;
    final currentUserId = auth.userId ?? '';

    if (_loading && _posts.isEmpty) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }
    if (_error != null && _posts.isEmpty) {
      return DesignRefreshIndicator(
        onRefresh: reload,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Padding(
            padding: EdgeInsets.all(tokens.spaceXxl),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 48, color: tokens.danger),
                  SizedBox(height: tokens.spaceSm),
                  DesignText(
                    _error!,
                    style: DesignTextStyle.body,
                    color: tokens.textHigh,
                  ),
                  SizedBox(height: tokens.spaceLg),
                  DesignButton(label: 'Erneut versuchen', onPressed: reload),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: AppScope.of(context).notification,
      builder: (context, _) {
        final notification = AppScope.of(context).notification;
        return DesignRefreshIndicator(
          onRefresh: reload,
          child: _posts.isEmpty
              ? SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.spaceXl,
                      vertical: tokens.spaceXxl,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            widget.showDiscoverButton
                                ? Icons.bookmark_border_rounded
                                : Icons.forum_outlined,
                            size: 48,
                            color: tokens.textLow,
                          ),
                          SizedBox(height: tokens.spaceMd),
                          DesignText(
                            widget.emptyText,
                            style: DesignTextStyle.body,
                            color: tokens.textLow,
                          ),
                          if (widget.showDiscoverButton) ...[
                            SizedBox(height: tokens.spaceLg),
                            DesignButton(
                              icon: Icons.forum_rounded,
                              label: 'Foren entdecken',
                              onPressed: widget.onManageTap,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    tokens.spaceLg,
                    tokens.spaceXs,
                    tokens.spaceLg,
                    tokens.spaceXxl + 72,
                  ),
                  itemCount: _posts.length + (_loadingMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index >= _posts.length) {
                      return Padding(
                        padding: EdgeInsets.all(tokens.spaceLg),
                        child: Center(
                          child: DesignSpinner(color: tokens.primary),
                        ),
                      );
                    }
                    final post = _posts[index];
                    return Padding(
                      padding: EdgeInsets.only(bottom: tokens.spaceSm),
                      child: PostCard(
                        key: ValueKey(post.id),
                        post: post,
                        currentUserId: currentUserId,
                        isAdmin: auth.isAdmin,
                        showForumBadge: true,
                        onForumTap: () => context.go('/forum/${post.forumId}'),
                        hasUnread: notification
                            .unreadIdsForPost(post.id)
                            .isNotEmpty,
                        onTap: () => context.go(
                          '/forum/${post.forumId}/beitrag/${post.id}',
                        ),
                        onVote: () => _votePost(post),
                        onDelete: (post.userId == currentUserId || auth.isAdmin)
                            ? () => _deletePost(post)
                            : null,
                        onToggleKeepForever: auth.isAdmin
                            ? () => _toggleKeepForever(post)
                            : null,
                        onReport: () => _reportPost(post),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}
