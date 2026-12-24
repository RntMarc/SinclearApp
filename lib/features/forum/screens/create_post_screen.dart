import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'package:go_router/go_router.dart';
import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_picker_field.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/forum_models.dart';
import '../widgets/post_type.dart';

/// Formular zum Erstellen und Bearbeiten von Forum-Beiträgen.
///
/// Ohne [postId] wird ein neuer Beitrag erstellt; mit [postId] wird der
/// bestehende Beitrag geladen, vorbelegt und per PUT aktualisiert.
class CreatePostScreen extends StatefulWidget {
  final String forumId;
  final String? postId;

  const CreatePostScreen({super.key, required this.forumId, this.postId});

  bool get isEdit => postId != null;

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  String _selectedType = 'text';
  final _titleController = TextEditingController();
  final _textController = TextEditingController();
  final List<_UrlEntry> _urls = [];
  bool _submitting = false;
  bool _loading = false;
  String? _loadError;
  bool _hasLoaded = false;
  bool _isDraft = true;
  String? _forumName;

  static const _types = [
    ('text', 'Text', Icons.text_fields_rounded),
    ('music', 'Musik', Icons.music_note_rounded),
    ('video', 'Video', Icons.videocam_rounded),
    ('web', 'Web', Icons.language_rounded),
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _textController.dispose();
    for (final entry in _urls) {
      entry.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _loadForumName();
      if (widget.isEdit) _load();
    }
  }

  Future<void> _loadForumName() async {
    try {
      final forum = await AppScope.of(context).forum.get(widget.forumId);
      if (!mounted) return;
      setState(() => _forumName = forum.name);
    } catch (e) {
      developer.log('Failed to load forum name', error: e);
    }
  }

