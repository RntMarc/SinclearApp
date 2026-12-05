import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart' as app_date;
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_picker_field.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../explore/models/explore_models.dart';
import '../admin_helpers.dart';
import '../widgets/admin_widgets.dart';

/// Detailansicht einer Orte-Einreichung inklusive Freigabe und Ablehnung.
class AdminSubmissionDetailScreen extends StatefulWidget {
  const AdminSubmissionDetailScreen({required this.id, super.key});

  final String id;

  @override
  State<AdminSubmissionDetailScreen> createState() =>
      _AdminSubmissionDetailScreenState();
}

class _AdminSubmissionDetailScreenState
    extends State<AdminSubmissionDetailScreen> {
  final _osmIdController = TextEditingController();
  final _noteController = TextEditingController();

  ExploreSubmission? _submission;
  Uint8List? _photoBytes;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _osmType = 'N';
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _osmIdController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final submission = await AppScope.of(context).admin.submission(widget.id);
      if (!mounted) return;
      setState(() {
        _submission = submission;
        _photoBytes = _decodePhoto(submission.photo);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = adminErrorMessage(error);
      });
    }
  }

  Future<void> _launch(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Link konnte nicht geöffnet werden.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Link konnte nicht geöffnet werden.')),
      );
    }
  }

  Future<void> _openOsmSearch() async {
    final submission = _submission;
    if (submission == null) return;
    final query = Uri.encodeComponent(
      [
        submission.name,
        submission.address ?? '',
      ].where((part) => part.trim().isNotEmpty).join(' '),
    );
    await _launch('https://www.openstreetmap.org/search?query=$query');
  }

  Future<void> _approve() async {
    final submission = _submission;
    if (submission == null) return;
    final osmId = parseAdminOsmId(_osmIdController.text);
    if (osmId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bitte eine gültige OSM-ID eingeben.')),
      );
      return;
    }
    final note = _noteController.text.trim();
    final confirmed = await showDesignSheet<bool>(
      context: context,
      child: _ApproveConfirmSheet(
        submission: submission,
        osmId: osmId,
        osmType: _osmType,
        note: note,
      ),
    );
    if (confirmed != true || !mounted) return;

    final admin = AppScope.of(context).admin;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await runAdminWrite(
        context,
        (token) => admin.approveSubmission(
          widget.id,
          osmId: osmId,
          osmType: _osmType,
          adminNote: note.isEmpty ? null : note,
          stepUpToken: token,
        ),
      );
      if (!mounted) return;
      if (updated == null) {
        setState(() => _saving = false);
        return;
      }
      setState(() {
        _submission = updated;
        _saving = false;
      });
      unawaited(admin.refreshWorkCountsSilently());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ort freigegeben und übernommen.')),
      );
      context.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = adminErrorMessage(error);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(adminErrorMessage(error))));
    }
  }

  Future<void> _reject() async {
    final reason = await showDesignSheet<String>(
      context: context,
      child: const _RejectSubmissionSheet(),
    );
    if (reason == null || !mounted) return;

    final admin = AppScope.of(context).admin;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await runAdminWrite(
        context,
        (token) => admin.rejectSubmission(
          widget.id,
          adminNote: reason,
          stepUpToken: token,
        ),
      );
      if (!mounted) return;
      if (updated == null) {
        setState(() => _saving = false);
        return;
      }
      setState(() {
        _submission = updated;
        _saving = false;
      });
      unawaited(admin.refreshWorkCountsSilently());
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Einreichung abgelehnt.')));
      context.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = adminErrorMessage(error);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(adminErrorMessage(error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminScaffold(
      title: 'Einreichung',
      fallbackRoute: '/admin/einreichungen',
      child: _buildBody(),
    );
  }

  Widget _buildBody() {
    final tokens = DesignTheme.of(context);
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final submission = _submission;
    if (submission == null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, color: tokens.danger),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                _error ?? 'Einreichung konnte nicht geladen werden.',
                style: DesignTextStyle.body,
                textAlign: TextAlign.center,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceMd),
              DesignButton(label: 'Erneut versuchen', onPressed: _load),
            ],
          ),
        ),
      );
    }

    final isPending = submission.isPending;
    return ListView(
      padding: EdgeInsets.only(bottom: tokens.spaceXl),
      children: [
        _buildHeaderCard(submission, tokens),
        if (submission.photo != null && submission.photo!.isNotEmpty)
          _buildPhotoCard(submission, tokens),
        _buildDetailsCard(submission, tokens),
        if (isPending)
          _buildDecisionCard(submission, tokens)
        else
          _buildResultCard(submission, tokens),
      ],
    );
  }

  Widget _buildHeaderCard(ExploreSubmission submission, DesignTokens tokens) {
    return DesignCard(
      margin: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: DesignText(
                  submission.name,
                  style: DesignTextStyle.title,
                  color: tokens.textHigh,
                  linkify: false,
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              AdminStatusBadge(
                label: adminSubmissionStatusLabel(submission.status),
                color: adminSubmissionStatusColor(tokens, submission.status),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            submission.address ?? 'Keine Adresse',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          const DesignDivider(),
          SizedBox(height: tokens.spaceMd),
          AdminInfoRow(
            label: 'Eingereicht',
            value: app_date.formatDateTime(
              app_date.parseApiDate(submission.createdAt),
            ),
          ),
          AdminInfoRow(
            label: 'Aktualisiert',
            value: app_date.formatDateTime(
              app_date.parseApiDate(submission.updatedAt),
            ),
          ),
        ],
      ),
    );
  }

  static Uint8List? _decodePhoto(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  Widget _buildPhotoCard(ExploreSubmission submission, DesignTokens tokens) {
    final bytes = _photoBytes;
    final Widget child = bytes == null
        ? DesignText(
            'Bild konnte nicht geladen werden.',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          )
        : ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            child: Image.memory(
              bytes,
              height: 220,
              width: double.infinity,
              fit: BoxFit.cover,
              cacheWidth: 900,
              errorBuilder: (_, _, _) => DesignText(
                'Bild konnte nicht geladen werden.',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ),
          );
    return DesignCard(
      margin: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
      padding: EdgeInsets.all(tokens.spaceMd),
      child: child,
    );
  }

  Widget _buildDetailsCard(ExploreSubmission submission, DesignTokens tokens) {
    return DesignCard(
      margin: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DesignText(
            'Angaben des Einreichers',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceSm),
          AdminInfoRow(
            label: 'Koordinaten',
            value:
                '${submission.latitude.toStringAsFixed(5)}, '
                '${submission.longitude.toStringAsFixed(5)}',
          ),
          AdminInfoRow(
            label: 'Bewertung',
            value: submission.rating != null ? '${submission.rating}/5' : '–',
          ),
          if ((submission.comment ?? '').trim().isNotEmpty)
            AdminInfoRow(label: 'Kommentar', value: submission.comment!),
          if ((submission.note ?? '').trim().isNotEmpty)
            AdminInfoRow(label: 'Notiz', value: submission.note!),
          if ((submission.adminNote ?? '').trim().isNotEmpty)
            AdminInfoRow(label: 'Admin-Notiz', value: submission.adminNote!),
          if (submission.mapLink != null || submission.website != null) ...[
            SizedBox(height: tokens.spaceMd),
            Wrap(
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceSm,
              children: [
                if (submission.mapLink != null)
                  DesignButton(
                    variant: DesignButtonVariant.outlined,
                    label: 'Karte öffnen',
                    icon: Icons.map_rounded,
                    onPressed: () => _launch(submission.mapLink!),
                  ),
                if (submission.website != null)
                  DesignButton(
                    variant: DesignButtonVariant.outlined,
                    label: 'Website öffnen',
                    icon: Icons.open_in_new_rounded,
                    onPressed: () => _launch(submission.website!),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDecisionCard(ExploreSubmission submission, DesignTokens tokens) {
    return DesignCard(
      margin: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DesignText(
            'Entscheiden',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Zum Übernehmen werden die OpenStreetMap-ID und der Objekttyp '
            'benötigt. Die ID steht in der OSM-URL des Objekts, z. B. '
            'openstreetmap.org/node/123456789.',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            hint: 'OSM-ID (z. B. 123456789)',
            controller: _osmIdController,
            keyboardType: TextInputType.number,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignPickerField(
            items: [
              for (final type in adminOsmTypes)
                DesignPickerItem(value: type, label: adminOsmTypeLabel(type)),
            ],
            value: _osmType,
            hint: 'OSM-Typ wählen',
            prefixIcon: Icons.category_rounded,
            onChanged: (value) => setState(() => _osmType = value),
          ),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            hint: 'Admin-Notiz (optional)',
            controller: _noteController,
            maxLines: 3,
          ),
          SizedBox(height: tokens.spaceSm),
          Align(
            alignment: Alignment.centerLeft,
            child: DesignButton(
              variant: DesignButtonVariant.text,
              label: 'In OpenStreetMap suchen',
              icon: Icons.search_rounded,
              onPressed: _openOsmSearch,
            ),
          ),
          if (_error != null) ...[
            SizedBox(height: tokens.spaceSm),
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
            label: '👑 Freigeben & übernehmen',
            icon: Icons.check_rounded,
            loading: _saving,
            onPressed: _saving ? null : _approve,
          ),
          SizedBox(height: tokens.spaceSm),
          DesignButton(
            fullWidth: true,
            variant: DesignButtonVariant.outlined,
            label: '👑 Ablehnen',
            icon: Icons.close_rounded,
            onPressed: _saving ? null : _reject,
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard(ExploreSubmission submission, DesignTokens tokens) {
    return DesignCard(
      margin: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DesignText(
            'Ergebnis',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceSm),
          Row(
            children: [
              AdminStatusBadge(
                label: adminSubmissionStatusLabel(submission.status),
                color: adminSubmissionStatusColor(tokens, submission.status),
              ),
            ],
          ),
          if ((submission.adminNote ?? '').trim().isNotEmpty) ...[
            SizedBox(height: tokens.spaceMd),
            AdminInfoRow(label: 'Begründung', value: submission.adminNote!),
          ],
          if (submission.targetPlaceId != null) ...[
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              variant: DesignButtonVariant.outlined,
              label: 'Angelegten Ort öffnen',
              icon: Icons.open_in_new_rounded,
              onPressed: () =>
                  context.push('/entdecken/${submission.targetPlaceId}'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ApproveConfirmSheet extends StatelessWidget {
  const _ApproveConfirmSheet({
    required this.submission,
    required this.osmId,
    required this.osmType,
    required this.note,
  });

  final ExploreSubmission submission;
  final int osmId;
  final String osmType;
  final String note;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignText(
          'Ort übernehmen?',
          style: DesignTextStyle.title,
          color: tokens.textHigh,
        ),
        SizedBox(height: tokens.spaceSm),
        DesignText(
          '„${submission.name}“ wird als Ort angelegt und ist danach für '
          'alle sichtbar.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceMd),
        AdminInfoRow(label: 'OSM-ID', value: '$osmId'),
        AdminInfoRow(label: 'OSM-Typ', value: adminOsmTypeLabel(osmType)),
        if (note.isNotEmpty) AdminInfoRow(label: 'Notiz', value: note),
        SizedBox(height: tokens.spaceLg),
        DesignButton(
          label: '👑 Freigeben & übernehmen',
          icon: Icons.check_rounded,
          onPressed: () => Navigator.pop(context, true),
        ),
        SizedBox(height: tokens.spaceSm),
        DesignButton(
          variant: DesignButtonVariant.text,
          label: 'Abbrechen',
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    );
  }
}

class _RejectSubmissionSheet extends StatefulWidget {
  const _RejectSubmissionSheet();

  @override
  State<_RejectSubmissionSheet> createState() => _RejectSubmissionSheetState();
}

class _RejectSubmissionSheetState extends State<_RejectSubmissionSheet> {
  static const _quickReasons = [
    'Kein echter Ort',
    'Duplikat',
    'Unvollständige Angaben',
    'Unangemessene Inhalte',
    'Nicht nachvollziehbar',
  ];

  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final reason = _controller.text.trim();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignText(
          'Einreichung ablehnen',
          style: DesignTextStyle.title,
          color: tokens.textHigh,
        ),
        SizedBox(height: tokens.spaceSm),
        DesignText(
          'Die Begründung wird dem Einreicher angezeigt.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceMd),
        Wrap(
          spacing: tokens.spaceSm,
          runSpacing: tokens.spaceSm,
          children: [
            for (final quickReason in _quickReasons)
              DesignChip(
                label: quickReason,
                selected: reason == quickReason,
                onTap: () {
                  _controller.text = quickReason;
                  setState(() {});
                },
              ),
          ],
        ),
        SizedBox(height: tokens.spaceMd),
        DesignTextField(
          hint: 'Begründung (Pflichtfeld)',
          controller: _controller,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
        ),
        SizedBox(height: tokens.spaceLg),
        DesignButton(
          label: '👑 Ablehnen',
          icon: Icons.close_rounded,
          onPressed: reason.isEmpty
              ? null
              : () => Navigator.pop(context, reason),
        ),
      ],
    );
  }
}
