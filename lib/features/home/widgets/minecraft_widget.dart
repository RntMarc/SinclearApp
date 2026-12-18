import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_pulse_dot.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../games/models/minecraft_overview.dart';
import '../../games/screens/minecraft_screen.dart';
import '../../games/services/games_service.dart';
import '../../games/utils/game_format.dart';
import '../dashboard_widget.dart';
import '../dashboard_widget_spec.dart';

/// Anzeige-Datensatz des Minecraft-Widgets.
class MinecraftRow implements DashboardRow {
  const MinecraftRow({
    required this.serverId,
    this.address,
    this.online = false,
    this.statusAvailable = false,
    this.playersOnline = 0,
    this.playersMax = 0,
  });

  final String serverId;
  final String? address;
  final bool online;

  /// `false`, wenn der Status-Anbieter nicht erreichbar war (oder keine
  /// Adresse hinterlegt ist) – dann bleibt die Anzahl unbekannt.
  final bool statusAvailable;
  final int playersOnline;
  final int playersMax;

  factory MinecraftRow.fromJson(Map<String, dynamic> json) {
    return MinecraftRow(
      serverId: json['serverId'] as String? ?? '',
      address: json['address'] as String?,
      online: json['online'] == true,
      statusAvailable: json['statusAvailable'] == true,
      playersOnline: (json['playersOnline'] as num?)?.toInt() ?? 0,
      playersMax: (json['playersMax'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'serverId': serverId,
    if (address != null) 'address': address,
    'online': online,
    'statusAvailable': statusAvailable,
    'playersOnline': playersOnline,
    'playersMax': playersMax,
  };
}

/// Widget „Spieler online“ – Live-Status eines gewählten Minecraft-Servers.
///
/// Der Live-Status kommt direkt vom Status-Anbieter (mcstatus.io), die
/// Serverliste aus `GET /minecraft/sources`. Ein Tap öffnet die
/// Server-Statistikseite.
class MinecraftWidgetSpec extends DashboardWidgetSpec {
  MinecraftWidgetSpec(this._games);

  final GamesService _games;

  @override
  DashboardWidgetType get type => DashboardWidgetType.minecraftPlayers;

  @override
  String get listRoute => '';

  @override
  Future<List<DashboardRow>> fetch(
    int count, {
    DashboardWidgetConfig? config,
  }) async {
    final serverId = config?.selectedServerId;
    if (serverId == null || serverId.isEmpty) return const [];

    try {
      // limit=1 trimmt nur die Rangliste; die Serverliste bleibt vollständig.
      final overview = await _games.minecraftOverview(limit: 1);
      MinecraftServerOverview? server;
      for (final candidate in overview.servers) {
        if (candidate.serverId == serverId) {
          server = candidate;
          break;
        }
      }
      if (server == null) return const [];

      final status = await _games.minecraftServerStatus(
        server.address,
        force: true,
      );
      return [
        MinecraftRow(
          serverId: server.serverId,
          address: server.address,
          online: status?.online ?? false,
          statusAvailable: status != null,
          playersOnline: status?.playersOnline ?? 0,
          playersMax: status?.playersMax ?? 0,
        ),
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  DashboardRow rowFromJson(Map<String, dynamic> json) =>
      MinecraftRow.fromJson(json);

  @override
  Widget rowBuilder(
    BuildContext context,
    DashboardRow row,
    VoidCallback? onTap,
  ) {
    final server = row as MinecraftRow;
    return ListenableBuilder(
      listenable: _games.minecraftStatusListenable,
      builder: (context, _) {
        final tokens = DesignTheme.of(context);
        final live = _games.cachedMinecraftServerStatus(server.address);
        final statusAvailable = live != null || server.statusAvailable;
        final online = live?.online ?? server.online;
        final playersOnline = live?.playersOnline ?? server.playersOnline;
        final playersMax = live?.playersMax ?? server.playersMax;
        final subtitle = switch ((statusAvailable, online)) {
          (false, _) => 'Status nicht verfügbar',
          (true, false) => 'Offline',
          (true, true) =>
            '${formatInt(playersOnline)}/${formatInt(playersMax)} Spieler online',
        };

        return PressScale(
          onTap: onTap,
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                ),
                child: Icon(
                  Icons.sports_esports_rounded,
                  size: 18,
                  color: tokens.primary,
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      server.serverId,
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    Row(
                      children: [
                        if (online)
                          DesignPulseDot(
                            size: 8,
                            color: tokens.success,
                            semanticLabel: 'Server online',
                          )
                        else
                          Icon(
                            Icons.circle_rounded,
                            size: 8,
                            color: tokens.textLow,
                          ),
                        SizedBox(width: tokens.spaceSm),
                        Flexible(
                          child: DesignText(
                            subtitle,
                            style: DesignTextStyle.label,
                            color: online ? tokens.success : tokens.textLow,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: tokens.textLow,
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void onRowTap(BuildContext context, DashboardRow row) {
    final server = row as MinecraftRow;
    context.push(
      minecraftRouteLocation(
        tab: MinecraftTab.rankings,
        scope: MinecraftViewScope.server,
        serverId: server.serverId,
      ),
    );
  }
}
