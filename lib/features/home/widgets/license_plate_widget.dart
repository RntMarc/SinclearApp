import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_progress_bar.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../license_plates/services/license_plate_capture_flow.dart';
import '../../license_plates/services/license_plate_service.dart';
import '../dashboard_widget.dart';
import '../dashboard_widget_spec.dart';

/// Serialisierbare Zeile für das Kennzeichensammler-Schnellerfassungs-Widget.
class LicensePlateWidgetRow implements DashboardRow {
  const LicensePlateWidgetRow({
    required this.caughtCount,
    required this.totalPlates,
    required this.countryCode,
  });

  final int caughtCount;
  final int totalPlates;
  final String countryCode;

  double get progress =>
      totalPlates > 0 ? (caughtCount / totalPlates).clamp(0.0, 1.0) : 0.0;

  factory LicensePlateWidgetRow.fromJson(Map<String, dynamic> json) {
    return LicensePlateWidgetRow(
      caughtCount: (json['caughtCount'] as num?)?.toInt() ?? 0,
      totalPlates: (json['totalPlates'] as num?)?.toInt() ?? 0,
      countryCode: json['countryCode'] as String? ?? 'DE',
    );
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'caughtCount': caughtCount,
    'totalPlates': totalPlates,
    'countryCode': countryCode,
  };
}

/// Optionales Dashboard-Widget für die Schnellerfassung von Kennzeichen.
///
/// Ein Tipp auf den Kamera-Button startet [captureLicensePlate] direkt im
/// Tap-Handler (erhält die Browser User-Activation auf iOS/Web) und wechselt
/// nach dem Speichern per `context.go` sauber in den Spiele-Tab.
class LicensePlateWidgetSpec extends DashboardWidgetSpec {
  LicensePlateWidgetSpec(this._service);

  final LicensePlateService _service;

  @override
  DashboardWidgetType get type => DashboardWidgetType.licensePlateCapture;

  @override
  String get listRoute => '/arcade/kennzeichensammler';

  @override
  Future<List<DashboardRow>> fetch(
    int count, {
    DashboardWidgetConfig? config,
  }) async {
    final countries = await _service.listCountries();
    if (countries.isEmpty) return const <DashboardRow>[];
    final de = countries.firstWhere(
      (c) => c.code == 'DE',
      orElse: () => countries.first,
    );
    return <DashboardRow>[
      LicensePlateWidgetRow(
        caughtCount: de.myCaughtCount,
        totalPlates: de.totalPlates,
        countryCode: de.code,
      ),
    ];
  }

  @override
  DashboardRow rowFromJson(Map<String, dynamic> json) =>
      LicensePlateWidgetRow.fromJson(json);

  @override
  Widget rowBuilder(
    BuildContext context,
    DashboardRow row,
    VoidCallback? onTap,
  ) {
    final data = row as LicensePlateWidgetRow;
    final tokens = DesignTheme.of(context);

    return PressScale(
      onTap: () => context.go('/arcade/kennzeichensammler'),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceMd),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  DesignText(
                    '${data.caughtCount} / ${data.totalPlates} (${data.countryCode})',
                    style: DesignTextStyle.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: tokens.spaceXs),
                  DesignProgressBar(
                    value: data.progress,
                    color: tokens.primary,
                  ),
                ],
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            DesignButton(
              label: 'Scannen',
              icon: Icons.camera_alt_rounded,
              onPressed: () {
                final future = captureLicensePlate(
                  context,
                  countryCode: data.countryCode,
                );
                future.then((saved) {
                  if (saved && context.mounted) {
                    context.go('/arcade/kennzeichensammler');
                  }
                });
              },
            ),
          ],
        ),
      ),
    );
  }
}
