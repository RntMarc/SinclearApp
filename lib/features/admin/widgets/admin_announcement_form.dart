import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart' as app_date;
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/primitives/design_switch.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_date_time_field.dart';
import '../../../design/widgets/composite/design_picker_field.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../announcements/models/announcement.dart';
import '../admin_helpers.dart';
import 'admin_widgets.dart';

/// Öffnet das Anlegen-/Bearbeiten-Sheet einer Ankündigung.
///
/// Rückgabe `true`, wenn gespeichert oder gelöscht wurde (Aufrufer lädt neu).
Future<bool?> showAdminAnnouncementForm(
  BuildContext context, {
  Announcement? announcement,
}) {
  return showDesignSheet<bool>(
    context: context,
    child: AdminAnnouncementFormSheet(announcement: announcement),
  );
}

/// Formular für Admin-Ankündigungen (Titel, Text, Zeitfenster, Link).
class AdminAnnouncementFormSheet extends StatefulWidget {
  const AdminAnnouncementFormSheet({this.announcement, super.key});

  /// `null` = neu anlegen, sonst bearbeiten.
  final Announcement? announcement;

  @override
  State<AdminAnnouncementFormSheet> createState() =>
      _AdminAnnouncementFormSheetState();
}

class _AdminAnnouncementFormSheetState
    extends State<AdminAnnouncementFormSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _textController;
  late final TextEditingController _linkUrlController;
  late final TextEditingController _linkLabelController;

  late AnnouncementSeverity _severity;
  late bool _isActive;
  DateTime? _validFrom;
  DateTime? _validUntil;

  bool _busy = false;
  String? _error;
  bool _windowInitialized = false;

  bool get _isEditing => widget.announcement != null;

  @override
  void initState() {
    super.initState();
    final announcement = widget.announcement;
    _titleController = TextEditingController(text: announcement?.title ?? '');
    _textController = TextEditingController(text: announcement?.text ?? '');
    _linkUrlController = TextEditingController(
      text: announcement?.linkUrl ?? '',
    );
    _linkLabelController = TextEditingController(
      text: announcement?.linkLabel ?? '',
    );
    _severity = announcement?.severity ?? AnnouncementSeverity.info;
    _isActive = announcement?.isActive ?? true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_windowInitialized) return;
    _windowInitialized = true;
    // Zeitfenster in der effektiven Zeitzone als Wandzeit anzeigen (das
    // Formular sendet sie über wallTimeToInstant wieder als Instant).
    final timezone = AppScope.of(context).timeZones.effective;
    final announcement = widget.announcement;
    if (announcement?.validFrom != null) {
      _validFrom = app_date.instantToWallTime(
        announcement!.validFrom!,
        timezone,
      );
    }
    if (announcement?.validUntil != null) {
      _validUntil = app_date.instantToWallTime(
        announcement!.validUntil!,
        timezone,
      );
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _textController.dispose();
    _linkUrlController.dispose();
    _linkLabelController.dispose();
    super.dispose();
  }

  /// Prüft die Eingaben vor dem Request (die API prüft zusätzlich).
  String? _validate() {
    final title = _titleController.text.trim();
    final text = _textController.text.trim();
    final link = _linkUrlController.text.trim();
    if (title.isEmpty) return 'Bitte einen Titel angeben.';
    if (title.length > 120) {
      return 'Der Titel ist zu lang (max. 120 Zeichen).';
    }
    if (text.isEmpty) return 'Bitte einen Text angeben.';
    if (text.length > 2000) {
      return 'Der Text ist zu lang (max. 2000 Zeichen).';
    }
    if (link.isNotEmpty &&
        !(link.startsWith('/') && !link.startsWith('//')) &&
        !(link.startsWith('https://') && link.length > 8)) {
      return 'Der Link muss eine App-Route (/…) oder eine https://-URL sein.';
    }
    if (_linkLabelController.text.trim().length > 60) {
      return 'Das Link-Label ist zu lang (max. 60 Zeichen).';
    }
    final from = _validFrom;
    final until = _validUntil;
    if (from != null && until != null && !from.isBefore(until)) {
      return '„Gültig bis" muss nach „gültig ab" liegen.';
    }
    return null;
  }

  Future<void> _save() async {
    final validation = _validate();
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    final admin = AppScope.of(context).admin;
    final timezone = AppScope.of(context).timeZones.effective;
    final linkUrl = _linkUrlController.text.trim();
    final linkLabel = _linkLabelController.text.trim();

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await runAdminWrite(context, (token) {
        if (_isEditing) {
          return admin.updateAnnouncement(
            widget.announcement!.id,
            title: _titleController.text,
            text: _textController.text,
            severity: _severity,
            isActive: _isActive,
            timezone: timezone,
            linkUrl: linkUrl.isEmpty ? null : linkUrl,
            linkLabel: linkLabel.isEmpty ? null : linkLabel,
            validFrom: _validFrom,
            validUntil: _validUntil,
            stepUpToken: token,
          );
        }
        return admin.createAnnouncement(
          title: _titleController.text,
          text: _textController.text,
          severity: _severity,
          isActive: _isActive,
          timezone: timezone,
          linkUrl: linkUrl.isEmpty ? null : linkUrl,
          linkLabel: linkLabel.isEmpty ? null : linkLabel,
          validFrom: _validFrom,
          validUntil: _validUntil,
          stepUpToken: token,
        );
      });
      if (!mounted) return;
      if (result == null) {
        setState(() => _busy = false);
        return;
      }
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = adminErrorMessage(error);
      });
    }
  }

  Future<void> _delete() async {
    final announcement = widget.announcement;
    if (announcement == null) return;
    final tokens = DesignTheme.of(context);
    final confirmed = await showDesignSheet<bool>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DesignText(
            'Ankündigung löschen',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignText(
            '„${announcement.title}" wirklich löschen?',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceLg),
          Row(
            children: [
              Expanded(
                child: DesignButton(
                  variant: DesignButtonVariant.outlined,
                  label: 'Abbrechen',
                  onPressed: () => Navigator.pop(context, false),
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: DesignButton(
                  label: 'Löschen',
                  onPressed: () => Navigator.pop(context, true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final admin = AppScope.of(context).admin;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await runAdminWrite<bool>(context, (token) async {
        await admin.deleteAnnouncement(announcement.id, stepUpToken: token);
        return true;
      });
      if (!mounted) return;
      if (result == null) {
        setState(() => _busy = false);
        return;
      }
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = adminErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            _isEditing ? 'Ankündigung bearbeiten' : 'Neue Ankündigung',
            style: DesignTextStyle.title,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignTextField(
            hint: 'Titel (max. 120 Zeichen)',
            controller: _titleController,
            maxLength: 120,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            hint: 'Text (max. 2000 Zeichen)',
            controller: _textController,
            maxLines: 5,
            maxLength: 2000,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignPickerField(
            items: const [
              DesignPickerItem(value: 'info', label: 'Info'),
              DesignPickerItem(value: 'warning', label: 'Warnung'),
              DesignPickerItem(value: 'critical', label: 'Kritisch'),
            ],
            value: _severity.name,
            hint: 'Schweregrad',
            prefixIcon: Icons.flag_rounded,
            onChanged: (value) => setState(
              () => _severity = AnnouncementSeverity.values.firstWhere(
                (severity) => severity.name == value,
                orElse: () => AnnouncementSeverity.info,
              ),
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          _DateTimeRow(
            label: 'Gültig ab',
            value: _validFrom,
            onChanged: (value) => setState(() => _validFrom = value),
            onClear: () => setState(() => _validFrom = null),
          ),
          SizedBox(height: tokens.spaceSm),
          _DateTimeRow(
            label: 'Gültig bis',
            value: _validUntil,
            onChanged: (value) => setState(() => _validUntil = value),
            onClear: () => setState(() => _validUntil = null),
          ),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            hint: 'Link (optional): /route oder https://…',
            controller: _linkUrlController,
            maxLength: 500,
            prefixIcon: Icons.link_rounded,
          ),
          SizedBox(height: tokens.spaceSm),
          DesignTextField(
            hint: 'Link-Beschriftung (optional)',
            controller: _linkLabelController,
            maxLength: 60,
          ),
          SizedBox(height: tokens.spaceSm),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      'Aktiv',
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                      linkify: false,
                    ),
                    DesignText(
                      'Aktive Ankündigungen werden ab „gültig ab" einmalig an '
                      'alle Nutzer als Benachrichtigung zugestellt '
                      '(nicht abschaltbar).',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
              DesignSwitch(
                value: _isActive,
                semanticLabel: 'Ankündigung aktiv',
                onChanged: (value) => setState(() => _isActive = value),
              ),
            ],
          ),
          if (_error != null) ...[
            SizedBox(height: tokens.spaceMd),
            DesignText(
              _error!,
              style: DesignTextStyle.label,
              color: tokens.danger,
              linkify: false,
            ),
          ],
          SizedBox(height: tokens.spaceLg),
          DesignButton(
            fullWidth: true,
            label: _isEditing ? 'Speichern' : 'Ankündigung anlegen',
            icon: Icons.save_rounded,
            loading: _busy,
            onPressed: _busy ? null : _save,
          ),
          if (_isEditing) ...[
            SizedBox(height: tokens.spaceSm),
            DesignButton(
              fullWidth: true,
              variant: DesignButtonVariant.text,
              label: 'Ankündigung löschen',
              icon: Icons.delete_rounded,
              onPressed: _busy ? null : _delete,
            ),
          ],
        ],
      ),
    );
  }
}

/// Optionales Zeitfenster-Feld mit Löschmöglichkeit.
class _DateTimeRow extends StatelessWidget {
  const _DateTimeRow({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.onClear,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 82,
          child: DesignText(
            label,
            style: DesignTextStyle.label,
            color: tokens.textLow,
            linkify: false,
          ),
        ),
        Expanded(
          child: DesignDateTimeField(
            value: value,
            hint: 'Unbegrenzt',
            onChanged: onChanged,
          ),
        ),
        if (value != null) ...[
          SizedBox(width: tokens.spaceXs),
          DesignIconButton(icon: Icons.close_rounded, onPressed: onClear),
        ],
      ],
    );
  }
}
