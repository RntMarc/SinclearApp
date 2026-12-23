import 'dart:async';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:logging/logging.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/image_compressor.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart' as app_date;
import '../../../core/utils/url_helper.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_chat_composer.dart';
import '../../../design/widgets/composite/design_chat_date.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_message_bubble.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../forum/widgets/og_preview_card.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../../stories/models/stories_models.dart';
import '../models/chat_models.dart';
import '../services/sticker_image_processor.dart';
import 'chat_image_viewer.dart';
import 'sticker_input_bridge.dart';
import 'sticker_picker_sheet.dart';

final _log = Logger('chat.ui');

/// Eingebettete Konversations-Ansicht: Nachrichtenverlauf mit Live-Sync,
/// Composer, Read-Marking, Edit/Delete, Tippindikator und Online-Status.
///
/// Wird in [TripDetailScreen] und [TravelEventDetailScreen] als Chat-Tab
/// verwendet, sowie als Basis für den eigenen [ConversationScreen].
class ConversationBody extends StatefulWidget {
  final String conversationId;
  final String? initialReplyStoryId;

  const ConversationBody({
    super.key,
    required this.conversationId,
    this.initialReplyStoryId,
  });

  @override
  State<ConversationBody> createState() => _ConversationBodyState();
}

class _ConversationBodyState extends State<ConversationBody> {
  /// Grobe Bubble-Höhe für den Sprung zu einer noch nicht gerenderten
  /// Nachricht (variable Höhen – wird per `ensureVisible` nachjustiert).
  static const double _estimatedBubbleExtent = 90;

  final ScrollController _scroll = ScrollController();
  ChatConversation? _conversation;
  bool _loading = true;
  String? _error;
  bool _sending = false;
  AppScope? _scope;
  bool _initialized = false;
  DirectMessage? _editingMessage;
  DirectMessage? _replyTo;
  StoryDetail? _replyToStory;
  bool _focusComposer = false;
  String? _highlightedMessageId;
  Timer? _highlightTimer;
  final Map<String, GlobalKey> _messageKeys = {};

  /// Tageslabel der obersten sichtbaren Nachricht (schwebendes Datum).
  final ValueNotifier<String?> _floatingDay = ValueNotifier<String?>(null);

  /// Scroll-Viewport für die Sichtbarkeitsermittlung des schwebenden Datums.
  final GlobalKey _listKey = GlobalKey();
  bool _floatingDayScheduled = false;

  /// Abstand vom Listenende, ab dem das schwebende Datum erscheint.
  static const double _floatingDayThreshold = 24;

  /// Noch nicht gesendete Bilder als Base64 (bereits komprimiert).
  final List<String> _pendingAttachments = [];

  /// Vorgemerkter Sticker (Vorschau-Modus, Text-/Bild-Entwurf pausiert).
  StickerPrepared? _pendingSticker;

