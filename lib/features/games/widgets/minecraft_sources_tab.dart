import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/game_models.dart';
import '../models/minecraft_server_status.dart';
import '../utils/game_format.dart';

/// Statistikstand je Minecraft-Server und Welt.
///
/// Ergänzt – sofern die API eine öffentliche Adresse liefert – den Live-Status
/// des Servers. Der Status wird direkt beim Anbieter abgefragt, nie über die
/// Sinclear-API.
class MinecraftSourcesTab extends StatefulWidget {
  const MinecraftSourcesTab({
    required this.data,
    required this.timezone,
    this.onOpenServer,
    super.key,
  });

  final MinecraftStats data;
  final String timezone;

  /// Öffnet die serverweite Statistik (aggregiert über alle Spieler).
  final ValueChanged<String>? onOpenServer;

  @override
  State<MinecraftSourcesTab> createState() => _MinecraftSourcesTabState();
}

class _MinecraftSourcesTabState extends State<MinecraftSourcesTab>
    with WidgetsBindingObserver {
  static const Duration _statusInterval = Duration(seconds: 60);

  final Map<String, MinecraftServerStatus?> _statuses =
      <String, MinecraftServerStatus?>{};
  Timer? _timer;
  bool _didLoad = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didLoad) return;
    _didLoad = true;
    WidgetsBinding.instance.addObserver(this);
    _loadStatuses();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant MinecraftSourcesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.syncedAt != widget.data.syncedAt ||
        !mapEquals(_addressesOf(oldWidget.data), _addressesOf(widget.data))) {
      _loadStatuses();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadStatuses();
      _startTimer();
      return;
    }
    _timer?.cancel();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(_statusInterval, (_) {
      if (!mounted) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      _loadStatuses(force: true);
    });
  }

  Map<String, String> _addressesOf(MinecraftStats data) {
    final addresses = <String, String>{};
    for (final source in data.sources) {
      final address = source.address;
      if (address != null && address.isNotEmpty) {
        addresses[source.serverId] = address;
      }
    }
    return addresses;
  }

  Future<void> _loadStatuses({bool force = false}) async {
    final addresses = _addressesOf(widget.data);
    if (addresses.isEmpty) {
      if (_statuses.isNotEmpty && mounted) setState(_statuses.clear);
      return;
    }

    final games = AppScope.of(context).games;
    final entries = await Future.wait(
      addresses.entries.map(
        (entry) async => MapEntry(
          entry.key,
          await games.minecraftServerStatus(entry.value, force: force),
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      _statuses
        ..clear()
        ..addEntries(entries);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (widget.data.sources.isEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          0,
          tokens.spaceLg,
          tokens.spaceLg,
        ),
        child: DesignCard(
          margin: EdgeInsets.zero,
          child: DesignText(
            'Noch keine Server- oder Weltdaten.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final (index, source) in widget.data.sources.indexed) ...<Widget>[
          if (index > 0) SizedBox(height: tokens.spaceMd),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: _SourceCard(
              source: source,
              timezone: widget.timezone,
              status: _statuses[source.serverId],
              playerUuid: widget.data.player?.uuid,
              playerName: widget.data.player?.name,
              onTap: widget.onOpenServer == null
                  ? null
                  : () => widget.onOpenServer!(source.serverId),
            ),
          ),
        ],
        SizedBox(height: tokens.spaceMd),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: DesignText(
            'Vanilla-Statistiken gelten pro Welt; die Übersicht summiert alle '
            'Quellen.',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
        ),
      ],
    );
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.source,
    required this.timezone,
    this.status,
    this.playerUuid,
    this.playerName,
    this.onTap,
  });

  final MinecraftStatsSource source;
  final String timezone;
  final MinecraftServerStatus? status;
  final String? playerUuid;
  final String? playerName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final collectedAt = source.collectedAt;
    return DesignCard(
      margin: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: DesignText(
                  '${source.serverId} · ${source.world}',
                  style: DesignTextStyle.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (onTap != null) ...<Widget>[
                SizedBox(width: tokens.spaceXs),
                Icon(Icons.chevron_right_rounded, color: tokens.textLow),
              ],
            ],
          ),
          if (status != null) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            _statusBadge(context, status!),
          ],
          if (collectedAt != null) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              'Stand: ${formatDateTimeInZone(parseApiInstant(collectedAt), timezone)}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          SizedBox(height: tokens.spaceMd),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 480 ? 3 : 2;
              final width =
                  (constraints.maxWidth - tokens.spaceSm * (columns - 1)) /
                  columns;
              final metrics = <Widget>[
                _metric(
                  context,
                  'Spielzeit',
                  formatTicksAsDuration(
                    source.value('minecraft:custom', 'minecraft:play_time'),
                  ),
                ),
                _metric(
                  context,
                  'Tode',
                  formatInt(
                    source.value('minecraft:custom', 'minecraft:deaths'),
                  ),
                ),
                _metric(
                  context,
                  'Mobs',
                  formatInt(
                    source.value('minecraft:custom', 'minecraft:mob_kills'),
                  ),
                ),
                _metric(
                  context,
                  'Blöcke',
                  formatInt(source.total('minecraft:mined')),
                ),
                _metric(
                  context,
                  'Distanz',
                  formatCentimeters(source.distanceCm),
                ),
              ];
              return Wrap(
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceSm,
                children: <Widget>[
                  for (final metric in metrics)
                    SizedBox(width: width, child: metric),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(BuildContext context, MinecraftServerStatus status) {
    final tokens = DesignTheme.of(context);
    if (!status.online) {
      return const DesignBadge(label: 'Offline');
    }

    final count =
        '${formatInt(status.playersOnline)}/${formatInt(status.playersMax)}';
    final selfOnline = status.isPlayerOnline(
      uuid: playerUuid,
      name: playerName,
    );
    return DesignBadge(
      label: 'Online · $count${selfOnline ? ' · Du bist online' : ''}',
      color: tokens.success,
    );
  }

  Widget _metric(BuildContext context, String label, String value) {
    final tokens = DesignTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        DesignText(
          value,
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        DesignText(label, style: DesignTextStyle.label, color: tokens.textLow),
      ],
    );
  }
}
