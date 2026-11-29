import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../utils/minecraft_stats_sort.dart';

/// Chip-Reihe für den Sortiermodus der Minecraft-Statistiklisten.
///
/// Laut Design-System bleiben [DesignChip]s die richtige Wahl für
/// Sortier-/Mehrfachfilter (im Gegensatz zu Tabs).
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
    final tokens = DesignTheme.of(context);
    return Wrap(
      spacing: tokens.spaceXs,
      runSpacing: tokens.spaceXs,
      children: <Widget>[
        for (final sort in MinecraftStatSort.values)
          DesignChip(
            label: sort.label,
            selected: sort == selected,
            onTap: () => onChanged(sort),
          ),
      ],
    );
  }
}
