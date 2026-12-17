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
    this.semanticLabel,
    this.tooltip,
    super.key,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final bool tinted;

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

    Widget button = PressScale(
      onTap: onPressed,
      borderRadius: radius,
      semanticLabel: semanticLabel ?? tooltip,
      semanticButton: true,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: bg, borderRadius: radius),
        child: Icon(icon, color: fg, size: 20),
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      button = Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}
