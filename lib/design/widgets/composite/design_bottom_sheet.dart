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
    child: Container(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceMd,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 40,
              height: tokens.spaceXs,
              decoration: BoxDecoration(
                color: tokens.textLow.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(tokens.radiusPill),
              ),
            ),
            SizedBox(height: tokens.spaceMd),
            child,
          ],
        ),
      ),
    ),
  );

  if (useGlass && tokens.useGlass) {
    return showModalBottomSheet<T>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => DesignGlass(
        borderRadius: topRadius,
        padding: EdgeInsets.zero,
        child: sheet,
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => Container(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: topRadius,
        boxShadow: tokens.surfaceShadow,
      ),
      child: sheet,
    ),
  );
}
