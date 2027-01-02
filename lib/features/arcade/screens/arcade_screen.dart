import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/arcade_models.dart';

/// Window target for opening an arcade game on the current platform.
///
/// On web the game must load in the current tab: iOS Safari blocks
/// `window.open` popups inside standalone PWAs, and the session request's
/// `await` has already consumed the click's user gesture by then. Native
/// platforms ignore the window name.
///
/// ponytail: a new tab would keep the app alive, but needs a window opened
/// synchronously in the click handler; upgrade there if the game page offers
/// a reliable way back to the PWA.
@visibleForTesting
String? arcadeWindowName({required bool isWeb}) => isWeb ? '_self' : null;

/// Stellt ein kurzlebiges Session-Token für [slug] aus und öffnet das Spiel.
Future<void> launchArcadeGame(BuildContext context, String slug) async {
  void showError() {
    if (!context.mounted) return;
    showDesignToast(context, 'Spiel konnte nicht gestartet werden.');
  }

  try {
    final session = await AppScope.of(context).arcade.startSession(slug);
    final uri = Uri.tryParse(session.playUrl);
    if (uri == null || uri.host.isEmpty) {
      showError();
      return;
    }
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: arcadeWindowName(isWeb: kIsWeb),
    );
    // url_launcher_web always reports success because it opens with
    // `noopener`, so only native launch results are meaningful.
    if (!kIsWeb && !launched) {
      showError();
    }
  } catch (e, st) {
    developer.log(
      'Failed to start arcade game',
      error: e,
      stackTrace: st,
      name: 'arcade',
    );
    showError();
  }
}

/// Übersicht der selbst gehosteten Arcade-Browser-Spiele.
///
/// „Spielen“ stellt über `POST /arcade/games/{slug}/session` ein kurzlebiges
/// Session-Token aus und öffnet die gelieferte `playUrl` im Browser. Das
/// Spiel liest das Token aus dem URL-Fragment und meldet seine Scores selbst.
class ArcadeScreen extends StatefulWidget {
  const ArcadeScreen({super.key});

  @override
  State<ArcadeScreen> createState() => _ArcadeScreenState();
}

