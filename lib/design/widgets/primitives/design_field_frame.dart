import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';

/// Shared visual frame for form input controls ([DesignTextField],
/// [DesignPickerField], [DesignDateTimeField]).
///
/// Centralizes label, error message, disabled styling, focus border/glow,
/// minimum touch-target height (48 px) and token spacing so all inputs match.
class DesignFieldFrame extends StatelessWidget {
  const DesignFieldFrame({
    required this.child,
    this.label,
    this.errorText,
    this.focused = false,
    this.enabled = true,
    this.prefixIcon,
    this.suffix,
    super.key,
  });

  final Widget child;

  /// Optional caption rendered above the field frame.
  final String? label;

  /// Optional validation error rendered below the field frame in `danger`.
  final String? errorText;

  /// Highlights the border and shows `tokens.glowShadow`.
  final bool focused;

  /// Greys out the frame when `false`.
  final bool enabled;

  /// Leading icon inside the field frame.
  final IconData? prefixIcon;

  /// Trailing widget inside the field frame (e.g. chevron, visibility badge).
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final hasError = errorText != null && errorText!.isNotEmpty;
    final borderColor = !enabled
        ? tokens.border.withValues(alpha: 0.4)
        : hasError
        ? tokens.danger
        : focused
        ? tokens.primary
        : tokens.border.withValues(alpha: 0.8);
    final bgColor = enabled
        ? tokens.surface
        : tokens.disabledBackground.withValues(alpha: 0.6);

    final box = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spaceMd,
          vertical: tokens.spaceSm,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(color: borderColor, width: 1.5),
          boxShadow: (focused && enabled && !hasError)
              ? tokens.glowShadow
              : null,
        ),
        child: Row(
          children: <Widget>[
            if (prefixIcon != null) ...<Widget>[
              Icon(
                prefixIcon,
                color: enabled ? tokens.textLow : tokens.disabledForeground,
                size: 20,
              ),
              SizedBox(width: tokens.spaceSm),
            ],
            Expanded(child: child),
            if (suffix != null) ...<Widget>[
              SizedBox(width: tokens.spaceSm),
              suffix!,
            ],
          ],
        ),
      ),
    );

    if (label == null && !hasError) return box;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (label != null) ...<Widget>[
          DesignText(
            label!,
            style: DesignTextStyle.label,
            color: enabled ? tokens.textHigh : tokens.disabledForeground,
          ),
          SizedBox(height: tokens.spaceXs),
        ],
        box,
        if (hasError) ...<Widget>[
          SizedBox(height: tokens.spaceXs),
          DesignText(
            errorText!,
            style: DesignTextStyle.label,
            color: tokens.danger,
          ),
        ],
      ],
    );
  }
}
