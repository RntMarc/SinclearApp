import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_activity_heatmap.dart';
import '../../../design/widgets/composite/design_bar_chart.dart';
import '../../../design/widgets/composite/design_comparison_table.dart';
import '../../../design/widgets/composite/design_donut_chart.dart';
import '../../../design/widgets/composite/design_line_chart.dart';
import '../../../design/widgets/composite/design_metric_bar.dart';
import '../../../design/widgets/composite/design_outcome_strip.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_stat_tile.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_progress_bar.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/bowling_models.dart';
import '../services/bowling_draft_store.dart';
import '../utils/bowling_achievements.dart';
import '../utils/game_error_messages.dart';
import '../widgets/bowling_player_picker_sheet.dart';
import '../widgets/bowling_scoreboard.dart';

enum BowlingTab {
  overview('uebersicht', 'Übersicht', Icons.insights_rounded),
  matches('matches', 'Matches', Icons.history_rounded),
  rankings('rangliste', 'Rangliste', Icons.leaderboard_rounded),
  achievements('erfolge', 'Erfolge', Icons.emoji_events_rounded),
  compare('vergleich', 'Vergleich', Icons.compare_arrows_rounded);

  const BowlingTab(this.slug, this.label, this.icon);

  final String slug;
  final String label;
  final IconData icon;

  static BowlingTab fromSlug(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final tab in BowlingTab.values) {
      if (tab.slug == normalized) return tab;
    }
    return BowlingTab.overview;
  }
}

enum _BowlingPeriod {
  all('Alle', null),
  d30('30 Tage', 30),
  d90('90 Tage', 90),
  year('1 Jahr', 365);

  const _BowlingPeriod(this.label, this.days);

  final String label;
  final int? days;
}

String bowlingRouteLocation({
  BowlingTab tab = BowlingTab.overview,
  String? userId,
  BowlingMode? mode,
}) {
  final params = <String, String>{
    if (tab != BowlingTab.overview) 'tab': tab.slug,
    if (userId != null && userId.isNotEmpty) 'spieler': userId,
    if (mode != null) 'modus': mode.slug,
  };
  return Uri(
    path: '/karriere/bowling',
    queryParameters: params.isEmpty ? null : params,
  ).toString();
}

/// Hauptscreen für das analoge Karriere-Spiel **Bowling**.
class BowlingScreen extends StatefulWidget {
  const BowlingScreen({
    this.tab = BowlingTab.overview,
    this.userId,
    this.mode,
    super.key,
  });

  factory BowlingScreen.fromQuery(Map<String, String> query) => BowlingScreen(
    tab: BowlingTab.fromSlug(query['tab']),
    userId: query['spieler']?.trim().isEmpty == true
        ? null
        : query['spieler']?.trim(),
    mode: query['modus'] != null && query['modus']!.isNotEmpty
        ? BowlingMode.fromSlug(query['modus'])
        : null,
  );

  final BowlingTab tab;
  final String? userId;
  final BowlingMode? mode;

  @override
  State<BowlingScreen> createState() => _BowlingScreenState();
}

class _BowlingScreenState extends State<BowlingScreen> {
  final BowlingDraftStore _draftStore = BowlingDraftStore();

  BowlingMode? _modeFilter;
  _BowlingPeriod _period = _BowlingPeriod.all;
  String _matchSort = 'date_desc';
  String _rankingSort = 'avg';
  int _minRounds = 1;
  bool _hasDraft = false;

  BowlingUserStats? _stats;
  List<BowlingMatch> _matches = const <BowlingMatch>[];
  List<BowlingLeaderboardEntry> _leaderboard =
      const <BowlingLeaderboardEntry>[];

  String? _compareUserB;
  BowlingCompareResult? _compareResult;

  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;

  String? get _effectiveUserId =>
      widget.userId ?? AppScope.of(context).auth.userId;

