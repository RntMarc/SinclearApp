import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/game_catalog.dart';
import '../models/game_models.dart';
import '../utils/game_account.dart';
import '../utils/game_error_messages.dart';
import '../utils/game_format.dart';
import '../widgets/game_logo.dart';

/// Übersicht der unterstützten Spiele mit den eigenen Statistiken.
class GamesScreen extends StatefulWidget {
  const GamesScreen({super.key});

  @override
  State<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends State<GamesScreen> {
  List<GameAccount> _accounts = const <GameAccount>[];
  final Map<String, GameStatsResponse> _stats = <String, GameStatsResponse>{};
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
      }
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _stats
          ..clear()
          ..addAll(stats);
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
        child: Center(child: CircularProgressIndicator(color: tokens.primary)),
      );
    }

    if (_error != null) {
      return DesignSurface(
        child: RefreshIndicator(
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
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.only(bottom: tokens.spaceXl),
          children: <Widget>[
            Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: DesignText(
                'Vergleiche deine Spielstatistiken mit anderen Beyond-Nutzern. '
                'Die Daten stammen aus den Spiel-APIs bzw. dem Minecraft-Server.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            ),
            SizedBox(height: tokens.spaceMd),
            for (final (index, game) in gameCatalog.indexed) ...<Widget>[
              if (index > 0) SizedBox(height: tokens.spaceMd),
              _GameOverviewCard(
                game: game,
                account: _accountFor(game.slug),
                stats: _stats[game.slug],
                onOpen: () => context.push('/karriere/${game.slug}'),
                onManage: () => context.push('/einstellungen/spiele'),
              ),
            ],
            SizedBox(height: tokens.spaceLg),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: DesignButton(
                label: 'Spiele-Accounts verwalten',
                icon: Icons.settings_rounded,
                variant: DesignButtonVariant.outlined,
                fullWidth: true,
                onPressed: () => context.push('/einstellungen/spiele'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GameOverviewCard extends StatelessWidget {
  const _GameOverviewCard({
    required this.game,
    required this.account,
    required this.stats,
    required this.onOpen,
    required this.onManage,
  });

  final GameDefinition game;
  final GameAccount? account;
  final GameStatsResponse? stats;
  final VoidCallback onOpen;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final linked = account != null;
    final isMinecraft = game.slug == 'minecraft';
    final minecraft = stats?.minecraft;
    final summary = stats?.stats == null
        ? null
        : GameSummary.fromStats(stats!.stats!);
    final rank = stats?.stats?.rank;
    final subtitle = linked
        ? (isMinecraft
              ? (minecraft?.playerName ??
                    account!.displayName ??
                    'Noch keine Statistiken')
              : (rank?.label ?? 'Noch keine Rangdaten'))
        : 'Nicht verknüpft';

    return DesignCard(
      onTap: linked ? onOpen : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              GameLogo(game: game),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(game.name, style: DesignTextStyle.subtitle),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      subtitle,
                      style: DesignTextStyle.body,
                      color: linked ? tokens.textHigh : tokens.textLow,
                    ),
                  ],
                ),
              ),
              if (linked)
                Icon(Icons.chevron_right_rounded, color: tokens.textLow),
            ],
          ),
          if (linked && summary != null) ...<Widget>[
            SizedBox(height: tokens.spaceLg),
            Row(
              children: <Widget>[
                Expanded(
                  child: _value(context, 'Spiele', '${summary.matches}'),
                ),
                Expanded(
                  child: _value(
                    context,
                    'Winrate',
                    '${(summary.winRate * 100).toStringAsFixed(0)} %',
                  ),
                ),
                Expanded(
                  child: _value(context, 'KDA', summary.kda.toStringAsFixed(2)),
                ),
              ],
            ),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              _syncLine(stats, AppScope.of(context).timeZones.effective),
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          if (linked && minecraft != null) ...<Widget>[
            SizedBox(height: tokens.spaceLg),
            Row(
              children: <Widget>[
                Expanded(
                  child: _value(
                    context,
                    'Spielzeit',
                    formatTicksAsDuration(minecraft.playTimeTicks),
                  ),
                ),
                Expanded(
                  child: _value(context, 'Tode', formatInt(minecraft.deaths)),
                ),
                Expanded(
                  child: _value(context, 'Mobs', formatInt(minecraft.mobKills)),
                ),
              ],
            ),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              _syncLine(stats, AppScope.of(context).timeZones.effective),
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          if (!linked) ...<Widget>[
            SizedBox(height: tokens.spaceLg),
            DesignButton(
              label: '${game.name} verknüpfen',
              icon: Icons.add_link_rounded,
              onPressed: onManage,
            ),
          ] else if (stats?.hasStats != true) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            DesignText(
              isMinecraft
                  ? 'Die Statistiken erscheinen, sobald der Server Daten sendet.'
                  : 'Die Statistiken erscheinen nach der nächsten Synchronisierung.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
        ],
      ),
    );
  }

  Widget _value(BuildContext context, String label, String value) {
    final tokens = DesignTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        DesignText(
          value,
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
        DesignText(label, style: DesignTextStyle.label, color: tokens.textLow),
      ],
    );
  }

  String _syncLine(GameStatsResponse? stats, String timeZone) {
    final parts = <String>[
      '${gameAccountIdLabel(game.slug)} ${account!.accountId}',
    ];
    final lastSynced = stats?.minecraft?.syncedAt ?? account!.lastSyncedAt;
    if (lastSynced != null) {
      parts.add('synchronisiert ${formatRelativeDate(lastSynced)}');
    }
    if (stats?.nextRefreshAt != null) {
      final next = formatTimeInZone(
        parseApiInstant(stats!.nextRefreshAt!),
        timeZone,
      );
      parts.add('nächste Aktualisierung $next');
    }
    return parts.join(' · ');
  }
}