  /// Entfernt die globalen Paste-/Drop-Listener (nur im Web aktiv).
  void Function()? _disposeStickerInput;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _scope = AppScope.of(context);
    _scope!.chat.registerActive();
    _scope!.chat.watchConversation(widget.conversationId);
    _scroll.addListener(_maybeMarkRead);
    _scroll.addListener(_scheduleFloatingDay);
    _scope!.chat.addListener(_onChatChanged);
    _disposeStickerInput = registerStickerInputListeners(
      (bytes, mimeType) => unawaited(_handleIncomingStickerBytes(bytes)),
    );
    _load();
  }

  @override
  void dispose() {
    _disposeStickerInput?.call();
    _scope?.chat.removeListener(_onChatChanged);
    _scope?.chat.unwatchConversation(widget.conversationId);
    _scope?.chat.unregisterActive();
    _highlightTimer?.cancel();
    _floatingDay.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChatChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _maybeMarkRead();
      final scope = _scope;
      if (scope == null) return;
      for (final c in scope.chat.conversations) {
        if (c.id != widget.conversationId) continue;
        setState(() => _conversation = c);
        break;
      }
      _dropDeletedTargets(scope.chat.messagesOf(widget.conversationId));
      _syncFloatingDay();
    });
  }

  /// Beendet Edit-/Antwortmodus, wenn die Zielnachricht inzwischen gelöscht
  /// wurde (eigenes Löschen oder Änderung von einem anderen Gerät).
  void _dropDeletedTargets(List<DirectMessage>? messages) {
    if (messages == null) return;
    bool isGone(DirectMessage? target) =>
        target != null && messages.any((m) => m.id == target.id && m.deleted);
    if (!isGone(_editingMessage) && !isGone(_replyTo)) return;
    setState(() {
      if (isGone(_editingMessage)) _editingMessage = null;
      if (isGone(_replyTo)) _replyTo = null;
    });
  }

  Future<void> _load() async {
    final scope = _scope;
    if (scope == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    String? prefetchedPresenceUserId;
    for (final c in scope.chat.conversations) {
      if (c.id != widget.conversationId) continue;
      final otherId = c.otherUser?.id;
      if (c.type != 'group' && otherId != null) {
        prefetchedPresenceUserId = otherId;
        unawaited(scope.chat.fetchUserPresence(otherId));
      }
      break;
    }
    try {
      await scope.chat.getMessages(widget.conversationId);
      final conversation = await scope.chat.loadConversation(
        widget.conversationId,
      );
      if (!mounted) return;
      setState(() {
        _conversation = conversation;
        _loading = false;
      });
      final otherId = conversation.otherUser?.id;
      if (conversation.type != 'group' &&
          otherId != null &&
          otherId != prefetchedPresenceUserId) {
        unawaited(scope.chat.fetchUserPresence(otherId));
      }
      await _markRead();
      final storyId = widget.initialReplyStoryId;
      if (storyId != null && storyId.isNotEmpty) {
        await _loadInitialReplyStory(storyId, conversation);
      }
    } catch (e, st) {
      _log.severe('Loading conversation failed', e, st);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Konversation konnte nicht geladen werden.';
      });
    }
  }

  Future<void> _loadInitialReplyStory(
    String storyId,
    ChatConversation conversation,
  ) async {
    final scope = _scope;
    if (scope == null) return;
    if (conversation.type != 'direct') {
      if (mounted) {
        _showError('Auf Stories kann nur im 1:1-Chat geantwortet werden.');
      }
      return;
    }
    try {
      final story = await scope.stories.getStory(storyId);
      if (!mounted) return;
      final expired = !app_date
          .parseApiDate(story.expiresAt)
          .isAfter(DateTime.now());
      final isForeignAuthor = story.author.userId != scope.auth.userId;
      final matchesPartner = story.author.userId == conversation.otherUser?.id;
      if (expired || !isForeignAuthor || !matchesPartner) {
        _showError('Diese Story ist nicht mehr verfügbar.');
        return;
      }
      setState(() {
        _replyToStory = story;
        _replyTo = null;
        _editingMessage = null;
        _pendingAttachments.clear();
        _focusComposer = true;
      });
    } catch (e, st) {
      _log.warning('Loading reply story $storyId failed', e, st);
      if (mounted) _showError('Diese Story ist nicht mehr verfügbar.');
    }
  }

  Future<void> _markRead() async {
    final scope = _scope;
    if (scope == null) return;
    await scope.chat.markConversationRead(widget.conversationId);
  }

  void _maybeMarkRead() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    // reverse: true → pixels=0 ist unten (neueste Nachrichten).
    // Nutzer ist "unten" wenn pixels <= 200 (nahe am unteren Rand).
    if (position.pixels <= 200) {
      unawaited(_markRead());
    }
  }

  /// Drosselt die Neuberechnung des schwebenden Datums auf einen Lauf pro
  /// Frame.
  void _scheduleFloatingDay() {
    if (_floatingDayScheduled) return;
    _floatingDayScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _floatingDayScheduled = false;
      if (mounted) _syncFloatingDay();
    });
  }

  /// Zeigt das Tageslabel der obersten sichtbaren Nachricht über der Liste.
  void _syncFloatingDay() {
    if (!_scroll.hasClients ||
        _scroll.position.pixels <= _floatingDayThreshold) {
      _floatingDay.value = null;
      return;
    }
    final viewport = _listKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return;
    final viewportTop = viewport.localToGlobal(Offset.zero).dy;

    String? topmostId;
    var topmostTop = double.infinity;
    // ponytail: lineare Suche über die gerenderten Keys; bei sehr großen
    // Verläufen auf Sliver-Offsets umstellen.
    for (final entry in _messageKeys.entries) {
      final box = entry.value.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top + box.size.height <= viewportTop) continue;
      if (top < topmostTop) {
        topmostTop = top;
        topmostId = entry.key;
      }
    }
    final messages = _scope?.chat.messagesOf(widget.conversationId);
    if (topmostId == null || messages == null) {
      _floatingDay.value = null;
      return;
    }
    for (final message in messages) {
      if (message.id == topmostId) {
        _floatingDay.value = app_date.formatChatDayLabel(message.createdAt);
        return;
      }
    }
    _floatingDay.value = null;
  }

  // ─── Senden / Bearbeiten ──────────────────────────────────────────────

  /// Sendet eine neue Nachricht; `false`, wenn der Server sie ablehnt.
  ///
  /// Mit angehängten Bildern läuft der Versand über
  /// `POST …/messages` (Base64), sonst wie bisher über den Centrifugo-Kanal.
  Future<bool> _send(String text) async {
    final scope = _scope;
    if (scope == null) return false;
    final replyTo = _replyTo;
    final replyToStory = _replyToStory;
    final sticker = _pendingSticker;
    final images = List<String>.of(_pendingAttachments);
    setState(() => _sending = true);
    try {
      if (sticker != null) {
        await scope.chat.sendStickerMessage(
          widget.conversationId,
          bytes: sticker.bytes,
          base64Image: sticker.base64,
          mimeType: sticker.mimeType,
          width: sticker.width,
          height: sticker.height,
          replyToMessageId: replyTo?.id,
          replyToStoryId: replyToStory?.id,
        );
      } else if (replyToStory != null) {
        await scope.chat.sendMessage(
          widget.conversationId,
          text,
          replyToStoryId: replyToStory.id,
        );
      } else if (images.isEmpty) {
        await scope.chat.sendMessage(
          widget.conversationId,
          text,
          replyToMessageId: replyTo?.id,
        );
      } else {
        await scope.chat.sendImageMessage(
          widget.conversationId,
          images: images,
          caption: text,
          replyToMessageId: replyTo?.id,
        );
      }
      _maybeMarkRead();
      if (mounted) {
        setState(() {
          _replyTo = null;
          _replyToStory = null;
          _focusComposer = false;
          if (sticker != null) {
            _pendingSticker = null;
          } else if (images.isNotEmpty) {
            _pendingAttachments.clear();
          }
        });
      }
      return true;
    } on ApiException catch (e) {
      _log.warning('Sending message failed', e);
      if (mounted) {
        if (_isStoryReplyError(e.errorCode)) {
          setState(() => _replyToStory = null);
          _showError('Diese Story ist nicht mehr verfügbar.');
        } else {
          _showError(_sendErrorMessage(e));
        }
      }
      return false;
    } catch (e, st) {
      _log.warning('Sending message failed', e, st);
      if (mounted) {
        if (_isStoryReplyError('$e')) {
          setState(() => _replyToStory = null);
          _showError('Diese Story ist nicht mehr verfügbar.');
        } else {
          _showError('Senden fehlgeschlagen. Bitte erneut versuchen.');
        }
      }
      return false;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static bool _isStoryReplyError(String? error) {
    if (error == null) return false;
    return error.contains('reply_story_expired') ||
        error.contains('reply_story_not_found') ||
        error.contains('reply_story_invalid');
  }

  /// Übersetzt die Fehlercodes des Bild-Versands in eine Meldung.
  static String _sendErrorMessage(ApiException e) {
    switch (e.errorCode) {
      case 'too_many_attachments':
        return 'Maximal $kMaxAttachments Bilder pro Nachricht.';
      case 'image_missing_alpha':
        return 'Nur Bilder mit transparentem Hintergrund werden als Sticker unterstützt.';
      case 'animated_image_not_supported':
        return 'Animierte Sticker werden derzeit nicht unterstützt.';
      case 'sticker_not_editable':
        return 'Sticker können nicht bearbeitet werden.';
      case 'invalid_sticker':
        return 'Der Sticker konnte nicht gesendet werden.';
      case 'image_too_large':
      case 'image_dimensions_too_large':
      case 'invalid_image':
      case 'invalid_image_encoding':
      case 'invalid_image_format':
      case 'unsupported_image_format':
      case 'invalid_attachment':
      case 'invalid_attachment_type':
        return 'Das Bild konnte nicht verarbeitet werden.';
      case 'rate_limit_exceeded':
        return 'Zu viele Nachrichten. Bitte kurz warten.';
      case 'content_required':
        return 'Bitte Text oder ein Bild hinzufügen.';
      default:
        return 'Senden fehlgeschlagen. Bitte erneut versuchen.';
    }
  }

  /// Öffnet das lokale Sticker-Menü (analog zum Bild-Anhang-Menü).
  Future<void> _openStickerMenu() async {
    final scope = _scope;
    if (scope == null || _editingMessage != null) return;
    final result = await StickerPickerSheet.show(
      context,
      cache: scope.chat.stickerCache,
    );
    if (!mounted || result == null) return;

    switch (result) {
      case StickerPickedFromCache(:final sticker):
        final bytes = base64Decode(sticker.base64);
        setState(() {
          _pendingSticker = StickerPrepared(
            bytes: bytes,
            base64: sticker.base64,
            mimeType: sticker.mimeType,
            width: sticker.width,
            height: sticker.height,
          );
        });
        unawaited(scope.chat.stickerCache.markUsed(sticker.id));
      case StickerAddFromGallery():
        await _pickStickerFromGallery();
    }
  }

  Future<void> _pickStickerFromGallery() async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(source: ImageSource.gallery);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      await _handleIncomingStickerBytes(bytes, saveToCache: true);
    } catch (e, st) {
      _log.warning('Picking sticker image failed', e, st);
      if (mounted) _showError('Bildauswahl fehlgeschlagen.');
    }
  }

  void _onKeyboardContentInserted(KeyboardInsertedContent content) {
    final bytes = content.data;
    if (bytes == null || bytes.isEmpty) return;
    unawaited(_handleIncomingStickerBytes(bytes));
  }

  Future<void> _handleIncomingStickerBytes(
    Uint8List bytes, {
    bool allowFirstFrame = false,
    bool saveToCache = false,
  }) async {
    if (!mounted || _editingMessage != null) return;
    final result = await prepareStickerImage(
      bytes,
      allowFirstFrame: allowFirstFrame,
    );
    if (!mounted) return;

    switch (result) {
      case StickerPrepared():
        setState(() => _pendingSticker = result);
        if (saveToCache) {
          final scope = _scope;
          if (scope != null) {
            unawaited(
              scope.chat.stickerCache.save(
                bytes: result.bytes,
                mimeType: result.mimeType,
                width: result.width,
                height: result.height,
                base64Data: result.base64,
              ),
            );
          }
        }
      case StickerAnimatedError():
        await _showAnimatedStickerSheet(bytes, saveToCache: saveToCache);
      case StickerMissingAlphaError():
        _showError(
          'Nur Bilder mit transparentem Hintergrund (Alpha-Kanal) werden als '
          'Sticker unterstützt.',
        );
      case StickerTooLargeError():
        _showError('Der Sticker konnte nicht unter 200 KB komprimiert werden.');
      case StickerInvalidError():
        _showError('Dieses Bild kann nicht als Sticker verwendet werden.');
    }
  }

  Future<void> _showAnimatedStickerSheet(
    Uint8List bytes, {
    required bool saveToCache,
  }) async {
    final tokens = DesignTheme.of(context);
    final useFirstFrame = await showDesignSheet<bool>(
      context: context,
      child: Padding(
        padding: EdgeInsets.all(tokens.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignText(
              'Animierte Sticker werden nicht unterstützt',
              style: DesignTextStyle.subtitle,
              color: tokens.textHigh,
            ),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              'Möchtest du stattdessen den ersten Frame als statischen Sticker '
              'verwenden?',
              style: DesignTextStyle.body,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceLg),
            DesignButton(
              label: 'Ersten Frame verwenden',
              onPressed: () => Navigator.pop(context, true),
            ),
            SizedBox(height: tokens.spaceSm),
            DesignButton(
              label: 'Abbrechen',
              variant: DesignButtonVariant.outlined,
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
    if (useFirstFrame == true && mounted) {
      await _handleIncomingStickerBytes(
        bytes,
        allowFirstFrame: true,
        saveToCache: saveToCache,
      );
    }
  }

  Future<void> _saveReceivedSticker(DirectMessage message) async {
    final scope = _scope;
    if (scope == null || message.attachments.isEmpty) return;
    final attachment = message.attachments.first;
    try {
      Uint8List? bytes;
      if (!attachment.needsFullQuality &&
          attachment.image != null &&
          attachment.image!.isNotEmpty) {
        bytes = base64Decode(attachment.image!);
      } else {
        bytes = await scope.media.loadChatAttachment(attachment.id);
      }
      if (bytes == null || bytes.isEmpty) {
        if (mounted) _showError('Sticker konnte nicht geladen werden.');
        return;
      }
      await scope.chat.stickerCache.save(
        bytes: bytes,
        mimeType: attachment.mimeType.isNotEmpty
            ? attachment.mimeType
            : 'image/png',
        width: attachment.width,
        height: attachment.height,
      );
      if (mounted) {
        showDesignToast(
          context,
          'Sticker lokal gespeichert.',
          tone: DesignToastTone.success,
        );
      }
    } catch (e, st) {
      _log.warning('Saving received sticker failed', e, st);
      if (mounted) _showError('Sticker konnte nicht gespeichert werden.');
    }
  }

  /// Öffnet die Auswahl: Galerie (mehrfach) oder Kamera.
  Future<void> _openAttachMenu() async {
    final remaining = kMaxAttachments - _pendingAttachments.length;
    if (remaining <= 0) {
      _showError('Maximal $kMaxAttachments Bilder pro Nachricht.');
      return;
    }
    final tokens = DesignTheme.of(context);
    final source = await showDesignSheet<ImageSource>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DesignListTile(
            leading: Icon(Icons.photo_library_rounded, color: tokens.textHigh),
            title: 'Galerie',
            subtitle: 'Bis zu $remaining Bilder',
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
          DesignListTile(
            leading: Icon(Icons.photo_camera_rounded, color: tokens.textHigh),
            title: 'Kamera',
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
        ],
      ),
    );
    if (source == null) return;
    await _pickImages(source);
  }

  /// Wählt Bilder, komprimiert sie auf die API-Grenzen (2000 px / 1 MB) und
  /// hängt sie an die Nachricht an.
  Future<void> _pickImages(ImageSource source) async {
    final remaining = kMaxAttachments - _pendingAttachments.length;
    if (remaining <= 0) return;
    try {
      final picker = ImagePicker();
      final List<XFile> files;
      if (source == ImageSource.camera) {
        final shot = await picker.pickImage(source: ImageSource.camera);
        files = shot == null ? const [] : [shot];
      } else {
        files = await picker.pickMultiImage();
      }
      if (files.isEmpty) return;
      if (files.length > remaining) {
        _showError('Maximal $kMaxAttachments Bilder pro Nachricht.');
      }

      final encoded = <String>[];
      for (final file in files.take(remaining)) {
        final bytes = await file.readAsBytes();
        final compressed = compressImage(
          bytes,
          maxDimension: 2000,
          maxBytes: 1024 * 1024,
        );
        if (compressed == null) continue;
        encoded.add(base64Encode(compressed));
      }
      if (!mounted) return;
      if (encoded.isEmpty) {
        _showError('Das Bild konnte nicht verarbeitet werden.');
        return;
      }
      setState(() => _pendingAttachments.addAll(encoded));
    } catch (e, st) {
      _log.warning('Picking chat images failed', e, st);
      if (mounted) _showError('Bildauswahl fehlgeschlagen.');
    }
  }

  void _startEdit(DirectMessage message) {
    if (_sending) return;
    setState(() {
      _editingMessage = message;
      _replyTo = null;
      _replyToStory = null;
      _focusComposer = false;
    });
  }

  void _cancelEdit() {
    if (_sending) return;
    setState(() => _editingMessage = null);
  }

  void _startReply(DirectMessage message) {
    if (_sending) return;
    setState(() {
      _replyTo = message;
      _replyToStory = null;
      _editingMessage = null;
      _focusComposer = false;
    });
  }

  void _cancelReply() {
    if (_sending) return;
    setState(() {
      _replyTo = null;
      _replyToStory = null;
      _focusComposer = false;
    });
  }

  void _showError(String message) {
    showDesignToast(context, message);
  }

  /// Anzeigename eines Absenders (eigene Nachrichten als „Du").
  String _senderLabel(String senderId, String displayName) {
    if (senderId == _scope?.auth.userId) return 'Du';
    return displayName.isNotEmpty ? displayName : 'Unbekannt';
  }

  /// Speichert die Bearbeitung; `false` lässt Modus und Text stehen, damit
  /// der Nutzer erneut senden kann.
  Future<bool> _submitEdit(String newContent) async {
    final scope = _scope;
    final msg = _editingMessage;
    if (scope == null || msg == null) return false;
    setState(() => _sending = true);
    try {
      await scope.chat.editMessage(widget.conversationId, msg.id, newContent);
      if (mounted) setState(() => _editingMessage = null);
      return true;
    } on ApiException catch (e) {
      _log.warning('Editing message failed', e);
      if (mounted) {
        _showError(
          e.errorCode == 'edit_window_expired'
              ? 'Die Bearbeitungszeit ist abgelaufen.'
              : 'Bearbeitung fehlgeschlagen. Bitte erneut versuchen.',
        );
      }
      return false;
    } catch (e, st) {
      _log.warning('Editing message failed', e, st);
      if (mounted) {
        _showError('Bearbeitung fehlgeschlagen. Bitte erneut versuchen.');
      }
      return false;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ─── Löschen ──────────────────────────────────────────────────────────

  Future<void> _confirmDelete(DirectMessage message) async {
    if (_sending) return;
    final tokens = DesignTheme.of(context);
    final confirmed = await showDesignSheet<bool>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DesignText(
            'Nachricht löschen?',
            style: DesignTextStyle.title,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignText(
            'Diese Nachricht wird für alle gelöscht.',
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
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignButton(
                  variant: DesignButtonVariant.filled,
                  label: 'Löschen',
                  onPressed: () => Navigator.pop(context, true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _scope?.chat.deleteMessage(widget.conversationId, message.id);
    }
  }

  // ─── Melden / Kopieren ────────────────────────────────────────────────

  void _reportMessage(DirectMessage message) {
    showModerationRequestSheet(
      context,
      objectType: ModerationObjectType.chatMessage,
      objectId: message.id,
      objectName: message.content.isNotEmpty ? message.content : 'Nachricht',
      isOwn: message.senderId == _scope?.auth.userId,
    );
  }

  void _copyMessage(DirectMessage message) {
    Clipboard.setData(ClipboardData(text: message.content));
    showDesignToast(
      context,
      'Nachricht kopiert.',
      duration: const Duration(seconds: 2),
    );
  }

  // ─── Long-Press-Menü ──────────────────────────────────────────────────

  void _showMessageActions(DirectMessage message) {
    final isOwn = message.senderId == _scope?.auth.userId;
    final tokens = DesignTheme.of(context);
    final tilePadding = EdgeInsets.symmetric(vertical: tokens.spaceSm);

    showDesignSheet(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!message.deleted) ...[
            _reactionQuickRow(message, tokens),
            SizedBox(height: tokens.spaceSm),
            DesignListTile(
              leading: Icon(Icons.reply_rounded, color: tokens.textHigh),
              title: 'Antworten',
              padding: tilePadding,
              onTap: () {
                Navigator.pop(context);
                _startReply(message);
              },
            ),
          ],
          if (isOwn && !message.deleted) ...[
            if (canEditMessage(message))
              DesignListTile(
                leading: Icon(Icons.edit_rounded, color: tokens.textHigh),
                title: 'Bearbeiten',
                padding: tilePadding,
                onTap: () {
                  Navigator.pop(context);
                  _startEdit(message);
                },
              ),
            DesignListTile(
              leading: Icon(Icons.delete_rounded, color: tokens.danger),
              title: 'Löschen',
              padding: tilePadding,
              onTap: () {
                Navigator.pop(context);
                _confirmDelete(message);
              },
            ),
          ],
          if (!message.deleted && message.isSticker)
            DesignListTile(
              leading: Icon(Icons.bookmark_add_rounded, color: tokens.textHigh),
              title: 'Sticker speichern',
              padding: tilePadding,
              onTap: () {
                Navigator.pop(context);
                unawaited(_saveReceivedSticker(message));
              },
            ),
          if (!message.deleted && message.content.isNotEmpty)
            DesignListTile(
              leading: Icon(Icons.content_copy_rounded, color: tokens.textHigh),
              title: 'Kopieren',
              padding: tilePadding,
              onTap: () {
                Navigator.pop(context);
                _copyMessage(message);
              },
            ),
          if (message.reactions.isNotEmpty)
            DesignListTile(
              leading: Icon(Icons.groups_rounded, color: tokens.textHigh),
              title: 'Reaktionen anzeigen',
              padding: tilePadding,
              onTap: () {
                Navigator.pop(context);
                _showReactionUsers(message);
              },
            ),
          DesignListTile(
            leading: Icon(Icons.flag_rounded, color: tokens.warning),
            title: 'Melden',
            padding: tilePadding,
            onTap: () {
              Navigator.pop(context);
              _reportMessage(message);
            },
          ),
        ],
      ),
    );
  }

  /// Kompakte Emoji-Reihe im Long-Press-Menü; ein Tipp toggelt die Reaktion.
  Widget _reactionQuickRow(DirectMessage message, DesignTokens tokens) {
    final userId = _scope?.auth.userId;
    return Wrap(
      spacing: tokens.spaceSm,
      runSpacing: tokens.spaceSm,
      alignment: WrapAlignment.center,
      children: [
        for (final emoji in kReactionEmojis)
          DesignChip(
            label: emoji,
            selected: message.reactions.any(
              (r) => r.emoji == emoji && r.isMine(userId),
            ),
            onTap: () {
              Navigator.pop(context);
              _toggleReaction(message, emoji);
            },
          ),
      ],
    );
  }

  Future<void> _toggleReaction(DirectMessage message, String emoji) async {
    final scope = _scope;
    if (scope == null || _sending) return;
    try {
      await scope.chat.toggleReaction(widget.conversationId, message, emoji);
    } catch (e, st) {
      _log.warning('Reaction failed', e, st);
      if (!mounted) return;
      _showError('Reaktion fehlgeschlagen. Bitte erneut versuchen.');
    }
  }

  /// Zeigt, wer mit welchem Emoji reagiert hat (gruppiert nach Emoji).
  void _showReactionUsers(DirectMessage message) {
    final tokens = DesignTheme.of(context);
    final userId = _scope?.auth.userId;
    showDesignSheet(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DesignText(
            'Reaktionen',
            style: DesignTextStyle.title,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceMd),
          for (final reaction in message.reactions) ...[
            DesignText(
              reaction.count > 1
                  ? '${reaction.emoji} ${reaction.count}'
                  : reaction.emoji,
              style: DesignTextStyle.body,
              color: tokens.textHigh,
            ),
            for (final user in reaction.users)
              DesignListTile(
                leading: DesignAvatar(
                  imageUrl: user.avatar,
                  name: user.displayName,
                ),
                title: user.displayName.isEmpty
                    ? 'Unbekannt'
                    : user.displayName,
                subtitle: user.id == userId ? 'Das bist du' : null,
                padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
              ),
            SizedBox(height: tokens.spaceSm),
          ],
        ],
      ),
    );
  }

  // ─── Sprung zur Nachricht ─────────────────────────────────────────────

  /// Scrollt zur Nachricht [messageId] und hebt sie kurz hervor. Fehlt sie im
  /// Puffer, wird älterer Verlauf nachgeladen.
  Future<void> _jumpToMessage(String messageId) async {
    final scope = _scope;
    if (scope == null) return;

    final loaded =
        scope.chat
            .messagesOf(widget.conversationId)
            ?.any((m) => m.id == messageId) ??
        false;
    if (!loaded) {
      try {
        await scope.chat.ensureMessageLoaded(widget.conversationId, messageId);
      } catch (e, st) {
        _log.warning('ensureMessageLoaded($messageId) failed', e, st);
        return;
      }
    }
    if (!mounted) return;
    setState(() {});
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    var context = _messageKeys[messageId]?.currentContext;

    // Nachricht ist (noch) nicht gerendert: grob in die Nähe scrollen und
    // anschließend per ensureVisible exakt ausrichten.
    if (context == null && _scroll.hasClients) {
      final list = scope.chat.messagesOf(widget.conversationId) ?? const [];
      final index = list.indexWhere((m) => m.id == messageId);
      if (index < 0) return;
      final fromBottom = list.length - 1 - index;
      final target = (fromBottom * _estimatedBubbleExtent).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      await _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      context = _messageKeys[messageId]?.currentContext;
    }

    if (context != null && context.mounted) {
      await Scrollable.ensureVisible(
        context,
        alignment: 0.3,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
      );
    }
    _highlight(messageId);
  }

  void _highlight(String messageId) {
    _highlightTimer?.cancel();
    if (mounted) setState(() => _highlightedMessageId = messageId);
    _highlightTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() => _highlightedMessageId = null);
    });
  }

  // ─── Build ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final tokens = DesignTheme.of(context);

    final list = scope.chat.conversations;
    ChatConversation? conversation;
    for (final c in list) {
      if (c.id == widget.conversationId) {
        conversation = c;
        break;
      }
    }
    conversation ??= _conversation;

    final messages = scope.chat.messagesOf(widget.conversationId);

    final typingUsers = scope.chat.typingUsers[widget.conversationId] ?? [];
    // _applyTyping filtert den eigenen Nutzer bereits heraus.
    final isTyping = typingUsers.isNotEmpty;

    return Column(
      children: [
        _buildStatusRow(conversation, isTyping, tokens),
        Expanded(child: _buildBody(tokens, conversation, messages)),
      ],
    );
  }

  Widget _buildStatusRow(
    ChatConversation? conversation,
    bool isTyping,
    DesignTokens tokens,
  ) {
    if (conversation == null) return const SizedBox.shrink();
    final scope = _scope;
    final isGroup = conversation.type == 'group';
    String? label;
    var color = tokens.textLow;

    if (isTyping) {
      return _TypingIndicator(tokens: tokens);
    } else if (isGroup) {
      final total = conversation.memberCount;
      if (total != null) {
        final online = scope?.chat.presentCount(conversation.id) ?? 0;
        label = '$online von $total online';
      }
    } else {
      final otherId = conversation.otherUser?.id;
      final online =
          otherId != null &&
          scope != null &&
          scope.chat.isPresent(conversation.id, otherId);
      final onlineViaMinecraft =
          otherId != null &&
          scope != null &&
          scope.chat.isPresentInMinecraft(conversation.id, otherId);
      if (online == true && onlineViaMinecraft) {
        label = 'online in Minecraft';
        color = tokens.primary;
      } else if (online == true) {
        label = 'online';
        color = tokens.success;
      } else {
        final seen = otherId != null ? scope?.chat.lastSeenAt(otherId) : null;
        if (seen != null) label = 'zuletzt online ${_relativeTime(seen)}';
      }
    }

    if (label == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceLg,
        vertical: tokens.spaceXs,
      ),
      child: DesignText(label, style: DesignTextStyle.label, color: color),
    );
  }

  static String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.isNegative) return 'gerade eben';
    if (diff.inMinutes < 1) return 'gerade eben';
    if (diff.inMinutes < 60) return 'vor ${diff.inMinutes} Min.';
    if (diff.inHours < 24) return 'vor ${diff.inHours} Std.';
    if (diff.inDays < 7) return 'vor ${diff.inDays} Tagen';
    return app_date.formatDate(dt);
  }

  Widget _buildBody(
    DesignTokens tokens,
    ChatConversation? conversation,
    List<DirectMessage>? messages,
  ) {
    if (_loading) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DesignText(_error!, style: DesignTextStyle.body),
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              label: 'Erneut versuchen',
              variant: DesignButtonVariant.outlined,
              onPressed: _load,
            ),
          ],
        ),
      );
    }

    final userId = _scope?.auth.userId;
    final allMessages = messages ?? const <DirectMessage>[];
    final otherLastReadSeq = conversation?.otherLastReadSeq ?? 0;
    final isGroup = conversation?.type == 'group';
    final pending =
        _scope?.chat.pendingMessagesOf(widget.conversationId) ??
        const <PendingChatMessage>[];
    // Neueste zuerst: pending-Bilder unten, danach der echte Verlauf.
    final rows = <_ChatRow>[
      for (final pendingMessage in pending.reversed)
        _ChatRow.pending(pendingMessage, userId),
      for (final message in allMessages.reversed) _ChatRow.message(message),
    ];

    return Column(
      children: [
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: DesignText(
                    'Noch keine Nachrichten. Schreib die erste!',
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                  ),
                )
              : Stack(
                  children: [
                    Positioned.fill(
                      child: ListView.builder(
                        key: _listKey,
                        controller: _scroll,
                        reverse: true,
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.spaceLg,
                          vertical: tokens.spaceMd,
                        ),
                        itemCount: rows.length,
                        itemBuilder: (context, index) => _buildRow(
                          rows,
                          index,
                          tokens,
                          userId: userId,
                          otherLastReadSeq: otherLastReadSeq,
                          isGroup: isGroup,
                        ),
                      ),
                    ),
                    Positioned(
                      top: tokens.spaceXs,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: ValueListenableBuilder<String?>(
                          valueListenable: _floatingDay,
                          builder: (context, label, _) =>
                              DesignChatFloatingDate(label: label),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            tokens.spaceXs,
            tokens.spaceLg,
            tokens.spaceLg,
          ),
          child: DesignChatComposer(
            sending: _sending,
            onSend: _editingMessage != null ? _submitEdit : _send,
            editInitialText: _editingMessage?.content,
            editLabel: _editingMessage != null ? 'Nachricht bearbeiten' : null,
            onCancelEdit: _editingMessage != null ? _cancelEdit : null,
            attachments: [
              for (final image in _pendingAttachments)
                DesignComposerImage(source: 'data:image/jpeg;base64,$image'),
            ],
            onAttach: _editingMessage == null && _replyToStory == null
                ? _openAttachMenu
                : null,
            onSticker: _editingMessage == null ? _openStickerMenu : null,
            pendingSticker: _pendingSticker != null
                ? DesignComposerImage(source: _pendingSticker!.dataUri)
                : null,
            onCancelSticker: _pendingSticker != null
                ? () => setState(() => _pendingSticker = null)
                : null,
            contentInsertionConfiguration: _editingMessage == null
                ? ContentInsertionConfiguration(
                    onContentInserted: _onKeyboardContentInserted,
                    allowedMimeTypes: const [
                      'image/png',
                      'image/webp',
                      'image/gif',
                    ],
                  )
                : null,
            onRemoveAttachment: (index) =>
                setState(() => _pendingAttachments.removeAt(index)),
            allowEmptySend: _editingMessage?.hasAttachments ?? false,
            autoFocus: _focusComposer,
            replySenderName: _replyTo != null
                ? _senderLabel(_replyTo!.senderId, _replyTo!.sender.displayName)
                : null,
            replyType: _replyToStory != null ? null : _replyTo?.type,
            replyLabel: _replyToStory != null
                ? (_replyToStory!.author.displayName.isNotEmpty
                      ? 'Antwort auf Story von ${_replyToStory!.author.displayName}'
                      : 'Antwort auf Story')
                : null,
            replySnippet: _replyToStory != null
                ? (_replyToStory!.caption ?? '')
                : _replyTo?.content,
            replyThumbnail: _replyToStory?.image,
            replyAttachmentCount: _replyToStory != null
                ? 0
                : (_replyTo?.attachments.length ?? 0),
            onCancelReply: (_replyTo != null || _replyToStory != null)
                ? _cancelReply
                : null,
            onTyping: () {
              _scope?.chat.sendTyping(widget.conversationId);
            },
          ),
        ),
      ],
    );
  }

  /// Rendert eine Listenzeile inklusive Tages-Trenner und Gruppen-Metadaten.
  Widget _buildRow(
    List<_ChatRow> rows,
    int index,
    DesignTokens tokens, {
    required String? userId,
    required int otherLastReadSeq,
    required bool isGroup,
  }) {
    final row = rows[index];
    final newer = index > 0 ? rows[index - 1] : null;
    final older = index + 1 < rows.length ? rows[index + 1] : null;
    final joinsNewer =
        newer != null &&
        isSameMessageGroup(
          senderId: row.senderId,
          createdAt: row.createdAt,
          newerSenderId: newer.senderId,
          newerCreatedAt: newer.createdAt,
        );
    final joinsOlder =
        older != null &&
        isSameMessageGroup(
          senderId: older.senderId,
          createdAt: older.createdAt,
          newerSenderId: row.senderId,
          newerCreatedAt: row.createdAt,
        );
    final message = row.message;
    // Reaktionen brauchen Abstand zur nächsten Bubble.
    final tightGap = joinsNewer && (message?.reactions.isEmpty ?? true);

    final Widget bubble = message != null
        ? _buildMessageBubble(
            message,
            userId: userId,
            otherLastReadSeq: otherLastReadSeq,
            isGroup: isGroup,
            lastInGroup: !joinsNewer,
            firstInGroup: !joinsOlder,
          )
        : _buildPendingBubble(
            row.pending!,
            firstInGroup: !joinsOlder,
            lastInGroup: !joinsNewer,
          );

    final Key key = message != null
        ? _messageKeys.putIfAbsent(message.id, () => GlobalKey())
        : ValueKey<String>('pending-${row.pending!.clientId}');

    final showsDay =
        older == null ||
        app_date.daysBetween(older.createdAt, row.createdAt) != 0;

    return Padding(
      key: key,
      padding: EdgeInsets.only(
        bottom: tightGap ? tokens.spaceXs : tokens.spaceMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showsDay)
            Padding(
              padding: EdgeInsets.only(bottom: tokens.spaceSm),
              child: DesignChatDateDivider(
                label: app_date.formatChatDayLabel(row.createdAt),
              ),
            ),
          bubble,
        ],
      ),
    );
  }

  Widget _buildMessageBubble(
    DirectMessage message, {
    required String? userId,
    required int otherLastReadSeq,
    required bool isGroup,
    required bool lastInGroup,
    required bool firstInGroup,
  }) {
    final isOwn = message.senderId == userId;
    final reply = message.replyTo;
    final storyReply = message.replyToStory;
    final images = [
      for (final attachment in message.attachments)
        if (attachment.isImage) attachment,
    ];
    final stickerAttachment =
        message.isSticker && message.attachments.isNotEmpty
        ? message.attachments.first
        : null;

    if (stickerAttachment != null && !message.deleted) {
      return _StickerAttachmentBubble(
        attachment: stickerAttachment,
        message: message,
        isOwn: isOwn,
        otherLastReadSeq: otherLastReadSeq,
        isGroup: isGroup,
        firstInGroup: firstInGroup,
        lastInGroup: lastInGroup,
        highlighted: _highlightedMessageId == message.id,
        replySenderName: storyReply != null
            ? 'Story'
            : (reply != null
                  ? _senderLabel(reply.senderId, reply.sender.displayName)
                  : null),
        replyType: storyReply != null ? null : reply?.type,
        replySnippet: storyReply != null
            ? (storyReply.available ? storyReply.caption : null)
            : reply?.content,
        replyAttachmentCount: storyReply != null
            ? 0
            : (reply?.attachmentCount ?? 0),
        replyDeleted: storyReply != null ? false : (reply?.deleted ?? false),
        replyStoryThumbnail: storyReply != null && storyReply.available
            ? storyReply.thumbnail
            : null,
        replyStoryUnavailable: storyReply != null && !storyReply.available,
        onReplyTap: storyReply != null
            ? (storyReply.available && storyReply.id != null
                  ? () => context.push('/stories/${storyReply.id}')
                  : null)
            : (reply != null ? () => _jumpToMessage(reply.id) : null),
        onLongPress: _sending ? null : () => _showMessageActions(message),
        userId: userId,
        onReactionTap: _sending
            ? null
            : (emoji) => _toggleReaction(message, emoji),
      );
    }

    return DesignMessageBubble(
      text: message.content,
      isOwn: isOwn,
      viaMinecraft:
          !message.deleted && message.payload?['source'] == 'minecraft',
      time: message.createdAt,
      deleted: message.deleted,
      edited: message.editedAt != null,
      read: isOwn && message.seq <= otherLastReadSeq,
      linkPreview: _linkPreview(message),
      firstInGroup: firstInGroup,
      lastInGroup: lastInGroup,
      images: [
        for (final attachment in images)
          DesignMessageImage(
            source: attachment.image ?? '',
            width: attachment.width.toDouble(),
            height: attachment.height.toDouble(),
          ),
      ],
      onImageTap: images.isEmpty
          ? null
          : (i) => ChatImageViewer.show(
              context,
              attachments: images,
              initialIndex: i,
            ),
      onLongPress: _sending ? null : () => _showMessageActions(message),
      highlighted: _highlightedMessageId == message.id,
      replySenderName: storyReply != null
          ? 'Story'
          : (reply != null
                ? _senderLabel(reply.senderId, reply.sender.displayName)
                : null),
      replyType: storyReply != null ? null : reply?.type,
      replySnippet: storyReply != null
          ? (storyReply.available ? storyReply.caption : null)
          : reply?.content,
      replyAttachmentCount: storyReply != null
          ? 0
          : (reply?.attachmentCount ?? 0),
      replyDeleted: storyReply != null ? false : (reply?.deleted ?? false),
      replyStoryThumbnail: storyReply != null && storyReply.available
          ? storyReply.thumbnail
          : null,
      replyStoryUnavailable: storyReply != null && !storyReply.available,
      onReplyTap: storyReply != null
          ? (storyReply.available && storyReply.id != null
                ? () => context.push('/stories/${storyReply.id}')
                : null)
          : (reply != null ? () => _jumpToMessage(reply.id) : null),
      reactions: [
        for (final r in message.reactions)
          DesignReaction(
            emoji: r.emoji,
            count: r.count,
            selected: r.isMine(userId),
          ),
      ],
      onReactionTap: message.deleted || _sending
          ? null
          : (emoji) => _toggleReaction(message, emoji),
      senderName: isGroup && !isOwn
          ? (firstInGroup && message.sender.displayName.isNotEmpty
                ? message.sender.displayName
                : null)
          : null,
    );
  }

  Widget _buildPendingBubble(
    PendingChatMessage pending, {
    required bool firstInGroup,
    required bool lastInGroup,
  }) {
    if (pending.isSticker) {
      final mime = pending.stickerMimeType ?? 'image/png';
      return DesignMessageBubble(
        text: '',
        isOwn: true,
        pending: true,
        time: pending.createdAt,
        firstInGroup: firstInGroup,
        lastInGroup: lastInGroup,
        sticker: DesignMessageImage(
          source: 'data:$mime;base64,${pending.stickerBase64}',
        ),
      );
    }
    return DesignMessageBubble(
      text: pending.content,
      isOwn: true,
      pending: true,
      time: pending.createdAt,
      firstInGroup: firstInGroup,
      lastInGroup: lastInGroup,
      images: [
        for (final image in pending.images)
          DesignMessageImage(source: 'data:image/jpeg;base64,$image'),
      ],
    );
  }

  Widget? _linkPreview(DirectMessage message) {
    if (message.deleted || message.type != 'text') return null;
    final url = firstUrlIn(message.content);
    if (url == null) return null;
    return OgPreviewCard(url: url);
  }
}

