import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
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
import '../models/arcade_models.dart';
import '../services/arcade_service.dart';
import 'arcade_screen.dart';

DateTime _monthStartUtc(DateTime d) => DateTime.utc(d.year, d.month);

DateTime _monthEndUtc(DateTime monthStart, DateTime today) {
  final last = DateTime.utc(monthStart.year, monthStart.month + 1, 0);
  return last.isAfter(today) ? today : last;
}

/// Formatiert einen Score; bei Daily-Spielen als Dauer.
String _scoreText(int score, Map<String, dynamic>? meta, bool isDaily) {
  if (isDaily) {
    return formatArcadeDurationMs(meta) ?? formatArcadeScore(score);
  }
  return formatArcadeScore(score);
}

/// Vollständiges Scoreboard für ein einzelnes Arcade-Spiel
/// (`/arcade/:slug`).
class ArcadeLeaderboardScreen extends StatefulWidget {
  const ArcadeLeaderboardScreen({
    required this.slug,
    this.initialGame,
    super.key,
  });

  final String slug;
  final ArcadeGame? initialGame;

  @override
  State<ArcadeLeaderboardScreen> createState() =>
      _ArcadeLeaderboardScreenState();
}

class _ArcadeLeaderboardScreenState extends State<ArcadeLeaderboardScreen> {
  static const int _pageSize = 20;

