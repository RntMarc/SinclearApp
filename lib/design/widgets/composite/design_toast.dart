import 'dart:async';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/design_button.dart';
import '../primitives/design_card.dart';

/// Semantic tone for [showDesignToast].
enum DesignToastTone { info, success, warning, danger }

OverlayEntry? _activeToastEntry;

/// Displays a floating, design-conformant toast notification via [Overlay]
/// (replacing Material `ScaffoldMessenger`/`SnackBar`).
///
/// Automatically replaces any currently visible toast, announces itself as a
/// live region for screen readers, respects bottom safe-area insets and
/// `MediaQuery.disableAnimationsOf(context)`, and cleans up its auto-dismiss
/// timer when the overlay disposes.
void showDesignToast(
  BuildContext context,
  String message, {
  DesignToastTone tone = DesignToastTone.info,
  Duration duration = const Duration(seconds: 3),
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  dismissDesignToast();

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayContext) => _DesignToastBanner(
      message: message,
      tone: tone,
      duration: duration,
      actionLabel: actionLabel,
      onAction: onAction,
      onDismiss: () {
        if (_activeToastEntry == entry) {
          _activeToastEntry = null;
        }
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _activeToastEntry = entry;
  overlay.insert(entry);
}

/// Immediately dismisses the active [showDesignToast] banner, if any.
void dismissDesignToast() {
  final entry = _activeToastEntry;
  _activeToastEntry = null;
  if (entry != null && entry.mounted) {
    entry.remove();
  }
}

class _DesignToastBanner extends StatefulWidget {
  const _DesignToastBanner({
    required this.message,
    required this.tone,
    required this.duration,
    required this.onDismiss,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final DesignToastTone tone;
  final Duration duration;
  final VoidCallback onDismiss;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<_DesignToastBanner> createState() => _DesignToastBannerState();
}

class _DesignToastBannerState extends State<_DesignToastBanner> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, widget.onDismiss);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final (Color accent, IconData icon) = switch (widget.tone) {
      DesignToastTone.info => (tokens.primary, Icons.info_outline_rounded),
      DesignToastTone.success => (
        tokens.success,
        Icons.check_circle_outline_rounded,
      ),
      DesignToastTone.warning => (tokens.warning, Icons.warning_amber_rounded),
      DesignToastTone.danger => (tokens.danger, Icons.error_outline_rounded),
    };

    return Positioned(
      left: tokens.spaceLg,
      right: tokens.spaceLg,
      bottom: bottomInset + tokens.spaceLg,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Semantics(
            liveRegion: true,
            label: widget.message,
            child: GestureDetector(
              onTap: widget.onDismiss,
              child: DesignCard(
                margin: EdgeInsets.zero,
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.spaceLg,
                  vertical: tokens.spaceMd,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(icon, size: 20, color: accent),
                    SizedBox(width: tokens.spaceMd),
                    Flexible(
                      child: DesignText(
                        widget.message,
                        style: DesignTextStyle.body,
                        color: tokens.textHigh,
                        linkify: false,
                      ),
                    ),
                    if (widget.actionLabel != null &&
                        widget.onAction != null) ...<Widget>[
                      SizedBox(width: tokens.spaceSm),
                      DesignButton(
                        label: widget.actionLabel!,
                        variant: DesignButtonVariant.text,
                        onPressed: () {
                          widget.onDismiss();
                          widget.onAction!();
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
