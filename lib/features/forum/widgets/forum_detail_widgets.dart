import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_adaptive_image.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/forum_models.dart';
import 'post_card.dart';

class ForumHeaderCard extends StatelessWidget {
  final ForumDetail forum;
  final VoidCallback? onJoin;
  final VoidCallback? onMembersTap;

  const ForumHeaderCard({
    super.key,
    required this.forum,
    this.onJoin,
    this.onMembersTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final hasDescription =
        forum.description != null && forum.description!.isNotEmpty;
    final showJoinButton = !forum.isMember && onJoin != null;

    return DesignCard(
      padding: EdgeInsets.all(tokens.spaceLg),
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DesignAdaptiveImage(
                source: forum.image,
                width: 56,
                height: 56,
                fit: BoxFit.cover,
                enableHd: false,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
                placeholder: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: tokens.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                  ),
                  child: Icon(
                    forum.isTripLinked
                        ? Icons.luggage_rounded
                        : Icons.forum_rounded,
                    size: 26,
                    color: tokens.primary,
                  ),
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hasDescription)
                      DesignText(
                        forum.description!,
                        style: DesignTextStyle.body,
                        color: tokens.textHigh,
                      )
                    else
                      DesignText(
                        forum.name,
                        style: DesignTextStyle.subtitle,
                        color: tokens.textHigh,
                      ),
                    SizedBox(height: tokens.spaceSm),
                    Wrap(
                      spacing: tokens.spaceSm,
                      runSpacing: tokens.spaceXs,
                      children: [
                        DesignChip(
                          label: '${forum.memberCount} Mitglieder',
                          onTap: onMembersTap,
                          semanticLabel: 'Mitglieder anzeigen',
                        ),
                        if (forum.isTripLinked)
                          const DesignChip(label: 'Reise-Forum', selected: true)
                        else if (forum.isMember)
                          const DesignChip(label: 'Abonniert', selected: true),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (showJoinButton) ...[
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              variant: DesignButtonVariant.filled,
              icon: Icons.add_rounded,
              label: 'Forum beitreten',
              fullWidth: true,
              onPressed: onJoin,
            ),
          ],
        ],
      ),
    );
  }
}

class ForumPostList extends StatelessWidget {
  final bool postsLoading;
  final List<FeedPost> posts;
  final bool isMember;
  final bool hasMorePosts;
  final String currentUserId;
  final bool isAdmin;
  final String forumId;
  final void Function(FeedPost post) onVote;
  final void Function(FeedPost post) onDelete;
  final void Function(FeedPost post)? onToggleKeepForever;
  final void Function(String forumId, String postId)? onPostTap;
  final void Function(FeedPost post)? onReport;

  /// Posts mit ungelesener Aktivität (kennzeichnet die zugehörigen
  /// [PostCard]s mit einem pulsierenden Glow).
  final Set<String> unreadPostIds;

  const ForumPostList({
    super.key,
    required this.postsLoading,
    required this.posts,
    required this.isMember,
    required this.hasMorePosts,
    required this.currentUserId,
    required this.isAdmin,
    required this.forumId,
    required this.onVote,
    required this.onDelete,
    this.onToggleKeepForever,
    this.onPostTap,
    this.onReport,
    this.unreadPostIds = const {},
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    if (postsLoading && posts.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceXl),
          child: DesignSpinner(color: tokens.primary),
        ),
      );
    }

    if (posts.isEmpty) {
      return Center(
        child: DesignText(
          isMember
              ? 'Noch keine Posts. Erstelle den ersten Beitrag!'
              : 'Tritt dem Forum bei, um Posts zu sehen.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
      );
    }

    return Column(
      children: [
        ...List.generate(posts.length, (index) {
          final post = posts[index];
          return Padding(
            padding: EdgeInsets.only(bottom: tokens.spaceSm),
            child: PostCard(
              key: ValueKey(post.id),
              post: post,
              currentUserId: currentUserId,
              onTap: () => onPostTap != null
                  ? onPostTap!(forumId, post.id)
                  : context.go('/forum/$forumId/beitrag/${post.id}'),
              onVote: () => onVote(post),
              hasUnread: unreadPostIds.contains(post.id),
              isAdmin: isAdmin,
              onDelete: (post.userId == currentUserId || isAdmin)
                  ? () => onDelete(post)
                  : null,
              onToggleKeepForever: isAdmin && onToggleKeepForever != null
                  ? () => onToggleKeepForever!(post)
                  : null,
              onReport: onReport != null ? () => onReport!(post) : null,
            ),
          );
        }),
        if (hasMorePosts && postsLoading)
          Padding(
            padding: EdgeInsets.all(tokens.spaceLg),
            child: Center(child: DesignSpinner(color: tokens.primary)),
          ),
      ],
    );
  }
}
