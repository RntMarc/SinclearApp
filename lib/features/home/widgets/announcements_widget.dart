import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../announcements/models/announcement.dart';
import '../../announcements/services/announcement_service.dart';
import '../dashboard_widget.dart';
import '../dashboard_widget_spec.dart';

/// Anzeige-Datensatz einer Ankündigung im Dashboard-Widget.
class AnnouncementRow implements DashboardRow {
  const AnnouncementRow(this.announcement);

  final Announcement announcement;

  factory AnnouncementRow.fromJson(Map<String, dynamic> json) =>
      AnnouncementRow(Announcement.fromJson(json));

  @override
  Map<String, dynamic> toJson() => announcement.toJson();
}

/// Widget „Ankündigungen“ – gepinnt, nicht konfigurierbar, nicht cachend.
///
/// Die API liefert bereits nur aktuell gültige Meldungen; [Announcement.
/// isVisibleAt] schützt zusätzlich vor veralteten Antworten. Ein Tap öffnet
/// den vollständigen Text samt optionalem Link.
class AnnouncementsWidgetSpec extends DashboardWidgetSpec {
  AnnouncementsWidgetSpec(this._service);

  final AnnouncementService _service;

  @override
  DashboardWidgetType get type => DashboardWidgetType.announcements;

  /// Kein eigenes Ziel: Die Kopfzeile ist nicht antippbar, nur die Zeilen.
  @override
  String get listRoute => '';

  @override
  bool get cacheable => false;

  @override
  Future<List<DashboardRow>> fetch(
    int count, {
    DashboardWidgetConfig? config,
  }) async {
    final announcements = await _service.listActive();
    final now = DateTime.now();
    return [
      for (final announcement in announcements)
        if (announcement.isVisibleAt(now)) AnnouncementRow(announcement),
    ].take(count).toList();
  }

  @override
  DashboardRow rowFromJson(Map<String, dynamic> json) =>
      AnnouncementRow.fromJson(json);

  @override
  Widget rowBuilder(
    BuildContext context,
    DashboardRow row,
    VoidCallback? onTap,
  ) {
    final tokens = DesignTheme.of(context);
    final announcement = (row as AnnouncementRow).announcement;
    final (icon, color) = switch (announcement.severity) {
      AnnouncementSeverity.critical => (Icons.error_rounded, tokens.danger),
      AnnouncementSeverity.warning => (
        Icons.warning_amber_rounded,
        tokens.warning,
      ),
      AnnouncementSeverity.info => (Icons.campaign_rounded, tokens.primary),
    };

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
            child: Icon(icon, size: 18, color: color),
          ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DesignText(
                  announcement.title,
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  announcement.text,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (announcement.linkUrl != null)
            Icon(Icons.chevron_right_rounded, size: 20, color: tokens.textLow),
        ],
      ),
    );
  }

  @override
  void onRowTap(BuildContext context, DashboardRow row) {
    final announcement = (row as AnnouncementRow).announcement;
    unawaited(showAnnouncementSheet(context, announcement));
  }
}

/// Öffnet die Detailansicht einer Ankündigung und markiert die zugehörige
/// Benachrichtigung als gelesen (Dashboard-Tap und Notification-Deep-Link).
Future<void> showAnnouncementSheet(
  BuildContext context,
  Announcement announcement,
) async {
  unawaited(_markAnnouncementRead(context, announcement.id));
  await showDesignSheet<void>(
    context: context,
    child: _AnnouncementDetails(announcement: announcement),
  );
}

Future<void> _markAnnouncementRead(BuildContext context, String id) async {
  final scope = AppScope.of(context);
  final ids = scope.notification.unreadIdsForAnnouncement(id);
  if (ids.isEmpty) return;
  try {
    await scope.notification.markRead(
      ids,
      token: await scope.auth.getAccessToken(),
    );
  } catch (_) {
    // Der nächste refreshUnread()-Zyklus räumt den Zustand auf.
  }
}

class _AnnouncementDetails extends StatelessWidget {
  const _AnnouncementDetails({required this.announcement});

  final Announcement announcement;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final color = switch (announcement.severity) {
      AnnouncementSeverity.critical => tokens.danger,
      AnnouncementSeverity.warning => tokens.warning,
      AnnouncementSeverity.info => tokens.primary,
    };
    final linkUrl = announcement.linkUrl;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              switch (announcement.severity) {
                AnnouncementSeverity.critical => Icons.error_rounded,
                AnnouncementSeverity.warning => Icons.warning_amber_rounded,
                AnnouncementSeverity.info => Icons.campaign_rounded,
              },
              size: 20,
              color: color,
            ),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: DesignText(
                announcement.title,
                style: DesignTextStyle.subtitle,
                color: tokens.textHigh,
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.spaceMd),
        DesignText(
          announcement.text,
          style: DesignTextStyle.body,
          color: tokens.textHigh,
        ),
        if (linkUrl != null) ...[
          SizedBox(height: tokens.spaceLg),
          DesignButton(
            label: announcement.linkLabel ?? 'Mehr erfahren',
            icon: Icons.open_in_new_rounded,
            onPressed: () {
              final router = GoRouter.of(context);
              Navigator.pop(context);
              _openLink(router, linkUrl);
            },
          ),
        ],
      ],
    );
  }

  Future<void> _openLink(GoRouter router, String linkUrl) async {
    if (announcement.hasInternalLink) {
      router.go(linkUrl);
      return;
    }

    final uri = Uri.tryParse(linkUrl);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
