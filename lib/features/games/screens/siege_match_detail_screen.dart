import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/game_models.dart';
import '../utils/game_error_messages.dart';
import '../utils/game_format.dart';
import '../widgets/stats_cc_attribution.dart';
import 'siege_screen.dart';

/// Detailansicht eines einzelnen Rainbow Six Siege Matches (Scoreboard +
/// Rundenverlauf + Beyond-Nutzer-Hervorhebung).
class SiegeMatchDetailScreen extends StatefulWidget {
  const SiegeMatchDetailScreen({required this.matchId, super.key});

  final String matchId;

  @override
  State<SiegeMatchDetailScreen> createState() => _SiegeMatchDetailScreenState();
}

class _SiegeMatchDetailScreenState extends State<SiegeMatchDetailScreen> {
  SiegeMatchDetail? _detail;
  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await AppScope.of(
        context,
      ).games.siegeMatchDetail(widget.matchId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load siege match detail',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = gameErrorMessage(e, game: 'siege');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final detail = _detail;

    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              onPressed: () => context.pop(),
            ),
            title: detail?.mapName.isNotEmpty == true
                ? detail!.mapName
                : 'Match-Details',
          ),
          Expanded(
            child: _loading
                ? Center(child: DesignSpinner(color: tokens.primary))
                : _error != null || detail == null
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.spaceLg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          DesignText(
                            _error ?? 'Keine Match-Details gefunden.',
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
                      padding: EdgeInsets.fromLTRB(
                        tokens.spaceLg,
                        tokens.spaceSm,
                        tokens.spaceLg,
                        tokens.spaceXl,
                      ),
                      children: <Widget>[
                        _MatchHeaderCard(detail: detail),
                        SizedBox(height: tokens.spaceMd),
                        for (final team in const <int>[0, 1]) ...[
                          _TeamScoreboardCard(
                            team: team,
                            score: team < detail.scores.length
                                ? detail.scores[team]
                                : 0,
                            players: detail.playersForTeam(team),
                            onTapBeyondUser: (userId) => context.push(
                              siegeRouteLocation(userId: userId),
                            ),
                          ),
                          SizedBox(height: tokens.spaceMd),
                        ],
                        if (detail.rounds.isNotEmpty)
                          _RoundsCard(rounds: detail.rounds),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _MatchHeaderCard extends StatelessWidget {
  const _MatchHeaderCard({required this.detail});

  final SiegeMatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final score0 = detail.scores.isNotEmpty ? detail.scores[0] : 0;
    final score1 = detail.scores.length > 1 ? detail.scores[1] : 0;
    final dateText = detail.endedAt ?? detail.startedAt;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(detail.mapName, style: DesignTextStyle.title),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      <String>[
                        if (detail.playlistName.isNotEmpty) detail.playlistName,
                        if (detail.modeName.isNotEmpty) detail.modeName,
                        if (detail.durationSeconds > 0)
                          formatMatchDuration(detail.durationSeconds),
                        if (dateText != null) formatRelativeDate(dateText),
                      ].join(' · '),
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
              DesignBadge(label: '$score0 : $score1', color: tokens.primary),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          const Align(
            alignment: Alignment.centerRight,
            child: StatsCcAttribution(),
          ),
        ],
      ),
    );
  }
}

class _TeamScoreboardCard extends StatelessWidget {
  const _TeamScoreboardCard({
    required this.team,
    required this.score,
    required this.players,
    required this.onTapBeyondUser,
  });

  final int team;
  final int score;
  final List<SiegeMatchPlayer> players;
  final ValueChanged<String> onTapBeyondUser;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final teamLabel = team == 0 ? 'Team Blau' : 'Team Orange';
    final teamColor = team == 0 ? tokens.primary : tokens.warning;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: DesignText(teamLabel, style: DesignTextStyle.subtitle),
              ),
              DesignBadge(label: '$score Runden', color: teamColor),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          for (final (i, player) in players.indexed) ...[
            if (i > 0) const DesignDivider(),
            _PlayerScoreRow(
              player: player,
              onTap: player.beyondUser == null
                  ? null
                  : () => onTapBeyondUser(player.beyondUser!.userId),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlayerScoreRow extends StatelessWidget {
  const _PlayerScoreRow({required this.player, this.onTap});

  final SiegeMatchPlayer player;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final beyond = player.beyondUser;
    final rankColor = parseSiegeHexColor(player.tierColor) ?? tokens.textLow;

    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusMd),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
        child: Row(
          children: <Widget>[
            if (beyond != null) ...<Widget>[
              DesignAvatar(
                imageUrl: beyond.avatarUrl,
                name: beyond.displayName ?? player.username,
                size: 30,
              ),
              SizedBox(width: tokens.spaceSm),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: DesignText(
                          player.username,
                          style: DesignTextStyle.body,
                          color: beyond != null
                              ? tokens.primary
                              : tokens.textHigh,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (beyond != null) ...<Widget>[
                        SizedBox(width: tokens.spaceXs),
                        DesignBadge(label: 'Beyond', color: tokens.primary),
                      ],
                    ],
                  ),
                  DesignText(
                    <String>[
                      if (player.rankName != null &&
                          player.rankName!.isNotEmpty)
                        player.rankName!,
                      if (player.headshots > 0) '${player.headshots} HS',
                      if (player.openingKills > 0 || player.openingDeaths > 0)
                        'OK/OD ${player.openingKills}/${player.openingDeaths}',
                      if (player.clutchesWon > 0)
                        '${player.clutchesWon} Clutch',
                    ].join(' · '),
                    style: DesignTextStyle.label,
                    color: rankColor,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                DesignText(
                  '${player.kills} / ${player.deaths} / ${player.assists}',
                  style: DesignTextStyle.subtitle,
                ),
                if (player.rankPointsDelta != null)
                  DesignText(
                    '${player.rankPointsDelta! >= 0 ? '+' : ''}${player.rankPointsDelta} RP',
                    style: DesignTextStyle.label,
                    color: player.rankPointsDelta! >= 0
                        ? tokens.success
                        : tokens.danger,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundsCard extends StatelessWidget {
  const _RoundsCard({required this.rounds});

  final List<SiegeMatchRound> rounds;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const DesignText('Rundenverlauf', style: DesignTextStyle.subtitle),
          SizedBox(height: tokens.spaceSm),
          for (final (i, round) in rounds.indexed) ...[
            if (i > 0) const DesignDivider(),
            Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      DesignText(
                        'Runde ${round.index + 1}',
                        style: DesignTextStyle.subtitle,
                      ),
                      SizedBox(width: tokens.spaceSm),
                      if (round.endReasonName.isNotEmpty)
                        Expanded(
                          child: DesignText(
                            round.endReasonName,
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                          ),
                        ),
                      if (round.scores.length >= 2)
                        DesignBadge(
                          label: '${round.scores[0]} : ${round.scores[1]}',
                          color: round.winnerTeam == 0
                              ? tokens.primary
                              : tokens.warning,
                        ),
                    ],
                  ),
                  if (round.players.isNotEmpty) ...<Widget>[
                    SizedBox(height: tokens.spaceXs),
                    Wrap(
                      spacing: tokens.spaceXs,
                      runSpacing: tokens.spaceXs,
                      children: <Widget>[
                        for (final rp in round.players)
                          DesignBadge(
                            label:
                                '${rp.username}'
                                '${rp.operatorName != null ? ' (${rp.operatorName})' : ''}'
                                '${rp.kills > 0 ? ' · ${rp.kills}K' : ''}',
                            color: rp.kills > 0
                                ? tokens.primary
                                : tokens.textLow,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
