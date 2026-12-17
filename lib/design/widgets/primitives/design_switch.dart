import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import 'press_scale.dart';

/// Custom pill toggle switch built purely on [DesignTokens] (no Material
/// `Switch`).
///
/// Renders a 50×28 visual track inside a 50×44 minimum touch target, respects
/// `MediaQuery.disableAnimationsOf(context)`, supports keyboard activation +
/// focus ring via [PressScale], and exposes toggle [Semantics].
class DesignSwitch extends StatelessWidget {
  const DesignSwitch({
    required this.value,
    required this.onChanged,
    this.activeColor,
    this.semanticLabel,
    super.key,
  });

  final bool value;

  /// Callback invoked with the negated value. Pass `null` to disable.
  final ValueChanged<bool>? onChanged;

  /// Optional active track fill color; defaults to `tokens.primary`.
  final Color? activeColor;

  /// Optional screen-reader label describing what this switch controls.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final enabled = onChanged != null;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : tokens.durationFast;
    final radius = BorderRadius.circular(tokens.radiusPill);

    final activeFill = activeColor ?? tokens.primary;
    final trackColor = !enabled
        ? tokens.disabledBackground
        : value
        ? activeFill
        : tokens.surfaceVariant;
    final borderColor = !enabled
        ? tokens.border.withValues(alpha: 0.4)
        : value
        ? activeFill
        : tokens.border;
    final thumbColor = !enabled
        ? tokens.disabledForeground
        : value
        ? (activeColor != null
              ? DesignTokens.contrastForeground(activeFill)
              : tokens.onPrimary)
        : tokens.textLow;

    return Semantics(
      toggled: value,
      enabled: enabled,
      label: semanticLabel,
      child: PressScale(
        onTap: enabled ? () => onChanged!(!value) : null,
        borderRadius: radius,
        semanticButton: false,
        showHoverOverlay: false,
        child: SizedBox(
          width: 50,
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              width: 50,
              height: 28,
              padding: EdgeInsets.all(tokens.spaceXs / 2 + 1),
              decoration: BoxDecoration(
                color: trackColor,
                borderRadius: radius,
                border: Border.all(color: borderColor, width: 1.5),
                boxShadow: (value && enabled) ? tokens.glowShadow : null,
              ),
              child: AnimatedAlign(
                duration: duration,
                curve: Curves.easeOutCubic,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: thumbColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
