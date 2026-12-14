import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/game_models.dart';
import '../utils/game_format.dart';
import '../utils/minecraft_stats_sort.dart';
import '../widgets/minecraft_sort_chips.dart';

/// Vollständige, durchsuch- und sortierbare Liste einer Minecraft-Kategorie
/// (z. B. alle abgebauten Blöcke oder alle getöteten Mobs).
class MinecraftStatListScreen extends StatefulWidget {
  const MinecraftStatListScreen({
    required this.title,
    required this.entries,
    this.icon,
    this.initialSort = MinecraftStatSort.valueDesc,
    super.key,
  });

  final String title;
  final List<MinecraftStatEntry> entries;
  final IconData? icon;
  final MinecraftStatSort initialSort;

  @override
  State<MinecraftStatListScreen> createState() =>
      _MinecraftStatListScreenState();
}

class _MinecraftStatListScreenState extends State<MinecraftStatListScreen> {
  final TextEditingController _search = TextEditingController();
  late MinecraftStatSort _sort = widget.initialSort;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final filtered = widget.entries
        .where((entry) => matchesMinecraftStatQuery(entry, _query))
        .toList();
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
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: MinecraftSortChips(
              selected: _sort,
              onChanged: (sort) => setState(() => _sort = sort),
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
                        'Kein Eintrag passt zur Suche.',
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
                      return Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.spaceLg,
                          vertical: tokens.spaceSm,
                        ),
                        child: Row(
                          children: <Widget>[
                            if (widget.icon != null) ...<Widget>[
                              Icon(
                                widget.icon,
                                size: 16,
                                color: tokens.primary,
                              ),
                              SizedBox(width: tokens.spaceSm),
                            ],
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
