import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/cropper_loader.dart';
import '../../../core/image/image_compressor.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/license_plate_models.dart';
import '../widgets/license_plate_gps_settings_dialog.dart';

const int _plateMaxDimension = 480;
const int _plateTargetBytes = 20 * 1024;
const int _plateHardApiBytes = 30 * 1024;

/// Zentraler Kamera-Erfassungsflow für den Kennzeichensammler.
///
/// Unterstützt sowohl die Schnellerfassung über den FAB (ohne [preselectedPlate])
/// als auch den direkten Start aus der Detailansicht (mit [preselectedPlate]).
/// Es wird ausschließlich die Kamera erlaubt — niemals ein Galerie-Upload.
///
/// Gibt `true` zurück, wenn ein neuer Fund gespeichert wurde.
Future<bool> captureLicensePlate(
  BuildContext context, {
  LicensePlateMeta? preselectedPlate,
  List<LicensePlateCatalogItem>? uncaughtCatalog,
}) async {
  final scope = AppScope.of(context);
  final service = scope.licensePlates;
  final picker = ImagePicker();

  // 1) Strikte Kamera-Prüfung (kein Galerie-Fallback auf irgendeiner Plattform).
  if (!picker.supportsImageSource(ImageSource.camera)) {
    if (context.mounted) {
      await _showCameraRequiredDialog(context);
    }
    return false;
  }

  XFile? captured;
  try {
    captured = await picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
      maxWidth: 1600,
    );
  } catch (e, st) {
    developer.log(
      'Camera capture failed or unavailable',
      error: e,
      stackTrace: st,
      name: 'license_plates',
    );
    if (context.mounted) {
      await _showCameraRequiredDialog(context);
    }
    return false;
  }
  if (captured == null || !context.mounted) return false;

  // 2) Pflicht-Zuschnitt auf das Ortskennzeichen.
  if (kIsWeb) {
    await ensureCropperLoaded();
  }
  if (!context.mounted) return false;

  CroppedFile? cropped;
  try {
    cropped = await ImageCropper().cropImage(
      sourcePath: captured.path,
      maxWidth: 1000,
      maxHeight: 1000,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 80,
      uiSettings: <PlatformUiSettings>[
        if (kIsWeb) WebUiSettings(context: context),
        if (defaultTargetPlatform == TargetPlatform.android)
          AndroidUiSettings(
            toolbarTitle: 'Nur Ortskennzeichen zuschneiden',
            lockAspectRatio: false,
          ),
        if (defaultTargetPlatform == TargetPlatform.iOS)
          IOSUiSettings(
            title: 'Nur Ortskennzeichen zuschneiden',
            aspectRatioLockEnabled: false,
          ),
      ],
    );
  } catch (e, st) {
    developer.log(
      'Image crop failed',
      error: e,
      stackTrace: st,
      name: 'license_plates',
    );
    if (context.mounted) {
      showDesignToast(context, 'Zuschnitt fehlgeschlagen.');
    }
    return false;
  }
  if (cropped == null || !context.mounted) return false;

  // 3) Starke Komprimierung (max 480 px, Ziel <= 20 KB JPEG).
  final rawBytes = await cropped.readAsBytes();
  final compressed = compressImage(
    rawBytes,
    maxDimension: _plateMaxDimension,
    maxBytes: _plateTargetBytes,
    initialQuality: 70,
    minQuality: 10,
  );
  if (compressed == null || compressed.length > _plateHardApiBytes) {
    if (context.mounted) {
      showDesignToast(
        context,
        'Foto konnte nicht stark genug komprimiert werden. Bitte enger zuschneiden.',
      );
    }
    return false;
  }
  if (!context.mounted) return false;

  // 4) Einmaliger GPS-Einrichtungs-Dialog beim ersten Fund.
  LicensePlateSettings settings;
  try {
    settings = await service.getSettings();
  } catch (_) {
    settings = const LicensePlateSettings(
      gpsMode: LicensePlateGpsMode.approx,
      gpsVisibility: LicensePlateGpsVisibility.all,
      onboardingCompleted: false,
    );
  }
  if (!context.mounted) return false;

  if (!settings.onboardingCompleted) {
    final chosen = await showLicensePlateGpsSettingsSheet(
      context,
      initial: settings,
      isOnboarding: true,
    );
    if (chosen == null || !context.mounted) return false;
    settings = chosen;
  }

  // 5) Kennzeichen auswählen (falls nicht vorausgewählt via Detailansicht).
  var plate = preselectedPlate;
  if (plate == null) {
    final candidates = uncaughtCatalog ?? const <LicensePlateCatalogItem>[];
    if (candidates.isEmpty) {
      showDesignToast(context, 'Keine offenen Kennzeichen mehr verfügbar.');
      return false;
    }
    final picked = await _showPlatePickerSheet(context, candidates);
    if (picked == null || !context.mounted) return false;
    plate = LicensePlateMeta(
      id: picked.id,
      countryCode: picked.countryCode,
      code: picked.code,
      regionName: picked.regionName,
      subdivision: picked.subdivision,
      category: picked.category,
    );
  }

  // 6) Bestätigungsvorschau inkl. komprimierter Dateigröße.
  final confirmed = await showDesignSheet<bool>(
    context: context,
    child: _ConfirmCatchSheet(
      plate: plate,
      photoBytes: compressed,
      gpsMode: settings.gpsMode,
    ),
  );
  if (confirmed != true || !context.mounted) return false;

  // 7) Optional GPS abfragen (Best-Effort, blockiert niemals den Upload).
  double? lat;
  double? lng;
  if (settings.gpsMode != LicensePlateGpsMode.none) {
    final pos = await _tryGetPosition();
    if (pos != null) {
      lat = pos.latitude;
      lng = pos.longitude;
    }
  }
  if (!context.mounted) return false;

  // 8) Upload an API.
  try {
    await service.createCatch(
      plateId: plate.id,
      photoBytes: compressed,
      caughtAtUtc: DateTime.now().toUtc(),
      timezone: scope.timeZones.effective,
      latitude: lat,
      longitude: lng,
    );
    if (!context.mounted) return true;
    showDesignToast(context, '${plate.code} gespeichert!');
    return true;
  } catch (e, st) {
    developer.log(
      'Failed to upload license plate catch',
      error: e,
      stackTrace: st,
      name: 'license_plates',
    );
    if (!context.mounted) return false;
    showDesignToast(context, 'Fund konnte nicht gespeichert werden.');
    return false;
  }
}

