import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/bowling_models.dart';
import '../../doomlings/models/doomlings_models.dart';
import '../models/game_catalog.dart';
import '../models/game_models.dart';
import '../utils/game_error_messages.dart';
import '../utils/game_format.dart';
import '../widgets/game_logo.dart';
import '../widgets/stats_cc_attribution.dart';

/// Übersicht der unterstützten Spiele mit den eigenen Statistiken.
class GamesScreen extends StatefulWidget {
  const GamesScreen({super.key});

  @override
  State<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends State<GamesScreen> {
  List<GameAccount> _accounts = const <GameAccount>[];
  final Map<String, GameStatsResponse> _stats = <String, GameStatsResponse>{};
  BowlingUserSummary? _bowlingSummary;
  DoomlingsUserStats? _doomlingsStats;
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
      final scope = AppScope.of(context);
      final userId = scope.auth.userId;
      final accounts = await scope.games.listMine();
      final stats = <String, GameStatsResponse>{};
      BowlingUserSummary? bowlingSummary;
      DoomlingsUserStats? doomlingsStats;
      if (userId != null) {
        for (final account in accounts) {
          try {
            stats[account.game] = await scope.games.stats(account.game, userId);
          } catch (e, st) {
            developer.log(
              'Failed to load own game stats',
              error: e,
              stackTrace: st,
              name: 'games',
            );
          }
        }
        try {
          bowlingSummary = (await scope.games.bowling.userStats(
            userId,
          )).summary;
        } catch (e, st) {
          developer.log(
            'Failed to load own bowling stats',
            error: e,
            stackTrace: st,
            name: 'games',
          );
        }
        try {
          doomlingsStats = await scope.doomlings.userStats(userId);
        } catch (e, st) {
          developer.log(
            'Failed to load own doomlings stats',
            error: e,
            stackTrace: st,
            name: 'games',
          );
        }
      }
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _stats
          ..clear()
          ..addAll(stats);
        _bowlingSummary = bowlingSummary;
        _doomlingsStats = doomlingsStats;
        _loading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load games',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = gameErrorMessage(e);
      });
    }
  }

  GameAccount? _accountFor(String game) {
    for (final account in _accounts) {
      if (account.game == game) return account;
    }
    return null;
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
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 700;
            final cards = <Widget>[
              for (final game in gameCatalog)
                _GameOverviewCard(
                  game: game,
                  account: _accountFor(game.slug),
                  stats: _stats[game.slug],
                  bowlingSummary: game.slug == 'bowling'
                      ? _bowlingSummary
                      : null,
                  doomlingsStats: game.slug == 'doomlings'
                      ? _doomlingsStats
                      : null,
                  hasUnreadBowling:
                      (game.slug == 'bowling' &&
                          AppScope.of(
                            context,
                          ).notification.hasUnreadBowlingMatches) ||
                      (game.slug == 'doomlings' &&
                          AppScope.of(context).notification.hasUnreadDoomlings),
                  onOpen: () => context.push('/karriere/${game.slug}'),
                  onManage: () => context.push('/einstellungen/spiele'),
                  margin: wide ? EdgeInsets.zero : null,
                ),
            ];

            return ListView(
              padding: EdgeInsets.only(
                top: tokens.spaceLg,
                bottom: tokens.spaceXl,
              ),
              children: <Widget>[
                _CareerHeroCard(
                  onManage: () => context.push('/einstellungen/spiele'),
                ),
                SizedBox(height: tokens.spaceLg),
                if (wide)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (
                          var start = 0,
                              columns = constraints.maxWidth >= 1080 ? 3 : 2;
                          start < cards.length;
                          start += columns
                        ) ...<Widget>[
                          if (start > 0) SizedBox(height: tokens.spaceMd),
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                for (
                                  var offset = 0;
                                  offset < columns;
                                  offset++
                                ) ...<Widget>[
                                  if (offset > 0)
                                    SizedBox(width: tokens.spaceMd),
                                  Expanded(
                                    child: start + offset < cards.length
                                        ? cards[start + offset]
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                else
                  for (var index = 0; index < cards.length; index++) ...[
                    if (index > 0) SizedBox(height: tokens.spaceMd),
                    cards[index],
                  ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CareerHeroCard extends StatelessWidget {
  const _CareerHeroCard({required this.onManage});

  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final intro = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: tokens.primary.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
          child: Icon(
            Icons.emoji_events_rounded,
            size: 26,
            color: tokens.primary,
          ),
        ),
        SizedBox(width: tokens.spaceMd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const DesignText('Deine Spiele', style: DesignTextStyle.subtitle),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                'Vergleiche deine Spielstatistiken mit anderen Beyond-Nutzern. '
                'Die Daten stammen aus den Spiel-APIs bzw. dem Minecraft-Server.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            ],
          ),
        ),
      ],
    );

    return DesignCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 560;
          final manageButton = DesignButton(
            label: 'Spiele-Accounts verwalten',
            icon: Icons.tune_rounded,
            variant: DesignButtonVariant.outlined,
            fullWidth: !wide,
            onPressed: onManage,
          );
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: intro),
                SizedBox(width: tokens.spaceLg),
                manageButton,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              intro,
              SizedBox(height: tokens.spaceLg),
              manageButton,
            ],
          );
        },
      ),
    );
  }
}