  ArcadeGame? _game;
  ArcadeLeaderboard? _leaderboard;
  List<ArcadeLeaderboardEntry> _entries = const <ArcadeLeaderboardEntry>[];
  ArcadeDailyOverview? _recentDaily;
  ArcadeDailyOverview? _monthDaily;
  DateTime _month = _monthStartUtc(DateTime.now().toUtc());
  String _selectedDate = '';
  bool _loading = true;
  bool _loadingMore = false;
  bool _starting = false;
  String? _error;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _game = widget.initialGame;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = _leaderboard == null;
      _error = null;
    });
    final arcade = AppScope.of(context).arcade;
    try {
      final game = _game ?? await arcade.getGame(widget.slug);
      if (!mounted) return;

      final isDaily = game.isDaily;
      if (isDaily && _selectedDate.isEmpty) {
        _selectedDate = _utcDateString(DateTime.now().toUtc());
      }

      final dailyFuture = isDaily ? _loadDaily(arcade) : Future<void>.value();
      final leaderboard = await arcade.getLeaderboard(
        widget.slug,
        page: 1,
        limit: _pageSize,
        date: isDaily ? _selectedDate : null,
      );
      await dailyFuture;
      if (!mounted) return;

      setState(() {
        _game = game;
        _leaderboard = leaderboard;
        _entries = leaderboard.entries;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.statusCode == 404
            ? 'Spiel nicht gefunden.'
            : 'Scoreboard konnte nicht geladen werden.';
      });
    } catch (e, st) {
      developer.log(
        'Failed to load arcade leaderboard',
        error: e,
        stackTrace: st,
        name: 'arcade',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Scoreboard konnte nicht geladen werden.';
      });
    }
  }

  Future<void> _loadDaily(ArcadeService arcade) async {
    final today = DateTime.now().toUtc();
    final todayStr = _utcDateString(today);
    final recentFrom = _utcDateString(today.subtract(const Duration(days: 6)));

    final monthStart = _monthStartUtc(_month);
    final monthEnd = _monthEndUtc(_month, today);

    final results =
        await Future.wait<ArcadeDailyOverview>(<Future<ArcadeDailyOverview>>[
          arcade.getDailyOverview(widget.slug, from: recentFrom, to: todayStr),
          arcade.getDailyOverview(
            widget.slug,
            from: _utcDateString(monthStart),
            to: _utcDateString(monthEnd),
          ),
        ]);
    if (!mounted) return;
    setState(() {
      _recentDaily = results[0];
      _monthDaily = results[1];
    });
  }

  Future<void> _reloadDaily() async {
    final arcade = AppScope.of(context).arcade;
    await _loadDaily(arcade);
    if (!mounted) return;
    await _reloadLeaderboard();
  }

  Future<void> _reloadLeaderboard() async {
    final game = _game;
    if (game == null) return;
    try {
      final leaderboard = await AppScope.of(context).arcade.getLeaderboard(
        widget.slug,
        page: 1,
        limit: _pageSize,
        date: game.isDaily ? _selectedDate : null,
      );
      if (!mounted) return;
      setState(() {
        _leaderboard = leaderboard;
        _entries = leaderboard.entries;
      });
    } catch (e, st) {
      developer.log(
        'Failed to reload arcade leaderboard',
        error: e,
        stackTrace: st,
        name: 'arcade',
      );
    }
  }

  void _selectDate(String date) {
    if (_selectedDate == date) return;
    _selectedDate = date;
    _reloadLeaderboard();
  }

  void _changeMonth(int delta) {
    _month = DateTime.utc(_month.year, _month.month + delta);
    _reloadDaily();
  }

  static String _utcDateString(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  Future<void> _loadMore() async {
    final current = _leaderboard;
    if (current == null || !current.meta.hasMore || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = await AppScope.of(context).arcade.getLeaderboard(
        widget.slug,
        page: current.meta.page + 1,
        limit: _pageSize,
        date: _game?.isDaily == true ? _selectedDate : null,
      );
      if (!mounted) return;
      setState(() {
        _leaderboard = ArcadeLeaderboard(
          entries: <ArcadeLeaderboardEntry>[..._entries, ...next.entries],
          meta: next.meta,
          scoreDirection: next.scoreDirection,
          me: next.me ?? current.me,
        );
        _entries = _leaderboard!.entries;
        _loadingMore = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load more arcade leaderboard entries',
        error: e,
        stackTrace: st,
        name: 'arcade',
      );
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _play() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await launchArcadeGame(context, widget.slug);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _openHistory(ArcadeLeaderboardEntry entry) {
    showDesignSheet<void>(
      context: context,
      child: _ScoreHistorySheet(
        slug: widget.slug,
        entry: entry,
        isDaily: _game?.isDaily == true,
      ),
    );
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/arcade');
    }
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
              semanticLabel: 'Zurück',
              onPressed: _goBack,
            ),
            title: _game?.title ?? 'Scoreboard',
            actions: _game != null
                ? <Widget>[
                    DesignIconButton(
                      icon: Icons.play_arrow_rounded,
                      tinted: true,
                      tooltip: 'Spielen',
                      onPressed: _starting ? null : _play,
                    ),
                  ]
                : null,
          ),
          Expanded(child: _buildBody(tokens)),
        ],
      ),
    );
  }

  Widget _buildBody(DesignTokens tokens) {
    if (_loading) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }

    if (_error != null && _leaderboard == null) {
      return DesignRefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: <Widget>[
            SizedBox(height: tokens.spaceXxl),
            Icon(Icons.error_outline_rounded, size: 48, color: tokens.danger),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              _error!,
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
        ),
      );
    }

    final leaderboard = _leaderboard;
    final me = leaderboard?.me;
    final direction =
        leaderboard?.scoreDirection ??
        _game?.scoreDirection ??
        ScoreDirection.desc;
    final directionLabel = direction == ScoreDirection.desc
        ? 'Mehr ist besser'
        : 'Weniger ist besser';
    final totalPlayers = leaderboard?.meta.total ?? 0;

    return DesignRefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.only(bottom: tokens.spaceXl),
        children: <Widget>[
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (_game?.description != null &&
                    _game!.description!.trim().isNotEmpty) ...<Widget>[
                  DesignText(
                    _game!.description!,
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                  ),
                  SizedBox(height: tokens.spaceXs),
                ],
                DesignText(
                  totalPlayers > 0
                      ? 'Wertung: $directionLabel · $totalPlayers Spieler'
                      : 'Wertung: $directionLabel',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          if (_game?.isDaily == true) ...<Widget>[
            _DailySection(
              recent: _recentDaily,
              month: _monthDaily,
              monthStart: _month,
              today: _utcDateString(DateTime.now().toUtc()),
              selectedDate: _selectedDate,
              onSelectDate: _selectDate,
              onChangeMonth: _changeMonth,
            ),
            SizedBox(height: tokens.spaceMd),
          ],
          if (me != null)
            _OwnPlacementCard(
              entry: me,
              durationScore: _game?.isDaily == true,
              onTap: () => _openHistory(me),
            )
          else if (_entries.isNotEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.spaceLg,
                0,
                tokens.spaceLg,
                tokens.spaceMd,
              ),
              child: DesignText(
                'Du hast noch keinen Score eingetragen.',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ),
          DesignCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.leaderboard_rounded,
                      size: 20,
                      color: tokens.primary,
                    ),
                    SizedBox(width: tokens.spaceSm),
                    const Expanded(
                      child: DesignText(
                        'Scoreboard',
                        style: DesignTextStyle.subtitle,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                if (_entries.isEmpty)
                  _EmptyBoard(onPlay: _game != null ? _play : null)
                else ...<Widget>[
                  for (var i = 0; i < _entries.length; i++) ...<Widget>[
                    if (i > 0) const DesignDivider(),
                    _LeaderboardRow(
                      entry: _entries[i],
                      isMe: me != null && _entries[i].userId == me.userId,
                      durationScore: _game?.isDaily == true,
                      onTap: () => _openHistory(_entries[i]),
                    ),
                  ],
                  if (leaderboard != null &&
                      leaderboard.meta.hasMore) ...<Widget>[
                    SizedBox(height: tokens.spaceMd),
                    DesignButton(
                      label: 'Mehr laden',
                      variant: DesignButtonVariant.outlined,
                      loading: _loadingMore,
                      fullWidth: true,
                      onPressed: _loadingMore ? null : _loadMore,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OwnPlacementCard extends StatelessWidget {
  const _OwnPlacementCard({
    required this.entry,
    required this.durationScore,
    required this.onTap,
  });

  final ArcadeLeaderboardEntry entry;
  final bool durationScore;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final duration = durationScore ? null : formatArcadeDurationMs(entry.meta);
    final subtitleParts = <String>[
      'Dein Bestwert',
      ?duration,
      if (entry.achievedAt != null) formatRelativeDate(entry.achievedAt!),
    ];

    return DesignCard(
      onTap: onTap,
      child: Row(
        children: <Widget>[
          _RankMarker(rank: entry.rank),
          SizedBox(width: tokens.spaceSm),
          DesignAvatar(
            imageUrl: entry.image,
            name: entry.name,
            userId: entry.userId,
            size: 40,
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
                        'Deine Platzierung',
                        style: DesignTextStyle.label,
                        color: tokens.primary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(width: tokens.spaceXs),
                    DesignBadge(label: '#${entry.rank}', color: tokens.primary),
                  ],
                ),
                DesignText(
                  subtitleParts.join(' · '),
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          DesignText(
            _scoreText(entry.score, entry.meta, durationScore),
            style: DesignTextStyle.title,
            color: tokens.primary,
          ),
          SizedBox(width: tokens.spaceXs),
          Icon(Icons.chevron_right_rounded, size: 18, color: tokens.textLow),
        ],
      ),
    );
  }
}

class _LeaderboardRow extends StatelessWidget {
  const _LeaderboardRow({
    required this.entry,
    required this.isMe,
    required this.durationScore,
    required this.onTap,
  });

  final ArcadeLeaderboardEntry entry;
  final bool isMe;
  final bool durationScore;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final duration = durationScore ? null : formatArcadeDurationMs(entry.meta);
    final subtitleParts = <String>[
      ?duration,
      if (entry.achievedAt != null) formatRelativeDate(entry.achievedAt!),
    ];

    return PressScale(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
        child: Row(
          children: <Widget>[
            _RankMarker(rank: entry.rank),
            SizedBox(width: tokens.spaceSm),
            DesignAvatar(
              imageUrl: entry.image,
              name: entry.name,
              userId: entry.userId,
              size: 36,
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
                          entry.name,
                          style: DesignTextStyle.body,
                          color: isMe ? tokens.primary : tokens.textHigh,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isMe) ...<Widget>[
                        SizedBox(width: tokens.spaceXs),
                        DesignBadge(label: 'Du', color: tokens.primary),
                      ],
                    ],
                  ),
                  if (subtitleParts.isNotEmpty)
                    DesignText(
                      subtitleParts.join(' · '),
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            DesignText(
              _scoreText(entry.score, entry.meta, durationScore),
              style: DesignTextStyle.subtitle,
              color: isMe ? tokens.primary : tokens.textHigh,
            ),
            SizedBox(width: tokens.spaceXs),
            Icon(Icons.chevron_right_rounded, size: 16, color: tokens.textLow),
          ],
        ),
      ),
    );
  }
}

class _RankMarker extends StatelessWidget {
  const _RankMarker({required this.rank});

  final int rank;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final Color? badgeColor = switch (rank) {
      1 => tokens.warning,
      2 => tokens.secondary,
      3 => tokens.accentB,
      _ => null,
    };

    if (badgeColor != null) {
      return Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: badgeColor, shape: BoxShape.circle),
        child: DesignText(
          '$rank',
          style: DesignTextStyle.label,
          color: DesignTokens.contrastForeground(badgeColor),
        ),
      );
    }

    return SizedBox(
      width: 28,
      child: DesignText(
        '$rank',
        style: DesignTextStyle.label,
        color: tokens.textLow,
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _EmptyBoard extends StatelessWidget {
  const _EmptyBoard({this.onPlay});

  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
      child: Column(
        children: <Widget>[
          Icon(Icons.emoji_events_outlined, size: 40, color: tokens.textLow),
          SizedBox(height: tokens.spaceSm),
          DesignText(
            'Noch keine Scores vorhanden. Sei der Erste!',
            style: DesignTextStyle.body,
            color: tokens.textLow,
            textAlign: TextAlign.center,
          ),
          if (onPlay != null) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              label: 'Jetzt spielen',
              icon: Icons.play_arrow_rounded,
              onPressed: onPlay,
            ),
          ],
        ],
      ),
    );
  }
}

