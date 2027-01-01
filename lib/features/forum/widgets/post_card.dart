import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart' as app_date;
import '../../../core/utils/spotify_helper.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/forum_models.dart';
import 'post_type.dart';
import 'youtube_thumbnail.dart';
import 'spotify_thumbnail.dart';
import 'og_preview_card.dart';

class PostCard extends StatelessWidget {
  final FeedPost post;
  final String currentUserId;
  final VoidCallback onTap;
  final VoidCallback onVote;
  final VoidCallback? onDelete;
  final VoidCallback? onToggleKeepForever;
  final VoidCallback? onReport;

  /// Admins dürfen fremde Beiträge löschen; die Aktion wird dann mit 👑
  /// gekennzeichnet.
  final bool isAdmin;

  /// Kennzeichnet ungelesene Aktivität in diesem Post mit einem
  /// pulsierenden Karten-Glow.
  final bool hasUnread;

  /// Zeigt ein klickbares Forum-Badge (`post.forumName`) im Kartenkopf an
  /// (für gemischte Feed-Ansichten).
  final bool showForumBadge;

  /// Wird beim Tippen auf das Forum-Badge ausgelöst.
  final VoidCallback? onForumTap;

  const PostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    required this.onTap,
    required this.onVote,
    this.onDelete,
    this.onToggleKeepForever,
    this.onReport,
    this.isAdmin = false,
    this.hasUnread = false,
    this.showForumBadge = false,
    this.onForumTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final typeIcon = postTypeIcon(post.type);
    final typeLabel = postTypeLabel(post.type);
    final isOwn = post.userId == currentUserId;
    final adminDelete = isAdmin && !isOwn;
    final canToggleRetention = isAdmin && onToggleKeepForever != null;
    final canDelete = (isOwn || isAdmin) && onDelete != null;
    final hasForumBadge =
        showForumBadge && post.forumName != null && post.forumName!.isNotEmpty;

