import 'dart:math' as math;
import 'package:flutter/rendering.dart';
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

    final labelWidget = DesignText(
      label,
      style: DesignTextStyle.label,
      color: foregroundColor,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    final inner = Padding(
      padding: contentPadding,
      child: hasLeading
          ? _AdaptiveButtonContent(
              leading: buildLeading(foregroundColor),
              label: labelWidget,
              horizontalGap: tokens.spaceSm,
              verticalGap: tokens.spaceXs,
            )
          : labelWidget,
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
      DesignButtonVariant.filled ||
      DesignButtonVariant.patterned => BoxDecoration(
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

/// Lays out a button's leading icon/spinner and label horizontally when there
/// is at least [compactBreakpoint] px of width, or stacked vertically when
/// narrower — while implementing intrinsic dimension calculations so
/// [DesignButton] works safely inside [IntrinsicHeight] / [IntrinsicWidth].
class _AdaptiveButtonContent extends MultiChildRenderObjectWidget {
  _AdaptiveButtonContent({
    required Widget leading,
    required Widget label,
    required this.horizontalGap,
    required this.verticalGap,
  }) : super(children: <Widget>[leading, label]);

  final double horizontalGap;
  final double verticalGap;

  @override
  _RenderAdaptiveButtonContent createRenderObject(BuildContext context) {
    return _RenderAdaptiveButtonContent(horizontalGap, verticalGap);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAdaptiveButtonContent renderObject,
  ) {
    renderObject
      ..horizontalGap = horizontalGap
      ..verticalGap = verticalGap;
  }
}

class _AdaptiveButtonParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderAdaptiveButtonContent extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _AdaptiveButtonParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _AdaptiveButtonParentData> {
  _RenderAdaptiveButtonContent(this._horizontalGap, this._verticalGap);

  static const double compactBreakpoint = 100.0;

  double _horizontalGap;
  set horizontalGap(double value) {
    if (_horizontalGap == value) return;
    _horizontalGap = value;
    markNeedsLayout();
  }

  double _verticalGap;
  set verticalGap(double value) {
    if (_verticalGap == value) return;
    _verticalGap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _AdaptiveButtonParentData) {
      child.parentData = _AdaptiveButtonParentData();
    }
  }

  bool _isCompact(double maxWidth) =>
      maxWidth.isFinite && maxWidth < compactBreakpoint;

  @override
  double computeMinIntrinsicWidth(double height) {
    final leading = firstChild;
    final label = leading == null ? null : childAfter(leading);
    if (leading == null || label == null) return 0;
    return leading.getMinIntrinsicWidth(height) +
        _horizontalGap +
        label.getMinIntrinsicWidth(height);
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    final leading = firstChild;
    final label = leading == null ? null : childAfter(leading);
    if (leading == null || label == null) return 0;
    return leading.getMaxIntrinsicWidth(height) +
        _horizontalGap +
        label.getMaxIntrinsicWidth(height);
  }

  @override
  double computeMinIntrinsicHeight(double width) {
    final leading = firstChild;
    final label = leading == null ? null : childAfter(leading);
    if (leading == null || label == null) return 0;
    if (_isCompact(width)) {
      return leading.getMinIntrinsicHeight(width) +
          _verticalGap +
          label.getMinIntrinsicHeight(width);
    }
    final leadingWidth = leading.getMaxIntrinsicWidth(double.infinity);
    final labelWidth = width.isFinite
        ? math.max(0.0, width - leadingWidth - _horizontalGap)
        : double.infinity;
    return math.max(
      leading.getMinIntrinsicHeight(leadingWidth),
      label.getMinIntrinsicHeight(labelWidth),
    );
  }

  @override
  double computeMaxIntrinsicHeight(double width) {
    final leading = firstChild;
    final label = leading == null ? null : childAfter(leading);
    if (leading == null || label == null) return 0;
    if (_isCompact(width)) {
      return leading.getMaxIntrinsicHeight(width) +
          _verticalGap +
          label.getMaxIntrinsicHeight(width);
    }
    final leadingWidth = leading.getMaxIntrinsicWidth(double.infinity);
    final labelWidth = width.isFinite
        ? math.max(0.0, width - leadingWidth - _horizontalGap)
        : double.infinity;
    return math.max(
      leading.getMaxIntrinsicHeight(leadingWidth),
      label.getMaxIntrinsicHeight(labelWidth),
    );
  }

  @override
  void performLayout() {
    final leading = firstChild;
    final label = leading == null ? null : childAfter(leading);
    if (leading == null || label == null) {
      size = constraints.smallest;
      return;
    }

    final leadingData = leading.parentData! as _AdaptiveButtonParentData;
    final labelData = label.parentData! as _AdaptiveButtonParentData;
    final loose = constraints.loosen();

    if (_isCompact(constraints.maxWidth)) {
      leading.layout(loose, parentUsesSize: true);
      label.layout(loose, parentUsesSize: true);
      final width = math.max(leading.size.width, label.size.width);
      final height = leading.size.height + _verticalGap + label.size.height;
      size = constraints.constrain(Size(width, height));
      leadingData.offset = Offset((size.width - leading.size.width) / 2, 0);
      labelData.offset = Offset(
        (size.width - label.size.width) / 2,
        leading.size.height + _verticalGap,
      );
      return;
    }

    leading.layout(loose, parentUsesSize: true);
    final remainingWidth = constraints.maxWidth.isFinite
        ? math.max(
            0.0,
            constraints.maxWidth - leading.size.width - _horizontalGap,
          )
        : double.infinity;
    label.layout(
      BoxConstraints(
        maxWidth: remainingWidth,
        maxHeight: constraints.maxHeight,
      ),
      parentUsesSize: true,
    );
    final width = leading.size.width + _horizontalGap + label.size.width;
    final height = math.max(leading.size.height, label.size.height);
    size = constraints.constrain(Size(width, height));
    final startX = (size.width - width) / 2;
    leadingData.offset = Offset(
      startX,
      (size.height - leading.size.height) / 2,
    );
    labelData.offset = Offset(
      startX + leading.size.width + _horizontalGap,
      (size.height - label.size.height) / 2,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}