class _ScoreHistorySheet extends StatefulWidget {
  const _ScoreHistorySheet({
    required this.slug,
    required this.entry,
    required this.isDaily,
  });

  final String slug;
  final ArcadeLeaderboardEntry entry;
  final bool isDaily;

  @override
  State<_ScoreHistorySheet> createState() => _ScoreHistorySheetState();
}

class _ScoreHistorySheetState extends State<_ScoreHistorySheet> {
  static const int _pageSize = 20;

  ArcadeScoreHistory? _history;
  List<ArcadeScore> _scores = const <ArcadeScore>[];
  bool _loading = true;
  bool _loadingMore = false;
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
      final history = await AppScope.of(context).arcade.getScoreHistory(
        widget.slug,
        widget.entry.userId,
        page: 1,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _history = history;
        _scores = history.scores;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.errorCode == 'score_not_found'
            ? 'Noch keine Versuche gespeichert.'
            : 'Historie konnte nicht geladen werden.';
      });
    } catch (e, st) {
      developer.log(
        'Failed to load arcade score history',
        error: e,
        stackTrace: st,
        name: 'arcade',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Historie konnte nicht geladen werden.';
      });
    }
  }

  Future<void> _loadMore() async {
    final current = _history;
    if (current == null || !current.meta.hasMore || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = await AppScope.of(context).arcade.getScoreHistory(
        widget.slug,
        widget.entry.userId,
        page: current.meta.page + 1,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _history = ArcadeScoreHistory(
          scores: <ArcadeScore>[..._scores, ...next.scores],
          meta: next.meta,
          bestScore: next.bestScore,
          scoreDirection: next.scoreDirection,
          userId: next.userId,
        );
        _scores = _history!.scores;
        _loadingMore = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load more arcade score history',
        error: e,
        stackTrace: st,
        name: 'arcade',
      );
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _openProfile() {
    final userId = widget.entry.userId;
    Navigator.of(context).pop();
    context.push('/kontakte/$userId');
  }

  Map<String, dynamic>? _bestMeta() {
    final scores = _history?.scores;
    if (scores == null || scores.isEmpty) return null;
    return scores.first.meta;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final bestScore = _history?.bestScore ?? widget.entry.score;
    final total = _history?.meta.total;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            DesignAvatar(
              imageUrl: widget.entry.image,
              name: widget.entry.name,
              size: 44,
            ),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  DesignText(
                    widget.entry.name,
                    style: DesignTextStyle.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  DesignText(
                    total != null
                        ? 'Platz #${widget.entry.rank} · Bestwert '
                              '${_scoreText(bestScore, _bestMeta(), widget.isDaily)} · $total '
                              '${total == 1 ? 'Versuch' : 'Versuche'}'
                        : 'Platz #${widget.entry.rank} · Bestwert '
                              '${_scoreText(bestScore, _bestMeta(), widget.isDaily)}',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              ),
            ),
            DesignIconButton(
              icon: Icons.person_outline_rounded,
              tooltip: 'Profil öffnen',
              onPressed: _openProfile,
            ),
          ],
        ),
        SizedBox(height: tokens.spaceMd),
        if (_loading)
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceXl),
            child: Center(child: DesignSpinner(color: tokens.primary)),
          )
        else if (_error != null)
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
            child: Column(
              children: <Widget>[
                DesignText(
                  _error!,
                  style: DesignTextStyle.body,
                  color: tokens.textLow,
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
          )
        else ...<Widget>[
          for (var i = 0; i < _scores.length; i++) ...<Widget>[
            if (i > 0) const DesignDivider(),
            _ScoreHistoryRow(
              score: _scores[i],
              isBest: _scores[i].score == bestScore,
              isDaily: widget.isDaily,
            ),
          ],
          if (_history != null && _history!.meta.hasMore) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              label: 'Mehr laden',
              variant: DesignButtonVariant.outlined,
              loading: _loadingMore,
              fullWidth: true,
              onPressed: _loadingMore ? null : _loadMore,
            ),
          ],
        ],
      ],
    );
  }
}

