import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../services/travel_service.dart';
import '../travel_error_messages.dart';
import 'qr_scanner_page.dart';

/// Öffnet das Formular zum Hinzufügen eines persönlichen Tickets.
Future<bool?> showTicketFormSheet({
  required BuildContext context,
  required TravelService service,
  String? tripId,
  String? eventId,
}) {
  return showDesignSheet<bool>(
    context: context,
    child: _TicketFormSheet(service: service, tripId: tripId, eventId: eventId),
  );
}

class _TicketFormSheet extends StatefulWidget {
  final TravelService service;
  final String? tripId;
  final String? eventId;

  const _TicketFormSheet({required this.service, this.tripId, this.eventId});

  @override
  State<_TicketFormSheet> createState() => _TicketFormSheetState();
}

class _TicketFormSheetState extends State<_TicketFormSheet> {
  final _titleController = TextEditingController();
  final _qrController = TextEditingController();
  Uint8List? _imageBytes;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_onTextChanged);
    _qrController.addListener(_onTextChanged);
  }

  void _onTextChanged() => setState(() {});

  @override
  void dispose() {
    _titleController.removeListener(_onTextChanged);
    _qrController.removeListener(_onTextChanged);
    _titleController.dispose();
    _qrController.dispose();
    super.dispose();
  }

  Future<void> _scanQr() async {
    final result = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<String>(MaterialPageRoute(builder: (_) => const QrScannerPage()));
    if (result != null && mounted) {
      setState(() => _qrController.text = result);
    }
  }

  Future<void> _pickImage() async {
    final tokens = DesignTheme.of(context);
    final source = await showDesignDialog<ImageSource>(
      context: context,
      title: 'Bild auswählen',
      actions: <Widget>[
        Expanded(
          child: DesignButton(
            label: 'Kamera',
            variant: DesignButtonVariant.outlined,
            onPressed: () => Navigator.pop(context, ImageSource.camera),
          ),
        ),
        SizedBox(width: tokens.spaceSm),
        Expanded(
          child: DesignButton(
            label: 'Galerie',
            onPressed: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ),
      ],
    );
    if (source == null || !mounted) return;

    try {
      final picker = ImagePicker();
      final photo = await picker.pickImage(source: source, maxWidth: 1024);
      if (photo == null) return;
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      setState(() => _imageBytes = bytes);
    } catch (e, st) {
      developer.log('Pick ticket image failed', error: e, stackTrace: st);
      if (!mounted) return;
      showDesignToast(
        context,
        source == ImageSource.camera
            ? 'Kamera nicht verfügbar.'
            : 'Bild konnte nicht geladen werden.',
      );
    }
  }

  bool get _hasContent =>
      _titleController.text.trim().isNotEmpty ||
      _qrController.text.trim().isNotEmpty ||
      _imageBytes != null;

  Future<void> _save() async {
    if (!_hasContent || _saving) return;
    setState(() => _saving = true);
    try {
      final title = _titleController.text.trim();
      final qr = _qrController.text.trim();
      await widget.service.createUserTicket(
        title: title.isNotEmpty ? title : null,
        qrcode: qr.isNotEmpty ? qr : null,
        image: _imageBytes != null ? base64Encode(_imageBytes!) : null,
        tripId: widget.tripId,
        eventId: widget.eventId,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      developer.log('Create ticket failed', error: e);
      if (!mounted) return;
      setState(() => _saving = false);
      showDesignToast(context, travelErrorMessage(e));
    } catch (e, st) {
      developer.log('Create ticket failed', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() => _saving = false);
      showDesignToast(context, describeApiError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: DesignText(
                  'Ticket hinzufügen',
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                ),
              ),
              DesignIconButton(
                icon: Icons.close_rounded,
                semanticLabel: 'Schließen',
                tooltip: 'Schließen',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceLg),
          DesignTextField(
            controller: _titleController,
            label: 'Titel (optional)',
            hint: 'z.B. Messe, Fahrschein',
          ),
          SizedBox(height: tokens.spaceMd),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: DesignTextField(
                  controller: _qrController,
                  label: 'QR-Code',
                  hint: 'Scannen oder manuell eingeben',
                  maxLines: 2,
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              DesignIconButton(
                icon: Icons.qr_code_scanner_rounded,
                tinted: true,
                semanticLabel: 'QR-Code scannen',
                tooltip: 'QR-Code scannen',
                onPressed: _scanQr,
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          DesignButton(
            variant: DesignButtonVariant.outlined,
            label: _imageBytes != null ? 'Bild ändern' : 'Bild auswählen',
            icon: Icons.image_rounded,
            fullWidth: true,
            onPressed: _pickImage,
          ),
          if (_imageBytes != null) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              child: Image.memory(
                _imageBytes!,
                height: 100,
                width: double.infinity,
                fit: BoxFit.contain,
              ),
            ),
          ],
          SizedBox(height: tokens.spaceXl),
          Row(
            children: <Widget>[
              Expanded(
                child: DesignButton(
                  variant: DesignButtonVariant.outlined,
                  label: 'Abbrechen',
                  onPressed: _saving ? null : () => Navigator.pop(context),
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignButton(
                  variant: DesignButtonVariant.filled,
                  label: 'Speichern',
                  icon: Icons.check_rounded,
                  loading: _saving,
                  onPressed: (_saving || !_hasContent) ? null : _save,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
