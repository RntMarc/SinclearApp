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
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/license_plate_models.dart';
import '../utils/license_plate_search.dart';
import '../widgets/license_plate_badge.dart';
import '../widgets/license_plate_gps_settings_dialog.dart';

const int _plateMaxDimension = 480;
const int _plateTargetBytes = 20 * 1024;
const int _plateHardApiBytes = 30 * 1024;

/// Zentraler Kamera-Erfassungsflow für den Kennzeichensammler.
///
/// Unterstützt sowohl die Schnellerfassung über den Button/FAB (ohne
/// [preselectedPlate]) als auch den direkten Start aus der Detailansicht (mit
/// [preselectedPlate]). Es wird ausschließlich die Kamera erlaubt — niemals ein
/// Galerie-Upload.
///
/// Das zugeschnittene Foto bleibt während der gesamten Kennzeichen-Suche
/// sichtbar angeheftet, damit es bequem abgelesen werden kann.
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
      showDesignToast(
        context,
        'Zuschnitt fehlgeschlagen.',
        tone: DesignToastTone.danger,
      );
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
        tone: DesignToastTone.warning,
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

  // 5) Kennzeichen auswählen (Foto bleibt dabei oben sichtbar!).
  var plate = preselectedPlate;
  if (plate == null) {
    final candidates = uncaughtCatalog ?? const <LicensePlateCatalogItem>[];
    if (candidates.isEmpty) {
      showDesignToast(
        context,
        'Keine offenen Kennzeichen mehr verfügbar.',
        tone: DesignToastTone.info,
      );
      return false;
    }
    final picked = await _showPlatePickerSheet(context, candidates, compressed);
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
    showDesignToast(
      context,
      '${plate.code} gespeichert!',
      tone: DesignToastTone.success,
    );
    return true;
  } catch (e, st) {
    developer.log(
      'Failed to upload license plate catch',
      error: e,
      stackTrace: st,
      name: 'license_plates',
    );
    if (!context.mounted) return false;
    showDesignToast(
      context,
      'Fund konnte nicht gespeichert werden.',
      tone: DesignToastTone.danger,
    );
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
  return showDesignDialog<void>(
    context: context,
    title: 'Kamera erforderlich',
    message:
        'Für den Kennzeichensammler dürfen Fotos ausschließlich direkt mit '
        'der Kamera aufgenommen werden. Auf diesem Gerät wurde keine nutzbare '
        'Kamera gefunden.',
    confirmLabel: 'Verstanden',
  );
}

Future<LicensePlateCatalogItem?> _showPlatePickerSheet(
  BuildContext context,
  List<LicensePlateCatalogItem> items,
  Uint8List photoBytes,
) {
  return showDesignSheet<LicensePlateCatalogItem>(
    context: context,
    child: _PlatePickerSheet(items: items, photoBytes: photoBytes),
  );
}

class _PlatePickerSheet extends StatefulWidget {
  const _PlatePickerSheet({required this.items, required this.photoBytes});

  final List<LicensePlateCatalogItem> items;
  final Uint8List photoBytes;

  @override
  State<_PlatePickerSheet> createState() => _PlatePickerSheetState();
}

class _PlatePickerSheetState extends State<_PlatePickerSheet> {
  final TextEditingController _query = TextEditingController();
  bool _photoExpanded = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final query = _query.text.trim();
    final filtered = filterAndSortLicensePlates(widget.items, query);
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight = MediaQuery.sizeOf(context).height - viewInsets;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: SizedBox(
        height: (availableHeight * 0.78).clamp(320.0, 620.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const DesignText(
              'Kennzeichen auswählen',
              style: DesignTextStyle.subtitle,
            ),
            SizedBox(height: tokens.spaceSm),
            // Das fotografierte Kennzeichen bleibt dauerhaft sichtbar,
            // bis das passende Kennzeichen gefunden wurde.
            PressScale(
              onTap: () => setState(() => _photoExpanded = !_photoExpanded),
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              semanticLabel: _photoExpanded
                  ? 'Foto verkleinern'
                  : 'Foto vergrößern',
              child: AnimatedContainer(
                duration: tokens.durationFast,
                height: _photoExpanded ? 176 : 92,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: Border.all(color: tokens.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Image.memory(widget.photoBytes, fit: BoxFit.contain),
                    Positioned(
                      right: tokens.spaceXs,
                      bottom: tokens.spaceXs,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.spaceSm,
                          vertical: tokens.spaceXs / 2,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.surface.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              _photoExpanded
                                  ? Icons.close_fullscreen_rounded
                                  : Icons.open_in_full_rounded,
                              size: 14,
                              color: tokens.textHigh,
                            ),
                            SizedBox(width: tokens.spaceXs),
                            DesignText(
                              _photoExpanded ? 'Kleiner' : 'Größer',
                              style: DesignTextStyle.label,
                              color: tokens.textHigh,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: tokens.spaceMd),
            DesignTextField(
              controller: _query,
              hint: 'Kürzel eingeben (z. B. B, AC, MON)…',
              prefixIcon: Icons.search_rounded,
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              query.isEmpty
                  ? '${filtered.length} offene Kennzeichen'
                  : '${filtered.length} Treffer (exakte Kürzel zuerst)',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceXs),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: DesignText(
                        'Kein passendes offenes Kennzeichen gefunden.',
                        style: DesignTextStyle.body,
                        color: tokens.textLow,
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const DesignDivider(),
                      itemBuilder: (ctx, idx) {
                        final item = filtered[idx];
                        final isExact =
                            query.isNotEmpty &&
                            item.code.toUpperCase() ==
                                query.toUpperCase().replaceAll(
                                  RegExp(r'\s+'),
                                  '',
                                );
                        return DesignListTile(
                          padding: EdgeInsets.symmetric(
                            vertical: tokens.spaceSm,
                          ),
                          leading: LicensePlateMiniBadge(
                            code: item.code,
                            countryCode: item.countryCode,
                            width: 68,
                            height: 34,
                          ),
                          title: item.regionName,
                          subtitle:
                              '${item.subdivision} · ${item.category.label}',
                          trailing: isExact
                              ? DesignBadge(
                                  label: 'Exakt',
                                  color: tokens.primary,
                                )
                              : null,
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

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Center(
          child: LicensePlateLargeBadge(
            code: plate.code,
            countryCode: plate.countryCode,
          ),
        ),
        SizedBox(height: tokens.spaceMd),
        DesignText(plate.regionName, style: DesignTextStyle.subtitle),
        SizedBox(height: tokens.spaceXs),
        DesignText(
          '${plate.subdivision} · ${plate.category.label}',
          style: DesignTextStyle.label,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceXs),
        DesignText(
          'Komprimiert: $kb KB · GPS: ${gpsMode.label}',
          style: DesignTextStyle.label,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceMd),
        Container(
          width: double.infinity,
          height: 176,
          decoration: BoxDecoration(
            color: tokens.surfaceVariant,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(color: tokens.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.memory(photoBytes, fit: BoxFit.contain),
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
    );
  }
}
