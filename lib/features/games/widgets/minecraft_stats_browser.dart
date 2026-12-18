import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/game_models.dart';
import '../utils/game_format.dart';
import '../utils/minecraft_stats_sort.dart';
import '../utils/minecraft_taxonomy.dart';
import 'minecraft_icon.dart';
import 'minecraft_sort_chips.dart';

/// Durchsuch-, filter- und sortierbarer Statistik-Browser für Minecraft
/// (funktioniert sowohl in Spieler- als auch in Server-Gesamt-Sicht).
///
/// Baut als Sliver-Gruppe ([SliverMainAxisGroup] + [SliverList.builder]),
/// sodass lange Listen mit 1.000+ Einträgen vollständig lazy gerendert werden
/// (ohne `shrinkWrap: true`).
class MinecraftStatsBrowser extends StatefulWidget {
  const MinecraftStatsBrowser({required this.data, super.key});

  final MinecraftStats data;

  @override
  State<MinecraftStatsBrowser> createState() => _MinecraftStatsBrowserState();
}

class _MinecraftStatsBrowserState extends State<MinecraftStatsBrowser> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  MinecraftStatSort _sort = MinecraftStatSort.grouped;
  String? _categoryFilter;
  MinecraftCustomStatGroup? _customGroupFilter;
  MinecraftMobCategory? _mobFilter;
  MinecraftBlockCategory? _blockFilter;

  static const List<String> _categoryOrder = <String>[
    'minecraft:custom',
    'minecraft:mined',
    'minecraft:killed',
    'minecraft:killed_by',
    'minecraft:crafted',
    'minecraft:used',
    'minecraft:picked_up',
    'minecraft:broken',
    'minecraft:dropped',
  ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final allEntries = widget.data.allEntries;
    final availableCategories = _availableCategories(allEntries);
    final items = _buildItems(allEntries);

    final isCustom = _categoryFilter == 'minecraft:custom';
    final isMobCategory =
        _categoryFilter == 'minecraft:killed' ||
        _categoryFilter == 'minecraft:killed_by';
    final isBlockCategory = _categoryFilter == 'minecraft:mined';

    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            0,
            tokens.spaceLg,
            tokens.spaceSm,
          ),
          child: DesignTextField(
            hint: 'Statistik suchen',
            controller: _search,
            prefixIcon: Icons.search_rounded,
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        if (availableCategories.length > 1) ...<Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceSm,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: DesignTabBar(
                size: DesignTabBarSize.compact,
                scrollable: true,
                index: _categoryFilter == null
                    ? 0
                    : availableCategories.indexOf(_categoryFilter!) + 1,
                onChanged: (index) => setState(() {
                  _categoryFilter = index == 0
                      ? null
                      : availableCategories[index - 1];
                  _customGroupFilter = null;
                  _mobFilter = null;
                  _blockFilter = null;
                }),
                items: <DesignTabBarItem>[
                  const DesignTabBarItem(label: 'Alle Kategorien'),
                  for (final category in availableCategories)
                    DesignTabBarItem(label: minecraftCategoryLabel(category)),
                ],
              ),
            ),
          ),
        ],
        if (isCustom)
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceSm,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: DesignTabBar(
                size: DesignTabBarSize.compact,
                scrollable: true,
                index: _customGroupFilter == null
                    ? 0
                    : MinecraftCustomStatGroup.values.indexOf(
                            _customGroupFilter!,
                          ) +
                          1,
                onChanged: (index) => setState(
                  () => _customGroupFilter = index == 0
                      ? null
                      : MinecraftCustomStatGroup.values[index - 1],
                ),
                items: <DesignTabBarItem>[
                  const DesignTabBarItem(label: 'Alle Themen'),
                  for (final group in MinecraftCustomStatGroup.values)
                    DesignTabBarItem(label: group.label),
                ],
              ),
            ),
          ),
        if (isMobCategory)
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceSm,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: DesignTabBar(
                size: DesignTabBarSize.compact,
                scrollable: true,
                index: _mobFilter == null
                    ? 0
                    : MinecraftMobCategory.values.indexOf(_mobFilter!) + 1,
                onChanged: (index) => setState(
                  () => _mobFilter = index == 0
                      ? null
                      : MinecraftMobCategory.values[index - 1],
                ),
                items: <DesignTabBarItem>[
                  const DesignTabBarItem(label: 'Alle Mobs'),
                  for (final category in MinecraftMobCategory.values)
                    DesignTabBarItem(label: category.label),
                ],
              ),
            ),
          ),
        if (isBlockCategory)
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceSm,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: DesignTabBar(
                size: DesignTabBarSize.compact,
                scrollable: true,
                index: _blockFilter == null
                    ? 0
                    : MinecraftBlockCategory.values.indexOf(_blockFilter!) + 1,
                onChanged: (index) => setState(
                  () => _blockFilter = index == 0
                      ? null
                      : MinecraftBlockCategory.values[index - 1],
                ),
                items: <DesignTabBarItem>[
                  const DesignTabBarItem(label: 'Alle Blöcke'),
                  for (final category in MinecraftBlockCategory.values)
                    DesignTabBarItem(label: category.label),
                ],
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            0,
            tokens.spaceLg,
            tokens.spaceSm,
          ),
          child: MinecraftSortChips(
            selected: _sort,
            onChanged: (sort) => setState(() => _sort = sort),
          ),
        ),
      ],
    );

    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverToBoxAdapter(child: controls),
        if (items.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(tokens.spaceLg),
              child: DesignText(
                'Keine Statistik passt zu Suche und Filter.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.only(bottom: tokens.spaceXl),
            sliver: SliverList.builder(
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                if (item is String) {
                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.spaceLg,
                      index == 0 ? tokens.spaceSm : tokens.spaceLg,
                      tokens.spaceLg,
                      tokens.spaceXs,
                    ),
                    child: DesignText(item, style: DesignTextStyle.subtitle),
                  );
                }
                final entry = item as MinecraftStatEntry;
                final sublabel = _rowSublabel(entry);
                return Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.spaceLg,
                    vertical: tokens.spaceXs,
                  ),
                  child: Row(
                    children: <Widget>[
                      MinecraftIcon(
                        minecraftId: entry.stat,
                        category: entry.category,
                        fallbackIcon: _fallbackIcon(entry.category),
                        size: 18,
                      ),
                      SizedBox(width: tokens.spaceSm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            DesignText(
                              minecraftStatLabel(entry.stat),
                              style: DesignTextStyle.body,
                            ),
                            if (sublabel != null)
                              DesignText(
                                sublabel,
                                style: DesignTextStyle.label,
                                color: tokens.textLow,
                              ),
                          ],
                        ),
                      ),
                      SizedBox(width: tokens.spaceSm),
                      DesignText(
                        formatMinecraftStatValue(
                          entry.category,
                          entry.stat,
                          entry.value,
                        ),
                        style: DesignTextStyle.body,
                        color: tokens.textHigh,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  List<String> _availableCategories(List<MinecraftStatEntry> entries) {
    final present = <String>{for (final entry in entries) entry.category};
    final sorted = present.toList()
      ..sort((a, b) {
        final ai = _categoryOrder.indexOf(a);
        final bi = _categoryOrder.indexOf(b);
        if (ai >= 0 && bi >= 0) return ai.compareTo(bi);
        if (ai >= 0) return -1;
        if (bi >= 0) return 1;
        return a.compareTo(b);
      });
    return sorted;
  }

  List<Object> _buildItems(List<MinecraftStatEntry> allEntries) {
    final filtered = allEntries.where((entry) {
      if (_categoryFilter != null && entry.category != _categoryFilter) {
        return false;
      }
      if (!matchesMinecraftStatQuery(entry, _query)) return false;
      if (entry.category == 'minecraft:custom' &&
          _customGroupFilter != null &&
          classifyMinecraftCustomStat(entry.stat) != _customGroupFilter) {
        return false;
      }
      if ((entry.category == 'minecraft:killed' ||
              entry.category == 'minecraft:killed_by') &&
          _mobFilter != null &&
          classifyMinecraftMob(entry.stat) != _mobFilter) {
        return false;
      }
      if (entry.category == 'minecraft:mined' &&
          _blockFilter != null &&
          classifyMinecraftBlock(entry.stat) != _blockFilter) {
        return false;
      }
      return true;
    }).toList();

    if (!_sort.isGrouped) {
      return List<Object>.of(sortedMinecraftStats(filtered, _sort));
    }

    // Gruppierte Ansicht: `minecraft:custom` nach Themen/Einheiten unterteilen,
    // übrige Kategorien absteigend nach Wert innerhalb der Kategorie sortieren.
    filtered.sort((a, b) {
      final aCatRank = _categoryRank(a.category);
      final bCatRank = _categoryRank(b.category);
      if (aCatRank != bCatRank) return aCatRank.compareTo(bCatRank);
      final byCat = a.category.compareTo(b.category);
      if (byCat != 0) return byCat;

      if (a.category == 'minecraft:custom') {
        final byGroup = classifyMinecraftCustomStat(
          a.stat,
        ).index.compareTo(classifyMinecraftCustomStat(b.stat).index);
        if (byGroup != 0) return byGroup;
      }
      final byVal = b.value.compareTo(a.value);
      if (byVal != 0) return byVal;
      return minecraftStatLabel(a.stat).compareTo(minecraftStatLabel(b.stat));
    });

    final items = <Object>[];
    String? currentHeader;
    for (final entry in filtered) {
      final header = entry.category == 'minecraft:custom'
          ? 'Allgemein · ${classifyMinecraftCustomStat(entry.stat).label}'
          : minecraftCategoryLabel(entry.category);
      if (header != currentHeader) {
        currentHeader = header;
        items.add(header);
      }
      items.add(entry);
    }
    return items;
  }

  int _categoryRank(String category) {
    final index = _categoryOrder.indexOf(category);
    return index >= 0 ? index : _categoryOrder.length;
  }

  String? _rowSublabel(MinecraftStatEntry entry) {
    if (entry.category == 'minecraft:killed' ||
        entry.category == 'minecraft:killed_by') {
      final mobGroup = classifyMinecraftMob(entry.stat).label;
      return _sort.isGrouped
          ? mobGroup
          : '${minecraftCategoryLabel(entry.category)} · $mobGroup';
    }
    if (entry.category == 'minecraft:mined') {
      final blockGroup = classifyMinecraftBlock(entry.stat).label;
      return _sort.isGrouped
          ? blockGroup
          : '${minecraftCategoryLabel(entry.category)} · $blockGroup';
    }
    if (!_sort.isGrouped) {
      if (entry.category == 'minecraft:custom') {
        return 'Allgemein · ${classifyMinecraftCustomStat(entry.stat).label}';
      }
      return minecraftCategoryLabel(entry.category);
    }
    return null;
  }

  static IconData _fallbackIcon(String category) {
    return switch (category) {
      'minecraft:mined' => Icons.terrain_rounded,
      'minecraft:killed' || 'minecraft:killed_by' => Icons.bug_report_rounded,
      'minecraft:crafted' => Icons.construction_rounded,
      'minecraft:used' => Icons.handyman_rounded,
      'minecraft:broken' => Icons.heart_broken_rounded,
      'minecraft:picked_up' => Icons.inventory_2_rounded,
      'minecraft:dropped' => Icons.file_download_outlined,
      _ => Icons.bar_chart_rounded,
    };
  }
}
