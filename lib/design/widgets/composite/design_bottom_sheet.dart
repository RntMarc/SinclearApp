import 'package:material_ui/material_ui.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_glass.dart';

/// Shows a design-conformant modal bottom sheet. The sheet surface uses the
/// active design's glass or solid treatment, keeps safe bottom insets, and
/// renders the standard drag handle and outer padding.
Future<T?> showDesignSheet<T>({
  required BuildContext context,
  required Widget child,
  bool useGlass = true,
}) {
  final tokens = DesignTheme.of(context);
  final topRadius = BorderRadius.vertical(
    top: Radius.circular(tokens.radiusXl),
  );
  final sheet = SafeArea(
    top: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: double.infinity,
          height: tokens.spaceXl * 2,
          child: Center(
            child: Container(
              width: 40,
              height: tokens.spaceXs,
              decoration: BoxDecoration(
                color: tokens.textLow.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(tokens.radiusPill),
              ),
            ),
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceXl,
            ),
            child: child,
          ),
        ),
      ],
    ),
  );

  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.9;
      final surface = useGlass && tokens.useGlass
          ? DesignGlass(
              borderRadius: topRadius,
              padding: EdgeInsets.zero,
              child: sheet,
            )
          : Container(
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: topRadius,
                boxShadow: tokens.surfaceShadow,
              ),
              child: sheet,
            );
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: surface,
      );
    },
  );
}
