import 'dart:async';
import 'dart:convert';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/bowling_models.dart';
import '../utils/game_error_messages.dart';
import '../widgets/bowling_scoreboard.dart';

/// Detailansicht eines Bowling-Matches (alle Runden im Scoreboard-Stil
/// Variante A, Belegfoto, Gewinner, Bearbeiten & Löschen).
class BowlingMatchDetailScreen extends StatefulWidget {
  const BowlingMatchDetailScreen({required this.matchId, super.key});

  final String matchId;

  @override
  State<BowlingMatchDetailScreen> createState() =>
      _BowlingMatchDetailScreenState();
}

class _BowlingMatchDetailScreenState extends State<BowlingMatchDetailScreen> {
  BowlingMatch? _match;
  BowlingMatchPhoto? _photo;
  bool _loading = true;
  bool _loadingFullPhoto = false;
  String? _error;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final scope = AppScope.of(context);
      final match = await scope.games.bowling.getMatch(widget.matchId);
      BowlingMatchPhoto? photo;
      if (match.hasPhoto) {
        try {
          photo = await scope.games.bowling.getMatchPhoto(
            widget.matchId,
            lowData: scope.networkQuality.lowData,
          );
        } catch (_) {}
      }
      // Ungelesene Bowling-Match-Benachrichtigungen beim Öffnen als gelesen markieren
      final unreadIds = scope.notification.unreadIdsForBowlingMatch(
        widget.matchId,
      );
      if (unreadIds.isNotEmpty) {
        unawaited(
          scope.auth.getAccessToken().then(
            (token) => scope.notification.markRead(unreadIds, token: token),
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _match = match;
        _photo = photo;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = gameErrorMessage(e, game: 'bowling');
      });
    }
  }

  Future<void> _loadFullPhoto() async {
    if (_loadingFullPhoto) return;
    setState(() => _loadingFullPhoto = true);
    try {
      final photo = await AppScope.of(
        context,
      ).games.bowling.getMatchPhoto(widget.matchId, lowData: false);
      if (!mounted) return;
      setState(() {
        _photo = photo;
        _loadingFullPhoto = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingFullPhoto = false);
    }
  }

  Future<void> _delete() async {
    final match = _match;
    if (match == null) return;
    final auth = AppScope.of(context).auth;
    final isAdminForeign = auth.isAdmin && match.createdByUserId != auth.userId;
    final confirmed = await showDesignSheet<bool>(
      context: context,
      child: Builder(
        builder: (sheetCtx) {
          final tokens = DesignTheme.of(sheetCtx);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DesignText(
                isAdminForeign ? '👑 Match löschen' : 'Match löschen',
                style: DesignTextStyle.subtitle,
              ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                'Alle ${match.rounds.length} Runden dieses Abends werden endgültig entfernt.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
              SizedBox(height: tokens.spaceLg),
              Row(
                children: <Widget>[
                  Expanded(
                    child: DesignButton(
                      label: 'Abbrechen',
                      variant: DesignButtonVariant.outlined,
                      onPressed: () => Navigator.pop(sheetCtx, false),
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: DesignButton(
                      label: 'Löschen',
                      onPressed: () => Navigator.pop(sheetCtx, true),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AppScope.of(context).games.bowling.deleteMatch(match.id);
      if (!mounted) return;
      showDesignToast(
        context,
        'Bowling-Match gelöscht.',
        tone: DesignToastTone.success,
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      showDesignToast(
        context,
        gameErrorMessage(e, game: 'bowling'),
        tone: DesignToastTone.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final auth = AppScope.of(context).auth;
    final match = _match;
    final canEdit =
        match != null && match.canEdit(auth.userId, isAdmin: auth.isAdmin);
    final canDelete =
        match != null && match.canDelete(auth.userId, isAdmin: auth.isAdmin);

    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Zurück',
              onPressed: () => context.pop(),
            ),
            title: match != null
                ? 'Bowling · ${match.formattedDate}'
                : 'Bowling-Match',
            actions: <Widget>[
              if (canEdit)
                DesignIconButton(
                  icon: Icons.edit_rounded,
                  tooltip: 'Match bearbeiten',
                  onPressed: () async {
                    await context.push(
                      '/karriere/bowling/match/${match.id}/bearbeiten',
                    );
                    if (mounted) unawaited(_load());
                  },
                ),
              if (canDelete)
                DesignIconButton(
                  icon: Icons.delete_outline_rounded,
                  tooltip: auth.isAdmin && match.createdByUserId != auth.userId
                      ? '👑 Match löschen'
                      : 'Match löschen',
                  onPressed: _delete,
                ),
            ],
          ),
          Expanded(
            child: _loading
                ? Center(child: DesignSpinner(color: tokens.primary))
                : _error != null || match == null
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.spaceLg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          DesignText(
                            _error ?? 'Match nicht gefunden.',
                            style: DesignTextStyle.body,
                            color: tokens.danger,
                            textAlign: TextAlign.center,
                          ),
                          SizedBox(height: tokens.spaceMd),
                          DesignButton(
                            label: 'Erneut versuchen',
                            variant: DesignButtonVariant.outlined,
                            onPressed: _load,
                          ),
                        ],
                      ),
                    ),
                  )
                : DesignRefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: EdgeInsets.only(
                        top: tokens.spaceSm,
                        bottom: tokens.spaceXl,
                      ),
                      children: <Widget>[
                        _buildSummaryCard(tokens, match),
                        SizedBox(height: tokens.spaceLg),
                        for (
                          var i = 0;
                          i < match.rounds.length;
                          i++
                        ) ...<Widget>[
                          if (i > 0) SizedBox(height: tokens.spaceLg),
                          BowlingScoreboard(
                            round: match.rounds[i],
                            headerDate: match.formattedDateTime,
                            locationLabel: match.displayLocation,
                            mode: match.mode,
                          ),
                        ],
                        if (_photo != null) ...<Widget>[
                          SizedBox(height: tokens.spaceLg),
                          _buildPhotoCard(tokens, _photo!),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(DesignTokens tokens, BowlingMatch match) {
    final totalsByPlayer =
        <
          String,
          ({String label, String? avatar, bool isGuest, int sum, int rounds})
        >{};
    for (final r in match.rounds) {
      for (final e in r.entries) {
        final key = e.userId ?? 'guest:${e.guestName}';
        final prev = totalsByPlayer[key];
        totalsByPlayer[key] = (
          label: e.label,
          avatar: e.avatarUrl,
          isGuest: e.isGuest,
          sum: (prev?.sum ?? 0) + e.totalScore,
          rounds: (prev?.rounds ?? 0) + 1,
        );
      }
    }
    final ranking = totalsByPlayer.values.toList()
      ..sort((a, b) => b.sum.compareTo(a.sum));

    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              DesignBadge(label: match.mode.label, color: tokens.primary),
              DesignText(
                match.formattedDateTime,
                style: DesignTextStyle.label,
                color: tokens.textLow,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
              if (match.displayLocation != null)
                DesignText(
                  '· ${match.displayLocation}',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          DesignText(
            'Abend-Wertung (${match.rounds.length} Runden)',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceSm),
          for (var i = 0; i < ranking.length; i++) ...<Widget>[
            if (i > 0) const DesignDivider(),
            Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 24,
                    child: DesignText(
                      '${i + 1}.',
                      style: DesignTextStyle.label,
                      color: i == 0 ? tokens.primary : tokens.textLow,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  DesignAvatar(
                    imageUrl: ranking[i].isGuest ? null : ranking[i].avatar,
                    name: ranking[i].label,
                    size: 32,
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        DesignText(
                          ranking[i].label,
                          style: DesignTextStyle.body,
                          linkify: false,
                        ),
                        if (ranking[i].isGuest)
                          DesignText(
                            'Gast',
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                          ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      DesignText(
                        '${ranking[i].sum}',
                        style: DesignTextStyle.subtitle,
                        color: tokens.textHigh,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                      DesignText(
                        'Ø ${(ranking[i].sum / ranking[i].rounds).toStringAsFixed(1)}',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPhotoCard(DesignTokens tokens, BowlingMatchPhoto photo) {
    final bytes = base64Decode(photo.image);
    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: DesignText(
                  'Scoreboard-Belegfoto',
                  style: DesignTextStyle.subtitle,
                ),
              ),
              if (photo.isThumbnail)
                DesignButton(
                  label: 'HD laden',
                  loading: _loadingFullPhoto,
                  variant: DesignButtonVariant.outlined,
                  onPressed: _loadFullPhoto,
                ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            child: Image.memory(bytes, fit: BoxFit.cover),
          ),
        ],
      ),
    );
  }
}