/// Eine Zeile der Chat-Liste: echte oder optimistische Nachricht.
class _ChatRow {
  final DirectMessage? message;
  final PendingChatMessage? pending;
  final String senderId;
  final DateTime createdAt;

  _ChatRow.message(DirectMessage message)
    : message = message,
      pending = null,
      senderId = message.senderId,
      createdAt = message.createdAt;

  _ChatRow.pending(PendingChatMessage pending, String? ownUserId)
    : message = null,
      pending = pending,
      senderId = ownUserId ?? '',
      createdAt = pending.createdAt;
}

/// Animierter Typing-Indikator: "schreibt..." mit pulsierenden Punkten.
class _TypingIndicator extends StatefulWidget {
  final DesignTokens tokens;

  const _TypingIndicator({required this.tokens});

  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    if (MediaQuery.of(context).disableAnimations) {
      return _buildStatic(tokens);
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => _buildAnimated(tokens, _controller.value),
    );
  }

  Widget _buildStatic(DesignTokens tokens) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceLg,
        vertical: tokens.spaceXs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DesignText(
            'schreibt',
            style: DesignTextStyle.label,
            color: tokens.primary,
          ),
          SizedBox(width: tokens.spaceXs),
          _Dot(color: tokens.primary, opacity: 1.0),
          SizedBox(width: tokens.spaceXs / 2),
          _Dot(color: tokens.primary, opacity: 1.0),
          SizedBox(width: tokens.spaceXs / 2),
          _Dot(color: tokens.primary, opacity: 1.0),
        ],
      ),
    );
  }

  Widget _buildAnimated(DesignTokens tokens, double progress) {
    // Drei Punkte mit versetzter Animation
    final double phase1 = (progress * 3) % 1.0;
    final double phase2 = ((progress + 0.33) * 3) % 1.0;
    final double phase3 = ((progress + 0.66) * 3) % 1.0;

    double opacity(double phase) {
      // Pulsiert zwischen 0.3 und 1.0
      return 0.3 + 0.7 * (0.5 - (phase - 0.5).abs());
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: widget.tokens.spaceLg,
        vertical: widget.tokens.spaceXs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DesignText(
            'schreibt',
            style: DesignTextStyle.label,
            color: widget.tokens.primary,
          ),
          SizedBox(width: widget.tokens.spaceXs),
          _Dot(color: widget.tokens.primary, opacity: opacity(phase1)),
          SizedBox(width: widget.tokens.spaceXs / 2),
          _Dot(color: widget.tokens.primary, opacity: opacity(phase2)),
          SizedBox(width: widget.tokens.spaceXs / 2),
          _Dot(color: widget.tokens.primary, opacity: opacity(phase3)),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  final double opacity;

  const _Dot({required this.color, required this.opacity});

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opacity,
      child: Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      ),
    );
  }
}