class _ArcadeScreenState extends State<ArcadeScreen> {
  List<ArcadeGame> _games = const <ArcadeGame>[];
  Map<String, ArcadeLeaderboard> _previews =
      const <String, ArcadeLeaderboard>{};
  Map<String, ArcadeProgress> _progress = const <String, ArcadeProgress>{};
  Map<String, ArcadeDailyOverview> _daily =
      const <String, ArcadeDailyOverview>{};
  final Set<String> _starting = <String>{};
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
    final arcade = AppScope.of(context).arcade;
    try {
      final games = await arcade.listGames();
      if (!mounted) return;
      setState(() {
        _games = games;
        _loading = false;
      });
      await _loadPreviews(games);
      await _loadExtras(games);
    } catch (e, st) {
      developer.log(
        'Failed to load arcade games',
        error: e,
        stackTrace: st,
        name: 'arcade',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Spiele konnten nicht geladen werden.';
      });
    }
  }

  Future<void> _loadPreviews(List<ArcadeGame> games) async {
    if (games.isEmpty) {
      if (mounted) {
        setState(() => _previews = const <String, ArcadeLeaderboard>{});
      }
      return;
    }
    final arcade = AppScope.of(context).arcade;
    final results = await Future.wait<MapEntry<String, ArcadeLeaderboard>?>(
      games.map((game) async {
        try {
          final board = await arcade.getLeaderboard(
            game.slug,
            page: 1,
            limit: 3,
          );
          return MapEntry<String, ArcadeLeaderboard>(game.slug, board);
        } catch (e, st) {
          developer.log(
            'Failed to load arcade leaderboard preview for ${game.slug}',
            error: e,
            stackTrace: st,
            name: 'arcade',
          );
          return null;
        }
      }),
    );
    if (!mounted) return;
    setState(() {
      _previews = <String, ArcadeLeaderboard>{
        for (final entry in results)
          if (entry != null) entry.key: entry.value,
      };
    });
  }

  Future<void> _loadExtras(List<ArcadeGame> games) async {
    final dailyGames = games.where((g) => g.isDaily).toList();
    if (dailyGames.isEmpty) {
      if (mounted) {
        setState(() {
          _progress = const <String, ArcadeProgress>{};
          _daily = const <String, ArcadeDailyOverview>{};
        });
      }
      return;
    }

    final arcade = AppScope.of(context).arcade;
    final today = _todayDateString();

    final results = await Future.wait<MapEntry<String, Object>?>(
      dailyGames.map((game) async {
        try {
          final progress = await arcade.getProgress(game.slug);
          final daily = await arcade.getDailyOverview(
            game.slug,
            from: today,
            to: today,
          );
          return MapEntry<String, Object>(game.slug, <Object>[progress, daily]);
        } catch (e, st) {
          developer.log(
            'Failed to load arcade extras for ${game.slug}',
            error: e,
            stackTrace: st,
            name: 'arcade',
          );
          return null;
        }
      }),
    );

    if (!mounted) return;
    setState(() {
      final progress = <String, ArcadeProgress>{};
      final daily = <String, ArcadeDailyOverview>{};
      for (final entry in results) {
        if (entry == null) continue;
        final pair = entry.value as List<Object>;
        progress[entry.key] = pair[0] as ArcadeProgress;
        daily[entry.key] = pair[1] as ArcadeDailyOverview;
      }
      _progress = progress;
      _daily = daily;
    });
  }

  static String _todayDateString() {
    final now = DateTime.now().toUtc();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  Future<void> _play(ArcadeGame game) async {
    if (game.isFlutter) {
      context.push(game.flutterRoute ?? '/arcade/${game.slug}');
      return;
    }
    if (_starting.contains(game.slug)) return;
    setState(() => _starting.add(game.slug));
    try {
      await launchArcadeGame(context, game.slug);
    } finally {
      if (mounted) setState(() => _starting.remove(game.slug));
    }
  }

  void _openScoreboard(ArcadeGame game) {
    if (game.slug == 'doomlings') {
      context.push('/karriere/doomlings');
      return;
    }
    context.push('/arcade/${game.slug}', extra: game);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    if (_loading) {
      return DesignSurface(
        child: Center(child: DesignSpinner(color: tokens.primary)),
      );
    }

    if (_error != null) {
      return DesignSurface(
        child: DesignRefreshIndicator(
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
        ),
      );
    }

    return DesignSurface(
      child: DesignRefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.only(bottom: tokens.spaceXl),
          children: <Widget>[
            Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: DesignText(
                'Spiele, die direkt im Browser laufen. Deine Bestleistungen '
                'werden über dein Beyond-Konto gespeichert.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            ),
            SizedBox(height: tokens.spaceMd),
            if (_games.isEmpty)
              Padding(
                padding: EdgeInsets.all(tokens.spaceXl),
                child: DesignText(
                  'Zurzeit sind keine Spiele verfügbar.',
                  style: DesignTextStyle.body,
                  color: tokens.textLow,
                  textAlign: TextAlign.center,
                ),
              )
            else
              for (final game in _games)
                _GameCard(
                  game: game,
                  preview: _previews[game.slug],
                  progress: _progress[game.slug],
                  daily: _daily[game.slug],
                  starting: _starting.contains(game.slug),
                  onPlay: () => _play(game),
                  onOpenScoreboard: () => _openScoreboard(game),
                ),
          ],
        ),
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  const _GameCard({
    required this.game,
    required this.preview,
    required this.progress,
    required this.daily,
    required this.starting,
    required this.onPlay,
    required this.onOpenScoreboard,
  });

  final ArcadeGame game;
  final ArcadeLeaderboard? preview;
  final ArcadeProgress? progress;
  final ArcadeDailyOverview? daily;
  final bool starting;
  final VoidCallback onPlay;
  final VoidCallback onOpenScoreboard;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final better = game.scoreDirection == ScoreDirection.desc
        ? 'mehr ist besser'
        : 'weniger ist besser';
    final topEntries = preview?.entries ?? const <ArcadeLeaderboardEntry>[];
    final me = preview?.me;
    final showSeparateMe =
        me != null && !topEntries.any((e) => e.userId == me.userId);

    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: DesignText(game.title, style: DesignTextStyle.subtitle),
              ),
              Icon(Icons.sports_esports_rounded, color: tokens.textLow),
            ],
          ),
          if (game.description != null) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              game.description!,
              style: DesignTextStyle.body,
              color: tokens.textLow,
            ),
          ],
          SizedBox(height: tokens.spaceSm),
          DesignText(
            game.isFlutter
                ? 'App-Spiel · Wertung: $better'
                : 'Wertung: $better',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          if (game.isDaily) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            _DailyStatusLine(daily: daily, progress: progress),
          ] else if (progress != null &&
              progress!.solvedLevels > 0) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              '${progress!.solvedLevels} Level gelöst',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          if (topEntries.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            const DesignDivider(),
            SizedBox(height: tokens.spaceSm),
            for (final entry in topEntries)
              _PreviewRow(
                entry: entry,
                isMe: me != null && entry.userId == me.userId,
              ),
            if (showSeparateMe) ...<Widget>[
              SizedBox(height: tokens.spaceXs),
              const DesignDivider(),
              SizedBox(height: tokens.spaceXs),
              _PreviewRow(entry: me, isMe: true),
            ],
          ],
          SizedBox(height: tokens.spaceLg),
          Row(
            children: <Widget>[
              Expanded(
                child: DesignButton(
                  label: 'Scoreboard',
                  icon: Icons.leaderboard_rounded,
                  variant: DesignButtonVariant.outlined,
                  fullWidth: true,
                  onPressed: onOpenScoreboard,
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignButton(
                  label: 'Spielen',
                  icon: Icons.play_arrow_rounded,
                  loading: starting,
                  fullWidth: true,
                  onPressed: starting ? null : onPlay,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.entry, required this.isMe});

  final ArcadeLeaderboardEntry entry;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final rankColor = switch (entry.rank) {
      1 => tokens.warning,
      2 => tokens.secondary,
      3 => tokens.accentB,
      _ => tokens.textLow,
    };

    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.spaceXs / 2),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 24,
            child: DesignText(
              '${entry.rank}.',
              style: DesignTextStyle.label,
              color: rankColor,
            ),
          ),
          DesignAvatar(imageUrl: entry.image, name: entry.name, size: 22),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: DesignText(
              isMe ? '${entry.name} (Du)' : entry.name,
              style: DesignTextStyle.label,
              color: isMe ? tokens.primary : tokens.textHigh,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          DesignText(
            formatArcadeScore(entry.score),
            style: DesignTextStyle.label,
            color: isMe ? tokens.primary : tokens.textHigh,
          ),
        ],
      ),
    );
  }
}

class _DailyStatusLine extends StatelessWidget {
  const _DailyStatusLine({required this.daily, required this.progress});

  final ArcadeDailyOverview? daily;
  final ArcadeProgress? progress;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final overview = daily;
    if (overview == null || overview.days.isEmpty) {
      return const SizedBox.shrink();
    }

    final today = overview.days.first.status;
    final (label, color) = switch (today) {
      ArcadeDailyStatus.completed => ('Heute geschafft', tokens.success),
      ArcadeDailyStatus.inProgress => ('Heute läuft', tokens.warning),
      ArcadeDailyStatus.failed => ('Heute verbraucht', tokens.danger),
      _ => ('Heute offen', tokens.primary),
    };

    final trailing = <String>[
      if (overview.currentStreak > 0) 'Serie ${overview.currentStreak}',
      if (progress != null && progress!.solvedLevels > 0)
        '${progress!.solvedLevels} Level',
    ];

    return Row(
      children: <Widget>[
        DesignBadge(label: label, color: color),
        if (trailing.isNotEmpty) ...<Widget>[
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: DesignText(
              trailing.join(' · '),
              style: DesignTextStyle.label,
              color: tokens.textLow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }
}