class _ScoreHistoryRow extends StatelessWidget {
  const _ScoreHistoryRow({
    required this.score,
    required this.isBest,
    required this.isDaily,
  });

  final ArcadeScore score;
  final bool isBest;
  final bool isDaily;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final duration = isDaily ? null : formatArcadeDurationMs(score.meta);
    final dateText = score.createdAt != null
        ? formatDateTime(parseApiDate(score.createdAt!))
        : null;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (dateText != null)
                  DesignText(
                    dateText,
                    style: DesignTextStyle.body,
                    color: tokens.textHigh,
                  ),
                if (duration != null)
                  DesignText(
                    'Dauer: $duration',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
              ],
            ),
          ),
          if (isBest) ...<Widget>[
            DesignBadge(label: 'Bestwert', color: tokens.primary),
            SizedBox(width: tokens.spaceSm),
          ],
          DesignText(
            _scoreText(score.score, score.meta, isDaily),
            style: DesignTextStyle.subtitle,
            color: isBest ? tokens.primary : tokens.textHigh,
          ),
        ],
      ),
    );
  }
}

class _DailySection extends StatelessWidget {
  const _DailySection({
    required this.recent,
    required this.month,
    required this.monthStart,
    required this.today,
    required this.selectedDate,
    required this.onSelectDate,
    required this.onChangeMonth,
  });

