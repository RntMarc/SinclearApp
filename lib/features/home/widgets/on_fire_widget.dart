import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_progress_bar.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../on_fire/models/on_fire_models.dart';
import '../../on_fire/services/on_fire_service.dart';
import '../dashboard_widget.dart';
import '../dashboard_widget_spec.dart';

/// Serializable row for the optional On Fire Dashboard Widget.
class OnFireWidgetRow implements DashboardRow {
  const OnFireWidgetRow({
    required this.activeLevel,
    required this.todayPoints,
    required this.progress,
    this.nextLevel,
    this.nextThreshold,
  });

  final int activeLevel;
  final int todayPoints;
  final double progress;
  final int? nextLevel;
  final int? nextThreshold;

  factory OnFireWidgetRow.fromMe(OnFireMe me) {
    return OnFireWidgetRow(
      activeLevel: me.activeLevel,
      todayPoints: me.todayPoints,
      progress: me.progressToNext,
      nextLevel: me.nextLevel,
      nextThreshold: me.nextThreshold,
    );
  }

  factory OnFireWidgetRow.fromJson(Map<String, dynamic> json) {
    return OnFireWidgetRow(
      activeLevel: (json['activeLevel'] as num?)?.toInt() ?? 0,
      todayPoints: (json['todayPoints'] as num?)?.toInt() ?? 0,
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      nextLevel: (json['nextLevel'] as num?)?.toInt(),
      nextThreshold: (json['nextThreshold'] as num?)?.toInt(),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'activeLevel': activeLevel,
    'todayPoints': todayPoints,
    'progress': progress,
    'nextLevel': nextLevel,
    'nextThreshold': nextThreshold,
  };
}

/// Optional Dashboard widget showing the user's current On Fire level and
/// daily progress towards the next level.
class OnFireWidgetSpec extends DashboardWidgetSpec {
  OnFireWidgetSpec(this._service);

  final OnFireService _service;

  @override
  DashboardWidgetType get type => DashboardWidgetType.onFire;

  @override
  String get listRoute => '/einstellungen';

  @override
  Future<List<DashboardRow>> fetch(
    int count, {
    DashboardWidgetConfig? config,
  }) async {
    final me = await _service.fetchMe();
    if (me == null || !me.enabled) return const [];
    return [OnFireWidgetRow.fromMe(me)];
  }

  @override
  DashboardRow rowFromJson(Map<String, dynamic> json) =>
      OnFireWidgetRow.fromJson(json);

  @override
  Widget rowBuilder(
    BuildContext context,
    DashboardRow row,
    VoidCallback? onTap,
  ) {
    final data = row as OnFireWidgetRow;
    final tokens = DesignTheme.of(context);
    final subtitle = data.nextLevel != null && data.nextThreshold != null
        ? '${data.todayPoints} / ${data.nextThreshold} Punkte bis Stufe ${data.nextLevel}'
        : '${data.todayPoints} Punkte · Maximale Stufe';

    return PressScale(
      onTap: () => context.push('/einstellungen'),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceMd),
        child: Row(
          children: [
            Icon(
              Icons.local_fire_department_rounded,
              color: data.activeLevel > 0 ? tokens.accentA : tokens.textLow,
              size: 24,
            ),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: DesignText(
                          'On Fire',
                          style: DesignTextStyle.label,
                          maxLines: 1,
                        ),
                      ),
                      DesignBadge(
                        label: data.activeLevel > 0
                            ? 'Stufe ${data.activeLevel}'
                            : 'Inaktiv',
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spaceXs),
                  DesignProgressBar(value: data.progress),
                  const SizedBox(height: 2),
                  DesignText(
                    subtitle,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 1,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
