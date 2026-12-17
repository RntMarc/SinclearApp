import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/design_button.dart';
import '../primitives/design_card.dart';

/// Shows a design-conformant modal dialog using [DesignCard] (glass or solid
/// according to the active theme) and [DesignButton] actions instead of
/// Material `AlertDialog`.
///
/// Provide [message] for simple text prompts and/or [content] for custom body
/// widgets. When [actions] is omitted, a single [confirmLabel] ("OK") button
/// closes the dialog returning `true`.
Future<T?> showDesignDialog<T>({
  required BuildContext context,
  required String title,
  String? message,
  Widget? content,
  List<Widget>? actions,
  String confirmLabel = 'OK',
  String? cancelLabel,
  bool barrierDismissible = true,
}) {
  final tokens = DesignTheme.of(context);
  final disableAnimations = MediaQuery.disableAnimationsOf(context);
  final duration = disableAnimations ? Duration.zero : tokens.durationNormal;

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dialog schließen',
    barrierColor: tokens.mediaScrim.withValues(alpha: 0.55),
    transitionDuration: duration,
    pageBuilder: (dialogContext, _, _) {
      final dTokens = DesignTheme.of(dialogContext);
      final List<Widget> effectiveActions =
          actions ??
          <Widget>[
            if (cancelLabel != null)
              Expanded(
                child: DesignButton(
                  label: cancelLabel,
                  variant: DesignButtonVariant.outlined,
                  onPressed: () => Navigator.of(dialogContext).pop(false as T?),
                ),
              ),
            if (cancelLabel != null) SizedBox(width: dTokens.spaceSm),
            Expanded(
              child: DesignButton(
                label: confirmLabel,
                onPressed: () => Navigator.of(dialogContext).pop(true as T?),
              ),
            ),
          ];

      return Center(
        child: Padding(
          padding: EdgeInsets.all(dTokens.spaceXl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Semantics(
              scopesRoute: true,
              explicitChildNodes: true,
              namesRoute: true,
              label: title,
              child: DesignCard(
                margin: EdgeInsets.zero,
                padding: EdgeInsets.zero,
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(dTokens.spaceLg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      DesignText(
                        title,
                        style: DesignTextStyle.subtitle,
                        color: dTokens.textHigh,
                      ),
                      if (message != null) ...<Widget>[
                        SizedBox(height: dTokens.spaceMd),
                        DesignText(
                          message,
                          style: DesignTextStyle.body,
                          color: dTokens.textLow,
                        ),
                      ],
                      if (content != null) ...<Widget>[
                        SizedBox(height: dTokens.spaceMd),
                        content,
                      ],
                      if (effectiveActions.isNotEmpty) ...<Widget>[
                        SizedBox(height: dTokens.spaceLg),
                        Row(children: effectiveActions),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, _, child) {
      if (disableAnimations) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}
