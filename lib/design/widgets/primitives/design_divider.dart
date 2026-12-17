import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';

/// Hairline divider that uses [DesignTokens.divider] without Material `Divider`.
///
/// Supports both [Axis.horizontal] (default) and [Axis.vertical] orientation so
/// horizontal and vertical rules share one catalog primitive.
class DesignDivider extends StatelessWidget {
  const DesignDivider({
    this.indent,
    this.axis = Axis.horizontal,
    this.thickness = 1,
    super.key,
  });

  /// Leading and trailing inset along the divider axis.
  final double? indent;

  /// Orientation of the hairline rule.
  final Axis axis;

  /// Line thickness in logical pixels.
  final double thickness;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final inset = indent ?? 0;
    if (axis == Axis.vertical) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: inset),
        child: SizedBox(
          width: thickness,
          child: ColoredBox(color: tokens.divider),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: SizedBox(
        height: thickness,
        width: double.infinity,
        child: ColoredBox(color: tokens.divider),
      ),
    );
  }
}
