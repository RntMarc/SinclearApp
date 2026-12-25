import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart' as app_date;
import '../../../core/image/image_compressor.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_adaptive_image.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../admin_helpers.dart';
import '../models/admin_models.dart';
import '../widgets/admin_widgets.dart';

/// Admin-Detailansicht eines Forums: Metadaten/Bild bearbeiten, Mitglieder
/// hinzufügen und entfernen sowie Forum löschen.
class AdminForumDetailScreen extends StatefulWidget {
  const AdminForumDetailScreen({required this.id, super.key});

  final String id;

  @override
  State<AdminForumDetailScreen> createState() => _AdminForumDetailScreenState();
}

class _AdminForumDetailScreenState extends State<AdminForumDetailScreen> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _memberFilterController = TextEditingController();

  AdminForumDetail? _forum;
  bool _loading = true;
  bool _saving = false;
  bool _deleting = false;
  String? _error;
  String? _formError;
  String _memberFilter = '';
  bool _hasLoaded = false;

  Uint8List? _pendingImageBytes;
  bool _removeImage = false;
  final Set<String> _removingUserIds = {};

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
    _nameController.dispose();
    _descriptionController.dispose();
    _memberFilterController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await AppScope.of(context).admin.forumDetail(widget.id);
      if (!mounted) return;
      _syncForm(detail);
      setState(() {
        _forum = detail;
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

  void _syncForm(AdminForumDetail detail) {
    _nameController.text = detail.name;
    _descriptionController.text = detail.description ?? '';
    _pendingImageBytes = null;
    _removeImage = false;
    _formError = null;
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
      setState(() => _formError = 'Bild konnte nicht verarbeitet werden.');
      return;
    }
    setState(() {
      _pendingImageBytes = compressed;
      _removeImage = false;
      _formError = null;
    });
  }

  Future<void> _saveForum() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _formError = 'Bitte einen Namen angeben.');
      return;
    }
    final description = _descriptionController.text.trim();
    final admin = AppScope.of(context).admin;

    setState(() {
      _saving = true;
      _formError = null;
    });
    try {
      final updated = await runAdminWrite<AdminForum>(
        context,
        (token) => admin.updateForum(
          widget.id,
          name: name,
          description: description.isEmpty ? null : description,
          clearDescription: description.isEmpty,
          image: _pendingImageBytes != null
              ? base64Encode(_pendingImageBytes!)
              : null,
          clearImage: _removeImage,
          stepUpToken: token,
        ),
      );
      if (!mounted) return;
      if (updated == null) {
        setState(() => _saving = false);
        return;
      }
      showDesignToast(context, 'Forum gespeichert.');
      setState(() => _saving = false);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _formError = adminErrorMessage(error);
      });
    }
  }

  Future<void> _openAddMemberSheet() async {
    final forum = _forum;
    if (forum == null) return;
    final existingIds = forum.members.map((m) => m.userId).toSet();
    var changed = false;
    await showDesignSheet<void>(
      context: context,
      child: _AddForumMemberSheet(
        forumId: forum.id,
        existingUserIds: existingIds,
        onChanged: () => changed = true,
      ),
    );
    if (changed && mounted) {
      await _load();
    }
  }

  Future<void> _confirmRemoveMember(AdminForumMember member) async {
    final forum = _forum;
    if (forum == null || _removingUserIds.contains(member.userId)) return;
    final tokens = DesignTheme.of(context);
    final label = member.displayName ?? member.email ?? 'Mitglied';

    final confirmed = await showDesignSheet<bool>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            'Mitglied entfernen',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignText(
            '„$label" aus „${forum.name}" entfernen?',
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
                  label: 'Entfernen',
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
    setState(() => _removingUserIds.add(member.userId));
    try {
      final done = await runAdminWrite<bool>(context, (token) async {
        await admin.removeForumMember(
          forum.id,
          member.userId,
          stepUpToken: token,
        );
        return true;
      });
      if (!mounted) return;
      if (done == true) {
        showDesignToast(context, 'Mitglied entfernt.');
        await _load();
      }
    } catch (error) {
      if (!mounted) return;
      showDesignToast(context, adminErrorMessage(error));
    } finally {
      if (mounted) setState(() => _removingUserIds.remove(member.userId));
    }
  }

  Future<void> _confirmDeleteForum() async {
    final forum = _forum;
    if (forum == null || _deleting) return;
    final tokens = DesignTheme.of(context);

    final confirmed = await showDesignSheet<bool>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            'Forum löschen',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignText(
            '„${forum.name}" wirklich löschen? Alle Beiträge, Kommentare, '
            'Votes und Mitgliedschaften werden endgültig entfernt.',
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
                  icon: Icons.delete_rounded,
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
    setState(() => _deleting = true);
    try {
      final done = await runAdminWrite<bool>(context, (token) async {
        await admin.deleteForum(forum.id, stepUpToken: token);
        return true;
      });
      if (!mounted) return;
      if (done == true) {
        showDesignToast(context, 'Forum gelöscht.');
        if (context.canPop()) {
          context.pop(true);
        } else {
          context.go('/admin/foren');
        }
      } else {
        setState(() => _deleting = false);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _deleting = false);
      showDesignToast(context, adminErrorMessage(error));
    }
  }

  List<AdminForumMember> _filteredMembers(AdminForumDetail forum) {
    final q = _memberFilter.trim().toLowerCase();
    if (q.isEmpty) return forum.members;
    return forum.members.where((m) {
      final name = m.displayName?.toLowerCase() ?? '';
      final email = m.email?.toLowerCase() ?? '';
      return name.contains(q) || email.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return AdminScaffold(
      title: _forum?.name ?? 'Forum',
      fallbackRoute: '/admin/foren',
      child: _buildBody(DesignTheme.of(context)),
    );
  }

  Widget _buildBody(DesignTokens tokens) {
    if (_loading && _forum == null) {
      return const Center(child: DesignSpinner());
    }
    if (_error != null && _forum == null) {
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

    final forum = _forum!;
    final visibleMembers = _filteredMembers(forum);
    final hasImage =
        _pendingImageBytes != null || (!_removeImage && forum.image != null);

    return DesignRefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          0,
          tokens.spaceLg,
          tokens.spaceXl,
        ),
        children: [
          if (forum.isTripLinked)
            DesignCard(
              margin: EdgeInsets.only(bottom: tokens.spaceMd),
              padding: EdgeInsets.all(tokens.spaceMd),
              child: Row(
                children: [
                  Icon(Icons.luggage_rounded, size: 20, color: tokens.primary),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: DesignText(
                      forum.linkedTrip != null
                          ? 'Reise-Forum · ${forum.linkedTrip!.name}'
                          : 'Mit einer Reise verknüpftes Forum',
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                      linkify: false,
                    ),
                  ),
                ],
              ),
            ),
          _buildEditCard(tokens, forum, hasImage),
          SizedBox(height: tokens.spaceMd),
          _buildMembersCard(tokens, forum, visibleMembers),
          SizedBox(height: tokens.spaceMd),
          DesignCard(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.all(tokens.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DesignText(
                  'Forum löschen',
                  style: DesignTextStyle.subtitle,
                  color: tokens.danger,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  'Löscht das Forum inklusive aller Beiträge, Kommentare, '
                  'Votes und Mitgliedschaften.',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                SizedBox(height: tokens.spaceMd),
                DesignButton(
                  variant: DesignButtonVariant.outlined,
                  icon: Icons.delete_rounded,
                  label: 'Forum löschen',
                  loading: _deleting,
                  onPressed: _deleting ? null : _confirmDeleteForum,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditCard(
    DesignTokens tokens,
    AdminForumDetail forum,
    bool hasImage,
  ) {
    return DesignCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            'Forum-Details',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceMd),
          Row(
            children: [
              _buildImagePreview(tokens, forum),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Wrap(
                  spacing: tokens.spaceSm,
                  runSpacing: tokens.spaceSm,
                  children: [
                    DesignButton(
                      variant: DesignButtonVariant.outlined,
                      icon: Icons.image_rounded,
                      label: hasImage ? 'Bild ändern' : 'Bild wählen',
                      onPressed: _saving ? null : _pickImage,
                    ),
                    if (hasImage)
                      DesignButton(
                        variant: DesignButtonVariant.text,
                        label: 'Entfernen',
                        onPressed: _saving
                            ? null
                            : () => setState(() {
                                _pendingImageBytes = null;
                                _removeImage = true;
                              }),
                      ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            label: 'Name',
            hint: 'Name des Forums',
            controller: _nameController,
            maxLength: 255,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            label: 'Beschreibung',
            hint: 'Beschreibung (optional)',
            controller: _descriptionController,
            maxLines: 4,
          ),
          if (forum.createdAt != null) ...[
            SizedBox(height: tokens.spaceSm),
            DesignText(
              'Erstellt am ${app_date.formatDateTime(forum.createdAt!)}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
              linkify: false,
            ),
          ],
          if (_formError != null) ...[
            SizedBox(height: tokens.spaceMd),
            DesignText(
              _formError!,
              style: DesignTextStyle.label,
              color: tokens.danger,
              linkify: false,
            ),
          ],
          SizedBox(height: tokens.spaceLg),
          DesignButton(
            fullWidth: true,
            icon: Icons.save_rounded,
            label: 'Änderungen speichern',
            loading: _saving,
            onPressed: _saving ? null : _saveForum,
          ),
        ],
      ),
    );
  }

  Widget _buildImagePreview(DesignTokens tokens, AdminForumDetail forum) {
    final radius = BorderRadius.circular(tokens.radiusMd);
    if (_pendingImageBytes != null) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.memory(
          _pendingImageBytes!,
          width: 64,
          height: 64,
          fit: BoxFit.cover,
        ),
      );
    }
    final source = _removeImage ? null : forum.image;
    return DesignAdaptiveImage(
      source: source,
      width: 64,
      height: 64,
      fit: BoxFit.cover,
      enableHd: false,
      borderRadius: radius,
      placeholder: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: tokens.primary.withValues(alpha: 0.15),
          borderRadius: radius,
        ),
        child: Icon(
          forum.isTripLinked ? Icons.luggage_rounded : Icons.forum_rounded,
          size: 28,
          color: tokens.primary,
        ),
      ),
    );
  }

  Widget _buildMembersCard(
    DesignTokens tokens,
    AdminForumDetail forum,
    List<AdminForumMember> visibleMembers,
  ) {
    return DesignCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DesignText(
                  'Mitglieder (${forum.members.length})',
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                  linkify: false,
                ),
              ),
              DesignButton(
                icon: Icons.person_add_rounded,
                label: 'Hinzufügen',
                onPressed: _openAddMemberSheet,
              ),
            ],
          ),
          if (forum.members.length > 6) ...[
            SizedBox(height: tokens.spaceMd),
            DesignTextField(
              controller: _memberFilterController,
              hint: 'Mitglieder filtern…',
              onChanged: (value) => setState(() => _memberFilter = value),
            ),
          ],
          SizedBox(height: tokens.spaceMd),
          if (visibleMembers.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceMd),
              child: Center(
                child: DesignText(
                  forum.members.isEmpty
                      ? 'Noch keine Mitglieder in diesem Forum.'
                      : 'Keine passenden Mitglieder.',
                  style: DesignTextStyle.body,
                  color: tokens.textLow,
                ),
              ),
            )
          else
            for (var i = 0; i < visibleMembers.length; i++) ...[
              _buildMemberRow(tokens, visibleMembers[i]),
              if (i < visibleMembers.length - 1) const DesignDivider(),
            ],
        ],
      ),
    );
  }

  Widget _buildMemberRow(DesignTokens tokens, AdminForumMember member) {
    final busy = _removingUserIds.contains(member.userId);
    final name = member.displayName ?? 'Unbekannt';
    return DesignListTile(
      leading: DesignAvatar(imageUrl: member.image, name: name, size: 38),
      title: name,
      subtitle: member.email,
      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
      onTap: () => context.push('/admin/nutzer/${member.userId}'),
      trailing: busy
          ? const SizedBox(width: 24, height: 24, child: DesignSpinner())
          : DesignIconButton(
              icon: Icons.person_remove_rounded,
              tooltip: 'Aus Forum entfernen',
              semanticLabel: '$name aus Forum entfernen',
              onPressed: () => _confirmRemoveMember(member),
            ),
    );
  }
}