class _GameOverviewCard extends StatelessWidget {
  const _GameOverviewCard({
    required this.game,
    required this.account,
    required this.stats,
    this.bowlingSummary,
    this.doomlingsStats,
    this.hasUnreadBowling = false,
    required this.onOpen,
    required this.onManage,
    this.margin,
  });

  final GameDefinition game;
  final GameAccount? account;
  final GameStatsResponse? stats;
  final BowlingUserSummary? bowlingSummary;
  final DoomlingsUserStats? doomlingsStats;
  final bool hasUnreadBowling;
  final VoidCallback onOpen;
  final VoidCallback onManage;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final isBowling = game.slug == 'bowling';
    final isDoomlings = game.slug == 'doomlings';
    final linked = isBowling || isDoomlings || account != null;
    final isMinecraft = game.slug == 'minecraft';
    final isSiege = game.slug == 'siege';
    final minecraft = stats?.minecraft;
    final siege = stats?.siege;
    final summary = stats?.stats == null
        ? null
        : GameSummary.fromStats(stats!.stats!);
    final rank = stats?.stats?.rank;
    final subtitle = isBowling
        ? (bowlingSummary != null && bowlingSummary!.rounds > 0
              ? (bowlingSummary!.favoritePlace != null
                    ? 'Lieblingsbahn: ${bowlingSummary!.favoritePlace}'
                    : '${bowlingSummary!.matches} Abende erfasst')
              : 'Manuelle Scoreboards & Statistik')
        : isDoomlings
        ? (doomlingsStats != null && doomlingsStats!.matchesPlayed > 0
              ? '${doomlingsStats!.onlineMatches} Online · ${doomlingsStats!.tabletopMatches} Tischrunden'
              : 'Online-Partien, Compendium & Score-Rechner')
        : linked
        ? (isMinecraft
              ? (minecraft?.playerName ??
                    account!.displayName ??
                    'Noch keine Statistiken')
              : isSiege
              ? (siege?.rank != null
                    ? '${siege!.rank!.rankName} · ${formatInt(siege.rank!.rankPoints)} RP'
                    : (siege?.username ??
                          account!.displayName ??
                          'Noch keine Rangdaten'))
              : (rank?.label ?? 'Noch keine Rangdaten'))
        : 'Nicht verknüpft';
    final metrics = isBowling
        ? (bowlingSummary != null && bowlingSummary!.rounds > 0
              ? <({String label, String value})>[
                  (label: 'Runden', value: '${bowlingSummary!.rounds}'),
                  (
                    label: 'Schnitt',
                    value: bowlingSummary!.averageScore.toStringAsFixed(1),
                  ),
                  (label: 'Bestwert', value: '${bowlingSummary!.bestScore}'),
                ]
              : const <({String label, String value})>[])
        : isDoomlings
        ? (doomlingsStats != null && doomlingsStats!.matchesPlayed > 0
              ? <({String label, String value})>[
                  (label: 'Partien', value: '${doomlingsStats!.matchesPlayed}'),
                  (label: 'Siege', value: '${doomlingsStats!.wins}'),
                  (label: 'Rekord', value: '${doomlingsStats!.bestScore}'),
                ]
              : const <({String label, String value})>[])
        : _metrics(summary, minecraft, siege, isMinecraft, isSiege);
    final hasMetrics = linked && metrics.isNotEmpty;
    final freshness = hasMetrics && !isBowling && !isDoomlings
        ? _freshnessLine()
        : null;

