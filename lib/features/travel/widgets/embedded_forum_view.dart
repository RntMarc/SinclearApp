import 'dart:async';
import 'dart:developer' as developer;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../forum/models/forum_models.dart';
import '../../forum/widgets/forum_detail_widgets.dart';

/// Eingebettete Forum-Ansicht innerhalb einer Reise oder eines Events.
class EmbeddedForumView extends StatefulWidget {
  final String forumId;

  const EmbeddedForumView({super.key, required this.forumId});

  @override
  State<EmbeddedForumView> createState() => _EmbeddedForumViewState();
}

class _EmbeddedForumViewState extends State<EmbeddedForumView> {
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
    if (_forum == null && _loading) _load();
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
      final forum = await forumService.get(widget.forumId);
      if (!mounted) return;
      setState(() {
        _forum = forum;
        _loading = false;
      });
      await _loadPosts();
    } catch (e, st) {
      developer.log('Failed to load forum', error: e, stackTrace: st);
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
        widget.forumId,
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
      showDesignToast(context, describeApiError(e));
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
        widget.forumId,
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
      setState(() {
        if (_postPage > 1) _postPage--;
        _postsLoading = false;
      });
      showDesignToast(context, describeApiError(e));
    }
  }

  Future<void> _votePost(FeedPost post) async {
    try {
      final forumService = AppScope.of(context).forum;
      if (post.hasVoted) {
        await forumService.removeVotePost(widget.forumId, post.id);
      } else {
        await forumService.votePost(widget.forumId, post.id);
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
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    }
  }

  Future<void> _deletePost(FeedPost post) async {
    final auth = AppScope.of(context).auth;
    final isAdminDelete = auth.isAdmin && post.userId != auth.userId;
    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: isAdminDelete ? '👑 Post löschen' : 'Post löschen',
      message: 'Möchtest du diesen Post wirklich löschen?',
      cancelLabel: 'Abbrechen',
      confirmLabel: 'Löschen',
    );
    if (confirmed != true || !mounted) return;

    try {
      final forumService = AppScope.of(context).forum;
      await forumService.deletePost(widget.forumId, post.id);
      if (!mounted) return;
      setState(() {
        _posts = _posts.where((p) => p.id != post.id).toList();
      });
    } catch (e) {
      developer.log('Delete post failed', error: e);
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    }
  }

  Future<void> _openPost(String forumId, String postId) async {
    await context.push('/forum/$forumId/beitrag/$postId');
    if (mounted) unawaited(_refresh());
  }

  Future<void> _openCreatePost() async {
    await context.push('/forum/${widget.forumId}/erstellen');
    if (mounted) unawaited(_refresh());
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final auth = AppScope.of(context).auth;

    if (_loading) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 48, color: tokens.danger),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                _error!,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                textAlign: TextAlign.center,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceLg),
              DesignButton(
                variant: DesignButtonVariant.filled,
                label: 'Erneut versuchen',
                onPressed: _load,
              ),
            ],
          ),
        ),
      );
    }

    final forum = _forum!;

    return Column(
      children: [
        Expanded(
          child: DesignRefreshIndicator(
            onRefresh: _refresh,
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(
                left: tokens.spaceLg,
                right: tokens.spaceLg,
                top: tokens.spaceSm,
                bottom: tokens.spaceXxl,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Column(
                    children: [
                      ForumHeaderCard(forum: forum),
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
                          forumId: widget.forumId,
                          unreadPostIds: AppScope.of(
                            context,
                          ).notification.unreadPostIdsForForum(widget.forumId),
                          onVote: _votePost,
                          onDelete: _deletePost,
                          onPostTap: _openPost,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_forum?.isMember == true)
          Padding(
            padding: EdgeInsets.all(tokens.spaceLg),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: DesignButton(
                  variant: DesignButtonVariant.filled,
                  icon: Icons.add_rounded,
                  label: 'Neuer Beitrag',
                  fullWidth: true,
                  onPressed: _openCreatePost,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
