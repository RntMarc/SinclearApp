import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/license_plate_models.dart';
import '../services/license_plate_capture_flow.dart';

/// Detailansicht eines einzelnen Kennzeichens inkl. eigenem Status und
/// Community-Finder-Liste. Beweisfotos werden ausschließlich auf Klick geladen.
class LicensePlateDetailScreen extends StatefulWidget {
  const LicensePlateDetailScreen({super.key, required this.plateId});

  final String plateId;

  @override
  State<LicensePlateDetailScreen> createState() =>
      _LicensePlateDetailScreenState();
}

class _LicensePlateDetailScreenState extends State<LicensePlateDetailScreen> {
  LicensePlateDetail? _detail;
  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;

  final Map<String, LicensePlateCatchPhoto> _loadedPhotos =
      <String, LicensePlateCatchPhoto>{};
  final Set<String> _loadingPhotos = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await AppScope.of(
        context,
      ).licensePlates.getPlateDetail(widget.plateId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load license plate detail',
        error: e,
        stackTrace: st,
        name: 'license_plates',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Kennzeichen konnte nicht geladen werden.';
      });
    }
  }

  Future<void> _capture() async {
    final plate = _detail?.plate;
    if (plate == null) return;
    final saved = await captureLicensePlate(context, preselectedPlate: plate);
    if (saved && mounted) {
      await _load();
    }
  }

  Future<void> _loadPhoto(String catchId) async {
    if (_loadingPhotos.contains(catchId)) return;
    setState(() => _loadingPhotos.add(catchId));
    try {
      final photo = await AppScope.of(
        context,
      ).licensePlates.getCatchPhoto(catchId);
      if (!mounted) return;
      setState(() {
        _loadedPhotos[catchId] = photo;
        _loadingPhotos.remove(catchId);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingPhotos.remove(catchId));
      showDesignToast(context, 'Foto konnte nicht geladen werden.');
    }
  }

  Future<void> _deleteOwnCatch(LicensePlateFinder mine) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Fund löschen?'),
        content: const Text(
          'Dein Foto und dein Fortschritt für dieses Kennzeichen werden '
          'gelöscht. Danach kannst du es erneut per Kamera erfassen.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await AppScope.of(context).licensePlates.deleteCatch(mine.catchId);
      if (!mounted) return;
      _loadedPhotos.remove(mine.catchId);
      showDesignToast(context, 'Fund gelöscht.');
      await _load();
    } catch (_) {
      if (!mounted) return;
      showDesignToast(context, 'Fund konnte nicht gelöscht werden.');
    }
  }

  Future<void> _reportCatch(LicensePlateFinder finder) async {
    final plate = _detail?.plate;
    if (plate == null) return;
    await showModerationRequestSheet(
      context,
      objectType: ModerationObjectType.licensePlateEntry,
      objectId: finder.catchId,
      objectName: '${plate.code} (${finder.user.displayName})',
      isOwn: finder.isOwn,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    if (_loading) {
      return DesignSurface(
        child: Center(child: DesignSpinner(color: tokens.primary)),
      );
    }

    if (_error != null || _detail == null) {
      return DesignSurface(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(tokens.spaceXl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DesignText(
                  _error ?? 'Kennzeichen nicht gefunden.',
                  style: DesignTextStyle.body,
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: tokens.spaceMd),
                DesignButton(
                  label: 'Erneut versuchen',
                  variant: DesignButtonVariant.outlined,
                  onPressed: _load,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final detail = _detail!;
    final plate = detail.plate;
    final mine = detail.myCatch;

    return DesignSurface(
      child: DesignRefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.only(bottom: tokens.spaceXl),
          children: <Widget>[
            _PlateHeaderCard(plate: plate),
            if (mine == null)
              DesignCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const DesignText(
                      'Noch nicht gesammelt',
                      style: DesignTextStyle.subtitle,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      'Fotografiere das Ortskennzeichen direkt mit der Kamera '
                      'und schneide es zu.',
                      style: DesignTextStyle.body,
                      color: tokens.textLow,
                    ),
                    SizedBox(height: tokens.spaceMd),
                    DesignButton(
                      label: 'Mit Kamera erfassen',
                      icon: Icons.camera_alt_rounded,
                      fullWidth: true,
                      onPressed: _capture,
                    ),
                  ],
                ),
              )
            else
              _FinderCard(
                title: 'Dein Fund',
                finder: mine,
                photo: _loadedPhotos[mine.catchId],
                loadingPhoto: _loadingPhotos.contains(mine.catchId),
                onLoadPhoto: () => _loadPhoto(mine.catchId),
                onReport: () => _reportCatch(mine),
                onDelete: () => _deleteOwnCatch(mine),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.spaceLg,
                tokens.spaceLg,
                tokens.spaceLg,
                tokens.spaceSm,
              ),
              child: DesignText(
                'Community-Funde (${detail.finders.length})',
                style: DesignTextStyle.subtitle,
              ),
            ),
            if (detail.finders.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                child: DesignText(
                  'Noch niemand hat dieses Kennzeichen gefunden.',
                  style: DesignTextStyle.body,
                  color: tokens.textLow,
                ),
              )
            else
              for (final finder in detail.finders)
                _FinderCard(
                  finder: finder,
                  photo: _loadedPhotos[finder.catchId],
                  loadingPhoto: _loadingPhotos.contains(finder.catchId),
                  onLoadPhoto: () => _loadPhoto(finder.catchId),
                  onReport: () => _reportCatch(finder),
                ),
          ],
        ),
      ),
    );
  }
}

