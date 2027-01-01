import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';

/// Kompaktes farbiges Mini-Grid (3×3, 4×4 oder 5×5), das im Hub und im
/// Leaderboard den Fortschritt eines Spielers zeigt, ohne Fotos zu verraten.
class ColorHuntMiniGrid extends StatelessWidget {
  const ColorHuntMiniGrid({
    super.key,
    required this.gridSize,
    required this.filledSlots,
    required this.color,
    this.cellSize = 7.0,
    this.spacing = 2.0,
  });

  final int gridSize;
  final List<int> filledSlots;
  final Color color;
  final double cellSize;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final filledSet = filledSlots.toSet();
    final totalSlots = gridSize * gridSize;
    final totalWidth = gridSize * cellSize + (gridSize - 1) * spacing;
    final cellRadius = BorderRadius.circular(tokens.spaceXs / 2);

    return Semantics(
      label: '${filledSet.length} von $totalSlots Feldern gefüllt',
      child: SizedBox(
        width: totalWidth,
        height: totalWidth,
        child: GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          clipBehavior: Clip.none,
          padding: EdgeInsets.zero,
          itemCount: totalSlots,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: gridSize,
            mainAxisSpacing: spacing,
            crossAxisSpacing: spacing,
          ),
          itemBuilder: (context, index) {
            final isFilled = filledSet.contains(index);
            return DecoratedBox(
              decoration: BoxDecoration(
                color: color.withValues(alpha: isFilled ? 0.95 : 0.18),
                borderRadius: cellRadius,
              ),
            );
          },
        ),
      ),
    );
  }
}
