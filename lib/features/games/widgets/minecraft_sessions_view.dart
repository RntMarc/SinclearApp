import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/primitives/design_spinner.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_donut_chart.dart';
import '../../../design/widgets/composite/design_metric_bar.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_pulse_dot.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/game_models.dart';
import '../models/minecraft_telemetry.dart';
import '../utils/game_format.dart';
import '../utils/minecraft_taxonomy.dart';
import 'minecraft_activity_card.dart';
import 'minecraft_icon.dart';

/// Callback beim Antippen eines Spielers in der serverweiten Session-Liste.
typedef MinecraftSessionPlayerTap =
    void Function(MinecraftSessionPlayer player);

/// Sessions-Ansicht: Aktivitäts-Heatmap/Verlauf plus die letzten
/// abgeschlossenen Spielsessions mit streng nach Einheiten/Kategorien
/// getrennten Delta-Zählern.
class MinecraftSessionsView extends StatelessWidget {
  const MinecraftSessionsView({
    required this.sessions,
    required this.timezone,
    this.activity,
    this.activityDays = 180,
    this.activityLoading = false,
    this.onActivityDaysChanged,
    this.isLoading = false,
    this.showPlayerInfo = false,
    this.isPlayerOnline,
    this.onTapPlayer,
    super.key,
  });

  final List<MinecraftSession> sessions;
  final String timezone;
  final MinecraftActivity? activity;
  final int activityDays;
  final bool activityLoading;
  final ValueChanged<int>? onActivityDaysChanged;
  final bool isLoading;
  final bool showPlayerInfo;
  final bool Function(String uuid, String? name)? isPlayerOnline;
  final MinecraftSessionPlayerTap? onTapPlayer;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (isLoading) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          0,
          tokens.spaceLg,
          tokens.spaceLg,
        ),
        child: Center(child: DesignSpinner(color: tokens.primary)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (activity != null || activityLoading) ...<Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceLg,
            ),
            child: MinecraftActivityCard(
              activity: activity,
              selectedDays: activityDays,
              isLoading: activityLoading,
              showPlayerCount: showPlayerInfo,
              onDaysChanged: onActivityDaysChanged,
            ),
          ),
        ],
        if (sessions.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceLg,
            ),
            child: DesignCard(
              margin: EdgeInsets.zero,
              child: DesignText(
                'Noch keine abgeschlossenen Sessions. Sessions erscheinen, '
                'sobald ein Spieler den Server verlässt oder der Server '
                'gestoppt wird.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            ),
          )
        else ...<Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceMd,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                DesignText(
                  'Die letzten ${sessions.length} abgeschlossenen '
                  '${sessions.length == 1 ? 'Session' : 'Sessions'}',
                  style: DesignTextStyle.subtitle,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  'Zuletzt abgeschlossen: '
                  '${formatDateTimeInZone(parseApiInstant(sessions.first.endedAt), timezone)}',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          for (final (index, session) in sessions.indexed) ...<Widget>[
            if (index > 0) SizedBox(height: tokens.spaceMd),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: _SessionCard(
                session: session,
                timezone: timezone,
                showPlayerInfo: showPlayerInfo,
                online: session.player != null && isPlayerOnline != null
                    ? isPlayerOnline!(
                        session.player!.uuid,
                        session.player!.name,
                      )
                    : false,
                onTapPlayer: session.player == null || onTapPlayer == null
                    ? null
                    : () => onTapPlayer!(session.player!),
              ),
            ),
          ],
          SizedBox(height: tokens.spaceXl),
        ],
      ],
    );
  }
}

/// Gruppiert Session-Statistiken strikt nach Kategorie/Einheit, sodass niemals
/// Zentimeter gegen Ticks oder Blöcke gegen Spielzeit auf einer Balkenskala
/// verglichen werden.
class _SessionStatGroup {
  const _SessionStatGroup({
    required this.id,
    required this.title,
    required this.icon,
    required this.entries,
    required this.comparableOnBarScale,
    this.allowDonut = false,
  });

  final String id;
  final String title;
  final IconData icon;
  final List<MinecraftStatEntry> entries;

  /// `true`, wenn alle Einträge dieselbe Einheit besitzen (z. B. Stück oder cm).
  final bool comparableOnBarScale;
  final bool allowDonut;

  int get totalValue => entries.fold(0, (sum, entry) => sum + entry.value);
}

