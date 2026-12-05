import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../home/dashboard_widget.dart';
import '../../home/dashboard_widget_spec.dart';
import '../models/admin_models.dart';
import '../services/admin_service.dart';

/// Eine Zeile im gepinnten Admin-Widget.
class AdminQueueRow implements DashboardRow {
  const AdminQueueRow({required this.kind, required this.count});

  final String kind;
  final int count;

  factory AdminQueueRow.fromJson(Map<String, dynamic> json) {
    return AdminQueueRow(
      kind: json['kind'] as String? ?? 'moderation',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Map<String, dynamic> toJson() => {'kind': kind, 'count': count};

  bool get isModeration => kind == 'moderation';

  String get label => isModeration ? 'Moderation' : 'Einreichungen';

  String get subtitle => isModeration ? '$count offen' : '$count in Prüfung';

  String get route =>
      isModeration ? '/admin/meldungen' : '/admin/einreichungen';

  IconData get icon =>
      isModeration ? Icons.flag_rounded : Icons.add_location_alt_rounded;
}

/// Gepinntes Dashboard-Widget „Admin-Aufgaben“.
///
/// Für Nicht-Admins oder ohne offene Arbeit liefert [fetch] eine leere Liste;
/// das Widget bleibt dann unsichtbar. Es teilt sich die Arbeitszahlen mit dem
/// Admin-Hub und dem PulseDot der Einstellungen.
class AdminQueueWidgetSpec extends DashboardWidgetSpec {
  AdminQueueWidgetSpec(this._admin);

  final AdminService _admin;

  @override
  DashboardWidgetType get type => DashboardWidgetType.adminQueue;

  @override
  String get listRoute => '/admin';

  /// Zähler sollen frisch sein; ein veralteter Cache würde Arbeit verstecken.
  @override
  bool get cacheable => false;

  @override
  Future<List<DashboardRow>> fetch(
    int count, {
    DashboardWidgetConfig? config,
  }) async {
    try {
      await _admin.refreshWorkCounts();
    } catch (_) {
      return const [];
    }
    final counts = _admin.workCounts.value ?? AdminWorkCounts.empty;
    final rows = <DashboardRow>[
      if (counts.openModeration > 0)
        AdminQueueRow(kind: 'moderation', count: counts.openModeration),
      if (counts.pendingSubmissions > 0)
        AdminQueueRow(kind: 'submissions', count: counts.pendingSubmissions),
    ];
    return rows.take(count).toList();
  }

  @override
  DashboardRow rowFromJson(Map<String, dynamic> json) =>
      AdminQueueRow.fromJson(json);

  @override
  Widget rowBuilder(
    BuildContext context,
    DashboardRow row,
    VoidCallback? onTap,
  ) {
    final tokens = DesignTheme.of(context);
    final queueRow = row as AdminQueueRow;
    final color = queueRow.isModeration ? tokens.warning : tokens.primary;

    return PressScale(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(tokens.radiusMd),
            ),
            child: Icon(queueRow.icon, size: 18, color: color),
          ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DesignText(
                  queueRow.label,
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  queueRow.subtitle,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.spaceSm,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(tokens.radiusPill),
            ),
            child: DesignText(
              '${queueRow.count}',
              style: DesignTextStyle.label,
              color: color,
              linkify: false,
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Icon(Icons.chevron_right_rounded, size: 20, color: tokens.textLow),
        ],
      ),
    );
  }

  @override
  void onRowTap(BuildContext context, DashboardRow row) {
    context.go((row as AdminQueueRow).route);
  }
}
