import 'package:material_ui/material_ui.dart';
import 'dart:ui' as ui;
import '../../theme/design_theme.dart';

/// A frosted-glass panel built from [ClipRRect] + [BackdropFilter].
///
/// Used by glass-first designs (Aurora Glass) and as an optional surface for
/// cards and sheets. The blur stays local to the panel, so it is cheap.
class DesignGlass extends StatelessWidget {
  const DesignGlass({
    this.child,
    this.radius,
    this.borderRadius,
    this.padding,
    this.tint,
    this.borderColor,
    super.key,
  });

  final Widget? child;
  final double? radius;

  /// Explicit border radius (overrides [radius], e.g. top-only for sheets).
  final BorderRadiusGeometry? borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? tint;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final effectiveRadius =
        borderRadius ?? BorderRadius.circular(radius ?? tokens.radiusLg);
    final effectiveTint = tint ?? tokens.surface;
    return ClipRRect(
      borderRadius: effectiveRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: tokens.glassBlur,
          sigmaY: tokens.glassBlur,
        ),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: effectiveTint.withValues(alpha: tokens.glassOpacity),
            borderRadius: effectiveRadius,
            border: Border.all(
              color: (borderColor ?? tokens.border).withValues(alpha: 0.6),
              width: 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
