import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart' as app_date;
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_picker_field.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../moderation/models/moderation_models.dart';
import '../admin_helpers.dart';
import '../widgets/admin_widgets.dart';

/// Detailansicht einer Moderations-Anfrage mit Status- und Kommentaränderung.
class AdminModerationDetailScreen extends StatefulWidget {
  const AdminModerationDetailScreen({required this.id, super.key});

  final String id;

  @override
  State<AdminModerationDetailScreen> createState() =>
      _AdminModerationDetailScreenState();
}

class _AdminModerationDetailScreenState
    extends State<AdminModerationDetailScreen> {
  final _commentController = TextEditingController();

  ModerationRequest? _request;
  bool _loading = true;
  bool _saving = false;
  bool _deleting = false;
  String? _error;
  String _status = ModerationRequestStatus.unread.apiValue;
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
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final request = await AppScope.of(
        context,
      ).admin.moderationRequest(widget.id);
      if (!mounted) return;
      setState(() {
        _request = request;
        _status = request.status.apiValue;
        _commentController.text = request.adminComment ?? '';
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

  Future<void> _save() async {
    final admin = AppScope.of(context).admin;
    final comment = _commentController.text.trim();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await runAdminWrite(
        context,
        (token) => admin.updateModerationRequest(
          widget.id,
          status: ModerationRequestStatus.fromApi(_status),
          adminComment: comment.isEmpty ? null : comment,
          stepUpToken: token,
        ),
      );
      if (!mounted) return;
      if (updated == null) {
        setState(() => _saving = false);
        return;
      }
      setState(() {
        _request = updated;
        _status = updated.status.apiValue;
        _commentController.text = updated.adminComment ?? '';
        _saving = false;
      });
      unawaited(admin.refreshWorkCountsSilently());
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Status gespeichert.')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(adminErrorMessage(error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminScaffold(
      title: 'Anfrage',
      fallbackRoute: '/admin/meldungen',
      child: _buildBody(),
    );
  }

  /// Löscht das gemeldete Objekt über den von der API gelieferten Pfad und
  /// setzt die Anfrage anschließend mit demselben Step-up-Token auf
  /// „Akzeptiert".
  Future<void> _deleteObject() async {
    final request = _request;
    final target = request?.deleteTarget;
    final path = target?.path;
    if (request == null ||
        target == null ||
        !target.deletable ||
        path == null) {
      return;
    }

    final comment = await showAdminModerationDeleteSheet(
      context,
      label: target.label.isEmpty ? request.objectType.label : target.label,
    );
    if (comment == null || !mounted) return;

    final admin = AppScope.of(context).admin;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      final updated = await runAdminWrite(context, (token) async {
        await admin.deleteModerationTarget(path, stepUpToken: token);
        return admin.updateModerationRequest(
          request.id,
          status: ModerationRequestStatus.accepted,
          adminComment: comment,
          stepUpToken: token,
        );
      });
      if (!mounted) return;
      if (updated == null) {
        setState(() => _deleting = false);
        return;
      }
      setState(() {
        _request = updated;
        _status = updated.status.apiValue;
        _commentController.text = updated.adminComment ?? '';
        _deleting = false;
      });
      unawaited(admin.refreshWorkCountsSilently());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Objekt gelöscht, Anfrage akzeptiert.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(adminErrorMessage(error))));
      await _load();
    }
  }

  Widget _buildBody() {
    final tokens = DesignTheme.of(context);
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final request = _request;
    if (request == null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, color: tokens.danger),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                _error ?? 'Anfrage konnte nicht geladen werden.',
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

    final objectRoute = adminObjectRoute(
      request.objectType.apiValue,
      request.objectId,
    );
    final deleteTarget = request.deleteTarget;

    return ListView(
      padding: EdgeInsets.only(bottom: tokens.spaceXl),
      children: [
        DesignCard(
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
                  DesignAvatar(
                    imageUrl: request.userImage,
                    name: request.userDisplayName ?? '',
                    size: 48,
                  ),
                  SizedBox(width: tokens.spaceMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DesignText(
                          request.userDisplayName ?? 'Unbekannt',
                          style: DesignTextStyle.subtitle,
                          color: tokens.textHigh,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          linkify: false,
                        ),
                        SizedBox(height: tokens.spaceXs),
                        DesignText(
                          '${request.requestType.label} · '
                          '${request.objectType.label}',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  AdminStatusBadge(
                    label: request.status.label,
                    color: adminModerationStatusColor(tokens, request.status),
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceMd),
              const DesignDivider(),
              SizedBox(height: tokens.spaceMd),
              AdminInfoRow(
                label: 'Erstellt',
                value: app_date.formatDateTime(
                  app_date.parseApiDate(request.createdAt),
                ),
              ),
              AdminInfoRow(
                label: 'Aktualisiert',
                value: app_date.formatDateTime(
                  app_date.parseApiDate(request.updatedAt),
                ),
              ),
            ],
          ),
        ),
        DesignCard(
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
                'Anliegen',
                style: DesignTextStyle.label,
                color: tokens.textLow,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                request.message,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
              ),
            ],
          ),
        ),
        DesignCard(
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
                'Gemeldetes Objekt',
                style: DesignTextStyle.label,
                color: tokens.textLow,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                request.objectType.label,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                'ID: ${request.objectId}',
                style: DesignTextStyle.label,
                color: tokens.textLow,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                linkify: false,
              ),
              if (deleteTarget != null) ...[
                SizedBox(height: tokens.spaceSm),
                AdminInfoRow(
                  label: 'Zustand',
                  value: deleteTarget.exists ? 'Vorhanden' : 'Bereits gelöscht',
                ),
                if (!deleteTarget.deletable)
                  DesignText(
                    deleteTarget.reason == 'user_account_deletion_not_supported'
                        ? 'Kontolöschung ist über die Admin-API nicht möglich.'
                        : 'Dieses Objekt kann nicht über die Admin-API gelöscht '
                              'werden.',
                    style: DesignTextStyle.label,
                    color: tokens.warning,
                    linkify: false,
                  ),
              ],
              SizedBox(height: tokens.spaceMd),
              if (deleteTarget != null &&
                  deleteTarget.deletable &&
                  deleteTarget.path != null)
                DesignButton(
                  variant: DesignButtonVariant.outlined,
                  label: 'Gemeldetes Objekt löschen',
                  icon: Icons.delete_rounded,
                  loading: _deleting,
                  onPressed: _deleting || _saving ? null : _deleteObject,
                ),
              if (objectRoute != null) ...[
                SizedBox(height: tokens.spaceSm),
                DesignButton(
                  variant: DesignButtonVariant.outlined,
                  label: 'Gemeldetes Objekt öffnen',
                  icon: Icons.open_in_new_rounded,
                  onPressed: () => context.push(objectRoute),
                ),
              ] else
                DesignText(
                  'Für diesen Objekttyp ist kein direkter Sprung möglich.',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
            ],
          ),
        ),
        DesignCard(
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
                'Bearbeitung',
                style: DesignTextStyle.label,
                color: tokens.textLow,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceSm),
              DesignPickerField(
                items: [
                  for (final status in ModerationRequestStatus.values)
                    DesignPickerItem(
                      value: status.apiValue,
                      label: status.label,
                    ),
                ],
                value: _status,
                hint: 'Status wählen',
                prefixIcon: Icons.flag_rounded,
                onChanged: (value) => setState(() => _status = value),
              ),
              SizedBox(height: tokens.spaceMd),
              DesignTextField(
                hint: 'Antwort an den Nutzer (optional)',
                controller: _commentController,
                maxLines: 4,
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
                label: '👑 Status speichern',
                icon: Icons.save_rounded,
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
