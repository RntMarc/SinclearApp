import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/image_compressor.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_adaptive_image.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../admin_helpers.dart';
import '../models/admin_models.dart';
import '../widgets/admin_widgets.dart';

/// Admin-Übersicht aller Foren (inkl. Reise-Foren) mit Erstellen-Sheet.
class AdminForumsScreen extends StatefulWidget {
  const AdminForumsScreen({super.key});

  @override
  State<AdminForumsScreen> createState() => _AdminForumsScreenState();
}

class _AdminForumsScreenState extends State<AdminForumsScreen> {
  List<AdminForum> _forums = const [];
  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final forums = await AppScope.of(context).admin.forums();
      if (!mounted) return;
      setState(() {
        _forums = forums;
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

  Future<void> _openDetail(AdminForum forum) async {
    await context.push('/admin/foren/${forum.id}');
    if (mounted) await _load();
  }

  Future<void> _openCreateSheet() async {
    final created = await showDesignSheet<AdminForum>(
      context: context,
      child: const _CreateForumSheet(),
    );
    if (created == null || !mounted) return;
    await context.push('/admin/foren/${created.id}');
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return AdminScaffold(
      title: 'Foren',
      fallbackRoute: '/admin',
      child: Stack(
        children: [
          _buildBody(tokens),
          Positioned(
            right: tokens.spaceLg,
            bottom: tokens.spaceLg,
            child: DesignFab(
              icon: Icons.add_rounded,
              tooltip: 'Forum anlegen',
              onPressed: _openCreateSheet,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(DesignTokens tokens) {
    if (_loading && _forums.isEmpty) {
      return const Center(child: DesignSpinner());
    }
    if (_error != null && _forums.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, color: tokens.danger),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                _error!,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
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

    return DesignRefreshIndicator(
      onRefresh: _load,
      child: _forums.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(height: tokens.spaceXl),
                Center(
                  child: DesignText(
                    'Noch keine Foren vorhanden.',
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                  ),
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                tokens.spaceLg,
                0,
                tokens.spaceLg,
                tokens.spaceXl * 2,
              ),
              itemCount: _forums.length,
              itemBuilder: (context, index) {
                final forum = _forums[index];
                return _AdminForumCard(
                  forum: forum,
                  onTap: () => _openDetail(forum),
                );
              },
            ),
    );
  }
}

class _AdminForumCard extends StatelessWidget {
  const _AdminForumCard({required this.forum, required this.onTap});

  final AdminForum forum;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.only(bottom: tokens.spaceMd),
      padding: EdgeInsets.all(tokens.spaceMd),
      onTap: onTap,
      child: Row(
        children: [
          DesignAdaptiveImage(
            source: forum.image,
            width: 48,
            height: 48,
            fit: BoxFit.cover,
            enableHd: false,
            borderRadius: BorderRadius.circular(tokens.radiusSm),
            placeholder: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: tokens.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(tokens.radiusSm),
              ),
              child: Icon(
                forum.isTripLinked
                    ? Icons.luggage_rounded
                    : Icons.forum_rounded,
                size: 22,
                color: tokens.primary,
              ),
            ),
          ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: DesignText(
                        forum.name,
                        style: DesignTextStyle.subtitle,
                        color: tokens.textHigh,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        linkify: false,
                      ),
                    ),
                    if (forum.isTripLinked) ...[
                      SizedBox(width: tokens.spaceSm),
                      AdminStatusBadge(label: 'Reise', color: tokens.primary),
                    ],
                  ],
                ),
                if (forum.description != null) ...[
                  SizedBox(height: tokens.spaceXs / 2),
                  DesignText(
                    forum.description!,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    linkify: false,
                  ),
                ],
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  '${forum.memberCount} Mitglieder',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  linkify: false,
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Icon(Icons.chevron_right_rounded, size: 20, color: tokens.textLow),
        ],
      ),
    );
  }
}

class _CreateForumSheet extends StatefulWidget {
  const _CreateForumSheet();

  @override
  State<_CreateForumSheet> createState() => _CreateForumSheetState();
}

class _CreateForumSheetState extends State<_CreateForumSheet> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  Uint8List? _imageBytes;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1000,
      maxHeight: 1000,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    final raw = await picked.readAsBytes();
    if (!mounted) return;
    final compressed = compressImage(raw);
    if (compressed == null) {
      setState(() => _error = 'Bild konnte nicht verarbeitet werden.');
      return;
    }
    setState(() {
      _imageBytes = compressed;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Bitte einen Namen angeben.');
      return;
    }
    final admin = AppScope.of(context).admin;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final created = await runAdminWrite<AdminForum>(
        context,
        (token) => admin.createForum(
          name: name,
          description: _descriptionController.text,
          image: _imageBytes != null ? base64Encode(_imageBytes!) : null,
          stepUpToken: token,
        ),
      );
      if (!mounted) return;
      if (created == null) {
        setState(() => _busy = false);
        return;
      }
      Navigator.pop(context, created);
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
            'Neues Forum',
            style: DesignTextStyle.title,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignTextField(
            hint: 'Name *',
            controller: _nameController,
            maxLength: 255,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            hint: 'Beschreibung (optional)',
            controller: _descriptionController,
            maxLines: 3,
          ),
          SizedBox(height: tokens.spaceMd),
          Row(
            children: [
              if (_imageBytes != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(tokens.radiusSm),
                  child: Image.memory(
                    _imageBytes!,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                  ),
                ),
                SizedBox(width: tokens.spaceSm),
              ],
              DesignButton(
                variant: DesignButtonVariant.outlined,
                icon: Icons.image_rounded,
                label: _imageBytes == null ? 'Bild wählen' : 'Bild ändern',
                onPressed: _busy ? null : _pickImage,
              ),
              if (_imageBytes != null) ...[
                SizedBox(width: tokens.spaceSm),
                DesignButton(
                  variant: DesignButtonVariant.text,
                  label: 'Entfernen',
                  onPressed: _busy
                      ? null
                      : () => setState(() => _imageBytes = null),
                ),
              ],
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
            label: 'Forum anlegen',
            icon: Icons.add_rounded,
            loading: _busy,
            onPressed: _busy ? null : _submit,
          ),
        ],
      ),
    );
  }
}
