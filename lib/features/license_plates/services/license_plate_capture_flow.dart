import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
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
import '../widgets/license_plate_crop_screen.dart';
import '../widgets/license_plate_gps_settings_dialog.dart';

const int _plateMaxDimension = 480;
const int _plateTargetBytes = 20 * 1024;
const int _plateHardApiBytes = 30 * 1024;

/// Zentraler Kamera-Erfassungsflow für den Kennzeichensammler.
///
/// Nutzt den eigenen plattformübergreifenden Cropper mit fester Box und
/// umschaltbarem Seitenverhältnis, zeigt während der Suche das angeheftete
/// Foto sowie bereits gesammelte Kennzeichen, und bietet optional auf
/// Knopfdruck eine OCR-Erkennung über die SinclearAPI an.
///
/// Gibt `true` zurück, wenn ein neuer Fund gespeichert wurde.
Future<bool> captureLicensePlate(
  BuildContext context, {
  LicensePlateMeta? preselectedPlate,
  List<LicensePlateCatalogItem>? catalog,
  String countryCode = 'DE',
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

  // 2) Eigener, einfacher Cropper (identisch auf Android, iOS & Web).
  final capturedBytes = await captured.readAsBytes();
  if (!context.mounted) return false;

  final croppedBytes = await showLicensePlateCropScreen(
    context,
    imageBytes: capturedBytes,
  );
  if (croppedBytes == null || !context.mounted) return false;

  // 3) Starke Komprimierung (max 480 px, Ziel <= 20 KB JPEG).
  final compressed = compressImage(
    croppedBytes,
    maxDimension: _plateMaxDimension,
    maxBytes: _plateTargetBytes,
    initialQuality: 70,
    minQuality: 10,
  );
  if (compressed == null || compressed.length > _plateHardApiBytes) {
    if (context.mounted) {
      showDesignToast(
        context,
        'Foto konnte nicht stark genug komprimiert werden. Bitte enger einpassen.',
        tone: DesignToastTone.warning,
      );
    }
    return false;
  }
  if (!context.mounted) return false;

  // 4) Einmaliger GPS-Einrichtungs-Dialog + OCR-Verfügbarkeit prüfen.
  LicensePlateSettings settings;
  try {
    settings = await service.getSettings();
  } catch (_) {
    settings = const LicensePlateSettings(
      gpsMode: LicensePlateGpsMode.approx,
      gpsVisibility: LicensePlateGpsVisibility.all,
      onboardingCompleted: false,
      ocrAvailable: false,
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
    settings = LicensePlateSettings(
      gpsMode: chosen.gpsMode,
      gpsVisibility: chosen.gpsVisibility,
      onboardingCompleted: chosen.onboardingCompleted,
      displayMode: chosen.displayMode,
      notificationMode: chosen.notificationMode,
      defaultTab: chosen.defaultTab,
      defaultCollectionView: chosen.defaultCollectionView,
      notificationOnboardingCompleted: chosen.notificationOnboardingCompleted,
      ocrAvailable: settings.ocrAvailable,
    );
  } else if (!settings.notificationOnboardingCompleted) {
    final chosen = await showLicensePlateGpsSettingsSheet(
      context,
      initial: settings,
      notificationOnly: true,
    );
    if (chosen == null || !context.mounted) return false;
    settings = LicensePlateSettings(
      gpsMode: chosen.gpsMode,
      gpsVisibility: chosen.gpsVisibility,
      onboardingCompleted: chosen.onboardingCompleted,
      displayMode: chosen.displayMode,
      notificationMode: chosen.notificationMode,
      defaultTab: chosen.defaultTab,
      defaultCollectionView: chosen.defaultCollectionView,
      notificationOnboardingCompleted: chosen.notificationOnboardingCompleted,
      ocrAvailable: settings.ocrAvailable,
    );
  }

  // 5) Kennzeichen auswählen (kompletter Katalog, Foto bleibt angeheftet,
  //    bereits gesammelte klar markiert, OCR nur auf Knopfdruck).
  var plate = preselectedPlate;
  if (plate == null) {
    var allItems = catalog ?? const <LicensePlateCatalogItem>[];
    if (allItems.isEmpty) {
      try {
        final loaded = await service.listCatalog(country: countryCode);
        allItems = loaded.items;
      } catch (_) {
        if (context.mounted) {
          showDesignToast(
            context,
            'Kennzeichen-Katalog konnte nicht geladen werden.',
            tone: DesignToastTone.danger,
          );
        }
        return false;
      }
      if (!context.mounted) return false;
    }
    if (allItems.isEmpty) {
      showDesignToast(
        context,
        'Kein Kennzeichen-Katalog geladen.',
        tone: DesignToastTone.info,
      );
      return false;
    }
    final picked = await _showPlatePickerSheet(
      context,
      items: allItems,
      photoBytes: compressed,
      ocrAvailable: settings.ocrAvailable,
      countryCode: countryCode,
    );
    if (picked == null || !context.mounted) return false;
    plate = LicensePlateMeta(
      id: picked.id,
      countryCode: picked.countryCode,
      code: picked.code,
      regionName: picked.regionName,
      originName: picked.originName,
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
  BuildContext context, {
  required List<LicensePlateCatalogItem> items,
  required Uint8List photoBytes,
  required bool ocrAvailable,
  required String countryCode,
}) {
  return showDesignSheet<LicensePlateCatalogItem>(
    context: context,
    child: _PlatePickerSheet(
      items: items,
      photoBytes: photoBytes,
      ocrAvailable: ocrAvailable,
      countryCode: countryCode,
    ),
  );
}

class _PlatePickerSheet extends StatefulWidget {
  const _PlatePickerSheet({
    required this.items,
    required this.photoBytes,
    required this.ocrAvailable,
    required this.countryCode,
  });

  final List<LicensePlateCatalogItem> items;
  final Uint8List photoBytes;
  final bool ocrAvailable;
  final String countryCode;

  @override
  State<_PlatePickerSheet> createState() => _PlatePickerSheetState();
}

class _PlatePickerSheetState extends State<_PlatePickerSheet> {
  final TextEditingController _query = TextEditingController();
  bool _photoExpanded = false;
  bool _ocrLoading = false;
  LicensePlateOcrResult? _ocrResult;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _runOcr() async {
    if (_ocrLoading) return;
    setState(() => _ocrLoading = true);
    try {
      final result = await AppScope.of(context).licensePlates.recognizePlate(
        photoBytes: widget.photoBytes,
        country: widget.countryCode,
      );
      if (!mounted) return;
      setState(() {
        _ocrResult = result;
        _ocrLoading = false;
      });
      if (result.candidates.isEmpty) {
        showDesignToast(
          context,
          'Kein Ortskürzel eindeutig erkannt – bitte manuell suchen.',
          tone: DesignToastTone.info,
        );
      }
    } catch (e, st) {
      developer.log(
        'OCR recognize failed',
        error: e,
        stackTrace: st,
        name: 'license_plates',
      );
      if (!mounted) return;
      setState(() => _ocrLoading = false);
      showDesignToast(
        context,
        'Erkennung derzeit nicht verfügbar.',
        tone: DesignToastTone.danger,
      );
    }
  }

  LicensePlateCatalogItem? _findItem(String plateId) {
    for (final item in widget.items) {
      if (item.id == plateId) return item;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final query = _query.text.trim();
    final filtered = filterAndSortLicensePlates(widget.items, query);
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight = MediaQuery.sizeOf(context).height - viewInsets;
    final openCount = widget.items.where((i) => !i.isCaughtByMe).length;
    final ocrCandidates =
        _ocrResult?.candidates ?? const <LicensePlateOcrCandidate>[];

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: SizedBox(
        height: (availableHeight * 0.80).clamp(320.0, 660.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const DesignText(
              'Kennzeichen auswählen',
              style: DesignTextStyle.subtitle,
            ),
            SizedBox(height: tokens.spaceSm),
            // Das fotografierte Kennzeichen bleibt dauerhaft sichtbar.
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
            if (widget.ocrAvailable) ...<Widget>[
              SizedBox(height: tokens.spaceSm),
              DesignButton(
                label: _ocrLoading ? 'Erkenne…' : 'Kürzel erkennen',
                icon: Icons.document_scanner_rounded,
                variant: DesignButtonVariant.outlined,
                loading: _ocrLoading,
                fullWidth: true,
                onPressed: _ocrLoading ? null : _runOcr,
              ),
              if (ocrCandidates.isNotEmpty) ...<Widget>[
                SizedBox(height: tokens.spaceSm),
                DesignText(
                  _ocrResult?.rawPlate != null
                      ? 'Vorschläge (erkannt: ${_ocrResult!.rawPlate}):'
                      : 'Vorschläge:',
                  style: DesignTextStyle.label,
                  color: tokens.primary,
                ),
                SizedBox(height: tokens.spaceXs),
                Wrap(
                  spacing: tokens.spaceXs,
                  runSpacing: tokens.spaceXs,
                  children: <Widget>[
                    for (final cand in ocrCandidates)
                      PressScale(
                        onTap: () {
                          final item = _findItem(cand.plateId);
                          if (item == null) return;
                          if (item.isCaughtByMe) {
                            showDesignToast(
                              context,
                              '${item.code} hast du bereits gesammelt.',
                              tone: DesignToastTone.info,
                            );
                            return;
                          }
                          Navigator.of(context).pop(item);
                        },
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                        child: DesignBadge(
                          label: cand.alreadyCaught
                              ? '${cand.code} (vorhanden)'
                              : cand.code,
                          color: cand.alreadyCaught
                              ? tokens.success
                              : tokens.primary,
                        ),
                      ),
                  ],
                ),
              ],
            ],
            SizedBox(height: tokens.spaceMd),
            DesignTextField(
              controller: _query,
              hint: 'Kürzel, Ort oder Altkennzeichen-Herkunft…',
              prefixIcon: Icons.search_rounded,
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              query.isEmpty
                  ? '${widget.items.length} Kennzeichen ($openCount offen)'
                  : '${filtered.length} Treffer (exakte Kürzel zuerst)',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceXs),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: DesignText(
                        'Kein passendes Kennzeichen gefunden.',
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
                        final alreadyCaught = item.isCaughtByMe;
                        final isExact =
                            query.isNotEmpty &&
                            item.code.toUpperCase() ==
                                query.toUpperCase().replaceAll(
                                  RegExp(r'\s+'),
                                  '',
                                );
                        return Opacity(
                          opacity: alreadyCaught ? 0.65 : 1.0,
                          child: DesignListTile(
                            padding: EdgeInsets.symmetric(
                              vertical: tokens.spaceSm,
                            ),
                            leading: LicensePlateMiniBadge(
                              code: item.code,
                              countryCode: item.countryCode,
                              caught: alreadyCaught,
                              width: 68,
                              height: 34,
                            ),
                            title: item.displayTitle,
                            subtitle: item.displaySubtitle,
                            trailing: alreadyCaught
                                ? DesignBadge(
                                    label: 'Gesammelt',
                                    color: tokens.success,
                                  )
                                : isExact
                                ? DesignBadge(
                                    label: 'Exakt',
                                    color: tokens.primary,
                                  )
                                : null,
                            onTap: () {
                              if (alreadyCaught) {
                                showDesignToast(
                                  ctx,
                                  '${item.code} ist bereits in deiner Sammlung.',
                                  tone: DesignToastTone.info,
                                );
                                return;
                              }
                              Navigator.of(ctx).pop(item);
                            },
                          ),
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
        DesignText(plate.displayTitle, style: DesignTextStyle.subtitle),
        SizedBox(height: tokens.spaceXs),
        DesignText(
          plate.displaySubtitle,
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