  Future<void> _showDraftsSheet() async {
    List<FeedPost>? drafts;
    String? error;
    try {
      final response = await AppScope.of(
        context,
      ).forum.listDrafts(widget.forumId, limit: 50);
      drafts = response.data;
    } catch (e) {
      developer.log('Failed to load drafts', error: e);
      error = 'Entwürfe konnten nicht geladen werden.';
    }
    if (!mounted) return;
    final tokens = DesignTheme.of(context);
    showDesignSheet<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            'Entwürfe',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          if (error != null)
            Center(child: DesignText(error, color: tokens.danger))
          else if (drafts == null || drafts.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
              child: Center(
                child: DesignText(
                  'Keine Entwürfe vorhanden.',
                  color: tokens.textLow,
                ),
              ),
            )
          else
            ...drafts.map(
              (draft) => DesignCard(
                margin: EdgeInsets.only(bottom: tokens.spaceSm),
                padding: EdgeInsets.all(tokens.spaceSm),
                onTap: () {
                  Navigator.pop(context);
                  context.go('/forum/${widget.forumId}/bearbeiten/${draft.id}');
                },
                child: Row(
                  children: [
                    Icon(
                      postTypeIcon(draft.type),
                      size: 22,
                      color: tokens.textLow,
                    ),
                    SizedBox(width: tokens.spaceSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DesignText(
                            draft.title ?? draft.text ?? 'Entwurf',
                            style: DesignTextStyle.body,
                            color: tokens.textHigh,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          DesignText(
                            postTypeLabel(draft.type),
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: tokens.textLow),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final forumService = AppScope.of(context).forum;
      final post = await forumService.getPost(widget.forumId, widget.postId!);
      if (!mounted) return;
      setState(() {
        _selectedType = post.type;
        _textController.text = post.text ?? '';
        _titleController.text = post.title ?? '';
        _isDraft = post.isDraft;
        if (post.type == 'music' || post.type == 'video') {
          for (final url in post.urls) {
            final entry = _UrlEntry();
            entry.urlController.text = url.url;
            entry.selectedPlatform = url.platform;
            _urls.add(entry);
          }
        } else if (post.type == 'web') {
          for (final url in post.webUrls) {
            final entry = _UrlEntry();
            entry.urlController.text = url;
            _urls.add(entry);
          }
        }
        _loading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load post for editing',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Beitrag konnte nicht geladen werden.';
      });
    }
  }

  void _addUrl() {
    setState(() {
      _urls.add(_UrlEntry());
    });
  }

  void _removeUrl(int index) {
    setState(() {
      _urls[index].dispose();
      _urls.removeAt(index);
    });
  }

  Map<String, dynamic> _buildContent() {
    final content = <String, dynamic>{};
    final text = _textController.text.trim();
    if (text.isNotEmpty) content['text'] = text;

    final title = _titleController.text.trim();
    if (title.isNotEmpty) content['title'] = title;

    final nonEmptyUrls = _urls
        .where((e) => e.urlController.text.trim().isNotEmpty)
        .toList();
    if (_selectedType != 'text' && nonEmptyUrls.isNotEmpty) {
      content['urls'] = switch (_selectedType) {
        'web' => nonEmptyUrls.map((e) => e.urlController.text.trim()).toList(),
        _ =>
          nonEmptyUrls
              .map(
                (e) => {
                  'platform': e.selectedPlatform ?? 'other',
                  'url': e.urlController.text.trim(),
                },
              )
              .toList(),
      };
    }

    return content;
  }

  Future<void> _submit({required bool publish}) async {
    final content = _buildContent();
    if (content.isEmpty) {
      showDesignToast(context, 'Bitte gib zuerst Text oder einen Link ein.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final forumService = AppScope.of(context).forum;
      if (widget.isEdit) {
        await forumService.updatePost(
          widget.forumId,
          widget.postId!,
          content: content,
        );
        if (publish) {
          await forumService.publishPost(widget.forumId, widget.postId!);
        }
      } else {
        await forumService.createPost(
          widget.forumId,
          type: _selectedType,
          content: content,
          isDraft: !publish,
        );
      }
      if (!mounted) return;
      context.go('/forum/${widget.forumId}');
    } catch (e) {
      developer.log('Failed to save post', error: e);
      if (mounted) {
        showDesignToast(context, 'Post konnte nicht gespeichert werden.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              onPressed: () => Navigator.pop(context),
            ),
            title: widget.isEdit ? 'Beitrag bearbeiten' : 'Neuer Beitrag',
            actions: [
              if (!widget.isEdit)
                DesignIconButton(
                  icon: Icons.edit_note_rounded,
                  onPressed: _showDraftsSheet,
                ),
            ],
          ),
          if (_loading)
            Expanded(
              child: Center(child: DesignSpinner(color: tokens.primary)),
            )
          else if (_loadError != null)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline, size: 48, color: tokens.danger),
                    SizedBox(height: tokens.spaceSm),
                    DesignText(
                      _loadError!,
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                    ),
                    SizedBox(height: tokens.spaceLg),
                    DesignButton(
                      variant: DesignButtonVariant.filled,
                      label: 'Erneut versuchen',
                      onPressed: _load,
                    ),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(tokens.spaceLg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_forumName != null && _forumName!.isNotEmpty) ...[
                      Row(
                        children: [
                          Icon(
                            Icons.forum_rounded,
                            size: 16,
                            color: tokens.primary,
                          ),
                          SizedBox(width: tokens.spaceXs),
                          Flexible(
                            child: DesignText(
                              _forumName!,
                              style: DesignTextStyle.label,
                              color: tokens.primary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.spaceMd),
                    ],
                    DesignTabBar(
                      size: DesignTabBarSize.compact,
                      scrollable: true,
                      index: _types.indexWhere((t) => t.$1 == _selectedType),
                      onChanged: (i) {
                        setState(() {
                          _selectedType = _types[i].$1;
                          for (final entry in _urls) {
                            entry.dispose();
                          }
                          _urls.clear();
                        });
                      },
                      items: _types
                          .map((t) => DesignTabBarItem(icon: t.$3, label: t.$2))
                          .toList(),
                    ),
                    SizedBox(height: tokens.spaceXl),
                    DesignTextField(
                      controller: _titleController,
                      hint: 'Titel (optional)',
                      textCapitalization: TextCapitalization.words,
                    ),
                    SizedBox(height: tokens.spaceMd),
                    DesignTextField(
                      controller: _textController,
                      hint: 'Was möchtest du teilen?',
                      maxLines: null,
                      minLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                    if (_selectedType != 'text') ...[
                      SizedBox(height: tokens.spaceXl),
                      Row(
                        children: [
                          DesignText(
                            _selectedType == 'music'
                                ? 'Streaming-Links'
                                : _selectedType == 'video'
                                ? 'Video-Links'
                                : 'Links',
                            style: DesignTextStyle.subtitle,
                            color: tokens.textHigh,
                          ),
                          const Spacer(),
                          DesignIconButton(
                            icon: Icons.add_circle_outline_rounded,
                            onPressed: _addUrl,
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.spaceSm),
                      ..._urls.asMap().entries.map(
                        (entry) => _UrlField(
                          key: ValueKey(entry.key),
                          entry: entry.value,
                          type: _selectedType,
                          onRemove: () => _removeUrl(entry.key),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (!_loading && _loadError == null)
            SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  tokens.spaceLg,
                  tokens.spaceSm,
                  tokens.spaceLg,
                  tokens.spaceLg,
                ),
                child: widget.isEdit && !_isDraft
                    ? DesignButton(
                        variant: DesignButtonVariant.filled,
                        label: 'Speichern',
                        fullWidth: true,
                        loading: _submitting,
                        onPressed: _submitting || _loading
                            ? null
                            : () => _submit(publish: false),
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: DesignButton(
                              variant: DesignButtonVariant.outlined,
                              label: 'Entwurf speichern',
                              loading: _submitting,
                              onPressed: _submitting || _loading
                                  ? null
                                  : () => _submit(publish: false),
                            ),
                          ),
                          SizedBox(width: tokens.spaceMd),
                          Expanded(
                            child: DesignButton(
                              variant: DesignButtonVariant.filled,
                              label: 'Veröffentlichen',
                              loading: _submitting,
                              onPressed: _submitting || _loading
                                  ? null
                                  : () => _submit(publish: true),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

class _UrlEntry {
  final TextEditingController urlController = TextEditingController();
  String? selectedPlatform;

  void dispose() => urlController.dispose();
}

class _UrlField extends StatefulWidget {
  final _UrlEntry entry;
  final String type;
  final VoidCallback onRemove;

  const _UrlField({
    super.key,
    required this.entry,
    required this.type,
    required this.onRemove,
  });

  @override
  State<_UrlField> createState() => _UrlFieldState();
}

class _UrlFieldState extends State<_UrlField> {
  static const _musicPlatforms = <DesignPickerItem>[
    DesignPickerItem(value: 'spotify', label: 'Spotify'),
    DesignPickerItem(value: 'apple_music', label: 'Apple Music'),
    DesignPickerItem(value: 'youtube_music', label: 'YouTube Music'),
    DesignPickerItem(value: 'youtube', label: 'YouTube'),
    DesignPickerItem(value: 'other', label: 'Sonstige'),
  ];

  static const _videoPlatforms = <DesignPickerItem>[
    DesignPickerItem(value: 'youtube', label: 'YouTube'),
    DesignPickerItem(value: 'peertube', label: 'PeerTube'),
    DesignPickerItem(value: 'odysee', label: 'Odysee'),
    DesignPickerItem(value: 'tv_mediathek', label: 'TV Mediathek'),
    DesignPickerItem(value: 'other', label: 'Sonstige'),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.type == 'music' && widget.entry.selectedPlatform == null) {
      widget.entry.selectedPlatform = 'spotify';
    }
    if (widget.type == 'video' && widget.entry.selectedPlatform == null) {
      widget.entry.selectedPlatform = 'youtube';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final platformItems = widget.type == 'music'
        ? _musicPlatforms
        : _videoPlatforms;

    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spaceMd),
      child: Row(
        children: [
          if (widget.type == 'music' || widget.type == 'video') ...[
            SizedBox(
              width: 140,
              child: DesignPickerField(
                items: platformItems,
                value: widget.entry.selectedPlatform,
                onChanged: (value) =>
                    setState(() => widget.entry.selectedPlatform = value),
                hint: 'Plattform',
              ),
            ),
            SizedBox(width: tokens.spaceSm),
          ],
          Expanded(
            child: DesignTextField(
              controller: widget.entry.urlController,
              hint: 'https://...',
              keyboardType: TextInputType.url,
              suffix: DesignIconButton(
                icon: Icons.remove_circle_outline_rounded,
                onPressed: widget.onRemove,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