class _AddForumMemberSheet extends StatefulWidget {
  const _AddForumMemberSheet({
    required this.forumId,
    required this.existingUserIds,
    required this.onChanged,
  });

  final String forumId;
  final Set<String> existingUserIds;
  final VoidCallback onChanged;

  @override
  State<_AddForumMemberSheet> createState() => _AddForumMemberSheetState();
}

class _AddForumMemberSheetState extends State<_AddForumMemberSheet> {
  final _searchController = TextEditingController();
  late final Set<String> _memberIds = Set<String>.from(widget.existingUserIds);
  final Set<String> _busyIds = {};

  List<AdminUser> _users = const [];
  bool _loading = true;
  String? _error;
  Timer? _debounce;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_search(''));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) unawaited(_search(query));
    });
  }

  Future<void> _search(String query) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await AppScope.of(
        context,
      ).admin.users(query: query, page: 1, limit: 30);
      if (!mounted) return;
      setState(() {
        _users = response.data;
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

  Future<void> _addUser(AdminUser user) async {
    if (_memberIds.contains(user.id) || _busyIds.contains(user.id)) return;
    final admin = AppScope.of(context).admin;
    setState(() => _busyIds.add(user.id));
    try {
      final member = await runAdminWrite<AdminForumMember>(
        context,
        (token) => admin.addForumMember(
          widget.forumId,
          userId: user.id,
          stepUpToken: token,
        ),
      );
      if (!mounted) return;
      if (member != null) {
        setState(() => _memberIds.add(user.id));
        widget.onChanged();
        showDesignToast(context, '${user.displayName} hinzugefügt.');
      }
    } catch (error) {
      if (!mounted) return;
      showDesignToast(context, adminErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busyIds.remove(user.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.65;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: DesignText(
                    'Mitglied hinzufügen',
                    style: DesignTextStyle.title,
                    color: tokens.textHigh,
                  ),
                ),
                DesignButton(
                  variant: DesignButtonVariant.text,
                  label: 'Fertig',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            SizedBox(height: tokens.spaceMd),
            DesignTextField(
              controller: _searchController,
              hint: 'Name oder E-Mail suchen…',
              onChanged: _onQueryChanged,
            ),
            SizedBox(height: tokens.spaceMd),
            Flexible(child: _buildList(tokens)),
          ],
        ),
      ),
    );
  }

  Widget _buildList(DesignTokens tokens) {
    if (_loading) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceXl),
        child: const Center(child: DesignSpinner()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DesignText(_error!, color: tokens.danger, linkify: false),
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              label: 'Erneut versuchen',
              onPressed: () => _search(_searchController.text),
            ),
          ],
        ),
      );
    }
    if (_users.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
        child: Center(
          child: DesignText(
            'Keine Nutzer gefunden.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
        ),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      itemCount: _users.length,
      separatorBuilder: (_, _) => const DesignDivider(),
      itemBuilder: (context, index) {
        final user = _users[index];
        final isMember = _memberIds.contains(user.id);
        final busy = _busyIds.contains(user.id);
        return DesignListTile(
          leading: DesignAvatar(
            imageUrl: user.image,
            name: user.displayName,
            size: 36,
          ),
          title: user.displayName,
          subtitle: user.email,
          padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
          trailing: isMember
              ? AdminStatusBadge(label: 'Mitglied', color: tokens.success)
              : DesignButton(
                  variant: DesignButtonVariant.filled,
                  label: 'Hinzufügen',
                  loading: busy,
                  onPressed: busy ? null : () => _addUser(user),
                ),
        );
      },
    );
  }
}
