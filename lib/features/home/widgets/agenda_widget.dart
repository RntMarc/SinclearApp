import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../calendar/models/calendar_models.dart';
import '../../calendar/services/calendar_service.dart';
import '../dashboard_widget.dart';
import '../dashboard_widget_spec.dart';

/// Anzeige-Datensatz eines kommenden Kalender-Events.
class AgendaRow implements DashboardRow {
  final String id;
  final String title;
  final String? creator;
  final bool allDay;
  final String timezone;
  final DateTime startTime;
  final DateTime endTime;

  const AgendaRow({
    required this.id,
    required this.title,
    this.creator,
    this.allDay = false,
    this.timezone = 'UTC',
    required this.startTime,
    required this.endTime,
  });

  factory AgendaRow.fromEvent(CalendarEvent event) {
    return AgendaRow(
      id: event.id,
      title: event.title,
      creator: event.creatorDisplayName,
      allDay: event.allDay,
      timezone: event.timezone,
      startTime: event.startInstant,
      endTime: event.endInstant,
    );
  }

  factory AgendaRow.fromJson(Map<String, dynamic> json) {
    return AgendaRow(
      id: json['id'] as String,
      title: json['title'] as String,
      creator: json['creator'] as String?,
      allDay: json['allDay'] as bool? ?? false,
      timezone: json['timezone'] as String? ?? 'UTC',
      startTime: DateTime.fromMillisecondsSinceEpoch(json['start'] as int),
      endTime: DateTime.fromMillisecondsSinceEpoch(json['end'] as int),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'creator': creator,
    'allDay': allDay,
    'timezone': timezone,
    'start': startTime.millisecondsSinceEpoch,
    'end': endTime.millisecondsSinceEpoch,
  };
}

/// Widget „Kommende Events“ – die nächsten Kalender-Events, laufende zuerst.
class AgendaWidgetSpec extends DashboardWidgetSpec {
  AgendaWidgetSpec(this._service);

  final CalendarService _service;

  @override
  DashboardWidgetType get type => DashboardWidgetType.calendarAgenda;

  @override
  String get listRoute => '/kalender';

  @override
  Future<List<DashboardRow>> fetch(
    int count, {
    DashboardWidgetConfig? config,
  }) async {
    final now = DateTime.now();
    final cutoff = now.add(const Duration(days: 14));
    final response = await _service.list(
      page: 1,
      limit: 100,
      start: now,
      end: cutoff,
    );
    final events = response.data
        .where(
          (event) =>
              event.endInstant.isAfter(now) &&
              event.startInstant.isBefore(cutoff),
        )
        .toList();
    events.sort((a, b) {
      final aOngoing = a.startInstant.isBefore(now);
      final bOngoing = b.startInstant.isBefore(now);
      if (aOngoing != bOngoing) return aOngoing ? -1 : 1;
      return a.startInstant.compareTo(b.startInstant);
    });
    return [for (final event in events.take(count)) AgendaRow.fromEvent(event)];
  }

  @override
  DashboardRow rowFromJson(Map<String, dynamic> json) =>
      AgendaRow.fromJson(json);

  @override
  Widget rowBuilder(
    BuildContext context,
    DashboardRow row,
    VoidCallback? onTap,
  ) {
    final event = row as AgendaRow;
    final tokens = DesignTheme.of(context);
    final day = DateFormat('d', 'de').format(event.startTime);
    final month = DateFormat('MMM', 'de').format(event.startTime);
    return PressScale(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tokens.surfaceVariant,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                DesignText(
                  day,
                  style: DesignTextStyle.subtitle,
                  color: tokens.primary,
                ),
                DesignText(
                  month,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DesignText(
                  event.title,
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  [
                    event.allDay
                        ? 'Ganztägig'
                        : '${formatTimeInZone(event.startTime, event.timezone)} – '
                              '${formatTimeInZone(event.endTime, event.timezone)}',
                    if (event.creator != null) event.creator!,
                  ].join(' · '),
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void onRowTap(BuildContext context, DashboardRow row) {
    context.go('/kalender/${(row as AgendaRow).id}');
  }
}
