import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_checkbox.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/license_plate_models.dart';

/// Öffnet den Einstellungs- bzw. Ersteinrichtungs-Dialog für GPS-Genauigkeit
/// und Sichtbarkeit. Liefert die gespeicherten Einstellungen oder `null` bei
/// Abbruch.
Future<LicensePlateSettings?> showLicensePlateGpsSettingsSheet(
  BuildContext context, {
  required LicensePlateSettings initial,
  bool isOnboarding = false,
  bool notificationOnly = false,
}) {
  return showDesignSheet<LicensePlateSettings>(
    context: context,
    child: _LicensePlateGpsSettingsSheet(
      initial: initial,
      isOnboarding: isOnboarding,
      notificationOnly: notificationOnly,
    ),
  );
}

class _LicensePlateGpsSettingsSheet extends StatefulWidget {
  const _LicensePlateGpsSettingsSheet({
    required this.initial,
    required this.isOnboarding,
    required this.notificationOnly,
  });

  final LicensePlateSettings initial;
  final bool isOnboarding;
  final bool notificationOnly;

  @override
  State<_LicensePlateGpsSettingsSheet> createState() =>
      _LicensePlateGpsSettingsSheetState();
}

class _LicensePlateGpsSettingsSheetState
    extends State<_LicensePlateGpsSettingsSheet> {
  late LicensePlateGpsMode _mode;
  late LicensePlateGpsVisibility _visibility;
  late LicensePlateNotificationMode _notificationMode;
  bool _applyToExisting = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initial.gpsMode;
    _visibility = widget.initial.gpsVisibility;
    _notificationMode = widget.initial.notificationMode;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final apply =
          !widget.notificationOnly &&
              _applyToExisting &&
              _mode != LicensePlateGpsMode.exact
          ? _mode.apiValue
          : 'keep';
      final updated = await AppScope.of(context).licensePlates.updateSettings(
        gpsMode: widget.notificationOnly ? null : _mode,
        gpsVisibility: widget.notificationOnly ? null : _visibility,
        notificationMode: _notificationMode,
        onboardingCompleted: true,
        notificationOnboardingCompleted: true,
        applyToExisting: apply,
      );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } catch (_) {
      if (!mounted) return;
      showDesignToast(
        context,
        'Einstellungen konnten nicht gespeichert werden.',
        tone: DesignToastTone.danger,
      );
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final canRetroApply =
        !widget.isOnboarding &&
        !widget.notificationOnly &&
        _mode != LicensePlateGpsMode.exact;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        DesignText(
          widget.notificationOnly
              ? 'Benachrichtigungen für Kennzeichen'
              : widget.isOnboarding
              ? 'Standort & Benachrichtigungen einrichten'
              : 'GPS & Sichtbarkeit',
          style: DesignTextStyle.subtitle,
        ),
        SizedBox(height: tokens.spaceXs),
        DesignText(
          widget.notificationOnly
              ? 'Möchtest du informiert werden, wenn andere Spieler neue '
                    'Kennzeichen sammeln? Standardmäßig ist dies deaktiviert.'
              : 'Lege fest, wie genau dein Fundort gespeichert wird und ob du '
                    'über Funde anderer informiert werden möchtest.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
        if (!widget.notificationOnly) ...<Widget>[
          SizedBox(height: tokens.spaceLg),
          const DesignText('Genauigkeit', style: DesignTextStyle.label),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceSm,
            children: <Widget>[
              for (final mode in LicensePlateGpsMode.values)
                DesignChip(
                  label: mode.label,
                  selected: _mode == mode,
                  onTap: () => setState(() => _mode = mode),
                ),
            ],
          ),
          SizedBox(height: tokens.spaceLg),
          const DesignText(
            'Wer sieht meine Pins?',
            style: DesignTextStyle.label,
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceSm,
            children: <Widget>[
              for (final vis in LicensePlateGpsVisibility.values)
                DesignChip(
                  label: vis.label,
                  selected: _visibility == vis,
                  onTap: () => setState(() => _visibility = vis),
                ),
            ],
          ),
        ],
        if (widget.isOnboarding || widget.notificationOnly) ...<Widget>[
          SizedBox(height: tokens.spaceLg),
          const DesignText(
            'Benachrichtigungen bei Funden anderer',
            style: DesignTextStyle.label,
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceSm,
            children: <Widget>[
              for (final notif in LicensePlateNotificationMode.values)
                DesignChip(
                  label: notif.label,
                  selected: _notificationMode == notif,
                  onTap: () => setState(() => _notificationMode = notif),
                ),
            ],
          ),
        ],
        if (canRetroApply) ...<Widget>[
          SizedBox(height: tokens.spaceMd),
          PressScale(
            onTap: () => setState(() => _applyToExisting = !_applyToExisting),
            borderRadius: BorderRadius.circular(tokens.radiusSm),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
              child: Row(
                children: <Widget>[
                  DesignCheckbox(
                    value: _applyToExisting,
                    onChanged: (v) => setState(() => _applyToExisting = v),
                    semanticLabel: 'Auf bestehende Funde anwenden',
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: DesignText(
                      _mode == LicensePlateGpsMode.none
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
        SizedBox(height: tokens.spaceLg),
        Row(
          children: <Widget>[
            Expanded(
              child: DesignButton(
                label: 'Abbrechen',
                variant: DesignButtonVariant.outlined,
                fullWidth: true,
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: DesignButton(
                label: (widget.isOnboarding || widget.notificationOnly)
                    ? 'Weiter'
                    : 'Speichern',
                loading: _saving,
                fullWidth: true,
                onPressed: _saving ? null : _save,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
