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
import 'arcade_screen.dart';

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
      final leaderboardFuture = arcade.getLeaderboard(
        widget.slug,
        page: 1,
        limit: _pageSize,
      );
      final gameFuture = _game != null
          ? Future<ArcadeGame>.value(_game)
          : arcade.getGame(widget.slug);

      final results = await Future.wait<Object>(<Future<Object>>[
        gameFuture,
        leaderboardFuture,
      ]);
      if (!mounted) return;
      final game = results[0] as ArcadeGame;
      final leaderboard = results[1] as ArcadeLeaderboard;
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

  Future<void> _loadMore() async {
    final current = _leaderboard;
    if (current == null || !current.meta.hasMore || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = await AppScope.of(context).arcade.getLeaderboard(
        widget.slug,
        page: current.meta.page + 1,
        limit: _pageSize,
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
      child: _ScoreHistorySheet(slug: widget.slug, entry: entry),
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
          if (me != null)
            _OwnPlacementCard(entry: me, onTap: () => _openHistory(me))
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
  const _OwnPlacementCard({required this.entry, required this.onTap});

  final ArcadeLeaderboardEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final duration = formatArcadeDurationMs(entry.meta);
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
          DesignAvatar(imageUrl: entry.image, name: entry.name, size: 40),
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
            formatArcadeScore(entry.score),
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
    required this.onTap,
  });

  final ArcadeLeaderboardEntry entry;
  final bool isMe;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final duration = formatArcadeDurationMs(entry.meta);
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
            DesignAvatar(imageUrl: entry.image, name: entry.name, size: 36),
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
              formatArcadeScore(entry.score),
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
  const _ScoreHistorySheet({required this.slug, required this.entry});

  final String slug;
  final ArcadeLeaderboardEntry entry;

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
                              '${formatArcadeScore(bestScore)} · $total '
                              '${total == 1 ? 'Versuch' : 'Versuche'}'
                        : 'Platz #${widget.entry.rank} · Bestwert '
                              '${formatArcadeScore(bestScore)}',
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
  const _ScoreHistoryRow({required this.score, required this.isBest});

  final ArcadeScore score;
  final bool isBest;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final duration = formatArcadeDurationMs(score.meta);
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
            formatArcadeScore(score.score),
            style: DesignTextStyle.subtitle,
            color: isBest ? tokens.primary : tokens.textHigh,
          ),
        ],
      ),
    );
  }
}
