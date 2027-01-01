import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';

import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/primitives/design_spinner.dart';

import 'package:go_router/go_router.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/forum_models.dart';
import '../widgets/forum_detail_widgets.dart';
import '../widgets/member_sheet.dart';
import '../widgets/post_type.dart';

class ForumDetailScreen extends StatefulWidget {
  final String id;

  const ForumDetailScreen({super.key, required this.id});

  @override
  State<ForumDetailScreen> createState() => _ForumDetailScreenState();
}

class _ForumDetailScreenState extends State<ForumDetailScreen> {
  ForumDetail? _forum;
  List<FeedPost> _posts = [];
  bool _loading = true;
  bool _postsLoading = false;
  String? _error;
  int _postPage = 1;
  bool _hasMorePosts = true;

  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_forum == null && _loading) {
      _load();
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

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        !_postsLoading &&
        _hasMorePosts) {
      _loadMorePosts();
    }
  }

  Future<void> _refresh() async {
    _postPage = 1;
    _hasMorePosts = true;
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final forumService = AppScope.of(context).forum;
      final forum = await forumService.get(widget.id);
      if (!mounted) return;
      setState(() {
        _forum = forum;
        _loading = false;
      });
      _loadPosts();
    } catch (e, st) {
      developer.log(
        'Forum load error',
        error: e,
        stackTrace: st,
        name: 'forum_detail',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Forum konnte nicht geladen werden.';
      });
    }
  }

  Future<void> _loadPosts() async {
    setState(() => _postsLoading = true);
    try {
      final forumService = AppScope.of(context).forum;
      final response = await forumService.listPosts(
        widget.id,
        page: _postPage,
        limit: 20,
      );
      if (!mounted) return;
      setState(() {
        _posts = response.data;
        _hasMorePosts = response.meta.hasMore;
        _postsLoading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load posts', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() => _postsLoading = false);
    }
  }

  Future<void> _loadMorePosts() async {
    if (_postsLoading || !_hasMorePosts) return;
    setState(() {
      _postPage++;
      _postsLoading = true;
    });
    try {
      final forumService = AppScope.of(context).forum;
      final response = await forumService.listPosts(
        widget.id,
        page: _postPage,
        limit: 20,
      );
      if (!mounted) return;
      setState(() {
        _posts = [..._posts, ...response.data];
        _hasMorePosts = response.meta.hasMore;
        _postsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _postsLoading = false);
    }
  }

  Future<void> _joinForum() async {
    final forum = _forum;
    if (forum == null || forum.isMember) return;
    try {
      await AppScope.of(context).forum.join(forum.id);
      if (!mounted) return;
      showDesignToast(context, 'Forum abonniert.');
      _load();
    } catch (e) {
      developer.log('Join failed', error: e);
      if (!mounted) return;
      showDesignToast(context, 'Beitritt fehlgeschlagen.');
    }
  }

  Future<void> _confirmLeaveForum() async {
    final forum = _forum;
    if (forum == null || !forum.isMember || forum.isTripLinked) return;
    final tokens = DesignTheme.of(context);
    final confirmed = await showDesignSheet<bool>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            'Forum verlassen',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignText(
            'Möchtest du „${forum.name}“ wirklich verlassen? Du erhältst '
            'keine Beiträge mehr im „Für Dich“-Feed.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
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
                  variant: DesignButtonVariant.filled,
                  label: 'Verlassen',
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
      await AppScope.of(context).forum.leave(forum.id);
      if (!mounted) return;
      showDesignToast(context, 'Forum verlassen.');
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      final msg = e.errorCode == 'cannot_leave_trip_forum'
          ? 'Reise-Foren können nicht verlassen werden.'
          : 'Forum konnte nicht verlassen werden.';
      showDesignToast(context, msg);
    } catch (e) {
      developer.log('Leave failed', error: e);
      if (!mounted) return;
      showDesignToast(context, 'Forum konnte nicht verlassen werden.');
    }
  }

  void _showForumMenu() {
    final forum = _forum;
    if (forum == null) return;
    final tokens = DesignTheme.of(context);
    final isAdmin = AppScope.of(context).auth.isAdmin;
    showDesignSheet<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            forum.name,
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignListTile(
            leading: Icon(Icons.people_rounded, color: tokens.textHigh),
            title: 'Mitglieder anzeigen',
            subtitle: '${forum.memberCount} Mitglieder',
            onTap: () {
              Navigator.pop(context);
              _showMembers();
            },
          ),
          if (forum.isMember)
            DesignListTile(
              leading: Icon(Icons.edit_note_rounded, color: tokens.textHigh),
              title: 'Meine Entwürfe',
              onTap: () {
                Navigator.pop(context);
                _showDraftsSheet();
              },
            ),
          if (isAdmin)
            DesignListTile(
              leading: Icon(Icons.edit_rounded, color: tokens.primary),
              title: '👑 Forum bearbeiten',
              subtitle: 'Details & Mitglieder verwalten',
              onTap: () async {
                Navigator.pop(context);
                final deleted = await context.push<bool>(
                  '/admin/foren/${forum.id}',
                );
                if (!mounted) return;
                if (deleted == true) {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/forum');
                  }
                } else {
                  _load();
                }
              },
            ),
          if (forum.isMember && !forum.isTripLinked) ...[
            const DesignDivider(),
            DesignListTile(
              leading: Icon(Icons.exit_to_app_rounded, color: tokens.danger),
              title: 'Forum verlassen',
              onTap: () {
                Navigator.pop(context);
                _confirmLeaveForum();
              },
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showMembers() async {
    try {
      final forumService = AppScope.of(context).forum;
      final response = await forumService.listMembers(widget.id);
      if (!mounted) return;
      if (response.data.isEmpty) {
        showDesignToast(context, 'Keine Mitglieder vorhanden.');
        return;
      }
      MemberSheet.show(context, members: response.data);
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, 'Mitglieder konnten nicht geladen werden.');
    }
  }

  Future<void> _votePost(FeedPost post) async {
    try {
      final forumService = AppScope.of(context).forum;
      if (post.hasVoted) {
        await forumService.removeVotePost(widget.id, post.id);
      } else {
        await forumService.votePost(widget.id, post.id);
      }
      if (!mounted) return;
      setState(() {
        _posts = _posts
            .map(
              (p) => p.id == post.id
                  ? p.copyWith(
                      upvoteCount: p.hasVoted
                          ? (p.upvoteCount > 0 ? p.upvoteCount - 1 : 0)
                          : p.upvoteCount + 1,
                      hasVoted: !p.hasVoted,
                    )
                  : p,
            )
            .toList();
      });
    } catch (e) {
      developer.log('Vote failed', error: e);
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
                  variant: DesignButtonVariant.filled,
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
      final forumService = AppScope.of(context).forum;
      await forumService.deletePost(widget.id, post.id);
      if (!mounted) return;
      setState(() {
        _posts = _posts.where((p) => p.id != post.id).toList();
      });
    } on ApiException catch (e) {
      developer.log('Delete post failed', error: e);
      if (!mounted) return;
      if (e.errorCode == 'edit_window_expired') {
        await showModerationRequestSheet(
          context,
          objectType: ModerationObjectType.forumPost,
          objectId: post.id,
          objectName: post.title ?? post.text ?? 'Beitrag',
          isOwn: true,
        );
      }
    } catch (e) {
      developer.log('Delete post failed', error: e);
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
      final updated = await AppScope.of(
        context,
      ).forum.setPostKeepForever(widget.id, post.id, keepForever: next);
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

  Future<void> _showDraftsSheet() async {
    List<FeedPost>? drafts;
    String? error;
    try {
      final forumService = AppScope.of(context).forum;
      final response = await forumService.listDrafts(widget.id, limit: 50);
      drafts = response.data;
    } catch (e) {
      developer.log('Failed to load drafts', error: e);
      error = 'Entwürfe konnten nicht geladen werden.';
    }
    if (!mounted) return;
    showDesignSheet(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DesignText('Entwürfe', style: DesignTextStyle.subtitle),
          SizedBox(height: DesignTheme.of(context).spaceLg),
          if (error != null)
            Padding(
              padding: EdgeInsets.all(DesignTheme.of(context).spaceLg),
              child: Center(
                child: DesignText(error, color: DesignTheme.of(context).danger),
              ),
            )
          else if (drafts == null)
            Padding(
              padding: EdgeInsets.all(DesignTheme.of(context).spaceLg),
              child: Center(
                child: DesignSpinner(color: DesignTheme.of(context).primary),
              ),
            )
          else if (drafts.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(
                vertical: DesignTheme.of(context).spaceLg,
              ),
              child: Center(
                child: DesignText(
                  'Keine Entwürfe vorhanden.',
                  color: DesignTheme.of(context).textLow,
                ),
              ),
            )
          else
            ...drafts.map((draft) => _draftTile(draft)),
        ],
      ),
    );
  }

  Widget _draftTile(FeedPost draft) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.only(bottom: tokens.spaceSm),
      onTap: () {
        Navigator.pop(context);
        context.go('/forum/${widget.id}/bearbeiten/${draft.id}');
      },
      child: Padding(
        padding: EdgeInsets.all(tokens.spaceSm),
        child: Row(
          children: [
            Icon(postTypeIcon(draft.type), size: 24, color: tokens.textLow),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DesignText(
                    draft.title ?? draft.text ?? 'Entwurf',
                    style: DesignTextStyle.body,
                    color: tokens.textHigh,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: tokens.spaceXs),
                  DesignText(
                    draft.type[0].toUpperCase() + draft.type.substring(1),
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: tokens.textLow),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final auth = AppScope.of(context).auth;

    return DesignSurface(
      child: Stack(
        children: [
          Column(
            children: [
              DesignSubpageHeader(
                leading: DesignIconButton(
                  icon: Icons.arrow_back_rounded,
                  onPressed: () => Navigator.pop(context),
                ),
                title: _forum?.name ?? 'Forum',
                actions: [
                  DesignIconButton(
                    icon: Icons.more_vert_rounded,
                    onPressed: _forum != null ? _showForumMenu : null,
                  ),
                ],
              ),
              Expanded(child: _buildBody(context, tokens, auth)),
            ],
          ),
          if (_forum?.isMember == true)
            Positioned(
              right: tokens.spaceLg,
              bottom: tokens.spaceLg,
              child: DesignFab(
                icon: Icons.add_rounded,
                onPressed: () => context.go('/forum/${widget.id}/erstellen'),
                tooltip: 'Neuer Beitrag',
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, DesignTokens tokens, dynamic auth) {
    if (_loading) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }

    if (_error != null) {
      return Center(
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
            DesignButton(
              variant: DesignButtonVariant.filled,
              label: 'Erneut versuchen',
              onPressed: _load,
            ),
          ],
        ),
      );
    }

    final forum = _forum!;

    return DesignRefreshIndicator(
      onRefresh: _refresh,
      child: SingleChildScrollView(
        controller: _scrollController,
        padding: EdgeInsets.only(
          left: tokens.spaceLg,
          right: tokens.spaceLg,
          top: tokens.spaceSm,
          bottom: tokens.spaceXxl,
        ),
        child: Column(
          children: [
            ForumHeaderCard(
              forum: forum,
              onJoin: forum.isMember ? null : _joinForum,
              onMembersTap: _showMembers,
            ),
            SizedBox(height: tokens.spaceMd),
            const DesignDivider(),
            SizedBox(height: tokens.spaceMd),
            ListenableBuilder(
              listenable: AppScope.of(context).notification,
              builder: (context, _) => ForumPostList(
                postsLoading: _postsLoading,
                posts: _posts,
                isMember: forum.isMember,
                hasMorePosts: _hasMorePosts,
                currentUserId: auth.userId ?? '',
                isAdmin: auth.isAdmin,
                forumId: widget.id,
                unreadPostIds: AppScope.of(
                  context,
                ).notification.unreadPostIdsForForum(widget.id),
                onVote: _votePost,
                onDelete: _deletePost,
                onToggleKeepForever: auth.isAdmin ? _toggleKeepForever : null,
                onReport: _reportPost,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