    return DesignCard(
      margin: margin ?? EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      pulseColor: hasUnreadBowling ? tokens.accentA : null,
      onTap: linked ? onOpen : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              GameLogo(game: game, size: 52),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: DesignText(
                            game.name,
                            style: DesignTextStyle.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: tokens.spaceSm),
                        (isBowling || isDoomlings)
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.edit_note_rounded,
                                    size: 16,
                                    color: tokens.primary,
                                  ),
                                  SizedBox(width: tokens.spaceXs),
                                  DesignText(
                                    'Analog',
                                    style: DesignTextStyle.label,
                                    color: tokens.primary,
                                  ),
                                ],
                              )
                            : _AccountStatus(linked: linked),
                      ],
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      subtitle,
                      style: DesignTextStyle.body,
                      color: linked ? tokens.textHigh : tokens.textLow,
                    ),
                  ],
                ),
              ),
              if (linked) ...<Widget>[
                SizedBox(width: tokens.spaceSm),
                Icon(Icons.chevron_right_rounded, color: tokens.textLow),
              ],
            ],
          ),
          if (hasMetrics) ...<Widget>[
            SizedBox(height: tokens.spaceLg),
            _MetricStrip(metrics: metrics),
            if (freshness != null || isSiege) ...<Widget>[
              SizedBox(height: tokens.spaceSm),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceXs,
                children: <Widget>[
                  if (freshness != null)
                    DesignText(
                      freshness,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  if (isSiege)
                    StatsCcAttribution(profileUrl: siege?.profileUrl),
                ],
              ),
            ],
          ] else if (isBowling) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            DesignText(
              'Trage deinen ersten Bowling-Abend ein — allein, mit Beyond-Freunden oder Gästen.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ] else if (linked && stats?.hasStats != true) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            DesignText(
              isMinecraft
                  ? 'Die Statistiken erscheinen, sobald der Server Daten sendet.'
                  : 'Die Statistiken erscheinen nach der nächsten Synchronisierung.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          if (!linked) ...<Widget>[
            SizedBox(height: tokens.spaceLg),
            DesignButton(
              label: '${game.name} verknüpfen',
              icon: Icons.add_link_rounded,
              fullWidth: true,
              onPressed: onManage,
            ),
          ],
        ],
      ),
    );
  }

  List<({String label, String value})> _metrics(
    GameSummary? summary,
    MinecraftStats? minecraft,
    SiegeStats? siege,
    bool isMinecraft,
    bool isSiege,
  ) {
    if (account == null) return const <({String label, String value})>[];
    if (isMinecraft) {
      if (minecraft == null) return const <({String label, String value})>[];
      return <({String label, String value})>[
        (
          label: 'Spielzeit',
          value: formatTicksAsDuration(minecraft.playTimeTicks),
        ),
        (label: 'Tode', value: formatInt(minecraft.deaths)),
        (label: 'Mobs', value: formatInt(minecraft.mobKills)),
      ];
    }
    if (isSiege) {
      if (siege == null) return const <({String label, String value})>[];
      return <({String label, String value})>[
        (label: 'Spiele', value: formatInt(siege.overall.matches)),
        (label: 'Winrate', value: formatPercent(siege.overall.winRate)),
        (label: 'K/D', value: formatDecimal(siege.overall.kd, digits: 2)),
      ];
    }
    if (summary == null) return const <({String label, String value})>[];
    return <({String label, String value})>[
      (label: 'Spiele', value: '${summary.matches}'),
      (
        label: 'Winrate',
        value: '${(summary.winRate * 100).toStringAsFixed(0)} %',
      ),
      (label: 'KDA', value: summary.kda.toStringAsFixed(2)),
    ];
  }

  String? _freshnessLine() {
    final lastSynced =
        stats?.minecraft?.syncedAt ??
        stats?.siege?.syncedAt ??
        stats?.lastRefreshedAt ??
        account?.lastSyncedAt;
    if (lastSynced == null) return null;
    return 'Stand: ${formatRelativeDate(lastSynced)}';
  }
}

class _AccountStatus extends StatelessWidget {
  const _AccountStatus({required this.linked});

  final bool linked;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final color = linked ? tokens.success : tokens.textLow;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(
          linked ? Icons.check_circle_rounded : Icons.link_off_rounded,
          size: 16,
          color: color,
        ),
        SizedBox(width: tokens.spaceXs),
        DesignText(
          linked ? 'Verknüpft' : 'Nicht verknüpft',
          style: DesignTextStyle.label,
          color: color,
        ),
      ],
    );
  }
}

class _MetricStrip extends StatelessWidget {
  const _MetricStrip({required this.metrics});

  final List<({String label, String value})> metrics;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceMd,
        vertical: tokens.spaceMd,
      ),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (var index = 0; index < metrics.length; index++) ...[
            if (index > 0)
              Container(width: 1, height: 38, color: tokens.divider),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: index == 0 ? 0 : tokens.spaceSm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(
                      metrics[index].value,
                      style: DesignTextStyle.subtitle,
                      color: tokens.textHigh,
                    ),
                    DesignText(
                      metrics[index].label,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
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
}