List<_SessionStatGroup> _groupSessionStats(MinecraftSession session) {
  final all = session.statEntries
      .where((entry) => entry.stat != 'minecraft:play_time')
      .toList(growable: false);

  final mined = <MinecraftStatEntry>[];
  final killed = <MinecraftStatEntry>[];
  final distance = <MinecraftStatEntry>[];
  final items = <MinecraftStatEntry>[];
  final damage = <MinecraftStatEntry>[];
  final other = <MinecraftStatEntry>[];

  for (final entry in all) {
    final unit = minecraftStatUnit(entry.category, entry.stat);
    if (entry.category == 'minecraft:mined') {
      mined.add(entry);
    } else if (entry.category == 'minecraft:killed') {
      killed.add(entry);
    } else if (unit == MinecraftStatUnit.distance) {
      distance.add(entry);
    } else if (entry.category == 'minecraft:crafted' ||
        entry.category == 'minecraft:used' ||
        entry.category == 'minecraft:picked_up' ||
        entry.category == 'minecraft:broken' ||
        entry.category == 'minecraft:dropped') {
      items.add(entry);
    } else if (unit == MinecraftStatUnit.damage) {
      damage.add(entry);
    } else {
      other.add(entry);
    }
  }

  final groups = <_SessionStatGroup>[];
  if (mined.isNotEmpty) {
    groups.add(
      _SessionStatGroup(
        id: 'mined',
        title: 'Abgebaute Blöcke',
        icon: Icons.terrain_rounded,
        entries: mined,
        comparableOnBarScale: true,
        allowDonut: mined.length >= 2,
      ),
    );
  }
  if (killed.isNotEmpty) {
    groups.add(
      _SessionStatGroup(
        id: 'killed',
        title: 'Getötete Mobs',
        icon: Icons.bug_report_rounded,
        entries: killed,
        comparableOnBarScale: true,
        allowDonut: killed.length >= 2,
      ),
    );
  }
  if (distance.isNotEmpty) {
    groups.add(
      _SessionStatGroup(
        id: 'distance',
        title: 'Bewegung',
        icon: Icons.route_rounded,
        entries: distance,
        comparableOnBarScale: true,
        allowDonut: distance.length >= 2,
      ),
    );
  }
  if (items.isNotEmpty) {
    groups.add(
      _SessionStatGroup(
        id: 'items',
        title: 'Items & Werkzeuge',
        icon: Icons.construction_rounded,
        entries: items,
        comparableOnBarScale: true,
      ),
    );
  }
  if (damage.isNotEmpty) {
    groups.add(
      _SessionStatGroup(
        id: 'damage',
        title: 'Kampf & Schaden',
        icon: Icons.shield_rounded,
        entries: damage,
        comparableOnBarScale: true,
      ),
    );
  }
  if (other.isNotEmpty) {
    groups.add(
      _SessionStatGroup(
        id: 'other',
        title: 'Weitere Zähler',
        icon: Icons.bar_chart_rounded,
        entries: other,
        // Enthält gemischte Einheiten (Zeit + Zähler) → kein irreführender Balken!
        comparableOnBarScale: false,
      ),
    );
  }

  return groups;
}

class _SessionCard extends StatefulWidget {
  const _SessionCard({
    required this.session,
    required this.timezone,
    required this.showPlayerInfo,
    required this.online,
    this.onTapPlayer,
  });

  final MinecraftSession session;
  final String timezone;
  final bool showPlayerInfo;
  final bool online;
  final VoidCallback? onTapPlayer;

  @override
  State<_SessionCard> createState() => _SessionCardState();
}