/// Lädt für Sticker mit Low-Data-/Realtime-Vorschau das Original über
/// `GET /chat/attachments/{id}/full` nach und rendert den Sticker ohne Box.
class _StickerAttachmentBubble extends StatefulWidget {
  final ChatAttachment attachment;
  final DirectMessage message;
  final bool isOwn;
  final int otherLastReadSeq;
  final bool isGroup;
  final bool firstInGroup;
  final bool lastInGroup;
  final bool highlighted;
  final String? replySenderName;
  final String? replyType;
  final String? replySnippet;
  final int replyAttachmentCount;
  final bool replyDeleted;
  final String? replyStoryThumbnail;
  final bool replyStoryUnavailable;
  final VoidCallback? onReplyTap;
  final VoidCallback? onLongPress;
  final String? userId;
  final ValueChanged<String>? onReactionTap;

  const _StickerAttachmentBubble({
    required this.attachment,
    required this.message,
    required this.isOwn,
    required this.otherLastReadSeq,
    required this.isGroup,
    required this.firstInGroup,
    required this.lastInGroup,
    required this.highlighted,
    this.replySenderName,
    this.replyType,
    this.replySnippet,
    this.replyAttachmentCount = 0,
    this.replyDeleted = false,
    this.replyStoryThumbnail,
    this.replyStoryUnavailable = false,
    this.onReplyTap,
    this.onLongPress,
    this.userId,
    this.onReactionTap,
  });