  final ArcadeDailyOverview? recent;
  final ArcadeDailyOverview? month;
  final DateTime monthStart;
  final String today;
  final String selectedDate;
  final ValueChanged<String> onSelectDate;
  final ValueChanged<int> onChangeMonth;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        _StreakCard(recent: recent, today: today),
        SizedBox(height: DesignTheme.of(context).spaceMd),
        _CalendarCard(
          month: month,
          monthStart: monthStart,
          today: today,
          selectedDate: selectedDate,
          onSelectDate: onSelectDate,
          onChangeMonth: onChangeMonth,
        ),
      ],
    );
  }
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.recent, required this.today});

  final ArcadeDailyOverview? recent;
  final String today;

  static const List<String> _weekday = <String>[
    'Mo',
    'Di',
    'Mi',
    'Do',
    'Fr',
    'Sa',
    'So',
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final overview = recent;

    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.local_fire_department_rounded,
                size: 20,
                color: tokens.warning,
              ),
              SizedBox(width: tokens.spaceSm),
              const Expanded(
                child: DesignText('Streak', style: DesignTextStyle.subtitle),
              ),
              DesignText(
                '${overview?.currentStreak ?? 0}',
                style: DesignTextStyle.title,
                color: tokens.warning,
              ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Rekord: ${overview?.longestStreak ?? 0}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          _SevenDayStrip(recent: overview, today: today, weekdays: _weekday),
        ],
      ),
    );
  }
}

class _SevenDayStrip extends StatelessWidget {
  const _SevenDayStrip({
    required this.recent,
    required this.today,
    required this.weekdays,
  });

  final ArcadeDailyOverview? recent;
  final String today;
  final List<String> weekdays;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final byDate = <String, ArcadeDailyStatus>{
      if (recent != null)
        for (final d in recent!.days) d.date: d.status,
    };

