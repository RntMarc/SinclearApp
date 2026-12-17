import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import 'press_scale.dart';

/// Custom checkbox built purely on [DesignTokens] (no Material `Checkbox`).
///
/// Renders a 22×22 rounded box inside a 44×44 touch target with animated
/// state transition, disabled visuals, keyboard focus ring, and [Semantics].
class DesignCheckbox extends StatelessWidget {
  const DesignCheckbox({
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    super.key,
  });

  final bool value;

  /// Callback invoked with the toggled value. Pass `null` to disable.
  final ValueChanged<bool>? onChanged;

  /// Optional screen-reader label describing this option.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final enabled = onChanged != null;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : tokens.durationFast;
    final boxRadius = BorderRadius.circular(tokens.radiusSm / 2);

    final fillColor = !enabled
        ? tokens.disabledBackground
        : value
        ? tokens.primary
        : tokens.surface;
    final borderColor = !enabled
        ? tokens.border.withValues(alpha: 0.4)
        : value
        ? tokens.primary
        : tokens.border;
    final checkColor = enabled ? tokens.onPrimary : tokens.disabledForeground;

    return Semantics(
      checked: value,
      enabled: enabled,
      label: semanticLabel,
      child: PressScale(
        onTap: enabled ? () => onChanged!(!value) : null,
        borderRadius: BorderRadius.circular(tokens.radiusSm),
        semanticButton: false,
        showHoverOverlay: false,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: fillColor,
                borderRadius: boxRadius,
                border: Border.all(color: borderColor, width: 1.5),
              ),
              alignment: Alignment.center,
              child: value
                  ? Icon(Icons.check_rounded, size: 16, color: checkColor)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