  String? get _fromDateIso {
    final days = _period.days;
    if (days == null) return null;
    final d = DateTime.now().subtract(Duration(days: days));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _modeFilter = widget.mode;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_load());
    }
  }

  @override
  void didUpdateWidget(covariant BowlingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId || oldWidget.mode != widget.mode) {
      _modeFilter = widget.mode;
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
      final userId = _effectiveUserId;
      final from = _fromDateIso;
      final draft = await _draftStore.load();

      final statsFuture = userId != null
          ? scope.games.bowling.userStats(userId, mode: _modeFilter, from: from)
          : Future<BowlingUserStats?>.value(null);
      final matchesFuture = scope.games.bowling.listMatches(
        mode: _modeFilter,
        from: from,
        sort: _matchSort,
        limit: 50,
      );
      final lbFuture = scope.games.bowling.leaderboard(
        mode: _modeFilter,
        from: from,
        minRounds: _minRounds,
        sort: _rankingSort,
      );

      final stats = await statsFuture;
      final matchRes = await matchesFuture;
      final lb = await lbFuture;

      BowlingCompareResult? compare;
      if (userId != null && _compareUserB != null && _compareUserB != userId) {
        try {
          compare = await scope.games.bowling.compare(
            userId,
            _compareUserB!,
            mode: _modeFilter,
            from: from,
          );
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _hasDraft = draft != null;
        _stats = stats;
        _matches = matchRes.items;
        _leaderboard = lb;
        _compareResult = compare;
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

  Future<void> _openNewMatch({bool resumeDraft = false}) async {
    final path = resumeDraft
        ? '/karriere/bowling/neu?draft=1'
        : '/karriere/bowling/neu';
    await context.push(path);
    if (mounted) unawaited(_load());
  }

  Future<void> _discardDraft() async {
    await _draftStore.clear();
    if (!mounted) return;
    setState(() => _hasDraft = false);
  }

  Future<void> _pickCompareOpponent() async {
    final userId = _effectiveUserId;
    final picked = await showBowlingPlayerPicker(
      context,
      excludedUserIds: userId != null ? <String>{userId} : const <String>{},
      allowGuest: false,
      title: 'Vergleichs-Spieler wählen',
    );
    if (picked == null || picked.userId == null || !mounted) return;
    setState(() => _compareUserB = picked.userId);
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final unreadMatches = AppScope.of(
      context,
    ).notification.unreadBowlingMatchIds;

    return DesignSurface(
      child: Stack(
        children: <Widget>[
          Column(
            children: <Widget>[
              DesignSubpageHeader(
                leading: DesignIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Zurück',
                  onPressed: () => context.pop(),
                ),
                title: 'Bowling',
                actions: <Widget>[
                  DesignIconButton(
                    icon: Icons.person_search_rounded,
                    tooltip: 'Spieler wechseln',
                    onPressed: () async {
                      final picked = await showBowlingPlayerPicker(
                        context,
                        allowGuest: false,
                        title: 'Spieler anzeigen',
                      );
                      if (picked?.userId != null && context.mounted) {
                        context.go(
                          bowlingRouteLocation(
                            tab: widget.tab,
                            userId: picked!.userId,
                            mode: _modeFilter,
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
              DesignTabBar(
                scrollable: true,
                padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                index: BowlingTab.values.indexOf(widget.tab),
                onChanged: (idx) => context.go(
                  bowlingRouteLocation(
                    tab: BowlingTab.values[idx],
                    userId: widget.userId,
                    mode: _modeFilter,
                  ),
                ),
                items: <DesignTabBarItem>[
                  for (final tab in BowlingTab.values)
                    DesignTabBarItem(label: tab.label, icon: tab.icon),
                ],
              ),
              SizedBox(height: tokens.spaceSm),
              // Persistente Filter-Leiste
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                child: Row(
                  children: <Widget>[
                    for (final period in _BowlingPeriod.values) ...<Widget>[
                      DesignChip(
                        label: period.label,
                        selected: _period == period,
                        onTap: () {
                          setState(() => _period = period);
                          unawaited(_load());
                        },
                      ),
                      SizedBox(width: tokens.spaceXs),
                    ],
                    SizedBox(width: tokens.spaceSm),
                    DesignChip(
                      label: 'Alle Modi',
                      selected: _modeFilter == null,
                      onTap: () {
                        setState(() => _modeFilter = null);
                        unawaited(_load());
                      },
                    ),
                    for (final mode in BowlingMode.values) ...<Widget>[
                      SizedBox(width: tokens.spaceXs),
                      DesignChip(
                        label: mode.label,
                        selected: _modeFilter == mode,
                        onTap: () {
                          setState(() => _modeFilter = mode);
                          unawaited(_load());
                        },
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(height: tokens.spaceSm),
              Expanded(
                child: _loading
                    ? Center(child: DesignSpinner(color: tokens.primary))
                    : _error != null
                    ? Center(
                        child: Padding(
                          padding: EdgeInsets.all(tokens.spaceLg),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              DesignText(
                                _error!,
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
                            top: tokens.spaceXs,
                            bottom: tokens.spaceXxl * 2,
                          ),
                          children: <Widget>[
                            if (_hasDraft &&
                                (widget.tab == BowlingTab.overview ||
                                    widget.tab ==
                                        BowlingTab.matches)) ...<Widget>[
                              _buildDraftBanner(tokens),
                              SizedBox(height: tokens.spaceMd),
                            ],
                            switch (widget.tab) {
                              BowlingTab.overview => _buildOverview(tokens),
                              BowlingTab.matches => _buildMatches(
                                tokens,
                                unreadMatches,
                              ),
                              BowlingTab.rankings => _buildRankings(tokens),
                              BowlingTab.achievements => _buildAchievements(
                                tokens,
                              ),
                              BowlingTab.compare => _buildCompare(tokens),
                            },
                          ],
                        ),
                      ),
              ),
            ],
          ),
          Positioned(
            right: tokens.spaceLg,
            bottom: tokens.spaceLg,
            child: DesignFab(
              icon: Icons.add_rounded,
              tooltip: 'Bowling-Match eintragen',
              onPressed: () => _openNewMatch(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDraftBanner(DesignTokens tokens) {
    return DesignCard(
      pulseColor: tokens.primary,
      child: Row(
        children: <Widget>[
          Icon(Icons.edit_note_rounded, color: tokens.primary, size: 28),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const DesignText(
                  'Live-Entwurf vorhanden',
                  style: DesignTextStyle.subtitle,
                ),
                DesignText(
                  'Setze deinen angefangenen Bowling-Abend fort.',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          DesignIconButton(
            icon: Icons.close_rounded,
            tooltip: 'Entwurf verwerfen',
            onPressed: _discardDraft,
          ),
          SizedBox(width: tokens.spaceXs),
          DesignButton(
            label: 'Weiter',
            onPressed: () => _openNewMatch(resumeDraft: true),
          ),
        ],
      ),
    );
  }

  Widget _buildOverview(DesignTokens tokens) {
    final stats = _stats;
    final s = stats?.summary;

    if (stats == null || s == null || s.rounds == 0) {
      return DesignCard(
        child: Column(
          children: <Widget>[
            Icon(Icons.sports_rounded, size: 48, color: tokens.primary),
            SizedBox(height: tokens.spaceMd),
            const DesignText(
              'Noch keine Bowling-Runden',
              style: DesignTextStyle.subtitle,
              textAlign: TextAlign.center,
            ),
            SizedBox(height: tokens.spaceXs),
            DesignText(
              'Erfasse euren ersten Bowling-Abend im klassischen Scoreboard — '
              'inklusive Gästen, mehreren Runden und Statistiken.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
              textAlign: TextAlign.center,
            ),
            SizedBox(height: tokens.spaceLg),
            DesignButton(
              label: 'Erstes Match eintragen',
              icon: Icons.add_rounded,
              onPressed: () => _openNewMatch(),
            ),
          ],
        ),
      );
    }

    final latestMatch = _matches.isNotEmpty ? _matches.first : null;
    final historyPoints = stats.history
        .asMap()
        .entries
        .map(
          (kv) => DesignLinePoint(
            value: kv.value.totalScore.toDouble(),
            label: kv.value.playedDate.length >= 5
                ? '${kv.value.playedDate.substring(8, 10)}.${kv.value.playedDate.substring(5, 7)}'
                : kv.value.playedDate,
            valueText: '${kv.value.totalScore} Pkt.',
          ),
        )
        .toList();

    final openFrames = (s.frameRounds * 10 - s.strikes - s.spares).clamp(
      0,
      999999,
    );
    final donutSlices = <DesignDonutSlice>[
      if (s.strikes > 0)
        DesignDonutSlice(
          label: 'Strikes',
          value: s.strikes.toDouble(),
          valueText: '${s.strikes}',
          color: tokens.primary,
        ),
      if (s.spares > 0)
        DesignDonutSlice(
          label: 'Spares',
          value: s.spares.toDouble(),
          valueText: '${s.spares}',
          color: tokens.success,
        ),
      if (openFrames > 0)
        DesignDonutSlice(
          label: 'Open Frames',
          value: openFrames.toDouble(),
          valueText: '$openFrames',
          color: tokens.textLow,
        ),
      if (s.fouls > 0)
        DesignDonutSlice(
          label: 'Fouls',
          value: s.fouls.toDouble(),
          valueText: '${s.fouls}',
          color: tokens.danger,
        ),
    ];

    final bars = stats.distribution.entries
        .map(
          (e) => DesignBar(
            value: e.value.toDouble(),
            label: e.key,
            semanticLabel: '${e.key}: ${e.value} Runden',
          ),
        )
        .toList();

    final dayCounts = <String, int>{};
    for (final h in stats.history) {
      dayCounts[h.playedDate] = (dayCounts[h.playedDate] ?? 0) + 1;
    }
    final heatmapDays = <DesignHeatmapDay>[];
    dayCounts.forEach((iso, count) {
      final parts = iso.split('-');
      if (parts.length == 3) {
        heatmapDays.add(
          DesignHeatmapDay(
            date: DateTime(
              int.parse(parts[0]),
              int.parse(parts[1]),
              int.parse(parts[2]),
            ),
            value: count.toDouble(),
            detailText: '$count ${count == 1 ? "Runde" : "Runden"}',
          ),
        );
      }
    });

    final now = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // KPI Grid
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: DesignStatTile(
                      label: 'Schnitt',
                      value: s.averageScore.toStringAsFixed(1),
                      icon: Icons.show_chart_rounded,
                      emphasis: true,
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: DesignStatTile(
                      label: 'Bestwert',
                      value: '${s.bestScore}',
                      icon: Icons.emoji_events_rounded,
                    ),
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceSm),
              Row(
                children: <Widget>[
                  Expanded(
                    child: DesignStatTile(
                      label: 'Runden',
                      value: '${s.rounds}',
                      icon: Icons.repeat_rounded,
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: DesignStatTile(
                      label: 'Siege',
                      value: '${s.wins}',
                      icon: Icons.military_tech_rounded,
                    ),
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceSm),
              Row(
                children: <Widget>[
                  Expanded(
                    child: DesignStatTile(
                      label: 'Strike-%',
                      value: s.strikeRate != null
                          ? '${(s.strikeRate! * 100).toStringAsFixed(1)} %'
                          : '—',
                      icon: Icons.bolt_rounded,
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: DesignStatTile(
                      label: 'Spare-%',
                      value: s.spareRate != null
                          ? '${(s.spareRate! * 100).toStringAsFixed(1)} %'
                          : '—',
                      icon: Icons.check_circle_outline_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        SizedBox(height: tokens.spaceLg),

        // Verlaufsdiagramm
        DesignCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const DesignText(
                'Score-Verlauf',
                style: DesignTextStyle.subtitle,
              ),
              SizedBox(height: tokens.spaceMd),
              DesignLineChart(
                points: historyPoints,
                maxLabelFormatter: (v) => '${v.round()}',
              ),
            ],
          ),
        ),

        SizedBox(height: tokens.spaceLg),

        // Wurf-Verteilung (Donut)
        if (donutSlices.isNotEmpty) ...<Widget>[
          DesignCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const DesignText(
                  'Wurf-Verteilung',
                  style: DesignTextStyle.subtitle,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  'Aus ${s.frameRounds} vollständig erfassten 10-Frame-Runden',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                SizedBox(height: tokens.spaceMd),
                Center(
                  child: DesignDonutChart(
                    slices: donutSlices,
                    centerTitle: '${s.strikes + s.spares}',
                    centerSubtitle: 'Marks',
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceLg),
        ],

        // Score-Histogramm
        DesignCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const DesignText(
                'Score-Verteilung',
                style: DesignTextStyle.subtitle,
              ),
              SizedBox(height: tokens.spaceMd),
              DesignBarChart(bars: bars),
            ],
          ),
        ),

        SizedBox(height: tokens.spaceLg),

        // Aktivitäts-Heatmap
        DesignCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const DesignText(
                'Bowling-Aktivität',
                style: DesignTextStyle.subtitle,
              ),
              SizedBox(height: tokens.spaceMd),
              DesignActivityHeatmap(
                startDate: now.subtract(const Duration(days: 180)),
                endDate: now,
                days: heatmapDays,
              ),
            ],
          ),
        ),

        if (latestMatch != null && latestMatch.rounds.isNotEmpty) ...<Widget>[
          SizedBox(height: tokens.spaceLg),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Row(
              children: <Widget>[
                const Expanded(
                  child: DesignText(
                    'Letztes Scoreboard',
                    style: DesignTextStyle.subtitle,
                  ),
                ),
                DesignButton(
                  label: 'Alle Details',
                  variant: DesignButtonVariant.ghost,
                  onPressed: () async {
                    await context.push(
                      '/karriere/bowling/match/${latestMatch.id}',
                    );
                    if (mounted) unawaited(_load());
                  },
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          BowlingScoreboard(
            round: latestMatch.rounds.first,
            headerDate: latestMatch.formattedDateTime,
            locationLabel: latestMatch.displayLocation,
            mode: latestMatch.mode,
          ),
        ],
      ],
    );
  }

  Widget _buildMatches(DesignTokens tokens, Set<String> unreadMatchIds) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: DesignTabBar(
            size: DesignTabBarSize.compact,
            scrollable: true,
            expand: false,
            index: const <String>[
              'date_desc',
              'date_asc',
              'high_score',
              'rounds',
            ].indexOf(_matchSort),
            onChanged: (idx) {
              setState(
                () => _matchSort = const <String>[
                  'date_desc',
                  'date_asc',
                  'high_score',
                  'rounds',
                ][idx],
              );
              unawaited(_load());
            },
            items: const <DesignTabBarItem>[
              DesignTabBarItem(label: 'Neueste'),
              DesignTabBarItem(label: 'Älteste'),
              DesignTabBarItem(label: 'Highscore'),
              DesignTabBarItem(label: 'Runden'),
            ],
          ),
        ),
        SizedBox(height: tokens.spaceMd),
        if (_matches.isEmpty)
          DesignCard(
            child: DesignText(
              'Keine Matches für die aktuelle Auswahl gefunden.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
              textAlign: TextAlign.center,
            ),
          )
        else
          for (var i = 0; i < _matches.length; i++) ...<Widget>[
            if (i > 0) SizedBox(height: tokens.spaceMd),
            _buildMatchCard(
              tokens,
              _matches[i],
              isUnread: unreadMatchIds.contains(_matches[i].id),
            ),
          ],
      ],
    );
  }

  Widget _buildMatchCard(
    DesignTokens tokens,
    BowlingMatch match, {
    required bool isUnread,
  }) {
    final totals = <String, ({String label, int best, int sum})>{};
    for (final r in match.rounds) {
      for (final e in r.entries) {
        final key = e.userId ?? 'guest:${e.guestName}';
        final prev = totals[key];
        totals[key] = (
          label: e.label,
          best: e.totalScore > (prev?.best ?? -1)
              ? e.totalScore
              : (prev?.best ?? 0),
          sum: (prev?.sum ?? 0) + e.totalScore,
        );
      }
    }
    final sorted = totals.values.toList()
      ..sort((a, b) => b.sum.compareTo(a.sum));

    return DesignCard(
      pulseColor: isUnread ? tokens.accentA : null,
      onTap: () async {
        await context.push('/karriere/bowling/match/${match.id}');
        if (mounted) unawaited(_load());
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              DesignBadge(label: match.mode.label, color: tokens.primary),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  match.formattedDateTime,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              if (match.hasPhoto)
                Icon(Icons.photo_outlined, size: 18, color: tokens.textLow),
              SizedBox(width: tokens.spaceXs),
              DesignBadge(
                label:
                    '${match.rounds.length} ${match.rounds.length == 1 ? "Runde" : "Runden"}',
              ),
            ],
          ),
          if (match.displayLocation != null) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            DesignText(match.displayLocation!, style: DesignTextStyle.subtitle),
          ],
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              for (var i = 0; i < sorted.length; i++)
                DesignText(
                  '${i == 0 ? "★ " : ""}${sorted[i].label}: ${sorted[i].sum}',
                  style: DesignTextStyle.label,
                  color: i == 0 ? tokens.primary : tokens.textHigh,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRankings(DesignTokens tokens) {
    const sortKeys = <String>[
      'avg',
      'best',
      'total_pins',
      'rounds',
      'strikes',
      'strike_rate',
      'spare_rate',
      'wins',
    ];
    const sortLabels = <String>[
      'Schnitt',
      'Bestwert',
      'Pins',
      'Runden',
      'Strikes',
      'Strike-%',
      'Spare-%',
      'Siege',
    ];

    double metricValue(BowlingLeaderboardEntry e) => switch (_rankingSort) {
      'best' => e.bestScore.toDouble(),
      'total_pins' => e.totalPins.toDouble(),
      'rounds' => e.rounds.toDouble(),
      'strikes' => e.strikes.toDouble(),
      'strike_rate' => (e.strikeRate ?? 0) * 100,
      'spare_rate' => (e.spareRate ?? 0) * 100,
      'wins' => e.wins.toDouble(),
      _ => e.averageScore,
    };

    String metricText(BowlingLeaderboardEntry e) => switch (_rankingSort) {
      'best' => '${e.bestScore}',
      'total_pins' => '${e.totalPins}',
      'rounds' => '${e.rounds}',
      'strikes' => '${e.strikes}',
      'strike_rate' =>
        e.strikeRate != null
            ? '${(e.strikeRate! * 100).toStringAsFixed(1)} %'
            : '—',
      'spare_rate' =>
        e.spareRate != null
            ? '${(e.spareRate! * 100).toStringAsFixed(1)} %'
            : '—',
      'wins' => '${e.wins}',
      _ => e.averageScore.toStringAsFixed(1),
    };

    var maxVal = 1.0;
    for (final e in _leaderboard) {
      final v = metricValue(e);
      if (v > maxVal) maxVal = v;
    }

    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const DesignText('Rangliste', style: DesignTextStyle.subtitle),
          SizedBox(height: tokens.spaceSm),
          DesignTabBar(
            size: DesignTabBarSize.compact,
            scrollable: true,
            index: sortKeys.indexOf(_rankingSort),
            onChanged: (idx) {
              setState(() => _rankingSort = sortKeys[idx]);
              unawaited(_load());
            },
            items: <DesignTabBarItem>[
              for (final label in sortLabels) DesignTabBarItem(label: label),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceXs,
            children: <Widget>[
              for (final minR in const <int>[1, 3, 5, 10])
                DesignChip(
                  label: minR == 1 ? 'Alle' : '≥ $minR Runden',
                  selected: _minRounds == minR,
                  onTap: () {
                    setState(() => _minRounds = minR);
                    unawaited(_load());
                  },
                ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          if (_leaderboard.isEmpty)
            DesignText(
              'Keine Einträge für diesen Filter.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
            )
          else
            for (var i = 0; i < _leaderboard.length; i++) ...<Widget>[
              if (i > 0) const DesignDivider(),
              PressScale(
                onTap: () => context.go(
                  bowlingRouteLocation(
                    tab: BowlingTab.overview,
                    userId: _leaderboard[i].userId,
                    mode: _modeFilter,
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                  child: Column(
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          SizedBox(
                            width: 24,
                            child: DesignText(
                              '${i + 1}.',
                              style: DesignTextStyle.label,
                              color: i < 3 ? tokens.primary : tokens.textLow,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          DesignAvatar(
                            imageUrl: _leaderboard[i].avatarUrl,
                            name: _leaderboard[i].displayName,
                            size: 36,
                          ),
                          SizedBox(width: tokens.spaceSm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                DesignText(
                                  _leaderboard[i].displayName,
                                  style: DesignTextStyle.body,
                                  linkify: false,
                                ),
                                DesignText(
                                  '${_leaderboard[i].rounds} Runden · Best: ${_leaderboard[i].bestScore}',
                                  style: DesignTextStyle.label,
                                  color: tokens.textLow,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          DesignText(
                            metricText(_leaderboard[i]),
                            style: DesignTextStyle.subtitle,
                            color: i == 0 ? tokens.primary : tokens.textHigh,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.spaceXs),
                      DesignMetricBar(
                        label: '',
                        valueText: '',
                        fraction: (metricValue(_leaderboard[i]) / maxVal).clamp(
                          0.0,
                          1.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }

  Widget _buildAchievements(DesignTokens tokens) {
    final stats = _stats;
    if (stats == null) {
      return DesignCard(
        child: DesignText(
          'Noch keine Daten für Erfolge.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
      );
    }

    final list = computeBowlingAchievements(stats);
    final unlockedCount = list.where((a) => a.unlocked).length;
    final categories = <String>{for (final a in list) a.category}.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DesignCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DesignText(
                '$unlockedCount / ${list.length} Erfolge freigeschaltet',
                style: DesignTextStyle.subtitle,
              ),
              SizedBox(height: tokens.spaceSm),
              DesignProgressBar(
                value: list.isEmpty ? 0 : unlockedCount / list.length,
              ),
            ],
          ),
        ),
        for (final category in categories) ...<Widget>[
          SizedBox(height: tokens.spaceLg),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: DesignText(category, style: DesignTextStyle.subtitle),
          ),
          SizedBox(height: tokens.spaceSm),
          for (final a in list.where(
            (x) => x.category == category,
          )) ...<Widget>[
            DesignCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color:
                          (a.unlocked
                                  ? _tierColor(tokens, a.tier)
                                  : tokens.surfaceVariant)
                              .withValues(alpha: a.unlocked ? 0.2 : 1),
                      borderRadius: BorderRadius.circular(tokens.radiusMd),
                    ),
                    child: Icon(
                      a.icon,
                      color: a.unlocked
                          ? _tierColor(tokens, a.tier)
                          : tokens.textLow,
                    ),
                  ),
                  SizedBox(width: tokens.spaceMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: DesignText(
                                a.title,
                                style: DesignTextStyle.body,
                                color: a.unlocked
                                    ? tokens.textHigh
                                    : tokens.textLow,
                                linkify: false,
                              ),
                            ),
                            DesignBadge(
                              label: a.unlocked
                                  ? a.tier.label
                                  : a.progressLabel,
                              color: a.unlocked
                                  ? _tierColor(tokens, a.tier)
                                  : null,
                            ),
                          ],
                        ),
                        SizedBox(height: tokens.spaceXs),
                        DesignText(
                          a.description,
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                        if (!a.unlocked) ...<Widget>[
                          SizedBox(height: tokens.spaceSm),
                          DesignProgressBar(value: a.progress),
                        ] else if (a.unlockedDate != null) ...<Widget>[
                          SizedBox(height: tokens.spaceXs),
                          DesignText(
                            'Erreicht am ${a.unlockedDate}',
                            style: DesignTextStyle.label,
                            color: tokens.success,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: tokens.spaceSm),
          ],
        ],
      ],
    );
  }

  Color _tierColor(DesignTokens tokens, BowlingAchievementTier tier) =>
      switch (tier) {
        BowlingAchievementTier.bronze => tokens.warning,
        BowlingAchievementTier.silver => tokens.secondary,
        BowlingAchievementTier.gold => tokens.primary,
        BowlingAchievementTier.legend => tokens.accentA,
      };

  Widget _buildCompare(DesignTokens tokens) {
    final result = _compareResult;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DesignCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const DesignText(
                'Spieler-Vergleich',
                style: DesignTextStyle.subtitle,
              ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                'Vergleiche Schnitt, Bestwert, Marks und direkte Duelle.',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
              SizedBox(height: tokens.spaceMd),
              DesignButton(
                label: result == null
                    ? 'Gegner zum Vergleich wählen'
                    : 'Gegner wechseln (${result.playerB.displayName})',
                icon: Icons.compare_arrows_rounded,
                fullWidth: true,
                onPressed: _pickCompareOpponent,
              ),
            ],
          ),
        ),
        if (result != null) ...<Widget>[
          SizedBox(height: tokens.spaceLg),
          DesignCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                DesignText(
                  'Head-to-Head (${result.headToHead.sharedRounds} gemeinsame Runden)',
                  style: DesignTextStyle.subtitle,
                ),
                SizedBox(height: tokens.spaceSm),
                DesignOutcomeStrip(
                  emptyLabel: 'Noch keine gemeinsamen Runden.',
                  items: result.headToHead.rounds
                      .map(
                        (r) => DesignOutcomeItem(
                          shortLabel: r.diff > 0
                              ? 'S'
                              : r.diff < 0
                              ? 'N'
                              : 'U',
                          label: '${r.playedDate}: ${r.scoreA} vs ${r.scoreB}',
                          tone: r.diff > 0
                              ? DesignOutcomeTone.positive
                              : r.diff < 0
                              ? DesignOutcomeTone.negative
                              : DesignOutcomeTone.neutral,
                        ),
                      )
                      .toList(),
                ),
                if (result.headToHead.sharedRounds > 0) ...<Widget>[
                  SizedBox(height: tokens.spaceSm),
                  DesignText(
                    '${result.headToHead.winsA} Siege · ${result.headToHead.draws} Unentschieden · ${result.headToHead.winsB} Niederlagen '
                    '(Ø Diff: ${result.headToHead.averageDiff >= 0 ? "+" : ""}${result.headToHead.averageDiff.toStringAsFixed(1)})',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: tokens.spaceLg),
          DesignCard(
            child: DesignComparisonTable(
              columns: <String>[
                result.playerA.displayName,
                result.playerB.displayName,
              ],
              rows: <DesignComparisonRow>[
                DesignComparisonRow(
                  label: 'Schnitt',
                  values: <String>[
                    result.playerA.summary.averageScore.toStringAsFixed(1),
                    result.playerB.summary.averageScore.toStringAsFixed(1),
                  ],
                  sortValues: <double?>[
                    result.playerA.summary.averageScore,
                    result.playerB.summary.averageScore,
                  ],
                ),
                DesignComparisonRow(
                  label: 'Bestwert',
                  values: <String>[
                    '${result.playerA.summary.bestScore}',
                    '${result.playerB.summary.bestScore}',
                  ],
                  sortValues: <double?>[
                    result.playerA.summary.bestScore.toDouble(),
                    result.playerB.summary.bestScore.toDouble(),
                  ],
                ),
                DesignComparisonRow(
                  label: 'Runden',
                  values: <String>[
                    '${result.playerA.summary.rounds}',
                    '${result.playerB.summary.rounds}',
                  ],
                  sortValues: <double?>[
                    result.playerA.summary.rounds.toDouble(),
                    result.playerB.summary.rounds.toDouble(),
                  ],
                ),
                DesignComparisonRow(
                  label: 'Strikes',
                  values: <String>[
                    '${result.playerA.summary.strikes}',
                    '${result.playerB.summary.strikes}',
                  ],
                  sortValues: <double?>[
                    result.playerA.summary.strikes.toDouble(),
                    result.playerB.summary.strikes.toDouble(),
                  ],
                ),
                DesignComparisonRow(
                  label: 'Spares',
                  values: <String>[
                    '${result.playerA.summary.spares}',
                    '${result.playerB.summary.spares}',
                  ],
                  sortValues: <double?>[
                    result.playerA.summary.spares.toDouble(),
                    result.playerB.summary.spares.toDouble(),
                  ],
                ),
                DesignComparisonRow(
                  label: 'Fouls',
                  values: <String>[
                    '${result.playerA.summary.fouls}',
                    '${result.playerB.summary.fouls}',
                  ],
                  sortValues: <double?>[
                    result.playerA.summary.fouls.toDouble(),
                    result.playerB.summary.fouls.toDouble(),
                  ],
                  higherIsBetter: false,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
