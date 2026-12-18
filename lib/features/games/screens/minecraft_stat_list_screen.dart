import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/game_models.dart';
import '../utils/game_format.dart';
import '../utils/minecraft_stats_sort.dart';
import '../utils/minecraft_taxonomy.dart';
import '../widgets/minecraft_icon.dart';
import '../widgets/minecraft_sort_chips.dart';

/// Vollständige, durchsuch-, filter- und sortierbare Liste einer
/// Minecraft-Kategorie (z. B. alle abgebauten Blöcke oder alle getöteten Mobs)
/// inklusive externer Icons und Verhaltens-/Gruppen-Filtern.
class MinecraftStatListScreen extends StatefulWidget {
  const MinecraftStatListScreen({
    required this.title,
    required this.entries,
    this.category,
    this.icon,
    this.initialSort = MinecraftStatSort.valueDesc,
    this.initialMobFilter,
    this.initialBlockFilter,
    super.key,
  });

  final String title;
  final List<MinecraftStatEntry> entries;
  final String? category;
  final IconData? icon;
  final MinecraftStatSort initialSort;
  final MinecraftMobCategory? initialMobFilter;
  final MinecraftBlockCategory? initialBlockFilter;

  @override
  State<MinecraftStatListScreen> createState() =>
      _MinecraftStatListScreenState();
}

class _MinecraftStatListScreenState extends State<MinecraftStatListScreen> {
  final TextEditingController _search = TextEditingController();
  late MinecraftStatSort _sort = widget.initialSort;
  late MinecraftMobCategory? _mobFilter = widget.initialMobFilter;
  late MinecraftBlockCategory? _blockFilter = widget.initialBlockFilter;
  String _query = '';

  bool get _isMobList =>
      widget.category == 'minecraft:killed' ||
      widget.category == 'minecraft:killed_by';
  bool get _isBlockList => widget.category == 'minecraft:mined';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final filtered = widget.entries.where((entry) {
      if (!matchesMinecraftStatQuery(entry, _query)) return false;
      if (_isMobList &&
          _mobFilter != null &&
          classifyMinecraftMob(entry.stat) != _mobFilter) {
        return false;
      }
      if (_isBlockList &&
          _blockFilter != null &&
          classifyMinecraftBlock(entry.stat) != _blockFilter) {
        return false;
      }
      return true;
    }).toList();
    final items = sortedMinecraftStats(filtered, _sort);

    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: widget.title,
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              tokens.spaceSm,
              tokens.spaceLg,
              tokens.spaceSm,
            ),
            child: DesignTextField(
              hint: 'Suchen',
              controller: _search,
              prefixIcon: Icons.search_rounded,
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          if (_isMobList) ...<Widget>[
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
                    const DesignTabBarItem(label: 'Alle'),
                    for (final category in MinecraftMobCategory.values)
                      DesignTabBarItem(label: category.label),
                  ],
                ),
              ),
            ),
          ],
          if (_isBlockList) ...<Widget>[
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
                      : MinecraftBlockCategory.values.indexOf(_blockFilter!) +
                            1,
                  onChanged: (index) => setState(
                    () => _blockFilter = index == 0
                        ? null
                        : MinecraftBlockCategory.values[index - 1],
                  ),
                  items: <DesignTabBarItem>[
                    const DesignTabBarItem(label: 'Alle'),
                    for (final category in MinecraftBlockCategory.values)
                      DesignTabBarItem(label: category.label),
                  ],
                ),
              ),
            ),
          ],
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Align(
              alignment: Alignment.centerLeft,
              child: MinecraftSortChips(
                selected: _sort,
                onChanged: (sort) => setState(() => _sort = sort),
              ),
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Row(
              children: <Widget>[
                DesignText(
                  '${formatInt(items.length)} Einträge',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.spaceLg),
                      child: DesignText(
                        'Kein Eintrag passt zu Suche und Filter.',
                        style: DesignTextStyle.body,
                        color: tokens.textLow,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.only(
                      top: tokens.spaceSm,
                      bottom: tokens.spaceXl,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final entry = items[index];
                      final sublabel = _isMobList
                          ? classifyMinecraftMob(entry.stat).label
                          : _isBlockList
                          ? classifyMinecraftBlock(entry.stat).label
                          : null;
                      return Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.spaceLg,
                          vertical: tokens.spaceSm,
                        ),
                        child: Row(
                          children: <Widget>[
                            MinecraftIcon(
                              minecraftId: entry.stat,
                              category: entry.category,
                              fallbackIcon:
                                  widget.icon ?? Icons.bar_chart_rounded,
                              size: 20,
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
      ),
    );
  }
}