Future<Position?> _tryGetPosition() async {
  try {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 6),
      ),
    );
  } catch (_) {
    return null;
  }
}

Future<void> _showCameraRequiredDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Kamera erforderlich'),
      content: const Text(
        'Für den Kennzeichensammler dürfen Fotos ausschließlich direkt mit '
        'der Kamera aufgenommen werden. Auf diesem Gerät wurde keine nutzbare '
        'Kamera gefunden.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Verstanden'),
        ),
      ],
    ),
  );
}

Future<LicensePlateCatalogItem?> _showPlatePickerSheet(
  BuildContext context,
  List<LicensePlateCatalogItem> items,
) {
  return showDesignSheet<LicensePlateCatalogItem>(
    context: context,
    child: _PlatePickerSheet(items: items),
  );
}

class _PlatePickerSheet extends StatefulWidget {
  const _PlatePickerSheet({required this.items});

  final List<LicensePlateCatalogItem> items;

  @override
  State<_PlatePickerSheet> createState() => _PlatePickerSheetState();
}

class _PlatePickerSheetState extends State<_PlatePickerSheet> {
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final q = _query.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.items
        : widget.items
              .where(
                (i) =>
                    i.code.toLowerCase().contains(q) ||
                    i.regionName.toLowerCase().contains(q) ||
                    i.subdivision.toLowerCase().contains(q),
              )
              .toList();

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.65,
      child: Padding(
        padding: EdgeInsets.all(tokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const DesignText(
              'Kennzeichen auswählen',
              style: DesignTextStyle.subtitle,
            ),
            SizedBox(height: tokens.spaceSm),
            DesignTextField(
              controller: _query,
              hint: 'Kürzel, Stadt oder Bundesland suchen…',
              prefixIcon: Icons.search_rounded,
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: tokens.spaceSm),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: DesignText(
                        'Kein passendes offenes Kennzeichen gefunden.',
                        style: DesignTextStyle.body,
                        color: tokens.textLow,
                      ),
                    )
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, idx) {
                        final item = filtered[idx];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Row(
                            children: <Widget>[
                              DesignBadge(
                                label: item.code,
                                color: tokens.primary,
                              ),
                              SizedBox(width: tokens.spaceSm),
                              Expanded(
                                child: DesignText(
                                  item.regionName,
                                  style: DesignTextStyle.body,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          subtitle: DesignText(
                            '${item.subdivision} · ${item.category.label}',
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                          ),
                          onTap: () => Navigator.of(ctx).pop(item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfirmCatchSheet extends StatelessWidget {
  const _ConfirmCatchSheet({
    required this.plate,
    required this.photoBytes,
    required this.gpsMode,
  });

  final LicensePlateMeta plate;
  final Uint8List photoBytes;
  final LicensePlateGpsMode gpsMode;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final kb = (photoBytes.length / 1024)
        .toStringAsFixed(1)
        .replaceAll('.', ',');

    return Padding(
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DesignText(
            '${plate.code} – ${plate.regionName}',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Komprimiert: $kb KB · GPS: ${gpsMode.label}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              photoBytes,
              height: 180,
              width: double.infinity,
              fit: BoxFit.contain,
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          DesignText(
            'Ein Fund ist endgültig (später nicht ersetzbar, nur löschbar).',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceLg),
          Row(
            children: <Widget>[
              Expanded(
                child: DesignButton(
                  label: 'Abbrechen',
                  variant: DesignButtonVariant.outlined,
                  fullWidth: true,
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignButton(
                  label: 'Speichern',
                  icon: Icons.check_rounded,
                  fullWidth: true,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
