import 'package:flutter/services.dart' show TextCapitalization;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../primitives/design_icon_button.dart';
import '../primitives/design_spinner.dart';
import '../primitives/design_text_field.dart';

/// Shared comment composer built on [DesignTextField], [DesignIconButton], and
/// [DesignSpinner] (used by Forum and Feedback).
class CommentInput extends StatefulWidget {
  final String hintText;
  final bool autofocus;
  final ValueChanged<String> onSubmit;
  final VoidCallback? onCancel;

  const CommentInput({
    super.key,
    this.hintText = 'Kommentar schreiben...',
    this.autofocus = false,
    required this.onSubmit,
    this.onCancel,
  });

  @override
  State<CommentInput> createState() => _CommentInputState();
}

class _CommentInputState extends State<CommentInput> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _submitting) return;

    setState(() => _submitting = true);
    try {
      widget.onSubmit(text);
      _controller.clear();
      _focusNode.unfocus();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Expanded(
          child: DesignTextField(
            controller: _controller,
            focusNode: _focusNode,
            hint: widget.hintText,
            textCapitalization: TextCapitalization.sentences,
            maxLines: null,
            enabled: !_submitting,
            onSubmitted: (_) => _submit(),
          ),
        ),
        if (widget.onCancel != null) ...<Widget>[
          SizedBox(width: tokens.spaceSm),
          DesignIconButton(
            icon: Icons.close_rounded,
            semanticLabel: 'Antwort abbrechen',
            onPressed: _submitting
                ? null
                : () {
                    _controller.clear();
                    widget.onCancel?.call();
                  },
          ),
        ],
        SizedBox(width: tokens.spaceSm),
        if (_submitting)
          SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: DesignSpinner(
                size: 20,
                strokeWidth: 2,
                color: tokens.primary,
              ),
            ),
          )
        else
          DesignIconButton(
            icon: Icons.send_rounded,
            tinted: true,
            semanticLabel: 'Kommentar senden',
            onPressed: _submit,
          ),
      ],
    );
  }
}