  @override
  State<_StickerAttachmentBubble> createState() =>
      _StickerAttachmentBubbleState();
}

class _StickerAttachmentBubbleState extends State<_StickerAttachmentBubble> {
  String? _fullBase64;
  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requested) return;
    _requested = true;
    if (widget.attachment.needsFullQuality) {
      unawaited(_loadFull());
    }
  }

  @override
  void didUpdateWidget(covariant _StickerAttachmentBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attachment.id != widget.attachment.id) {
      _fullBase64 = null;
      _requested = true;
      if (widget.attachment.needsFullQuality) {
        unawaited(_loadFull());
      }
    }
  }

  Future<void> _loadFull() async {
    try {
      final bytes = await AppScope.of(
        context,
      ).media.loadChatAttachment(widget.attachment.id);
      if (!mounted || bytes == null || bytes.isEmpty) return;
      setState(() => _fullBase64 = base64Encode(bytes));
    } catch (e, st) {
      _log.warning('Loading full sticker attachment failed', e, st);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mime = widget.attachment.mimeType.isNotEmpty
        ? widget.attachment.mimeType
        : 'image/png';
    final source = _fullBase64 != null
        ? 'data:$mime;base64,$_fullBase64'
        : (widget.attachment.image ?? '');
    return DesignMessageBubble(
      text: '',
      isOwn: widget.isOwn,
      viaMinecraft: widget.message.payload?['source'] == 'minecraft',
      time: widget.message.createdAt,
      read: widget.isOwn && widget.message.seq <= widget.otherLastReadSeq,
      firstInGroup: widget.firstInGroup,
      lastInGroup: widget.lastInGroup,
      highlighted: widget.highlighted,
      sticker: DesignMessageImage(
        source: source,
        width: widget.attachment.width.toDouble(),
        height: widget.attachment.height.toDouble(),
      ),
      replySenderName: widget.replySenderName,
      replyType: widget.replyType,
      replySnippet: widget.replySnippet,
      replyAttachmentCount: widget.replyAttachmentCount,
      replyDeleted: widget.replyDeleted,
      replyStoryThumbnail: widget.replyStoryThumbnail,
      replyStoryUnavailable: widget.replyStoryUnavailable,
      onReplyTap: widget.onReplyTap,
      onLongPress: widget.onLongPress,
      reactions: [
        for (final r in widget.message.reactions)
          DesignReaction(
            emoji: r.emoji,
            count: r.count,
            selected: r.isMine(widget.userId),
          ),
      ],
      onReactionTap: widget.onReactionTap,
      senderName: widget.isGroup && !widget.isOwn
          ? (widget.firstInGroup && widget.message.sender.displayName.isNotEmpty
                ? widget.message.sender.displayName
                : null)
          : null,
    );
  }
}