class _PlateHeaderCard extends StatelessWidget {
  const _PlateHeaderCard({required this.plate});

  final LicensePlateMeta plate;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Center(
            child: Container(
              height: 58,
              constraints: const BoxConstraints(minWidth: 168),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.black87, width: 2.5),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 28,
                    height: double.infinity,
                    decoration: const BoxDecoration(
                      color: Color(0xFF003399),
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(5),
                        bottomLeft: Radius.circular(5),
                      ),
                    ),
                    alignment: Alignment.bottomCenter,
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      plate.countryCode,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Text(
                      plate.code,
                      style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.w800,
                        fontSize: 30,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          DesignText(plate.regionName, style: DesignTextStyle.subtitle),
          SizedBox(height: tokens.spaceXs),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              DesignBadge(label: plate.subdivision, color: tokens.secondary),
              DesignBadge(
                label: plate.category.label,
                color: plate.category == LicensePlateCategory.altkennzeichen
                    ? tokens.accentB
                    : tokens.primary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FinderCard extends StatelessWidget {
  const _FinderCard({
    this.title,
    required this.finder,
    required this.photo,
    required this.loadingPhoto,
    required this.onLoadPhoto,
    required this.onReport,
    this.onDelete,
  });

  final String? title;
  final LicensePlateFinder finder;
  final LicensePlateCatchPhoto? photo;
  final bool loadingPhoto;
  final VoidCallback onLoadPhoto;
  final VoidCallback onReport;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final caughtInstant = parseApiInstant(finder.caughtAt);
    final formattedTime =
        '${formatDateTimeInZone(caughtInstant, finder.timezone)} (${finder.timezone})';

    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (title != null) ...<Widget>[
            DesignText(
              title!,
              style: DesignTextStyle.label,
              color: tokens.primary,
            ),
            SizedBox(height: tokens.spaceXs),
          ],
          Row(
            children: <Widget>[
              DesignAvatar(
                imageUrl: finder.user.image,
                name: finder.user.displayName,
                size: 32,
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(
                      finder.isOwn
                          ? '${finder.user.displayName} (Du)'
                          : finder.user.displayName,
                      style: DesignTextStyle.body,
                    ),
                    DesignText(
                      formattedTime,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.flag_rounded, color: tokens.textLow),
                tooltip: 'Melden / Anfrage',
                onPressed: onReport,
              ),
            ],
          ),
          if (finder.hasCoordinates) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              'GPS: ${finder.gpsPrecision.label} '
              '(${finder.latitude!.toStringAsFixed(finder.gpsPrecision == LicensePlateGpsMode.approx ? 2 : 5)}, '
              '${finder.longitude!.toStringAsFixed(finder.gpsPrecision == LicensePlateGpsMode.approx ? 2 : 5)})',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          SizedBox(height: tokens.spaceSm),
          if (photo != null) ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(
                photo!.bytes,
                height: 180,
                width: double.infinity,
                fit: BoxFit.contain,
              ),
            ),
            SizedBox(height: tokens.spaceXs),
            DesignText(
              '${photo!.width}×${photo!.height} px · '
              '${(photo!.sizeBytes / 1024).toStringAsFixed(1).replaceAll('.', ',')} KB',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ] else
            DesignButton(
              label: 'Foto laden',
              icon: Icons.image_rounded,
              variant: DesignButtonVariant.outlined,
              loading: loadingPhoto,
              onPressed: loadingPhoto ? null : onLoadPhoto,
            ),
          if (onDelete != null) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            DesignButton(
              label: 'Fund löschen',
              icon: Icons.delete_outline_rounded,
              variant: DesignButtonVariant.outlined,
              onPressed: onDelete,
            ),
          ],
        ],
      ),
    );
  }
}
