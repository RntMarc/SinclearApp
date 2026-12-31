import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_checkbox.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../license_plates/models/license_plate_models.dart';
import '../../license_plates/widgets/license_plate_badge.dart';

/// Einstellungsseite für das Flutter-native Spiel **Kennzeichensammler**.
///
/// Erreichbar über `/einstellungen/kennzeichensammler` und per direkter
/// Verknüpfung oben im Kennzeichensammler-Screen.
class LicensePlateSettingsScreen extends StatefulWidget {
  const LicensePlateSettingsScreen({super.key});

  @override
  State<LicensePlateSettingsScreen> createState() =>
      _LicensePlateSettingsScreenState();
}

class _LicensePlateSettingsScreenState
    extends State<LicensePlateSettingsScreen> {
  bool _loading = true;
  bool _saving = false;
  bool _loadedOnce = false;
  String? _error;

  LicensePlateGpsMode _gpsMode = LicensePlateGpsMode.approx;
  LicensePlateGpsVisibility _gpsVisibility = LicensePlateGpsVisibility.all;
  LicensePlateDisplayMode _displayMode = LicensePlateDisplayMode.districtFirst;
  LicensePlateNotificationMode _notificationMode =
      LicensePlateNotificationMode.disabled;
  LicensePlateDefaultTab _defaultTab = LicensePlateDefaultTab.overview;
  LicensePlateDefaultCollectionView _defaultCollectionView =
      LicensePlateDefaultCollectionView.all;
  bool _applyToExisting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loadedOnce) {
      _loadedOnce = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await AppScope.of(context).licensePlates.getSettings();
      if (!mounted) return;
      setState(() {
        _gpsMode = s.gpsMode;
        _gpsVisibility = s.gpsVisibility;
        _displayMode = s.displayMode;
        _notificationMode = s.notificationMode;
        _defaultTab = s.defaultTab;
        _defaultCollectionView = s.defaultCollectionView;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Einstellungen konnten nicht geladen werden.';
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final apply = _applyToExisting && _gpsMode != LicensePlateGpsMode.exact
          ? _gpsMode.apiValue
          : 'keep';
      await AppScope.of(context).licensePlates.updateSettings(
        gpsMode: _gpsMode,
        gpsVisibility: _gpsVisibility,
        displayMode: _displayMode,
        notificationMode: _notificationMode,
        defaultTab: _defaultTab,
        defaultCollectionView: _defaultCollectionView,
        onboardingCompleted: true,
        notificationOnboardingCompleted: true,
        applyToExisting: apply,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _applyToExisting = false;
      });
      showDesignToast(
        context,
        'Einstellungen gespeichert.',
        tone: DesignToastTone.success,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showDesignToast(
        context,
        'Einstellungen konnten nicht gespeichert werden.',
        tone: DesignToastTone.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final previewTitle = formatPlateDisplayTitle(
      regionName: 'Ostalbkreis',
      originName: 'Aalen',
      category: LicensePlateCategory.regular,
      displayMode: _displayMode,
    );
    final previewSubtitle = formatPlateDisplaySubtitle(
      regionName: 'Ostalbkreis',
      originName: 'Aalen',
      subdivision: 'Baden-Württemberg',
      category: LicensePlateCategory.regular,
      displayMode: _displayMode,
    );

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
            title: 'Kennzeichensammler',
          ),
          Expanded(
            child: _loading
                ? Center(child: DesignSpinner(color: tokens.primary))
                : _error != null
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.spaceXl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          DesignText(_error!, textAlign: TextAlign.center),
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
                : ListView(
                    padding: EdgeInsets.fromLTRB(
                      tokens.spaceLg,
                      tokens.spaceSm,
                      tokens.spaceLg,
                      tokens.spaceXl,
                    ),
                    children: <Widget>[
                      DesignCard(
                        margin: EdgeInsets.zero,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const DesignText(
                              'Anzeige regulärer Kennzeichen',
                              style: DesignTextStyle.subtitle,
                            ),
                            SizedBox(height: tokens.spaceXs),
                            DesignText(
                              'Lege fest, ob bei regulären Kennzeichen mit '
                              'abweichendem Ortsnamen zuerst der offizielle '
                              'Kreis oder der namensgebende Ort groß angezeigt '
                              'wird. Altkennzeichen zeigen immer ihren '
                              'eigentlichen Ort zuerst.',
                              style: DesignTextStyle.label,
                              color: tokens.textLow,
                            ),
                            SizedBox(height: tokens.spaceMd),
                            Wrap(
                              spacing: tokens.spaceSm,
                              runSpacing: tokens.spaceSm,
                              children: <Widget>[
                                for (final mode
                                    in LicensePlateDisplayMode.values)
                                  DesignChip(
                                    label: mode.label,
                                    selected: _displayMode == mode,
                                    onTap: () =>
                                        setState(() => _displayMode = mode),
                                  ),
                              ],
                            ),
                            SizedBox(height: tokens.spaceMd),
                            Container(
                              padding: EdgeInsets.all(tokens.spaceSm),
                              decoration: BoxDecoration(
                                color: tokens.surfaceVariant,
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusSm,
                                ),
                              ),
                              child: Row(
                                children: <Widget>[
                                  const LicensePlateMiniBadge(
                                    code: 'AA',
                                    countryCode: 'DE',
                                    caught: true,
                                  ),
                                  SizedBox(width: tokens.spaceMd),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        DesignText(
                                          previewTitle,
                                          style: DesignTextStyle.body,
                                        ),
                                        DesignText(
                                          previewSubtitle,
                                          style: DesignTextStyle.label,
                                          color: tokens.textLow,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: tokens.spaceMd),
                      DesignCard(
                        margin: EdgeInsets.zero,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const DesignText(
                              'Benachrichtigungen',
                              style: DesignTextStyle.subtitle,
                            ),
                            SizedBox(height: tokens.spaceXs),
                            DesignText(
                              'Erhalte optional eine Benachrichtigung, wenn '
                              'andere Spieler neue Kennzeichen sammeln. '
                              '„Tageszusammenfassung“ wird abends ab 21:00 Uhr '
                              'gebündelt verschickt.',
                              style: DesignTextStyle.label,
                              color: tokens.textLow,
                            ),
                            SizedBox(height: tokens.spaceMd),
                            Wrap(
                              spacing: tokens.spaceSm,
                              runSpacing: tokens.spaceSm,
                              children: <Widget>[
                                for (final mode
                                    in LicensePlateNotificationMode.values)
                                  DesignChip(
                                    label: mode.label,
                                    selected: _notificationMode == mode,
                                    onTap: () => setState(
                                      () => _notificationMode = mode,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: tokens.spaceMd),
                      DesignCard(
                        margin: EdgeInsets.zero,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const DesignText(
                              'Standardansichten',
                              style: DesignTextStyle.subtitle,
                            ),
                            SizedBox(height: tokens.spaceMd),
                            const DesignText(
                              'Start-Tab im Spiel',
                              style: DesignTextStyle.label,
                            ),
                            SizedBox(height: tokens.spaceXs),
                            Wrap(
                              spacing: tokens.spaceSm,
                              runSpacing: tokens.spaceSm,
                              children: <Widget>[
                                for (final tab in LicensePlateDefaultTab.values)
                                  DesignChip(
                                    label: tab.label,
                                    selected: _defaultTab == tab,
                                    onTap: () =>
                                        setState(() => _defaultTab = tab),
                                  ),
                              ],
                            ),
                            SizedBox(height: tokens.spaceMd),
                            const DesignText(
                              'Standard in der Sammlung',
                              style: DesignTextStyle.label,
                            ),
                            SizedBox(height: tokens.spaceXs),
                            Wrap(
                              spacing: tokens.spaceSm,
                              runSpacing: tokens.spaceSm,
                              children: <Widget>[
                                for (final view
                                    in LicensePlateDefaultCollectionView.values)
                                  DesignChip(
                                    label: view.label,
                                    selected: _defaultCollectionView == view,
                                    onTap: () => setState(
                                      () => _defaultCollectionView = view,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: tokens.spaceMd),
                      DesignCard(
                        margin: EdgeInsets.zero,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const DesignText(
                              'GPS & Sichtbarkeit',
                              style: DesignTextStyle.subtitle,
                            ),
                            SizedBox(height: tokens.spaceXs),
                            DesignText(
                              'Lege fest, wie genau Fundorte gespeichert werden '
                              'und wer deine Pins auf der Karte sieht.',
                              style: DesignTextStyle.label,
                              color: tokens.textLow,
                            ),
                            SizedBox(height: tokens.spaceMd),
                            const DesignText(
                              'Genauigkeit',
                              style: DesignTextStyle.label,
                            ),
                            SizedBox(height: tokens.spaceXs),
                            Wrap(
                              spacing: tokens.spaceSm,
                              runSpacing: tokens.spaceSm,
                              children: <Widget>[
                                for (final mode in LicensePlateGpsMode.values)
                                  DesignChip(
                                    label: mode.label,
                                    selected: _gpsMode == mode,
                                    onTap: () =>
                                        setState(() => _gpsMode = mode),
                                  ),
                              ],
                            ),
                            SizedBox(height: tokens.spaceMd),
                            const DesignText(
                              'Wer sieht meine Pins?',
                              style: DesignTextStyle.label,
                            ),
                            SizedBox(height: tokens.spaceXs),
                            Wrap(
                              spacing: tokens.spaceSm,
                              runSpacing: tokens.spaceSm,
                              children: <Widget>[
                                for (final vis
                                    in LicensePlateGpsVisibility.values)
                                  DesignChip(
                                    label: vis.label,
                                    selected: _gpsVisibility == vis,
                                    onTap: () =>
                                        setState(() => _gpsVisibility = vis),
                                  ),
                              ],
                            ),
                            if (_gpsMode !=
                                LicensePlateGpsMode.exact) ...<Widget>[
                              SizedBox(height: tokens.spaceMd),
                              PressScale(
                                onTap: () => setState(
                                  () => _applyToExisting = !_applyToExisting,
                                ),
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusSm,
                                ),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    vertical: tokens.spaceXs,
                                  ),
                                  child: Row(
                                    children: <Widget>[
                                      DesignCheckbox(
                                        value: _applyToExisting,
                                        onChanged: (v) => setState(
                                          () => _applyToExisting = v,
                                        ),
                                        semanticLabel:
                                            'Auf bestehende Funde anwenden',
                                      ),
                                      SizedBox(width: tokens.spaceSm),
                                      Expanded(
                                        child: DesignText(
                                          _gpsMode == LicensePlateGpsMode.none
                                              ? 'Koordinaten auch aus bestehenden Funden löschen'
                                              : 'Bestehende exakte Funde auf ~1 km vergröbern',
                                          style: DesignTextStyle.body,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      SizedBox(height: tokens.spaceLg),
                      DesignButton(
                        label: 'Speichern',
                        loading: _saving,
                        fullWidth: true,
                        onPressed: _saving ? null : _save,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