    return DesignCard(
      onTap: onTap,
      margin: EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceLg),
      pulseColor: hasUnread ? tokens.accentA : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DesignAvatar(
                imageUrl: post.userImage,
                name: post.userName ?? post.userId,
                userId: post.userId,
                size: 32,
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      post.userName ?? 'Benutzer',
                      style: DesignTextStyle.label,
                      color: tokens.textHigh,
                    ),
                    DesignText(
                      app_date.formatRelativeDate(post.createdAt),
                      style: DesignTextStyle.label,
                      color: tokens.textLow.withValues(alpha: 0.6),
                    ),
                  ],
                ),
              ),
              Icon(typeIcon, size: 16, color: tokens.primary),
              SizedBox(width: tokens.spaceXs),
              DesignText(
                typeLabel,
                style: DesignTextStyle.label,
                color: tokens.primary,
              ),
              if (onReport != null)
                DesignIconButton(icon: Icons.flag_rounded, onPressed: onReport),
              if (canDelete || canToggleRetention)
                DesignIconButton(
                  icon: Icons.more_vert_rounded,
                  onPressed: () {
                    if (canToggleRetention) {
                      _showAdminActionsSheet(
                        context,
                        tokens,
                        adminDelete: adminDelete,
                      );
                    } else {
                      _showDeleteConfirmSheet(
                        context,
                        tokens,
                        adminDelete: adminDelete,
                      );
                    }
                  },
                ),
            ],
          ),
          if (hasForumBadge || post.keepForever) ...[
            SizedBox(height: tokens.spaceSm),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (hasForumBadge)
                  PressScale(
                    onTap: onForumTap,
                    borderRadius: BorderRadius.circular(tokens.radiusPill),
                    semanticButton: onForumTap != null,
                    semanticLabel: 'Forum ${post.forumName}',
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.spaceSm,
                        vertical: tokens.spaceXs / 2 + 2,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.forum_rounded,
                            size: 13,
                            color: tokens.primary,
                          ),
                          SizedBox(width: tokens.spaceXs),
                          Flexible(
                            child: DesignText(
                              post.forumName!,
                              style: DesignTextStyle.label,
                              color: tokens.primary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (post.keepForever)
                  DesignBadge(label: 'Dauerhaft', color: tokens.primary),
              ],
            ),
          ],
          if (post.title != null && post.title!.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            DesignText(
              post.title!,
              style: DesignTextStyle.subtitle,
              color: tokens.textHigh,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (post.text != null && post.text!.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            DesignText(
              post.text!,
              style: DesignTextStyle.body,
              color: tokens.textHigh,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (post.type == 'web') ...[
            if (post.youtubeIds.isNotEmpty) ...[
              SizedBox(height: tokens.spaceSm),
              YouTubeThumbnail(videoId: post.youtubeIds.first),
            ],
            if (post.spotifyItems.isNotEmpty) ...[
              SizedBox(height: tokens.spaceSm),
              SpotifyThumbnail(
                item: post.spotifyItems.first,
                originalUrl: post.webUrls.firstWhere(
                  (u) => SpotifyHelper.parseUrl(u) != null,
                  orElse: () => post.webUrls.first,
                ),
              ),
            ],
            if (post.genericUrls.isNotEmpty) ...[
              SizedBox(height: tokens.spaceSm),
              OgPreviewCard(url: post.genericUrls.first),
            ],
          ],
          if (post.type == 'video' && post.youtubeVideoIds.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            YouTubeThumbnail(videoId: post.youtubeVideoIds.first),
          ],
          if (post.type == 'music' && post.spotifyMusicItems.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            SpotifyThumbnail(
              item: post.spotifyMusicItems.first,
              originalUrl: post.urls
                  .firstWhere(
                    (u) => u.platform.toLowerCase().contains('spotify'),
                  )
                  .url,
            ),
          ],
          ..._linkListEntries(tokens, post),
          SizedBox(height: tokens.spaceMd),
          Row(
            children: [
              Semantics(
                button: true,
                toggled: post.hasVoted,
                label:
                    '${post.hasVoted ? 'Gefällt mir entfernen' : 'Gefällt mir'}, '
                    '${post.upvoteCount} Stimmen',
                child: PressScale(
                  onTap: onVote,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          post.hasVoted
                              ? Icons.thumb_up_rounded
                              : Icons.thumb_up_outlined,
                          size: 18,
                          color: post.hasVoted
                              ? tokens.primary
                              : tokens.textLow,
                        ),
                        SizedBox(width: tokens.spaceXs),
                        DesignText(
                          '${post.upvoteCount}',
                          style: DesignTextStyle.label,
                          color: post.hasVoted
                              ? tokens.primary
                              : tokens.textLow,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(width: tokens.spaceLg),
              Icon(
                Icons.chat_bubble_outline_rounded,
                size: 18,
                color: tokens.textLow,
              ),
              SizedBox(width: tokens.spaceXs),
              DesignText(
                '${post.commentCount}',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showAdminActionsSheet(
    BuildContext context,
    DesignTokens tokens, {
    required bool adminDelete,
  }) {
    final keepForever = post.keepForever;
    showDesignSheet(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            'Beitrag-Aktionen',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignListTile(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            leading: Icon(
              keepForever
                  ? Icons.bookmark_remove_rounded
                  : Icons.bookmark_add_rounded,
              color: tokens.primary,
            ),
            title: keepForever
                ? '👑 Löschschutz aufheben'
                : '👑 Dauerhaft behalten',
            subtitle: keepForever
                ? 'Wird wieder nach 3 Jahren automatisch gelöscht.'
                : 'Von der automatischen Löschung nach 3 Jahren ausnehmen.',
            onTap: () {
              Navigator.pop(context);
              onToggleKeepForever!();
            },
          ),
          if (onDelete != null) ...[
            SizedBox(height: tokens.spaceXs),
            DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(Icons.delete_outline_rounded, color: tokens.danger),
              title: adminDelete ? '👑 Post löschen' : 'Post löschen',
              onTap: () {
                Navigator.pop(context);
                onDelete!();
              },
            ),
          ],
        ],
      ),
    );
  }

  void _showDeleteConfirmSheet(
    BuildContext context,
    DesignTokens tokens, {
    required bool adminDelete,
  }) {
    showDesignSheet(
      context: context,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignText(
              adminDelete ? '👑 Post löschen' : 'Post löschen',
              style: DesignTextStyle.subtitle,
              color: tokens.textHigh,
            ),
            SizedBox(height: tokens.spaceLg),
            DesignText(
              'Möchtest du diesen Post wirklich löschen?',
              style: DesignTextStyle.body,
              color: tokens.textHigh,
            ),
            SizedBox(height: tokens.spaceLg),
            Row(
              children: [
                Expanded(
                  child: DesignButton(
                    variant: DesignButtonVariant.outlined,
                    label: 'Abbrechen',
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: DesignButton(
                    variant: DesignButtonVariant.filled,
                    label: 'Löschen',
                    onPressed: () {
                      Navigator.pop(context);
                      onDelete!();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _linkListEntries(DesignTokens tokens, FeedPost post) {
    final links = post.type == 'video' || post.type == 'music'
        ? post.genericMusicUrls
        : post.type != 'web' && post.type != 'text'
        ? post.urls
        : const <MusicUrl>[];
    if (links.isEmpty) return const [];
    return [
      SizedBox(height: tokens.spaceSm),
      ...links.map(
        (url) => Padding(
          padding: EdgeInsets.only(bottom: tokens.spaceXs),
          child: Row(
            children: [
              Icon(Icons.link_rounded, size: 16, color: tokens.textLow),
              const SizedBox(width: 6),
              Expanded(
                child: DesignText(
                  '${url.platform} – ${Uri.tryParse(url.url)?.host ?? url.url}',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }
}