    final todayUtc = DateTime.now().toUtc();
    final days = <Widget>[];
    for (var i = 6; i >= 0; i--) {
      final day = todayUtc.subtract(Duration(days: i));
      final date = _utcDate(day);
      final status = byDate[date] ?? ArcadeDailyStatus.missed;
      final weekdayIndex = (day.weekday - 1) % 7;
      days.add(
        _DayDot(
          label: weekdays[weekdayIndex],
          status: status,
          dimmed: date.compareTo(today) > 0,
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        for (final d in days) d,
        SizedBox(
          width: 56,
          child: DesignText(
            'letzte 7 Tage',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  static String _utcDate(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$dd';
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({
    required this.label,
    required this.status,
    required this.dimmed,
  });

  final String label;
  final ArcadeDailyStatus status;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final color = _statusColor(status, tokens);
    final filled =
        status == ArcadeDailyStatus.completed ||
        status == ArcadeDailyStatus.inProgress ||
        status == ArcadeDailyStatus.failed;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: filled ? color : tokens.surfaceVariant,
            shape: BoxShape.circle,
            border: status == ArcadeDailyStatus.available
                ? Border.all(color: tokens.primary, width: 2)
                : null,
          ),
          child: status == ArcadeDailyStatus.completed
              ? Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: DesignTokens.contrastForeground(color),
                )
              : null,
        ),
        SizedBox(height: tokens.spaceXs / 2),
        DesignText(
          label,
          style: DesignTextStyle.label,
          color: dimmed ? tokens.textLow : tokens.textHigh,
        ),
      ],
    );
  }
}

class _CalendarCard extends StatelessWidget {
  const _CalendarCard({
    required this.month,
    required this.monthStart,
    required this.today,
    required this.selectedDate,
    required this.onSelectDate,
    required this.onChangeMonth,
  });

  final ArcadeDailyOverview? month;
  final DateTime monthStart;
  final String today;
  final String selectedDate;
  final ValueChanged<String> onSelectDate;
  final ValueChanged<int> onChangeMonth;

