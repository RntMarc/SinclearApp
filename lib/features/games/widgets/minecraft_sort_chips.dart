import 'package:material_ui/material_ui.dart';

import '../../../design/widgets/composite/design_tab_bar.dart';
import '../utils/minecraft_stats_sort.dart';

/// Kompakte, horizontal scrollende Leiste für den Sortiermodus der
/// Minecraft-Statistiklisten.
class MinecraftSortChips extends StatelessWidget {
  const MinecraftSortChips({
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final MinecraftStatSort selected;
  final ValueChanged<MinecraftStatSort> onChanged;

  @override
  Widget build(BuildContext context) {
    final activeIndex = MinecraftStatSort.values.indexOf(selected);
    return Align(
      alignment: Alignment.centerLeft,
      child: DesignTabBar(
        size: DesignTabBarSize.compact,
        scrollable: true,
        index: activeIndex < 0 ? 0 : activeIndex,
        onChanged: (index) => onChanged(MinecraftStatSort.values[index]),
        items: <DesignTabBarItem>[
          for (final sort in MinecraftStatSort.values)
            DesignTabBarItem(label: sort.label),
        ],
      ),
    );
  }
}
