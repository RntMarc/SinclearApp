import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';

/// Interactive tactile wrapper that provides press scale, hover cursor,
/// keyboard focus & activation (Enter/Space), reduced-motion compliance, and
/// optional [Semantics] for catalog controls.
class PressScale extends StatefulWidget {
  const PressScale({
    required this.child,
    this.onTap,
    this.borderRadius,
    this.semanticLabel,
    this.semanticButton,
    this.semanticSelected,
    this.showHoverOverlay = true,
    super.key,
  });

  final Widget child;

  /// Callback invoked on tap or keyboard activation. Passing `null` disables
  /// interaction, press scaling, pointer cursor, and focusability.
  final VoidCallback? onTap;

  /// Radius for the keyboard focus ring and hover tint.
  final BorderRadiusGeometry? borderRadius;

  /// Optional screen-reader label attached to the interactive surface.
  final String? semanticLabel;

  /// Marks this widget as a semantic button when interactive. Defaults to
  /// `true` whenever [onTap] is non-null.
  final bool? semanticButton;

  /// Optional semantic selected state (e.g. chips, tabs, segmented switches).
  final bool? semanticSelected;

  /// Draws a subtle token hover tint on pointer hover (web/desktop).
  final bool showHoverOverlay;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  bool get _enabled => widget.onTap != null;

  @override
  void didUpdateWidget(covariant PressScale oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled && (_pressed || _hovered || _focused)) {
      _pressed = false;
      _hovered = false;
      _focused = false;
    }
  }

  void _setPressed(bool value) {
    if (!_enabled || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.maybeOf(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations
        ? Duration.zero
        : (tokens?.durationFast ?? const Duration(milliseconds: 120));
    final radius =
        widget.borderRadius ?? BorderRadius.circular(tokens?.radiusMd ?? 20);
    final focusColor = tokens?.focusRing ?? DesignTokens.defaultCustomAccent;
    final hoverColor =
        tokens?.hoverOverlay ?? const Color(0xFF000000).withValues(alpha: 0.05);

    Widget content = widget.child;
    if (_enabled && (_focused || (_hovered && widget.showHoverOverlay))) {
      content = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          color: _hovered && widget.showHoverOverlay ? hoverColor : null,
          border: _focused ? Border.all(color: focusColor, width: 2) : null,
        ),
        child: content,
      );
    }

    final animated = AnimatedScale(
      scale: (_enabled && _pressed && !disableAnimations) ? 0.96 : 1.0,
      duration: duration,
      curve: Curves.easeOutCubic,
      child: content,
    );

    final interactive = FocusableActionDetector(
      enabled: _enabled,
      mouseCursor: _enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onShowHoverHighlight: (v) {
        if (_hovered != v) setState(() => _hovered = v);
      },
      onShowFocusHighlight: (v) {
        if (_focused != v) setState(() => _focused = v);
      },
      actions: _enabled
          ? <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  widget.onTap?.call();
                  return null;
                },
              ),
              ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
                onInvoke: (_) {
                  widget.onTap?.call();
                  return null;
                },
              ),
            }
          : const <Type, Action<Intent>>{},
      child: GestureDetector(
        onTapDown: _enabled ? (_) => _setPressed(true) : null,
        onTapUp: _enabled ? (_) => _setPressed(false) : null,
        onTapCancel: _enabled ? () => _setPressed(false) : null,
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: animated,
      ),
    );

    final isButton = widget.semanticButton ?? _enabled;
    if (!isButton &&
        widget.semanticLabel == null &&
        widget.semanticSelected == null) {
      return interactive;
    }

    return Semantics(
      button: isButton,
      enabled: _enabled,
      selected: widget.semanticSelected,
      label: widget.semanticLabel,
      child: interactive,
    );
  }
}
