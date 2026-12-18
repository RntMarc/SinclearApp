import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_donut_chart.dart';
import '../../../design/widgets/composite/design_metric_bar.dart';
import '../../../design/widgets/composite/design_stat_tile.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/game_models.dart';
import '../models/minecraft_telemetry.dart';
import '../screens/minecraft_stat_list_screen.dart';
import '../utils/game_format.dart';
import '../utils/minecraft_taxonomy.dart';
import 'minecraft_activity_card.dart';
import 'minecraft_icon.dart';

enum _DistributionChartMode { bars, donut }

/// Übersicht der Minecraft-Statistiken: Kennzahlen, Aktivitäts-Heatmap,
/// Bewegungs-Verteilung (einheitenrein in cm), Kampf-Bilanz sowie filterbare
/// Top-Mobs (Friendly/Neutral/Hostile/Boss) und Top-Blöcke (Erze/Holz/…).
class MinecraftOverviewTab extends StatefulWidget {
  const MinecraftOverviewTab({
    required this.data,
    required this.timezone,
    this.activity,
    this.activityDays = 180,
    this.activityLoading = false,
    this.showActivityPlayerCount = false,
    this.onActivityDaysChanged,
    this.footerLabel,
    super.key,
  });

  final MinecraftStats data;
  final String timezone;
  final MinecraftActivity? activity;
  final int activityDays;
  final bool activityLoading;
  final bool showActivityPlayerCount;
  final ValueChanged<int>? onActivityDaysChanged;

  /// Ersetzt die Standard-Fußzeile („N Quellen · Stand …“).
  final String? footerLabel;

  @override
  State<MinecraftOverviewTab> createState() => _MinecraftOverviewTabState();
}

class _MinecraftOverviewTabState extends State<MinecraftOverviewTab> {
  _DistributionChartMode _distanceMode = _DistributionChartMode.donut;
  _DistributionChartMode _combatMode = _DistributionChartMode.donut;
  _DistributionChartMode _mobsMode = _DistributionChartMode.bars;
  _DistributionChartMode _blocksMode = _DistributionChartMode.bars;

