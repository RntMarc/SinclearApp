import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/stories_models.dart';
import '../services/stories_service.dart';

/// Öffnet das Insights-Bottom-Sheet für eine Story.
///
/// - Bei [canViewViewers] (`true` für Ersteller und Admins) werden Zuschauer
///   und ihre Reaktionen zusammengeführt angezeigt. Bei fremden Stories trägt
///   der Titel für Admins die Krone (`👑 Zuschauer & Reaktionen`).
/// - Bei [canViewViewers] == `false` werden ausschließlich die öffentlichen
///   Reaktionen angezeigt.
Future<void> showStoryInsightsSheet(
  BuildContext context, {
  required String storyId,
  required StoriesService service,
  required bool canViewViewers,
  bool isAdminForeign = false,
}) {
  return showDesignSheet<void>(
    context: context,
    child: _StoryInsightsContent(
      storyId: storyId,
      service: service,
      canViewViewers: canViewViewers,
      isAdminForeign: isAdminForeign,
    ),
  );
}

class _StoryInsightsContent extends StatefulWidget {
  const _StoryInsightsContent({
    required this.storyId,
    required this.service,
    required this.canViewViewers,
    required this.isAdminForeign,
  });

  final String storyId;
  final StoriesService service;
  final bool canViewViewers;
  final bool isAdminForeign;

  @override
  State<_StoryInsightsContent> createState() => _StoryInsightsContentState();
}

class _StoryInsightsContentState extends State<_StoryInsightsContent> {
  bool _loading = true;
  String? _error;
  List<StoryViewerItem> _viewers = const [];
  List<StoryReaction> _reactions = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      if (widget.canViewViewers) {
        final results = await Future.wait<Object>([
          widget.service.getViewers(widget.storyId),
          widget.service.getReactions(widget.storyId),
        ]);
        if (!mounted) return;
        setState(() {
          _viewers = results[0] as List<StoryViewerItem>;
          _reactions = results[1] as List<StoryReaction>;
          _loading = false;
        });
      } else {
        final reactions = await widget.service.getReactions(widget.storyId);
        if (!mounted) return;
        setState(() {
          _reactions = reactions;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.statusCode == 403
            ? 'Keine Berechtigung.'
            : 'Daten konnten nicht geladen werden.';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Daten konnten nicht geladen werden.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final title = widget.canViewViewers
        ? (widget.isAdminForeign
              ? '👑 Zuschauer & Reaktionen'
              : 'Zuschauer & Reaktionen')
        : 'Reaktionen';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesignText(title, style: DesignTextStyle.subtitle),
        SizedBox(height: tokens.spaceLg),
        if (_loading)
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceXl),
            child: const Center(child: DesignSpinner()),
          )
        else if (_error != null)
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
            child: Center(
              child: DesignText(
                _error!,
                style: DesignTextStyle.body,
                color: tokens.textLow,
                textAlign: TextAlign.center,
              ),
            ),
          )
        else if (widget.canViewViewers)
          _buildViewersAndReactions(tokens)
        else
          _buildReactionsOnly(tokens),
      ],
    );
  }

  Widget _buildViewersAndReactions(DesignTokens tokens) {
    final reactionByUser = <String, StoryReaction>{
      for (final reaction in _reactions) reaction.userId: reaction,
    };
    final viewerIds = {for (final v in _viewers) v.userId};
    final extraReactions = [
      for (final reaction in _reactions)
        if (!viewerIds.contains(reaction.userId)) reaction,
    ];

    if (_viewers.isEmpty && extraReactions.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
        child: Center(
          child: DesignText(
            'Noch niemand hat diese Story gesehen.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final viewer in _viewers)
          _InsightRow(
            name: viewer.displayName,
            avatar: viewer.avatar,
            timestamp: formatRelativeDayTime(viewer.viewedAt),
            emoji: reactionByUser[viewer.userId]?.emoji,
          ),
        if (extraReactions.isNotEmpty) ...[
          if (_viewers.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            const DesignDivider(),
            SizedBox(height: tokens.spaceSm),
          ],
          for (final reaction in extraReactions)
            _InsightRow(
              name: reaction.displayName,
              avatar: reaction.avatar,
              timestamp: formatRelativeDayTime(reaction.createdAt),
              emoji: reaction.emoji,
            ),
        ],
      ],
    );
  }

  Widget _buildReactionsOnly(DesignTokens tokens) {
    if (_reactions.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
        child: Center(
          child: DesignText(
            'Noch keine Reaktionen.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final reaction in _reactions)
          _InsightRow(
            name: reaction.displayName,
            avatar: reaction.avatar,
            timestamp: formatRelativeDayTime(reaction.createdAt),
            emoji: reaction.emoji,
          ),
      ],
    );
  }
}

class _InsightRow extends StatelessWidget {
  const _InsightRow({
    required this.name,
    required this.avatar,
    required this.timestamp,
    this.emoji,
  });

  final String name;
  final String? avatar;
  final String timestamp;
  final String? emoji;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final label = name.trim().isEmpty ? 'Unbekannt' : name.trim();
    return DesignListTile(
      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
      leading: DesignAvatar(imageUrl: avatar, name: label, size: 40),
      title: label,
      subtitle: timestamp,
      trailing: emoji != null
          ? Semantics(
              label: 'Reaktion $emoji',
              child: DesignText(emoji!, style: DesignTextStyle.subtitle),
            )
          : null,
    );
  }
}