class _SessionCardState extends State<_SessionCard> {
  bool _expanded = false;
  final Set<String> _donutGroups = <String>{};

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final session = widget.session;
    final ended = parseApiInstant(session.endedAt);
    final started = parseApiInstant(session.startedAt);
    final groups = _groupSessionStats(session);
    final visibleGroups = _expanded ? groups : groups.take(2).toList();
    final hasMore =
        groups.length > 2 || groups.any((group) => group.entries.length > 3);

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (widget.showPlayerInfo && session.player != null) ...<Widget>[
            _playerHeader(tokens, session.player!),
            SizedBox(height: tokens.spaceSm),
          ],
          Row(
            children: <Widget>[
              Expanded(
                child: DesignText(
                  formatDateTimeInZone(ended, widget.timezone),
                  style: DesignTextStyle.subtitle,
                ),
              ),
              DesignText(
                formatTicksAsDuration(session.durationTicks),
                style: DesignTextStyle.subtitle,
                color: tokens.primary,
              ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            '${formatTimeInZone(started, widget.timezone)} – '
            '${formatTimeInZone(ended, widget.timezone)} · '
            '${session.serverId}${session.world.isEmpty ? '' : ' · ${session.world}'}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          if (groups.isEmpty)
            DesignText(
              'Keine Zähleränderungen in dieser Session.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else
            for (var i = 0; i < visibleGroups.length; i++) ...<Widget>[
              if (i > 0) SizedBox(height: tokens.spaceMd),
              _buildGroup(tokens, visibleGroups[i]),
            ],
          if (hasMore) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            DesignButton(
              label: _expanded
                  ? 'Weniger anzeigen'
                  : 'Alle Kategorien & Änderungen anzeigen',
              variant: DesignButtonVariant.text,
              onPressed: () => setState(() => _expanded = !_expanded),
            ),
          ],
        ],
      ),
    );
  }

  Widget _playerHeader(DesignTokens tokens, MinecraftSessionPlayer player) {
    final content = Row(
      children: <Widget>[
        Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            DesignAvatar(
              imageUrl: player.avatarUrl,
              name: player.displayName,
              size: 30,
            ),
            if (widget.online)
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
        SizedBox(width: tokens.spaceSm),
        Expanded(
          child: DesignText(
            player.displayName,
            style: DesignTextStyle.body,
            color: tokens.textHigh,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (widget.onTapPlayer != null)
          Icon(Icons.chevron_right_rounded, size: 18, color: tokens.textLow),
      ],
    );
    if (widget.onTapPlayer == null) return content;
    return PressScale(onTap: widget.onTapPlayer!, child: content);
  }

  Widget _buildGroup(DesignTokens tokens, _SessionStatGroup group) {
    final entries = _expanded
        ? group.entries
        : group.entries.take(3).toList(growable: false);
    final useDonut =
        group.allowDonut &&
        _donutGroups.contains(group.id) &&
        entries.length >= 2;
    final maxValue = entries.isEmpty ? 0 : entries.first.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(group.icon, size: 15, color: tokens.primary),
            SizedBox(width: tokens.spaceXs),
            Expanded(
              child: DesignText(
                group.title,
                style: DesignTextStyle.label,
                color: tokens.primary,
              ),
            ),
            if (group.allowDonut)
              DesignTabBar(
                size: DesignTabBarSize.compact,
                expand: false,
                index: useDonut ? 1 : 0,
                onChanged: (index) => setState(() {
                  if (index == 0) {
                    _donutGroups.remove(group.id);
                  } else {
                    _donutGroups.add(group.id);
                  }
                }),
                items: const <DesignTabBarItem>[
                  DesignTabBarItem(
                    icon: Icons.bar_chart_rounded,
                    label: 'Balkendiagramm',
                    iconOnly: true,
                  ),
                  DesignTabBarItem(
                    icon: Icons.donut_large_rounded,
                    label: 'Kreisdiagramm',
                    iconOnly: true,
                  ),
                ],
              ),
          ],
        ),
        SizedBox(height: tokens.spaceXs),
        if (useDonut)
          DesignDonutChart(
            size: 120,
            strokeWidth: 16,
            centerTitle: group.id == 'distance'
                ? formatCentimeters(group.totalValue)
                : formatInt(group.totalValue),
            centerSubtitle: 'Gesamt',
            slices: _slicesForGroup(group),
          )
        else if (!group.comparableOnBarScale)
          for (final entry in entries)
            Padding(
              padding: EdgeInsets.only(bottom: tokens.spaceXs),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: DesignText(
                      minecraftStatLabel(entry.stat),
                      style: DesignTextStyle.body,
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  DesignText(
                    formatMinecraftStatValue(
                      entry.category,
                      entry.stat,
                      entry.value,
                    ),
                    style: DesignTextStyle.label,
                    color: tokens.textHigh,
                  ),
                ],
              ),
            )
        else
          for (final entry in entries)
            Padding(
              padding: EdgeInsets.only(bottom: tokens.spaceSm),
              child: DesignMetricBar(
                leading: MinecraftIcon(
                  minecraftId: entry.stat,
                  category: entry.category,
                  fallbackIcon: group.icon,
                  size: 18,
                ),
                label: group.id == 'items'
                    ? '${minecraftStatLabel(entry.stat)} (${minecraftCategoryLabel(entry.category)})'
                    : minecraftStatLabel(entry.stat),
                fraction: maxValue == 0 ? 0 : entry.value / maxValue,
                valueText: formatMinecraftStatValue(
                  entry.category,
                  entry.stat,
                  entry.value,
                ),
              ),
            ),
      ],
    );
  }

  List<DesignDonutSlice> _slicesForGroup(_SessionStatGroup group) {
    final top = group.entries.take(5).toList(growable: false);
    final rest = group.entries.skip(5).fold<int>(0, (s, e) => s + e.value);
    final slices = <DesignDonutSlice>[
      for (final entry in top)
        DesignDonutSlice(
          label: minecraftStatLabel(entry.stat),
          value: entry.value.toDouble(),
          valueText: formatMinecraftStatValue(
            entry.category,
            entry.stat,
            entry.value,
          ),
        ),
      if (rest > 0)
        DesignDonutSlice(
          label: 'Sonstige',
          value: rest.toDouble(),
          valueText: group.id == 'distance'
              ? formatCentimeters(rest)
              : formatInt(rest),
        ),
    ];
    return slices;
  }
}
