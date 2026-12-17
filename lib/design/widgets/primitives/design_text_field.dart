import 'package:material_ui/material_ui.dart';
import '../../theme/design_theme.dart';
import 'design_field_frame.dart';

/// Custom text input that follows the active design tokens via
/// [DesignFieldFrame]. Uses Material's `TextField` strictly as the low-level
/// text editing & selection engine (unstyled, borderless) so all visual chrome
/// comes from the design catalog.
class DesignTextField extends StatefulWidget {
  const DesignTextField({
    this.hint,
    this.label,
    this.errorText,
    this.controller,
    this.focusNode,
    this.obscure = false,
    this.enabled = true,
    this.readOnly = false,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction,
    this.textAlign = TextAlign.start,
    this.maxLines = 1, // null = auto-expand
    this.minLines,
    this.textCapitalization = TextCapitalization.none,
    this.maxLength,
    this.prefixIcon,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.semanticLabel,
    this.scrollPadding = const EdgeInsets.only(bottom: 140.0),
    super.key,
  });

  final String? hint;

  /// Optional caption rendered above the field.
  final String? label;

  /// Optional validation error rendered below the field.
  final String? errorText;
  final TextEditingController? controller;

  /// External [FocusNode]. When omitted, the widget owns an internal one.
  final FocusNode? focusNode;
  final bool obscure;
  final bool enabled;
  final bool readOnly;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextAlign textAlign;
  final int? maxLines;

  /// Minimum height when auto-expanding (`maxLines: null`).
  final int? minLines;
  final TextCapitalization textCapitalization;
  final int? maxLength;
  final IconData? prefixIcon;

  /// Optional trailing widget rendered inside the field frame.
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String? semanticLabel;
  final EdgeInsets scrollPadding;

  @override
  State<DesignTextField> createState() => _DesignTextFieldState();
}

class _DesignTextFieldState extends State<DesignTextField> {
  FocusNode? _internalFocus;
  bool _focused = false;

  FocusNode get _focus {
    final external = widget.focusNode;
    if (external != null) return external;
    return _internalFocus ??= FocusNode();
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
    _focused = _focus.hasFocus;
  }

  @override
  void didUpdateWidget(covariant DesignTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      final oldNode = oldWidget.focusNode ?? _internalFocus;
      oldNode?.removeListener(_onFocusChanged);
      if (widget.focusNode != null && _internalFocus != null) {
        _internalFocus!.dispose();
        _internalFocus = null;
      }
      _focus.addListener(_onFocusChanged);
      _focused = _focus.hasFocus;
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _internalFocus?.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (_focused != _focus.hasFocus) {
      setState(() => _focused = _focus.hasFocus);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    final field = DesignFieldFrame(
      label: widget.label,
      errorText: widget.errorText,
      focused: _focused,
      enabled: widget.enabled,
      prefixIcon: widget.prefixIcon,
      suffix: widget.suffix,
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: widget.controller,
          focusNode: _focus,
          enabled: widget.enabled,
          readOnly: widget.readOnly,
          autofocus: widget.autofocus,
          obscureText: widget.obscure,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          textAlign: widget.textAlign,
          maxLines: widget.maxLines,
          minLines: widget.minLines,
          textCapitalization: widget.textCapitalization,
          maxLength: widget.maxLength,
          style: tokens.bodyStyle(
            widget.enabled ? tokens.textHigh : tokens.disabledForeground,
          ),
          cursorColor: tokens.primary,
          scrollPadding: widget.scrollPadding,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: tokens.bodyStyle(tokens.textLow),
            border: InputBorder.none,
            isCollapsed: true,
            counterText: widget.maxLength != null ? '' : null,
          ),
        ),
      ),
    );

    if (widget.semanticLabel == null) return field;
    return Semantics(
      label: widget.semanticLabel,
      textField: true,
      enabled: widget.enabled,
      child: field,
    );
  }
}
