import 'package:flutter/widgets.dart';
import '../../design_variant.dart';
import '../../theme/app_design.dart';
import '../../theme/design_theme.dart';
import 'design_tab_bar.dart';

/// The design switcher bound to [DesignScope]. Delegates all rendering,
/// overflow protection, hover/focus and semantics to [DesignTabBar].
class DesignSegmentedSwitch extends StatelessWidget {
  const DesignSegmentedSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final active = DesignScope.variantOf(context);
    final notifier = DesignScope.notifierOf(context);
    final activeIndex = AppDesign.all.indexOf(active).clamp(
      0,
      AppDesign.all.length - 1,
    );

    return DesignTabBar(
      padding: EdgeInsets.zero,
      index: activeIndex,
      onChanged: (i) => notifier.value = AppDesign.all[i],
      items: AppDesign.all
          .map((variant) => DesignTabBarItem(label: variant.shortLabel))
          .toList(),
    );
  }
}
