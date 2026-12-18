import 'package:material_ui/material_ui.dart' show Tooltip;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import 'press_scale.dart';

/// Rounded icon button with springy press feedback, disabled visuals, hover,
/// keyboard focus and screen-reader semantics.
class DesignIconButton extends StatelessWidget {
  const DesignIconButton({
    required this.icon,
    this.onPressed,
    this.tinted = false,
    this.size = 44,
    this.semanticLabel,
    this.tooltip,
    super.key,
  }) : assert(size > 0);

  final IconData icon;
  final VoidCallback? onPressed;
  final bool tinted;

  /// Visuelle Kantenlänge des Buttons.
  ///
  /// Das Touch-Ziel bleibt mindestens 44×44 logische Pixel.
  final double size;

  /// Accessibility label for screen readers. Falls back to [tooltip].
  final String? semanticLabel;

  /// Optional hover/long-press tooltip.
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final enabled = onPressed != null;
    final bg = !enabled
        ? tokens.disabledBackground.withValues(alpha: 0.6)
        : tinted
        ? tokens.primary
        : tokens.surfaceVariant;
    final fg = !enabled
        ? tokens.disabledForeground
        : tinted
        ? tokens.onPrimary
        : tokens.textHigh;
    final radius = BorderRadius.circular(tokens.radiusMd);
    final hitSize = size < 44 ? 44.0 : size;
    final iconSize = size < 44 ? 18.0 : 20.0;

    Widget button = PressScale(
      onTap: onPressed,
      borderRadius: radius,
      semanticLabel: semanticLabel ?? tooltip,
      semanticButton: true,
      child: SizedBox(
        width: hitSize,
        height: hitSize,
        child: Center(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: bg, borderRadius: radius),
            child: Icon(icon, color: fg, size: iconSize),
          ),
        ),
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      button = Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}
