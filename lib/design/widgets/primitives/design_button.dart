import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import 'design_spinner.dart';
import 'press_scale.dart';

/// Draws a repeating wave pattern, used as a decorative texture on the
/// `patterned` button variant (Wellen-Muster).
class _WavePatternPainter extends CustomPainter {
  const _WavePatternPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const amplitude = 6.0;
    const wavelength = 22.0;
    for (var row = 0; row < 3; row++) {
      final baseY = size.height * (0.35 + row * 0.18);
      final path = Path()..moveTo(0, baseY);
      for (var x = 0; x <= size.width; x++) {
        final y = baseY + amplitude * math.sin(x / wavelength * 2 * math.pi);
        path.lineTo(x.toDouble(), y);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WavePatternPainter old) => old.color != color;
}

/// Visual variants for [DesignButton].
enum DesignButtonVariant { filled, outlined, ghost, patterned, text }

/// The catalog button. All variants share shape, minimum touch-target size
/// (44 px), states (`default`/`hover`/`focus`/`pressed`/`disabled`/`loading`),
/// and [Semantics] from this single widget.
class DesignButton extends StatelessWidget {
  const DesignButton({
    required this.label,
    this.onPressed,
    this.variant = DesignButtonVariant.filled,
    this.icon,
    this.loading = false,
    this.fullWidth = false,
    this.semanticLabel,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final DesignButtonVariant variant;
  final IconData? icon;
  final bool loading;
  final bool fullWidth;

  /// Optional screen-reader label overriding [label].
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final radius = BorderRadius.circular(tokens.radiusPill);
    final enabled = onPressed != null && !loading;
    final foregroundColor = _foregroundColor(tokens, enabled);

    final contentPadding = variant == DesignButtonVariant.text
        ? EdgeInsets.symmetric(
            horizontal: tokens.spaceSm,
            vertical: tokens.spaceSm,
          )
        : EdgeInsets.symmetric(
            horizontal: tokens.spaceLg,
            vertical: tokens.spaceMd,
          );

    final hasLeading = loading || icon != null;

    Widget buildLeading(Color color) => loading
        ? DesignSpinner(
            size: 16,
            strokeWidth: 2,
            color: color,
            semanticLabel: '$label wird geladen',
          )
        : Icon(icon!, size: 16, color: color);

    final inner = Padding(
      padding: contentPadding,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final isCompact =
              constraints.maxWidth.isFinite && constraints.maxWidth < 100;
          final labelWidget = DesignText(
            label,
            style: DesignTextStyle.label,
            color: foregroundColor,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );

          if (isCompact && hasLeading) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                buildLeading(foregroundColor),
                SizedBox(height: tokens.spaceXs),
                labelWidget,
              ],
            );
          }

          return Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (hasLeading) ...<Widget>[
                buildLeading(foregroundColor),
                SizedBox(width: tokens.spaceSm),
              ],
              Flexible(child: labelWidget),
            ],
          );
        },
      ),
    );

    Widget surface = Container(
      constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
      decoration: _decoration(tokens, enabled),
      alignment: Alignment.center,
      child: variant == DesignButtonVariant.patterned
          ? Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Positioned.fill(
                  child: IgnorePointer(
                    child: ClipRRect(
                      borderRadius: radius,
                      child: CustomPaint(
                        painter: _WavePatternPainter(
                          (enabled ? tokens.accentA : tokens.border).withValues(
                            alpha: 0.35,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                inner,
              ],
            )
          : inner,
    );

    final button = PressScale(
      onTap: enabled ? onPressed : null,
      borderRadius: radius,
      semanticLabel: semanticLabel ?? label,
      semanticButton: true,
      child: surface,
    );

    if (fullWidth) {
      return SizedBox(width: double.infinity, child: button);
    }
    return button;
  }

  BoxDecoration _decoration(DesignTokens tokens, bool enabled) {
    final radius = BorderRadius.circular(tokens.radiusPill);
    return switch (variant) {
      DesignButtonVariant.filled || DesignButtonVariant.patterned =>
        BoxDecoration(
          color: enabled ? tokens.primary : tokens.disabledBackground,
          borderRadius: radius,
          border: enabled
              ? null
              : Border.all(color: tokens.border.withValues(alpha: 0.6)),
          boxShadow: enabled ? tokens.glowShadow : null,
        ),
      DesignButtonVariant.outlined => BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: enabled ? tokens.primary : tokens.border,
          width: 1.5,
        ),
      ),
      DesignButtonVariant.ghost => BoxDecoration(
        color: enabled
            ? tokens.surfaceVariant.withValues(alpha: 0.6)
            : tokens.disabledBackground.withValues(alpha: 0.4),
        borderRadius: radius,
      ),
      DesignButtonVariant.text => BoxDecoration(borderRadius: radius),
    };
  }

  Color _foregroundColor(DesignTokens tokens, bool enabled) {
    if (!enabled) return tokens.disabledForeground;
    return switch (variant) {
      DesignButtonVariant.filled ||
      DesignButtonVariant.patterned => tokens.onPrimary,
      DesignButtonVariant.outlined ||
      DesignButtonVariant.ghost ||
      DesignButtonVariant.text => tokens.primary,
    };
  }
}
