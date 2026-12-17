import 'package:material_ui/material_ui.dart' show RefreshIndicator;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';

/// Token-styled wrapper around Flutter's pull-to-refresh gesture indicator so
/// colors always come from [DesignTokens] rather than Material's default theme.
class DesignRefreshIndicator extends StatelessWidget {
  const DesignRefreshIndicator({
    required this.onRefresh,
    required this.child,
    super.key,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: tokens.primary,
      backgroundColor: tokens.surface,
      child: child,
    );
  }
}
