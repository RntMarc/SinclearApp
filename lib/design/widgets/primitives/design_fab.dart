import 'package:material_ui/material_ui.dart' show Tooltip;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import 'design_spinner.dart';
import 'press_scale.dart';

/// Floating action button from the design system.
///
/// A filled primary circle with a glow shadow and springy press feedback. The
/// [DesignFabSize.small] variant renders a 40 px visual circle inside a 44 px
/// minimum touch target for secondary actions stacked above the main FAB.
class DesignFab extends StatelessWidget {
  const DesignFab({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.semanticLabel,
    this.size = DesignFabSize.regular,
    this.loading = false,
  });

  /// Icon shown inside the button.
  final IconData icon;

  /// Callback invoked when the button is tapped. Passing `null` disables it.
  final VoidCallback? onPressed;

  /// Tooltip shown on long-press and hover.
  final String? tooltip;

  /// Accessibility label for screen readers; falls back to [tooltip].
  final String? semanticLabel;

  /// Size variant; use [DesignFabSize.small] for stacked secondary actions.
  final DesignFabSize size;

  /// Replaces the icon with a spinner and blocks taps while an action runs.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final isSmall = size == DesignFabSize.small;
    final dimension = isSmall ? 40.0 : 56.0;
    final iconSize = isSmall ? 20.0 : 28.0;
    final enabled = onPressed != null && !loading;
    final bg = enabled ? tokens.primary : tokens.disabledBackground;
    final fg = enabled ? tokens.onPrimary : tokens.disabledForeground;
    final radius = BorderRadius.circular(tokens.radiusPill);

    Widget button = PressScale(
      onTap: enabled ? onPressed : null,
      borderRadius: radius,
      semanticLabel: semanticLabel ?? tooltip,
      semanticButton: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            width: dimension,
            height: dimension,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              boxShadow: enabled ? tokens.glowShadow : null,
            ),
            child: loading
                ? Center(
                    child: DesignSpinner(
                      size: iconSize,
                      strokeWidth: 2,
                      color: tokens.onPrimary,
                    ),
                  )
                : Icon(icon, color: fg, size: iconSize),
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

/// Size variants for [DesignFab].
enum DesignFabSize { regular, small }
