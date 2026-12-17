import 'dart:async';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_pulse_dot.dart';
import '../models/minecraft_overview.dart';
import '../models/minecraft_server_status.dart';
import '../models/minecraft_telemetry.dart';
import '../utils/game_error_messages.dart';
import '../utils/game_format.dart';
import '../widgets/minecraft_overview_tab.dart';

/// Serverweite Minecraft-Statistik über alle getrackten Spieler.
///
/// Die Daten stammen aus `GET /minecraft/sources?serverId=…` und enthalten auch
/// Spieler ohne verknüpftes Beyond-Profil.
class MinecraftServerScreen extends StatefulWidget {
  const MinecraftServerScreen({required this.serverId, super.key});

  final String serverId;

  @override
  State<MinecraftServerScreen> createState() => _MinecraftServerScreenState();
}

class _MinecraftServerScreenState extends State<MinecraftServerScreen>
    with WidgetsBindingObserver {
  /// Die API-Rangliste ist auf diesen Wert begrenzt; die Summen bleiben voll.
  static const int _rankingLimit = 100;

  /// mcstatus.io aktualisiert seinen Cache alle 5 s; 60 s reichen für eine
  /// lebende Anzeige und halten die Last klein.
  static const Duration _statusInterval = Duration(seconds: 60);

  MinecraftServerOverview? _server;
  MinecraftServerStatus? _status;
  List<MinecraftSession> _sessions = const <MinecraftSession>[];
  MinecraftAdvancementRanking? _achievementRanking;
  Timer? _statusTimer;
  bool _loading = true;
  bool _hasLoaded = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      WidgetsBinding.instance.addObserver(this);
      _load();
      _startStatusTimer();
    }
  }

  @override
  void didUpdateWidget(covariant MinecraftServerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serverId != widget.serverId) {
      _status = null;
      _load();
      _startStatusTimer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatus();
      _startStatusTimer();
      return;
    }
    _statusTimer?.cancel();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _statusTimer?.cancel();
    super.dispose();
  }

  void _startStatusTimer() {
    _statusTimer?.cancel();
    _statusTimer = Timer.periodic(_statusInterval, (_) {
      if (!mounted) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      _refreshStatus();
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final games = AppScope.of(context).games;
      final overview = await games.minecraftOverview(
        serverId: widget.serverId,
        limit: _rankingLimit,
      );
      var sessions = const <MinecraftSession>[];
      try {
        sessions = await games.minecraftRecentSessions(
          serverId: widget.serverId,
          limit: 10,
        );
      } catch (e, st) {
        developer.log(
          'Failed to load minecraft sessions',
          error: e,
          stackTrace: st,
          name: 'games',
        );
      }
      MinecraftAdvancementRanking? achievementRanking;
      try {
        achievementRanking = await games.minecraftAdvancementRanking(
          serverId: widget.serverId,
          limit: 50,
        );
      } catch (e, st) {
        developer.log(
          'Failed to load minecraft advancement ranking',
          error: e,
          stackTrace: st,
          name: 'games',
        );
      }
      if (!mounted) return;
      setState(() {
        _server = overview.servers.isEmpty ? null : overview.servers.first;
        _sessions = sessions;
        _achievementRanking = achievementRanking;
        _loading = false;
      });
      // Status im Hintergrund aktualisieren; die Statistik soll nicht auf den
      // Status-Anbieter warten (Timeout bis 8 s).
      unawaited(_refreshStatus(force: true));
    } catch (e, st) {
      developer.log(
        'Failed to load minecraft server overview',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = gameErrorMessage(e, game: 'minecraft');
      });
    }
  }

  /// Live-Status direkt beim Anbieter; Fehler lassen die Statistik intakt.
  Future<void> _refreshStatus({bool force = false}) async {
    final address = _server?.address;
    if (address == null || address.isEmpty) {
      if (_status != null && mounted) setState(() => _status = null);
      return;
    }

    final games = AppScope.of(context).games;
    final status = await games.minecraftServerStatus(address, force: force);
    if (!mounted) return;
    setState(() => _status = status);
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
              onPressed: () => context.pop(),
            ),
            title: widget.serverId,
          ),
          Expanded(
            child: _loading
                ? Center(
                    child: DesignSpinner(color: tokens.primary),
                  )
                : DesignRefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.only(bottom: tokens.spaceXl),
                      children: <Widget>[
                        if (_error != null)
                          _MessageCard(
                            message: _error!,
                            isError: true,
                            onRetry: _load,
                          )
                        else if (_server == null)
                          const _MessageCard(
                            message:
                                'Für diesen Server liegen noch keine '
                                'Statistiken vor.',
                          )
                        else ...<Widget>[
                          SizedBox(height: tokens.spaceMd),
                          if (_status != null) _statusLine(context, _status!),
                          if (_status != null) SizedBox(height: tokens.spaceSm),
                          _overview(context, _server!),
                          SizedBox(height: tokens.spaceLg),
                          if (_sessions.isNotEmpty) ...<Widget>[
                            _sessionsCard(context),
                            SizedBox(height: tokens.spaceLg),
                          ],
                          _ranking(context, _server!),
                          if (_achievementRanking != null) ...<Widget>[
                            SizedBox(height: tokens.spaceLg),
                            _achievementsCard(context, _achievementRanking!),
                          ],
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statusLine(BuildContext context, MinecraftServerStatus status) {
    final tokens = DesignTheme.of(context);
    final online = status.online;
    final label = online
        ? 'Online · ${formatInt(status.playersOnline)}'
              '/${formatInt(status.playersMax)} Spieler'
        : 'Offline';
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      child: Row(
        children: <Widget>[
          if (online)
            DesignPulseDot(
              size: 8,
              color: tokens.success,
              semanticLabel: 'Server online',
            )
          else
            Icon(Icons.circle_rounded, size: 8, color: tokens.textLow),
          SizedBox(width: tokens.spaceSm),
          DesignText(
            label,
            style: DesignTextStyle.label,
            color: online ? tokens.success : tokens.textLow,
          ),
        ],
      ),
    );
  }

  Widget _overview(BuildContext context, MinecraftServerOverview server) {
    final timezone = AppScope.of(context).timeZones.effective;
    final worlds = server.worlds.length;
    final parts = <String>[
      '${formatInt(server.playerCount)} Spieler',
      '$worlds ${worlds == 1 ? 'Welt' : 'Welten'}',
    ];
    final collectedAt = server.lastCollectedAt;
    if (collectedAt != null) {
      parts.add(
        'Stand ${formatDateTimeInZone(parseApiInstant(collectedAt), timezone)}',
      );
    }

    // ponytail: Rangliste fix nach Spielzeit; weitere Zähler brauchen einen
    // Picker, der sortCategory/sortStat an die API gibt.
    return MinecraftOverviewTab(
      data: server.asStats(),
      timezone: timezone,
      footerLabel: parts.join(' · '),
    );
  }

  Widget _ranking(BuildContext context, MinecraftServerOverview server) {
    final tokens = DesignTheme.of(context);
    if (server.ranking.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      child: DesignCard(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const DesignText('Spieler', style: DesignTextStyle.subtitle),
            SizedBox(height: tokens.spaceXs),
            DesignText(
              'Rangliste nach Spielzeit'
              '${server.ranking.length >= _rankingLimit ? ' (Top $_rankingLimit)' : ''}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceSm),
            for (
              var index = 0;
              index < server.ranking.length;
              index++
            ) ...<Widget>[
              if (index > 0) const DesignDivider(),
              _rankingTile(context, server.ranking[index]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sessionsCard(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final timezone = AppScope.of(context).timeZones.effective;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      child: DesignCard(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const DesignText(
              'Letzte Sessions',
              style: DesignTextStyle.subtitle,
            ),
            SizedBox(height: tokens.spaceXs),
            DesignText(
              'Abgeschlossene Spielsessions der zuletzt aktiven Spieler',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceSm),
            for (var index = 0; index < _sessions.length; index++) ...<Widget>[
              if (index > 0) const DesignDivider(),
              _sessionTile(context, _sessions[index], timezone),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sessionTile(
    BuildContext context,
    MinecraftSession session,
    String timezone,
  ) {
    final tokens = DesignTheme.of(context);
    final player = session.player;
    final linkedUserId = player?.linkedUserId;
    final top = session.topEntries(limit: 1);
    final topLabel = top.isEmpty
        ? ''
        : ' · ${minecraftStatLabel(top.first.stat)} '
              '${formatMinecraftStatValue(top.first.category, top.first.stat, top.first.value)}';
    final subtitle =
        '${formatTicksAsDuration(session.durationTicks)} · '
        '${formatDateTimeInZone(parseApiInstant(session.endedAt), timezone)}'
        '$topLabel';
    return DesignListTile(
      leading: DesignAvatar(
        imageUrl: player?.avatarUrl,
        name: player?.displayName ?? 'Unbekannt',
        size: 28,
      ),
      title: player?.displayName ?? 'Unbekannt',
      subtitle: subtitle,
      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
      onTap: linkedUserId == null
          ? null
          : () => context.push('/karriere/minecraft?spieler=$linkedUserId'),
    );
  }

  Widget _achievementsCard(
    BuildContext context,
    MinecraftAdvancementRanking ranking,
  ) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      child: DesignCard(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const DesignText('Erfolge', style: DesignTextStyle.subtitle),
            SizedBox(height: tokens.spaceXs),
            DesignText(
              'Rangliste nach erledigten Erfolgen'
              '${ranking.catalogSize > 0 ? ' (${ranking.catalogSize} insgesamt)' : ''}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceSm),
            if (ranking.ranking.isEmpty)
              DesignText(
                'Noch keine erledigten Erfolge gemeldet.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              )
            else
              for (
                var index = 0;
                index < ranking.ranking.length;
                index++
              ) ...<Widget>[
                if (index > 0) const DesignDivider(),
                _achievementRankingTile(context, ranking.ranking[index]),
              ],
          ],
        ),
      ),
    );
  }

  Widget _achievementRankingTile(
    BuildContext context,
    MinecraftAdvancementRankingEntry entry,
  ) {
    final tokens = DesignTheme.of(context);
    final linkedUserId = entry.linkedUserId;
    return DesignListTile(
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 28,
            child: DesignText(
              '${entry.rank}',
              style: DesignTextStyle.label,
              color: entry.rank <= 3 ? tokens.primary : tokens.textLow,
            ),
          ),
          DesignAvatar(
            imageUrl: entry.avatarUrl,
            name: entry.displayName,
            size: 28,
          ),
        ],
      ),
      title: entry.displayName,
      subtitle: _rankingSubtitle(
        context,
        lastOnlineAt: entry.lastOnlineAt,
        unlinked: linkedUserId == null,
      ),
      trailing: DesignText(
        '${entry.completedCount}/${entry.total}',
        style: DesignTextStyle.body,
        color: tokens.textHigh,
      ),
      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
      onTap: linkedUserId == null
          ? null
          : () => context.push('/karriere/minecraft?spieler=$linkedUserId'),
    );
  }

  String? _rankingSubtitle(
    BuildContext context, {
    required String? lastOnlineAt,
    required bool unlinked,
  }) {
    final parts = <String>[];
    if (lastOnlineAt != null) {
      final timezone = AppScope.of(context).timeZones.effective;
      parts.add(
        'Zuletzt online: '
        '${formatDateTimeInZone(parseApiInstant(lastOnlineAt), timezone)}',
      );
    }
    if (unlinked) parts.add('Nicht mit Beyond verknüpft');
    return parts.isEmpty ? null : parts.join(' · ');
  }

  Widget _rankingTile(BuildContext context, MinecraftRankingEntry entry) {
    final tokens = DesignTheme.of(context);
    final linkedUserId = entry.linkedUserId;
    // ponytail: Das Spieler-Sample des Server-Pings ist oft leer oder gekürzt;
    // ein fehlender Punkt heißt nicht zwingend "offline". Upgrade: Presence
    // direkt aus dem Ingest (Plugin meldet die Online-Spieler).
    final online =
        _status?.isPlayerOnline(uuid: entry.uuid, name: entry.name) ?? false;
    return DesignListTile(
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 28,
            child: DesignText(
              '${entry.rank}',
              style: DesignTextStyle.label,
              color: entry.rank <= 3 ? tokens.primary : tokens.textLow,
            ),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              DesignAvatar(
                imageUrl: entry.avatarUrl,
                name: entry.displayName,
                size: 32,
              ),
              if (online)
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: DesignPulseDot(
                    size: 8,
                    color: tokens.success,
                    semanticLabel: 'Online',
                  ),
                ),
            ],
          ),
        ],
      ),
      title: entry.displayName,
      subtitle: _rankingSubtitle(
        context,
        lastOnlineAt: entry.lastOnlineAt,
        unlinked: linkedUserId == null,
      ),
      trailing: DesignText(
        formatTicksAsDuration(entry.value),
        style: DesignTextStyle.body,
        color: tokens.textHigh,
      ),
      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
      onTap: linkedUserId == null
          ? null
          : () => context.push('/karriere/minecraft?spieler=$linkedUserId'),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.message,
    this.isError = false,
    this.onRetry,
  });

  final String message;
  final bool isError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.all(tokens.spaceLg),
      child: DesignCard(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            DesignText(
              message,
              style: DesignTextStyle.body,
              color: isError ? tokens.danger : tokens.textLow,
            ),
            if (onRetry != null) ...<Widget>[
              SizedBox(height: tokens.spaceMd),
              DesignButton(
                label: 'Erneut versuchen',
                variant: DesignButtonVariant.outlined,
                onPressed: onRetry,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
