import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/license_plate_models.dart';
import '../services/license_plate_capture_flow.dart';
import '../widgets/license_plate_badge.dart';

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
      showDesignToast(
        context,
        'Foto konnte nicht geladen werden.',
        tone: DesignToastTone.danger,
      );
    }
  }

  Future<void> _deleteOwnCatch(LicensePlateFinder mine) async {
    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: 'Fund löschen?',
      message:
          'Dein Foto und dein Fortschritt für dieses Kennzeichen werden '
          'gelöscht. Danach kannst du es erneut per Kamera erfassen.',
      cancelLabel: 'Abbrechen',
      confirmLabel: 'Löschen',
    );
    if (confirmed != true || !mounted) return;

    try {
      await AppScope.of(context).licensePlates.deleteCatch(mine.catchId);
      if (!mounted) return;
      _loadedPhotos.remove(mine.catchId);
      showDesignToast(context, 'Fund gelöscht.', tone: DesignToastTone.success);
      await _load();
    } catch (_) {
      if (!mounted) return;
      showDesignToast(
        context,
        'Fund konnte nicht gelöscht werden.',
        tone: DesignToastTone.danger,
      );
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
    final plateCode = _detail?.plate.code;

    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Zurück',
              semanticLabel: 'Zurück',
              onPressed: () => context.pop(),
            ),
            title: plateCode != null ? 'Kennzeichen $plateCode' : 'Kennzeichen',
          ),
          Expanded(
            child: _loading
                ? Center(child: DesignSpinner(color: tokens.primary))
                : _error != null || _detail == null
                ? Center(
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
                  )
                : _buildBody(context, _detail!),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, LicensePlateDetail detail) {
    final tokens = DesignTheme.of(context);
    final plate = detail.plate;
    final mine = detail.myCatch;

    return DesignRefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceXs,
          tokens.spaceLg,
          tokens.spaceXl,
        ),
        children: <Widget>[
          _PlateHeaderCard(plate: plate, caught: mine != null),
          SizedBox(height: tokens.spaceMd),
          if (mine == null)
            DesignCard(
              margin: EdgeInsets.zero,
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
              onTapUser: () => context.push(
                '/arcade/kennzeichensammler/spieler/${mine.user.id}',
              ),
            ),
          SizedBox(height: tokens.spaceLg),
          DesignText(
            'Community-Funde (${detail.finders.length})',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceSm),
          if (detail.finders.isEmpty)
            DesignText(
              'Noch niemand hat dieses Kennzeichen gefunden.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
            )
          else
            for (final (idx, finder) in detail.finders.indexed) ...<Widget>[
              if (idx > 0) SizedBox(height: tokens.spaceMd),
              _FinderCard(
                finder: finder,
                photo: _loadedPhotos[finder.catchId],
                loadingPhoto: _loadingPhotos.contains(finder.catchId),
                onLoadPhoto: () => _loadPhoto(finder.catchId),
                onReport: () => _reportCatch(finder),
                onTapUser: () => context.push(
                  '/arcade/kennzeichensammler/spieler/${finder.user.id}',
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class _PlateHeaderCard extends StatelessWidget {
  const _PlateHeaderCard({required this.plate, required this.caught});

  final LicensePlateMeta plate;
  final bool caught;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final displayMode =
        AppScope.of(
          context,
        ).licensePlates.settingsNotifier.value?.displayMode ??
        LicensePlateDisplayMode.districtFirst;
    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Center(
            child: LicensePlateLargeBadge(
              code: plate.code,
              countryCode: plate.countryCode,
              caught: caught,
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          DesignText(
            plate.titleFor(displayMode),
            style: DesignTextStyle.subtitle,
          ),
          if (plate.category == LicensePlateCategory.altkennzeichen &&
              plate.originName != null &&
              plate.originName!.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              'Heute zugehörig zu: ${plate.regionName}',
              style: DesignTextStyle.body,
              color: tokens.textLow,
            ),
          ] else if (plate.category == LicensePlateCategory.regular &&
              plate.originName != null &&
              plate.originName!.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              displayMode == LicensePlateDisplayMode.originFirst
                  ? 'Offizieller Kreis: ${plate.regionName}'
                  : 'Namensgebender Ort: ${plate.originName}',
              style: DesignTextStyle.body,
              color: tokens.textLow,
            ),
          ],
          SizedBox(height: tokens.spaceXs),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              DesignBadge(label: plate.subdivision, color: tokens.secondary),
              DesignBadge(
                label: plate.category.label,
                color: switch (plate.category) {
                  LicensePlateCategory.altkennzeichen => tokens.accentB,
                  LicensePlateCategory.special => tokens.accentA,
                  LicensePlateCategory.regular => tokens.primary,
                },
              ),
              if (plate.registeredVehicles != null)
                DesignBadge(
                  label: plate.rarity.label,
                  color: switch (plate.rarity) {
                    LicensePlateRarity.veryRare => tokens.accentA,
                    LicensePlateRarity.rare => tokens.warning,
                    LicensePlateRarity.uncommon => tokens.secondary,
                    LicensePlateRarity.common => tokens.primary,
                    LicensePlateRarity.veryCommon => tokens.success,
                    LicensePlateRarity.unknown => tokens.surfaceVariant,
                  },
                ),
            ],
          ),
          if (plate.registeredVehicles != null) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            DesignText(
              'Zulassungen im Bezirk (KBA FZ 1.1, ${plate.registeredVehiclesYear ?? 2024}): '
              '${formatVehicleCount(plate.registeredVehicles)}'
              '${plate.category == LicensePlateCategory.altkennzeichen ? ' (Bezirksgesamtwert, nicht je Altkennzeichen)' : ''}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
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
    required this.onTapUser,
    this.onDelete,
  });

  final String? title;
  final LicensePlateFinder finder;
  final LicensePlateCatchPhoto? photo;
  final bool loadingPhoto;
  final VoidCallback onLoadPhoto;
  final VoidCallback onReport;
  final VoidCallback onTapUser;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final caughtInstant = parseApiInstant(finder.caughtAt);
    final formattedTime =
        '${formatDateTimeInZone(caughtInstant, finder.timezone)} (${finder.timezone})';

    return DesignCard(
      margin: EdgeInsets.zero,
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
              Expanded(
                child: PressScale(
                  onTap: onTapUser,
                  borderRadius: BorderRadius.circular(tokens.radiusSm),
                  child: Row(
                    children: <Widget>[
                      DesignAvatar(
                        imageUrl: finder.user.image,
                        name: finder.user.displayName,
                        size: 36,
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
                              linkify: false,
                            ),
                            DesignText(
                              formattedTime,
                              style: DesignTextStyle.label,
                              color: tokens.textLow,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              DesignIconButton(
                icon: Icons.flag_rounded,
                tooltip: 'Melden / Anfrage',
                semanticLabel: 'Melden / Anfrage',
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
            Container(
              width: double.infinity,
              height: 180,
              decoration: BoxDecoration(
                color: tokens.surfaceVariant,
                borderRadius: BorderRadius.circular(tokens.radiusSm),
                border: Border.all(color: tokens.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.memory(photo!.bytes, fit: BoxFit.contain),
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