  MinecraftMobCategory? _mobFilter;
  MinecraftBlockCategory? _blockFilter;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final data = widget.data;
    final sourceCount = data.sources.length;
    final syncedAt = data.syncedAt;
    final distanceEntries = _distanceEntries(data);
    final damageEntries = _damageEntries(data);
    final allMobs = data.entriesForCategory('minecraft:killed');
    final allBlocks = data.entriesForCategory('minecraft:mined');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: _statGrid(context, data),
        ),
        if (widget.activity != null || widget.activityLoading) ...<Widget>[
          SizedBox(height: tokens.spaceLg),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: MinecraftActivityCard(
              activity: widget.activity,
              selectedDays: widget.activityDays,
              isLoading: widget.activityLoading,
              showPlayerCount: widget.showActivityPlayerCount,
              onDaysChanged: widget.onActivityDaysChanged,
            ),
          ),
        ],
        if (distanceEntries.isNotEmpty) ...<Widget>[
          SizedBox(height: tokens.spaceLg),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: _distanceCard(tokens, distanceEntries),
          ),
        ],
        SizedBox(height: tokens.spaceLg),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: _mobsCard(context, tokens, allMobs),
        ),
        SizedBox(height: tokens.spaceLg),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: _blocksCard(context, tokens, allBlocks),
        ),
        if (damageEntries.length >= 2) ...<Widget>[
          SizedBox(height: tokens.spaceLg),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: _combatCard(tokens, damageEntries),
          ),
        ],
        SizedBox(height: tokens.spaceLg),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: DesignText(
            widget.footerLabel ??
                '$sourceCount ${sourceCount == 1 ? 'Quelle' : 'Quellen'}'
                    '${syncedAt == null ? '' : ' · Stand ${formatDateTimeInZone(parseApiInstant(syncedAt), widget.timezone)}'}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
        ),
      ],
    );
  }

  Widget _statGrid(BuildContext context, MinecraftStats data) {
    final tokens = DesignTheme.of(context);
    final tiles = <Widget>[
      DesignStatTile(
        label: 'Spielzeit',
        value: formatTicksAsDuration(data.playTimeTicks),
        icon: Icons.schedule_rounded,
        emphasis: true,
      ),
      DesignStatTile(
        label: 'Tode',
        value: formatInt(data.deaths),
        icon: Icons.dangerous_rounded,
      ),
      DesignStatTile(
        label: 'Mobs getötet',
        value: formatInt(data.mobKills),
        icon: Icons.bug_report_rounded,
      ),
      DesignStatTile(
        label: 'Blöcke abgebaut',
        value: formatInt(data.blocksMined),
        icon: Icons.terrain_rounded,
      ),
      DesignStatTile(
        label: 'Distanz',
        value: formatCentimeters(data.distanceCm),
        icon: Icons.route_rounded,
      ),
      DesignStatTile(
        label: 'Sprünge',
        value: formatInt(data.jumps),
        icon: Icons.north_rounded,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 3 : 2;
        final width =
            (constraints.maxWidth - tokens.spaceSm * (columns - 1)) / columns;
        return Wrap(
          spacing: tokens.spaceSm,
          runSpacing: tokens.spaceSm,
          children: <Widget>[
            for (final tile in tiles) SizedBox(width: width, child: tile),
          ],
        );
      },
    );
  }

  Widget _distanceCard(
    DesignTokens tokens,
    List<MinecraftStatEntry> distanceEntries,
  ) {
    final totalCm = distanceEntries.fold<int>(0, (s, e) => s + e.value);
    final top = distanceEntries.take(6).toList(growable: false);
    final rest = distanceEntries.skip(6).fold<int>(0, (s, e) => s + e.value);
    final maxValue = top.isEmpty ? 0 : top.first.value;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const DesignText(
                    'Bewegung nach Art',
                    style: DesignTextStyle.subtitle,
                  ),
                  DesignText(
                    'Einheitlich in Metern/Kilometern · Gesamt ${formatCentimeters(totalCm)}',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              ),
              _chartModeToggle(
                tokens: tokens,
                mode: _distanceMode,
                onChanged: (mode) => setState(() => _distanceMode = mode),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          if (_distanceMode == _DistributionChartMode.donut)
            DesignDonutChart(
              centerTitle: formatCentimeters(totalCm),
              centerSubtitle: 'Distanz',
              slices: <DesignDonutSlice>[
                for (final entry in top)
                  DesignDonutSlice(
                    label: minecraftStatLabel(entry.stat),
                    value: entry.value.toDouble(),
                    valueText: formatCentimeters(entry.value),
                  ),
                if (rest > 0)
                  DesignDonutSlice(
                    label: 'Weitere',
                    value: rest.toDouble(),
                    valueText: formatCentimeters(rest),
                  ),
              ],
            )
          else
            for (final entry in top)
              Padding(
                padding: EdgeInsets.only(bottom: tokens.spaceSm),
                child: DesignMetricBar(
                  leading: Icon(
                    Icons.route_rounded,
                    size: 16,
                    color: tokens.primary,
                  ),
                  label: minecraftStatLabel(entry.stat),
                  fraction: maxValue == 0 ? 0 : entry.value / maxValue,
                  valueText: formatCentimeters(entry.value),
                ),
              ),
        ],
      ),
    );
  }

  Widget _combatCard(
    DesignTokens tokens,
    List<MinecraftStatEntry> damageEntries,
  ) {
    final total = damageEntries.fold<int>(0, (s, e) => s + e.value);
    final maxValue = damageEntries.first.value;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              const DesignText(
                'Schaden-Bilanz',
                style: DesignTextStyle.subtitle,
              ),
              _chartModeToggle(
                tokens: tokens,
                mode: _combatMode,
                onChanged: (mode) => setState(() => _combatMode = mode),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          if (_combatMode == _DistributionChartMode.donut)
            DesignDonutChart(
              centerTitle: formatInt(total),
              centerSubtitle: 'Schaden',
              slices: <DesignDonutSlice>[
                for (final entry in damageEntries)
                  DesignDonutSlice(
                    label: minecraftStatLabel(entry.stat),
                    value: entry.value.toDouble(),
                    valueText: formatInt(entry.value),
                    color: _damageColor(tokens, entry.stat),
                  ),
              ],
            )
          else
            for (final entry in damageEntries)
              Padding(
                padding: EdgeInsets.only(bottom: tokens.spaceSm),
                child: DesignMetricBar(
                  leading: Icon(
                    Icons.shield_rounded,
                    size: 16,
                    color: _damageColor(tokens, entry.stat),
                  ),
                  color: _damageColor(tokens, entry.stat),
                  label: minecraftStatLabel(entry.stat),
                  fraction: maxValue == 0 ? 0 : entry.value / maxValue,
                  valueText: formatInt(entry.value),
                ),
              ),
        ],
      ),
    );
  }

  Widget _mobsCard(
    BuildContext context,
    DesignTokens tokens,
    List<MinecraftStatEntry> allMobs,
  ) {
    final totalsByCategory = <MinecraftMobCategory, int>{};
    for (final entry in allMobs) {
      final cat = classifyMinecraftMob(entry.stat);
      totalsByCategory[cat] = (totalsByCategory[cat] ?? 0) + entry.value;
    }
    final filtered = _mobFilter == null
        ? allMobs
        : allMobs
              .where((entry) => classifyMinecraftMob(entry.stat) == _mobFilter)
              .toList(growable: false);
    final preview = filtered.take(5).toList(growable: false);
    final maxValue = preview.isEmpty ? 0 : preview.first.value;
    final totalKills = allMobs.fold<int>(0, (s, e) => s + e.value);

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              const DesignText('Top-Mobs', style: DesignTextStyle.subtitle),
              _chartModeToggle(
                tokens: tokens,
                mode: _mobsMode,
                onChanged: (mode) => setState(() => _mobsMode = mode),
              ),
            ],
          ),
          if (allMobs.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            _buildMobFilterBar(totalsByCategory, totalKills),
          ],
          SizedBox(height: tokens.spaceMd),
          if (allMobs.isEmpty)
            DesignText(
              'Noch keine Daten.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else if (_mobsMode == _DistributionChartMode.donut)
            DesignDonutChart(
              centerTitle: formatInt(
                _mobFilter == null
                    ? totalKills
                    : (totalsByCategory[_mobFilter!] ?? 0),
              ),
              centerSubtitle: _mobFilter?.label ?? 'Mobs',
              slices: _mobFilter == null
                  ? <DesignDonutSlice>[
                      for (final category in MinecraftMobCategory.values)
                        if ((totalsByCategory[category] ?? 0) > 0)
                          DesignDonutSlice(
                            label: category.label,
                            value: totalsByCategory[category]!.toDouble(),
                            valueText: formatInt(totalsByCategory[category]!),
                            color: _mobCategoryColor(tokens, category),
                          ),
                    ]
                  : <DesignDonutSlice>[
                      for (final entry in filtered.take(6))
                        DesignDonutSlice(
                          label: minecraftStatLabel(entry.stat),
                          value: entry.value.toDouble(),
                          valueText: formatInt(entry.value),
                        ),
                    ],
            )
          else if (preview.isEmpty)
            DesignText(
              'Keine Mobs in dieser Kategorie.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else
            for (final entry in preview)
              Padding(
                padding: EdgeInsets.only(bottom: tokens.spaceSm),
                child: DesignMetricBar(
                  leading: MinecraftIcon(
                    minecraftId: entry.stat,
                    category: entry.category,
                    fallbackIcon: Icons.bug_report_rounded,
                    size: 18,
                  ),
                  color: _mobCategoryColor(
                    tokens,
                    classifyMinecraftMob(entry.stat),
                  ),
                  label: minecraftStatLabel(entry.stat),
                  fraction: maxValue == 0 ? 0 : entry.value / maxValue,
                  valueText: formatInt(entry.value),
                ),
              ),
          if (allMobs.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MinecraftStatListScreen(
                      title: 'Alle Mobs',
                      entries: allMobs,
                      category: 'minecraft:killed',
                      icon: Icons.bug_report_rounded,
                      initialMobFilter: _mobFilter,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    DesignText(
                      'Alle anzeigen',
                      style: DesignTextStyle.label,
                      color: tokens.primary,
                    ),
                    SizedBox(width: tokens.spaceXs),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: tokens.primary,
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

  Widget _blocksCard(
    BuildContext context,
    DesignTokens tokens,
    List<MinecraftStatEntry> allBlocks,
  ) {
    final totalsByCategory = <MinecraftBlockCategory, int>{};
    for (final entry in allBlocks) {
      final cat = classifyMinecraftBlock(entry.stat);
      totalsByCategory[cat] = (totalsByCategory[cat] ?? 0) + entry.value;
    }
    final filtered = _blockFilter == null
        ? allBlocks
        : allBlocks
              .where(
                (entry) => classifyMinecraftBlock(entry.stat) == _blockFilter,
              )
              .toList(growable: false);
    final preview = filtered.take(5).toList(growable: false);
    final maxValue = preview.isEmpty ? 0 : preview.first.value;
    final totalBlocks = allBlocks.fold<int>(0, (s, e) => s + e.value);

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              const DesignText('Top-Blöcke', style: DesignTextStyle.subtitle),
              _chartModeToggle(
                tokens: tokens,
                mode: _blocksMode,
                onChanged: (mode) => setState(() => _blocksMode = mode),
              ),
            ],
          ),
          if (allBlocks.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            _buildBlockFilterBar(totalsByCategory, totalBlocks),
          ],
          SizedBox(height: tokens.spaceMd),
          if (allBlocks.isEmpty)
            DesignText(
              'Noch keine Daten.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else if (_blocksMode == _DistributionChartMode.donut)
            DesignDonutChart(
              centerTitle: formatInt(
                _blockFilter == null
                    ? totalBlocks
                    : (totalsByCategory[_blockFilter!] ?? 0),
              ),
              centerSubtitle: _blockFilter?.label ?? 'Blöcke',
              slices: _blockFilter == null
                  ? <DesignDonutSlice>[
                      for (final category in MinecraftBlockCategory.values)
                        if ((totalsByCategory[category] ?? 0) > 0)
                          DesignDonutSlice(
                            label: category.label,
                            value: totalsByCategory[category]!.toDouble(),
                            valueText: formatInt(totalsByCategory[category]!),
                          ),
                    ]
                  : <DesignDonutSlice>[
                      for (final entry in filtered.take(6))
                        DesignDonutSlice(
                          label: minecraftStatLabel(entry.stat),
                          value: entry.value.toDouble(),
                          valueText: formatInt(entry.value),
                        ),
                    ],
            )
          else if (preview.isEmpty)
            DesignText(
              'Keine Blöcke in dieser Gruppe.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else
            for (final entry in preview)
              Padding(
                padding: EdgeInsets.only(bottom: tokens.spaceSm),
                child: DesignMetricBar(
                  leading: MinecraftIcon(
                    minecraftId: entry.stat,
                    category: entry.category,
                    fallbackIcon: Icons.terrain_rounded,
                    size: 18,
                  ),
                  label: minecraftStatLabel(entry.stat),
                  fraction: maxValue == 0 ? 0 : entry.value / maxValue,
                  valueText: formatInt(entry.value),
                ),
              ),
          if (allBlocks.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MinecraftStatListScreen(
                      title: 'Alle Blöcke',
                      entries: allBlocks,
                      category: 'minecraft:mined',
                      icon: Icons.terrain_rounded,
                      initialBlockFilter: _blockFilter,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    DesignText(
                      'Alle anzeigen',
                      style: DesignTextStyle.label,
                      color: tokens.primary,
                    ),
                    SizedBox(width: tokens.spaceXs),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: tokens.primary,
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

  Widget _buildMobFilterBar(
    Map<MinecraftMobCategory, int> totalsByCategory,
    int totalKills,
  ) {
    final options = <MinecraftMobCategory?>[
      null,
      for (final category in MinecraftMobCategory.values)
        if ((totalsByCategory[category] ?? 0) > 0) category,
    ];
    final activeIndex = options.indexOf(_mobFilter);
    return Align(
      alignment: Alignment.centerLeft,
      child: DesignTabBar(
        size: DesignTabBarSize.compact,
        scrollable: true,
        index: activeIndex < 0 ? 0 : activeIndex,
        onChanged: (index) => setState(() => _mobFilter = options[index]),
        items: <DesignTabBarItem>[
          for (final option in options)
            DesignTabBarItem(
              label: option == null
                  ? 'Alle (${formatInt(totalKills)})'
                  : '${option.label} (${formatInt(totalsByCategory[option]!)})',
            ),
        ],
      ),
    );
  }

  Widget _buildBlockFilterBar(
    Map<MinecraftBlockCategory, int> totalsByCategory,
    int totalBlocks,
  ) {
    final options = <MinecraftBlockCategory?>[
      null,
      for (final category in MinecraftBlockCategory.values)
        if ((totalsByCategory[category] ?? 0) > 0) category,
    ];
    final activeIndex = options.indexOf(_blockFilter);
    return Align(
      alignment: Alignment.centerLeft,
      child: DesignTabBar(
        size: DesignTabBarSize.compact,
        scrollable: true,
        index: activeIndex < 0 ? 0 : activeIndex,
        onChanged: (index) => setState(() => _blockFilter = options[index]),
        items: <DesignTabBarItem>[
          for (final option in options)
            DesignTabBarItem(
              label: option == null
                  ? 'Alle (${formatInt(totalBlocks)})'
                  : '${option.label} (${formatInt(totalsByCategory[option]!)})',
            ),
        ],
      ),
    );
  }

  Widget _chartModeToggle({
    required DesignTokens tokens,
    required _DistributionChartMode mode,
    required ValueChanged<_DistributionChartMode> onChanged,
  }) {
    return DesignTabBar(
      size: DesignTabBarSize.compact,
      expand: false,
      index: mode == _DistributionChartMode.bars ? 0 : 1,
      onChanged: (index) => onChanged(
        index == 0 ? _DistributionChartMode.bars : _DistributionChartMode.donut,
      ),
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
    );
  }

  static List<MinecraftStatEntry> _distanceEntries(MinecraftStats data) {
    return data
        .entriesForCategory('minecraft:custom')
        .where(
          (entry) =>
              entry.value > 0 &&
              minecraftStatUnit(entry.category, entry.stat) ==
                  MinecraftStatUnit.distance,
        )
        .toList(growable: false);
  }

  static List<MinecraftStatEntry> _damageEntries(MinecraftStats data) {
    const keys = <String>{
      'minecraft:damage_dealt',
      'minecraft:damage_taken',
      'minecraft:damage_blocked_by_shield',
      'minecraft:damage_absorbed',
    };
    return data
        .entriesForCategory('minecraft:custom')
        .where((entry) => entry.value > 0 && keys.contains(entry.stat))
        .toList(growable: false);
  }

  static Color _mobCategoryColor(
    DesignTokens tokens,
    MinecraftMobCategory category,
  ) {
    final palette = tokens.chartPalette;
    return switch (category) {
      MinecraftMobCategory.hostile => palette[3], // Red
      MinecraftMobCategory.boss => palette[4], // Violet
      MinecraftMobCategory.neutral => palette[1], // Amber
      MinecraftMobCategory.friendly => palette[2], // Emerald
      MinecraftMobCategory.other => palette[0], // Blue
    };
  }

  static Color _damageColor(DesignTokens tokens, String stat) {
    final palette = tokens.chartPalette;
    return switch (stat) {
      'minecraft:damage_dealt' => palette[0], // Blue
      'minecraft:damage_taken' => palette[3], // Red
      'minecraft:damage_blocked_by_shield' => palette[2], // Emerald
      _ => palette[4], // Violet
    };
  }
}