  static const List<String> _months = <String>[
    'Januar',
    'Februar',
    'März',
    'April',
    'Mai',
    'Juni',
    'Juli',
    'August',
    'September',
    'Oktober',
    'November',
    'Dezember',
  ];
  static const List<String> _weekdays = <String>[
    'Mo',
    'Di',
    'Mi',
    'Do',
    'Fr',
    'Sa',
    'So',
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final year = monthStart.year;
    final monthIndex = monthStart.month;

    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              DesignIconButton(
                icon: Icons.chevron_left_rounded,
                tooltip: 'Vorheriger Monat',
                onPressed: () => onChangeMonth(-1),
              ),
              Expanded(
                child: DesignText(
                  '${_months[monthIndex - 1]} $year',
                  style: DesignTextStyle.subtitle,
                  textAlign: TextAlign.center,
                ),
              ),
              DesignIconButton(
                icon: Icons.chevron_right_rounded,
                tooltip: 'Nächster Monat',
                onPressed: _isFutureMonth ? null : () => onChangeMonth(1),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          _weekdayHeader(tokens),
          SizedBox(height: tokens.spaceXs),
          _monthGrid(tokens),
          SizedBox(height: tokens.spaceMd),
          _legend(tokens),
        ],
      ),
    );
  }

  bool get _isFutureMonth {
    final now = DateTime.now().toUtc();
    return monthStart.year > now.year ||
        (monthStart.year == now.year && monthStart.month >= now.month);
  }

  Widget _weekdayHeader(DesignTokens tokens) {
    return Row(
      children: <Widget>[
        for (final w in _weekdays)
          Expanded(
            child: DesignText(
              w,
              style: DesignTextStyle.label,
              color: tokens.textLow,
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Widget _monthGrid(DesignTokens tokens) {
    final daysInMonth = DateTime.utc(
      monthStart.year,
      monthStart.month + 1,
      0,
    ).day;
    final leading =
        DateTime.utc(monthStart.year, monthStart.month, 1).weekday - 1;

    final byDate = <String, ArcadeDailyStatus>{
      if (month != null)
        for (final d in month!.days) d.date: d.status,
    };

    final cells = <Widget>[];
    for (var i = 0; i < leading; i++) {
      cells.add(const Expanded(child: SizedBox()));
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final date = _dateString(
        year: monthStart.year,
        month: monthStart.month,
        day: day,
      );
      final status = _statusFor(date, month, today, byDate);
      cells.add(
        Expanded(
          child: _DayCell(
            day: day,
            date: date,
            status: status,
            selected: date == selectedDate,
            selectable: date.compareTo(today) <= 0,
            onTap: () => onSelectDate(date),
          ),
        ),
      );
    }

    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 7) {
      final row = cells.sublist(i, i + 7 > cells.length ? cells.length : i + 7);
      while (row.length < 7) {
        row.add(const Expanded(child: SizedBox()));
      }
      rows.add(
        Padding(
          padding: EdgeInsets.symmetric(vertical: tokens.spaceXs / 2),
          child: Row(children: row),
        ),
      );
    }

    return Column(children: rows);
  }

  Widget _legend(DesignTokens tokens) {
    Widget item(ArcadeDailyStatus status, String label) {
      final color = _statusColor(status, tokens);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          SizedBox(width: tokens.spaceXs),
          DesignText(
            label,
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
        ],
      );
    }

    return Wrap(
      spacing: tokens.spaceMd,
      runSpacing: tokens.spaceXs,
      children: <Widget>[
        item(ArcadeDailyStatus.completed, 'Geschafft'),
        item(ArcadeDailyStatus.failed, 'Nicht geschafft'),
        item(ArcadeDailyStatus.missed, 'Verpasst'),
        item(ArcadeDailyStatus.available, 'Heute'),
      ],
    );
  }

  static ArcadeDailyStatus _statusFor(
    String date,
    ArcadeDailyOverview? month,
    String today,
    Map<String, ArcadeDailyStatus> byDate,
  ) {
    if (month == null) return ArcadeDailyStatus.locked;
    if (date.compareTo(month.startDate) < 0 || date.compareTo(today) > 0) {
      return ArcadeDailyStatus.locked;
    }
    return byDate[date] ??
        (date == today
            ? ArcadeDailyStatus.available
            : ArcadeDailyStatus.missed);
  }

  static String _dateString({
    required int year,
    required int month,
    required int day,
  }) {
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$year-$m-$d';
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.date,
    required this.status,
    required this.selected,
    required this.selectable,
    required this.onTap,
  });

  final int day;
  final String date;
  final ArcadeDailyStatus status;
  final bool selected;
  final bool selectable;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final color = _statusColor(status, tokens);
    final filled =
        status == ArcadeDailyStatus.completed ||
        status == ArcadeDailyStatus.inProgress ||
        status == ArcadeDailyStatus.failed;
    final locked = status == ArcadeDailyStatus.locked;

    final box = Container(
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled
            ? color
            : (locked ? tokens.surfaceVariant : tokens.surfaceVariant),
        borderRadius: BorderRadius.circular(10),
        border: selected
            ? Border.all(color: tokens.primary, width: 2)
            : (status == ArcadeDailyStatus.available
                  ? Border.all(color: tokens.primary, width: 1.5)
                  : null),
      ),
      child: status == ArcadeDailyStatus.completed
          ? Icon(
              Icons.check_rounded,
              size: 16,
              color: DesignTokens.contrastForeground(color),
            )
          : DesignText(
              '$day',
              style: DesignTextStyle.label,
              color: locked ? tokens.textLow : tokens.textHigh,
            ),
    );

    if (!selectable) return box;

    return PressScale(
      onTap: onTap,
      semanticLabel: '$day. – ${_statusLabel(status)}',
      child: box,
    );
  }
}

Color _statusColor(ArcadeDailyStatus status, DesignTokens tokens) {
  return switch (status) {
    ArcadeDailyStatus.completed => tokens.success,
    ArcadeDailyStatus.inProgress => tokens.warning,
    ArcadeDailyStatus.failed => tokens.danger,
    ArcadeDailyStatus.available => tokens.primary,
    ArcadeDailyStatus.missed => tokens.surfaceVariant,
    ArcadeDailyStatus.locked => tokens.surfaceVariant,
  };
}

String _statusLabel(ArcadeDailyStatus status) {
  return switch (status) {
    ArcadeDailyStatus.completed => 'Geschafft',
    ArcadeDailyStatus.inProgress => 'Läuft',
    ArcadeDailyStatus.failed => 'Nicht geschafft',
    ArcadeDailyStatus.missed => 'Verpasst',
    ArcadeDailyStatus.available => 'Heute offen',
    ArcadeDailyStatus.locked => 'Gesperrt',
  };
}
