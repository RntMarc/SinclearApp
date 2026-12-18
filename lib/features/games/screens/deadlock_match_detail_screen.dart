import 'dart:async';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/game_models.dart';
import '../utils/game_error_messages.dart';
import '../utils/game_format.dart';

enum _ScoreboardMode {
  overview('Übersicht'),
  combat('Schaden & Kampf'),
  items('Items');

  const _ScoreboardMode(this.label);

  final String label;
}

/// Detaillierte Match-Ansicht (`/karriere/deadlock/match/:matchId`):
/// Team-Übersicht, persönlicher Vergleich zum Helden-Durchschnitt, Item-Build
/// (Weapon / Vitality / Spirit) und 12-Spieler-Scoreboard mit Beyond-Highlight.
class DeadlockMatchDetailScreen extends StatefulWidget {
  const DeadlockMatchDetailScreen({
    required this.matchId,
    this.focusUserId,
    super.key,
  });

  final String matchId;
  final String? focusUserId;

  @override
  State<DeadlockMatchDetailScreen> createState() =>
      _DeadlockMatchDetailScreenState();
}

class _DeadlockMatchDetailScreenState extends State<DeadlockMatchDetailScreen> {
  DeadlockMatchDetail? _detail;
  DeadlockStats? _focusStats;
  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;
  _ScoreboardMode _scoreboardMode = _ScoreboardMode.overview;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_load());
    }
  }

  @override
  void didUpdateWidget(covariant DeadlockMatchDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.matchId != widget.matchId ||
        oldWidget.focusUserId != widget.focusUserId) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final scope = AppScope.of(context);
    final targetUserId = widget.focusUserId ?? scope.auth.userId;

    try {
      final detailFuture = scope.games.deadlockMatchDetail(widget.matchId);
      final statsFuture = targetUserId == null
          ? Future<GameStatsResponse?>.value(null)
          : scope.games
                .stats('deadlock', targetUserId)
                .then<GameStatsResponse?>((value) => value)
                .catchError((_) => null);

      final detail = await detailFuture;
      final stats = await statsFuture;
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _focusStats = stats?.stats;
        _loading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load deadlock match detail',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = gameErrorMessage(e, game: 'deadlock');
      });
    }
  }

  DeadlockMatchPlayer? _focusedPlayer(DeadlockMatchDetail detail) {
    final targetUserId = widget.focusUserId ?? AppScope.of(context).auth.userId;
    if (targetUserId != null) {
      for (final player in detail.players) {
        if (player.beyondUserId == targetUserId) return player;
      }
    }
    for (final player in detail.players) {
      if (player.isBeyondPlayer) return player;
    }
    return detail.players.isEmpty ? null : detail.players.first;
  }

  DeadlockHeroStat? _heroAverageFor(int heroId) {
    for (final hero in _focusStats?.heroStats ?? const <DeadlockHeroStat>[]) {
      if (hero.heroId == heroId) return hero;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/karriere/deadlock?tab=matches');
                }
              },
            ),
            title: 'Match #${widget.matchId}',
            actions: <Widget>[
              DesignIconButton(icon: Icons.refresh_rounded, onPressed: _load),
            ],
          ),
          Expanded(
            child: _loading
                ? Center(
                    child: DesignSpinner(color: tokens.primary),
                  )
                : _error != null
                ? _errorView(tokens)
                : _detail == null
                ? _errorView(tokens)
                : _content(tokens, _detail!),
          ),
        ],
      ),
    );
  }

  Widget _errorView(DesignTokens tokens) {
    return ListView(
      padding: EdgeInsets.all(tokens.spaceXl),
      children: <Widget>[
        Icon(Icons.error_outline_rounded, size: 48, color: tokens.danger),
        SizedBox(height: tokens.spaceSm),
        DesignText(
          _error ?? 'Match-Details konnten nicht geladen werden.',
          style: DesignTextStyle.body,
          textAlign: TextAlign.center,
        ),
        SizedBox(height: tokens.spaceLg),
        Center(
          child: DesignButton(
            label: 'Erneut versuchen',
            variant: DesignButtonVariant.outlined,
            onPressed: _load,
          ),
        ),
      ],
    );
  }

  Widget _content(DesignTokens tokens, DeadlockMatchDetail detail) {
    final timezone = AppScope.of(context).timeZones.effective;
    final focused = _focusedPlayer(detail);
    final heroAverage = focused == null
        ? null
        : _heroAverageFor(focused.heroId);
    final winnerTeam = detail.winningTeam;
    final teamOrder = winnerTeam == 1 ? const <int>[1, 0] : const <int>[0, 1];

    return DesignRefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceSm,
          tokens.spaceLg,
          tokens.spaceXl,
        ),
        children: <Widget>[
          _matchHeaderCard(tokens, detail, focused, timezone),
          if (focused != null) ...<Widget>[
            SizedBox(height: tokens.spaceLg),
            _personalPerformanceCard(tokens, detail, focused, heroAverage),
            if (focused.items.isNotEmpty) ...<Widget>[
              SizedBox(height: tokens.spaceLg),
              _itemBuildCard(tokens, focused),
            ],
          ],
          SizedBox(height: tokens.spaceLg),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              const DesignText('Scoreboard', style: DesignTextStyle.subtitle),
              DesignTabBar(
                size: DesignTabBarSize.compact,
                scrollable: true,
                index: _ScoreboardMode.values.indexOf(_scoreboardMode),
                onChanged: (index) => setState(
                  () => _scoreboardMode = _ScoreboardMode.values[index],
                ),
                items: <DesignTabBarItem>[
                  for (final mode in _ScoreboardMode.values)
                    DesignTabBarItem(label: mode.label),
                ],
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          for (var i = 0; i < teamOrder.length; i++) ...<Widget>[
            if (i > 0) SizedBox(height: tokens.spaceMd),
            _teamScoreboardCard(
              tokens,
              detail,
              teamOrder[i],
              focusedAccountId: focused?.accountId,
            ),
          ],
        ],
      ),
    );
  }

  Widget _matchHeaderCard(
    DesignTokens tokens,
    DeadlockMatchDetail detail,
    DeadlockMatchPlayer? focused,
    String timezone,
  ) {
    final won =
        focused != null &&
        detail.winningTeam != null &&
        focused.team == detail.winningTeam;
    final team0 = detail.teamFor(0);
    final team1 = detail.teamFor(1);

    final metaParts = <String>[
      if (detail.startTime != null)
        formatDateTimeInZone(parseApiInstant(detail.startTime!), timezone),
      if (detail.gameModeLabel != null) detail.gameModeLabel!,
      formatMatchDuration(detail.durationSeconds),
    ];

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(
                      focused != null
                          ? (won ? 'Sieg' : 'Niederlage')
                          : 'Abgeschlossenes Match',
                      style: DesignTextStyle.title,
                      color: focused != null
                          ? (won ? tokens.success : tokens.danger)
                          : tokens.textHigh,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      metaParts.join(' · '),
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
              if (team0 != null && team1 != null)
                DesignBadge(
                  label: '${team0.kills} : ${team1.kills}',
                  color: tokens.primary,
                ),
            ],
          ),
          if (team0 != null && team1 != null) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            Row(
              children: <Widget>[
                Expanded(
                  child: _teamRankChip(tokens, team0, detail.winningTeam == 0),
                ),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: _teamRankChip(tokens, team1, detail.winningTeam == 1),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _teamRankChip(
    DesignTokens tokens,
    DeadlockMatchTeam team,
    bool isWinner,
  ) {
    return Container(
      padding: EdgeInsets.all(tokens.spaceSm),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: isWinner
              ? tokens.success.withValues(alpha: 0.45)
              : tokens.border.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: DesignText(
                  team.name,
                  style: DesignTextStyle.label,
                  color: isWinner ? tokens.success : tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isWinner)
                DesignText(
                  'Sieg',
                  style: DesignTextStyle.label,
                  color: tokens.success,
                ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            '${formatInt(team.netWorth)} Netto · ${team.kills} Kills',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (team.averageRankLabel != null)
            DesignText(
              'Ø-Rang: ${team.averageRankLabel}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
  }

  Widget _personalPerformanceCard(
    DesignTokens tokens,
    DeadlockMatchDetail detail,
    DeadlockMatchPlayer player,
    DeadlockHeroStat? heroAvg,
  ) {
    final minutes = detail.durationSeconds > 0
        ? detail.durationSeconds / 60.0
        : 1.0;
    final nwPerMin = player.netWorth / minutes;
    final dmgPerMin = player.playerDamage / minutes;
    final lhPerMin = player.lastHits / minutes;
    final playerAccuracy = player.accuracy;
    final avgAccuracy = heroAvg?.accuracy;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              DesignAvatar(
                imageUrl: player.heroIconUrl,
                name: player.displayHeroName,
                size: 40,
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(
                      '${player.displayPlayerName} · ${player.displayHeroName}',
                      style: DesignTextStyle.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    DesignText(
                      heroAvg != null
                          ? 'Vergleich zum persönlichen ${heroAvg.displayName}-Schnitt'
                          : 'Persönliche Match-Kennzahlen',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          Wrap(
            spacing: tokens.spaceMd,
            runSpacing: tokens.spaceMd,
            children: <Widget>[
              _deltaMetric(
                tokens,
                label: 'KDA',
                value: formatDecimal(player.kda, digits: 2),
                subValue: '${player.kills}/${player.deaths}/${player.assists}',
                delta: heroAvg == null ? null : player.kda - heroAvg.kda,
                deltaLabel: heroAvg == null
                    ? null
                    : _signedDelta(player.kda - heroAvg.kda, digits: 2),
              ),
              _deltaMetric(
                tokens,
                label: 'Netto/Min.',
                value: formatInt(nwPerMin.round()),
                subValue: '${formatInt(player.netWorth)} gesamt',
                delta: heroAvg?.networthPerMin == null
                    ? null
                    : nwPerMin - heroAvg!.networthPerMin!,
                deltaLabel: heroAvg?.networthPerMin == null
                    ? null
                    : _percentDelta(nwPerMin, heroAvg!.networthPerMin!),
              ),
              _deltaMetric(
                tokens,
                label: 'Schaden/Min.',
                value: formatInt(dmgPerMin.round()),
                subValue: '${formatInt(player.playerDamage)} gesamt',
                delta: heroAvg?.damagePerMin == null
                    ? null
                    : dmgPerMin - heroAvg!.damagePerMin!,
                deltaLabel: heroAvg?.damagePerMin == null
                    ? null
                    : _percentDelta(dmgPerMin, heroAvg!.damagePerMin!),
              ),
              _deltaMetric(
                tokens,
                label: 'Last Hits/Min.',
                value: formatDecimal(lhPerMin, digits: 1),
                subValue: '${player.lastHits} LH · ${player.denies} DN',
                delta: heroAvg?.lastHitsPerMin == null
                    ? null
                    : lhPerMin - heroAvg!.lastHitsPerMin!,
                deltaLabel: heroAvg?.lastHitsPerMin == null
                    ? null
                    : _signedDelta(
                        lhPerMin - heroAvg!.lastHitsPerMin!,
                        digits: 1,
                      ),
              ),
              if (playerAccuracy != null)
                _deltaMetric(
                  tokens,
                  label: 'Genauigkeit',
                  value: formatPercent(playerAccuracy),
                  delta: avgAccuracy == null
                      ? null
                      : playerAccuracy - avgAccuracy,
                  deltaLabel: avgAccuracy == null
                      ? null
                      : '${(playerAccuracy - avgAccuracy) >= 0 ? '+' : ''}'
                            '${((playerAccuracy - avgAccuracy) * 100).round()} %',
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _deltaMetric(
    DesignTokens tokens, {
    required String label,
    required String value,
    String? subValue,
    double? delta,
    String? deltaLabel,
  }) {
    return SizedBox(
      width: 132,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          DesignText(
            label,
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceXs),
          Row(
            children: <Widget>[
              Flexible(
                child: DesignText(
                  value,
                  style: DesignTextStyle.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (deltaLabel != null && delta != null) ...<Widget>[
                SizedBox(width: tokens.spaceXs),
                DesignBadge(
                  label: deltaLabel,
                  color: delta > 0
                      ? tokens.success
                      : delta < 0
                      ? tokens.danger
                      : null,
                ),
              ],
            ],
          ),
          if (subValue != null)
            DesignText(
              subValue,
              style: DesignTextStyle.label,
              color: tokens.textLow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
  }

  Widget _itemBuildCard(DesignTokens tokens, DeadlockMatchPlayer player) {
    final active = player.activeItems;
    final sold = player.items.where((i) => i.sold).toList(growable: false);

    final weapon = active
        .where((i) => i.slotType == 'weapon')
        .toList(growable: false);
    final vitality = active
        .where((i) => i.slotType == 'vitality')
        .toList(growable: false);
    final spirit = active
        .where((i) => i.slotType == 'spirit')
        .toList(growable: false);
    final other = active
        .where(
          (i) =>
              i.slotType != 'weapon' &&
              i.slotType != 'vitality' &&
              i.slotType != 'spirit',
        )
        .toList(growable: false);

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesignText(
            'Item-Build (${active.length} aktiv${sold.isNotEmpty ? ' · ${sold.length} verkauft' : ''})',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceMd),
          if (weapon.isNotEmpty)
            _itemCategorySection(
              tokens,
              title: 'Weapon',
              color: const Color(0xFFD98B2B),
              items: weapon,
            ),
          if (vitality.isNotEmpty)
            _itemCategorySection(
              tokens,
              title: 'Vitality',
              color: tokens.success,
              items: vitality,
            ),
          if (spirit.isNotEmpty)
            _itemCategorySection(
              tokens,
              title: 'Spirit',
              color: const Color(0xFF9C6ADE),
              items: spirit,
            ),
          if (other.isNotEmpty)
            _itemCategorySection(
              tokens,
              title: 'Weitere Items',
              color: tokens.primary,
              items: other,
            ),
        ],
      ),
    );
  }

  Widget _itemCategorySection(
    DesignTokens tokens, {
    required String title,
    required Color color,
    required List<DeadlockMatchItem> items,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DesignBadge(label: '$title (${items.length})', color: color),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceSm,
            children: <Widget>[
              for (final item in items)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.spaceSm,
                    vertical: tokens.spaceXs,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.surfaceVariant.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                    border: Border.all(color: color.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (item.iconUrl != null &&
                          item.iconUrl!.isNotEmpty) ...<Widget>[
                        DesignAvatar(
                          imageUrl: item.iconUrl,
                          name: item.displayName,
                          size: 22,
                        ),
                        SizedBox(width: tokens.spaceXs),
                      ],
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          DesignText(
                            item.displayName,
                            style: DesignTextStyle.label,
                            color: tokens.textHigh,
                          ),
                          DesignText(
                            [
                              if (item.tier != null) 'T${item.tier}',
                              if (item.purchasedAtSeconds > 0)
                                formatMatchDuration(item.purchasedAtSeconds),
                            ].join(' · '),
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _teamScoreboardCard(
    DesignTokens tokens,
    DeadlockMatchDetail detail,
    int team, {
    String? focusedAccountId,
  }) {
    final teamSummary = detail.teamFor(team);
    final players = detail.playersForTeam(team);
    final isWinner = detail.winningTeam == team;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: DesignText(
                  teamSummary?.name ??
                      (team == 0 ? 'Amber Hand' : 'Sapphire Flame'),
                  style: DesignTextStyle.subtitle,
                ),
              ),
              DesignBadge(
                label: isWinner ? 'Sieg' : 'Niederlage',
                color: isWinner ? tokens.success : tokens.danger,
              ),
            ],
          ),
          if (teamSummary != null) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              '${teamSummary.kills} Kills · ${formatInt(teamSummary.netWorth)} Netto · '
              '${formatInt(teamSummary.playerDamage)} Schaden',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          SizedBox(height: tokens.spaceSm),
          for (var i = 0; i < players.length; i++) ...<Widget>[
            if (i > 0) const DesignDivider(),
            _scoreboardRow(
              tokens,
              players[i],
              isFocused: players[i].accountId == focusedAccountId,
            ),
          ],
        ],
      ),
    );
  }

  Widget _scoreboardRow(
    DesignTokens tokens,
    DeadlockMatchPlayer player, {
    required bool isFocused,
  }) {
    final content = Container(
      padding: EdgeInsets.symmetric(
        horizontal: isFocused ? tokens.spaceSm : 0,
        vertical: tokens.spaceSm,
      ),
      decoration: isFocused || player.isBeyondPlayer
          ? BoxDecoration(
              color: tokens.primary.withValues(alpha: isFocused ? 0.12 : 0.06),
              borderRadius: BorderRadius.circular(tokens.radiusSm),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              DesignAvatar(
                imageUrl: player.heroIconUrl,
                name: player.displayHeroName,
                size: 32,
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: DesignText(
                            player.displayPlayerName,
                            style: DesignTextStyle.body,
                            color: player.isBeyondPlayer
                                ? tokens.primary
                                : tokens.textHigh,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (player.isBeyondPlayer) ...<Widget>[
                          SizedBox(width: tokens.spaceXs),
                          DesignBadge(label: 'Beyond', color: tokens.primary),
                        ],
                      ],
                    ),
                    DesignText(
                      '${player.displayHeroName}'
                      '${player.heroLevel > 0 ? ' · Lvl ${player.heroLevel}' : ''}',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (player.isBeyondPlayer)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: tokens.primary,
                ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          if (_scoreboardMode == _ScoreboardMode.overview)
            Row(
              children: <Widget>[
                Expanded(
                  child: _cell(
                    tokens,
                    'K/D/A',
                    '${player.kills}/${player.deaths}/${player.assists}',
                  ),
                ),
                Expanded(
                  child: _cell(tokens, 'Netto', formatInt(player.netWorth)),
                ),
                Expanded(
                  child: _cell(
                    tokens,
                    'LH / DN',
                    '${player.lastHits} / ${player.denies}',
                  ),
                ),
                Expanded(
                  child: _cell(
                    tokens,
                    'Schaden',
                    formatInt(player.playerDamage),
                  ),
                ),
              ],
            )
          else if (_scoreboardMode == _ScoreboardMode.combat)
            Row(
              children: <Widget>[
                Expanded(
                  child: _cell(
                    tokens,
                    'Spieler',
                    formatInt(player.playerDamage),
                  ),
                ),
                Expanded(
                  child: _cell(tokens, 'Objekte', formatInt(player.objDamage)),
                ),
                Expanded(
                  child: _cell(tokens, 'Heilung', formatInt(player.healing)),
                ),
                Expanded(
                  child: _cell(
                    tokens,
                    'Eingesteckt',
                    formatInt(player.damageTaken),
                  ),
                ),
              ],
            )
          else if (player.activeItems.isEmpty)
            DesignText(
              'Keine Item-Daten',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: <Widget>[
                for (final item in player.activeItems.take(12))
                  Tooltip(
                    message: item.displayName,
                    child: DesignAvatar(
                      imageUrl: item.iconUrl,
                      name: item.displayName,
                      size: 24,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );

    if (!player.isBeyondPlayer) return content;
    return PressScale(
      onTap: () =>
          context.push('/karriere/deadlock?spieler=${player.beyondUserId}'),
      child: content,
    );
  }

  Widget _cell(DesignTokens tokens, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        DesignText(
          value,
          style: DesignTextStyle.label,
          color: tokens.textHigh,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        DesignText(
          label,
          style: DesignTextStyle.label,
          color: tokens.textLow,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  String _signedDelta(double delta, {int digits = 1}) {
    final prefix = delta >= 0 ? '+' : '';
    return '$prefix${formatDecimal(delta, digits: digits)}';
  }

  String _percentDelta(double actual, double baseline) {
    if (baseline <= 0) return '–';
    final pct = ((actual - baseline) / baseline) * 100;
    final prefix = pct >= 0 ? '+' : '';
    return '$prefix${pct.round()} %';
  }
}
