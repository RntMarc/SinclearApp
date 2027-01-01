import 'package:material_ui/material_ui.dart';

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
    final filledSet = filledSlots.toSet();
    final totalWidth = gridSize * cellSize + (gridSize - 1) * spacing;

    return SizedBox(
      width: totalWidth,
      height: totalWidth,
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: gridSize * gridSize,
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
              borderRadius: BorderRadius.circular(2),
            ),
          );
        },
      ),
    );
  }
}
