import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/image/image_provider_helper.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/design_icon_button.dart';
import '../primitives/design_spinner.dart';
import '../primitives/press_scale.dart';

/// Eingabefeld am unteren Rand einer Chat-Konversation.
///
/// Mehrzeilige Texteingabe (max. 2000 Zeichen, serverseitiges Limit) mit
/// Senden-Button und optionalem Anhang-Button. Während [sending] wird ein
/// Ladeindikator gezeigt und das Senden gesperrt, bis der Server geantwortet
/// hat.
///
/// **Bild-Anhänge:** [attachments] erscheinen als Vorschau-Leiste über dem
/// Eingabefeld (einzeln entfernbar über [onRemoveAttachment]); [onAttach]
/// öffnet die Auswahl im Feature (Galerie/Kamera). Solange ein Anhang
/// vorliegt, darf der Text leer sein (Bild ohne Bildunterschrift).
///
/// **Edit-Modus:** Wird [editInitialText] gesetzt, wechselt der Composer
/// in den Bearbeitungsmodus — der Text wird vorausgefüllt, ein Label mit
/// Abbrechen-Button erscheint über dem Eingabefeld, und das Sende-Icon
/// wechselt zu einem Häkchen. Beim Verlassen des Modus (Speichern oder
/// Abbrechen) kehrt der vorherige Entwurf zurück, damit ein gespeicherter
/// Nachrichtentext nicht als neue Nachricht im Feld stehen bleibt.
class DesignChatComposer extends StatefulWidget {
  final String hintText;

  /// `true`, während die Nachricht auf den Server gesendet wird.
  final bool sending;

  /// Meldet den Text und liefert `true`, wenn das Senden erfolgreich war.
  /// Nur dann leert der Composer das Feld; bei `false` bleibt der Text zum
  /// erneuten Senden stehen.
  final Future<bool> Function(String) onSend;

  /// Wenn gesetzt, wird der Composer im Bearbeitungsmodus angezeigt mit
  /// diesem Text als Startwert. Der Parent muß [onCancelEdit] aufrufen,
  /// um den Modus zu verlassen.
  final String? editInitialText;

  /// Label über dem Eingabefeld im Edit-Modus (z. B. „Nachricht bearbeiten").
  final String? editLabel;

  /// Wird im Edit-Modus beim Tippen auf den Abbrechen-Button aufgerufen.
  final VoidCallback? onCancelEdit;

  /// Antwort-Modus: Name des Absenders der zitierten Nachricht.
  final String? replySenderName;

  /// Antwort-Modus: optionales eigenes Label (z. B. „Antwort auf Story von Alice").
  final String? replyLabel;

  /// Antwort-Modus: gekürzter Text der zitierten Nachricht bzw. Story-Caption.
  final String? replySnippet;

  /// Antwort-Modus: optionales Vorschaubild (Base64 oder `data:`-URI) für
  /// Story-Zitate im Banner.
  final String? replyThumbnail;

  /// Antwort-Modus: Typ der zitierten Nachricht (`text`, `image`, `sticker`).
  final String? replyType;

  /// Antwort-Modus: Anzahl der Anhänge der zitierten Nachricht (0 = keine).
  /// Zeigt ein Bild-Symbol im Banner.
  final int replyAttachmentCount;

  /// Antwort-Modus: wird beim Abbrechen der Antwort aufgerufen.
  final VoidCallback? onCancelReply;

  /// Fokussiert das Eingabefeld automatisch (z. B. beim Öffnen über „Auf
  /// Story antworten").
  final bool autoFocus;

  /// Wird bei jeder Texteingabe aufgerufen (z. B. für Tippindikator).
  final VoidCallback? onTyping;

  /// Angehängte, noch nicht gesendete Bilder als `data:`-URI (Base64).
  final List<DesignComposerImage> attachments;

  /// Wird mit dem Index des zu entfernenden Anhangs aufgerufen.
  final ValueChanged<int>? onRemoveAttachment;

  /// Öffnet die Bildauswahl; `null` blendet den Anhang-Button aus.
  final VoidCallback? onAttach;

  /// Öffnet das Sticker-Menü; `null` blendet den Sticker-Button aus.
  final VoidCallback? onSticker;

  /// Vorgemerkter Sticker (Vorschau-Modus ohne Text-/Bildeingabe).
  final DesignComposerImage? pendingSticker;

  /// Bricht die Sticker-Vorschau ab und stellt den vorherigen Entwurf wieder her.
  final VoidCallback? onCancelSticker;

  /// Ermöglicht das Einfügen von Bildern/Stickern direkt aus Tastatur-Apps
  /// (z. B. Android `CommitContent` für Gboard / Samsung Keyboard).
  final ContentInsertionConfiguration? contentInsertionConfiguration;

  /// Obergrenze der Anhänge (Senden-Button bleibt bis dahin aktiv).
  final int maxAttachments;

  /// Erlaubt leeres Senden ohne Anhänge (z. B. Bildunterschrift entfernen).
  final bool allowEmptySend;

  const DesignChatComposer({
    this.hintText = 'Nachricht schreiben...',
    this.sending = false,
    required this.onSend,
    this.editInitialText,
    this.editLabel,
    this.onCancelEdit,
    this.replySenderName,
    this.replyLabel,
    this.replySnippet,
    this.replyThumbnail,
    this.replyType,
    this.replyAttachmentCount = 0,
    this.onCancelReply,
    this.autoFocus = false,
    this.onTyping,
    this.attachments = const [],
    this.onRemoveAttachment,
    this.onAttach,
    this.onSticker,
    this.pendingSticker,
    this.onCancelSticker,
    this.contentInsertionConfiguration,
    this.maxAttachments = 5,
    this.allowEmptySend = false,
    super.key,
  });

  @override
  State<DesignChatComposer> createState() => _DesignChatComposerState();
}

/// Model-freies Vorschaubild in der Anhang-Leiste des Composer.
class DesignComposerImage {
  /// `data:`-URI (Base64) des komprimierten Bildes.
  final String source;

  const DesignComposerImage({required this.source});
}

class _DesignChatComposerState extends State<DesignChatComposer> {
  static const _maxLength = 2000;
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  /// Text, der vor dem Start der Bearbeitung im Feld stand.
  String _draftBeforeEdit = '';

  /// Lokales Lock: gesetzt, bevor auf den Server gewartet wird, damit ein
  /// zweiter Tap/Enter im selben Frame keinen zweiten Request auslöst.
  bool _submitting = false;

  bool get _isEditing => widget.editInitialText != null;

  bool get _hasSticker => widget.pendingSticker != null && !_isEditing;

  bool get _busy => _submitting || widget.sending;

  /// Text darf leer sein, wenn Anhänge oder ein Sticker vorliegen oder der
  /// Parent es erlaubt (Bildnachricht mit leerer Bildunterschrift bearbeiten).
  bool get _canSendEmpty =>
      _hasSticker || widget.attachments.isNotEmpty || widget.allowEmptySend;

  @override
  void initState() {
    super.initState();
    final initial = widget.editInitialText;
    if (initial != null) {
      _fillWithEditText(initial);
    } else if (widget.autoFocus) {
      _requestFocusAfterFrame();
    }
  }

  @override
  void didUpdateWidget(covariant DesignChatComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasEditing = oldWidget.editInitialText != null;
    final isEditing = widget.editInitialText != null;
    if (!wasEditing && isEditing) {
      _draftBeforeEdit = _controller.text;
      _fillWithEditText(widget.editInitialText);
    } else if (wasEditing &&
        isEditing &&
        oldWidget.editInitialText != widget.editInitialText) {
      // Wechsel des Bearbeitungsziels: Entwurf bleibt gesichert.
      _fillWithEditText(widget.editInitialText);
    } else if (wasEditing && !isEditing) {
      // Speichern oder Abbrechen: der Text der bearbeiteten Nachricht darf
      // nicht als neue Nachricht im Feld zurückbleiben.
      _controller.text = _draftBeforeEdit;
      _draftBeforeEdit = '';
    } else if (!oldWidget.autoFocus && widget.autoFocus && !isEditing) {
      _requestFocusAfterFrame();
    }
  }

  void _requestFocusAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
    });
  }

  void _fillWithEditText(String? text) {
    _controller.text = text ?? '';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final sendingSticker = _hasSticker;
    final text = sendingSticker ? '' : _controller.text.trim();
    if (_busy) return;
    if (text.isEmpty && !_canSendEmpty) return;
    final wasEditing = _isEditing;
    setState(() => _submitting = true);
    try {
      final sent = await widget.onSend(text);
      if (!mounted || !sent) return;
      // Sticker-Versand lässt einen pausierten Text-Entwurf unangetastet.
      if (!wasEditing && !sendingSticker && _controller.text.trim() == text) {
        _controller.clear();
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _insertNewline() {
    final value = _controller.value;
    final selection = value.selection;
    final text = value.text;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final updated = text.replaceRange(start, end, '\n');
    if (updated.length > _maxLength) return;
    _controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + 1),
    );
    widget.onTyping?.call();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isShiftPressed) {
      if (event is KeyDownEvent) _insertNewline();
      return KeyEventResult.handled;
    }
    if (keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final composing = _controller.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) _send();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_isEditing)
          _ComposerBanner(
            icon: Icons.edit_rounded,
            label: widget.editLabel ?? 'Nachricht bearbeiten',
            onCancel: _busy ? null : widget.onCancelEdit,
          )
        else if (widget.replySnippet != null ||
            widget.replyType == 'sticker' ||
            widget.replyAttachmentCount > 0 ||
            widget.replyLabel != null ||
            widget.replyThumbnail != null)
          _ComposerBanner(
            icon: widget.replyType == 'sticker'
                ? Icons.sticky_note_2_rounded
                : (widget.replyAttachmentCount > 0
                      ? Icons.image_rounded
                      : (widget.replyThumbnail != null
                            ? Icons.amp_stories_rounded
                            : Icons.reply_rounded)),
            thumbnail: widget.replyThumbnail,
            label:
                widget.replyLabel ??
                'Antwort an '
                    '${widget.replySenderName?.isNotEmpty == true ? widget.replySenderName : 'Nachricht'}',
            snippet: widget.replySnippet?.isNotEmpty == true
                ? widget.replySnippet
                : (widget.replyType == 'sticker'
                      ? 'Sticker'
                      : (widget.replyAttachmentCount > 0
                            ? (widget.replyAttachmentCount == 1
                                  ? 'Bild'
                                  : '${widget.replyAttachmentCount} Bilder')
                            : widget.replySnippet)),
            onCancel: _busy ? null : widget.onCancelReply,
          ),
        Container(
          decoration: BoxDecoration(
            color: tokens.surfaceVariant.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(tokens.radiusLg),
          ),
          padding: EdgeInsets.all(tokens.spaceMd),
          child: _hasSticker
              ? _StickerPreviewRow(
                  source: widget.pendingSticker!.source,
                  busy: _busy,
                  onCancel: widget.onCancelSticker,
                  onSend: _send,
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.attachments.isNotEmpty && !_isEditing)
                      Padding(
                        padding: EdgeInsets.only(bottom: tokens.spaceSm),
                        child: SizedBox(
                          height: _attachmentSize,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: widget.attachments.length,
                            separatorBuilder: (_, _) =>
                                SizedBox(width: tokens.spaceXs),
                            itemBuilder: (context, index) => _AttachmentThumb(
                              source: widget.attachments[index].source,
                              onRemove:
                                  _busy || widget.onRemoveAttachment == null
                                  ? null
                                  : () => widget.onRemoveAttachment!(index),
                            ),
                          ),
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (widget.onAttach != null && !_isEditing)
                          Padding(
                            padding: EdgeInsets.only(right: tokens.spaceXs),
                            child: Opacity(
                              opacity:
                                  _busy ||
                                      widget.attachments.length >=
                                          widget.maxAttachments
                                  ? 0.4
                                  : 1,
                              child: DesignIconButton(
                                size: _composerButtonSize,
                                icon: Icons.add_photo_alternate_rounded,
                                semanticLabel: 'Bild anhängen',
                                onPressed:
                                    _busy ||
                                        widget.attachments.length >=
                                            widget.maxAttachments
                                    ? null
                                    : widget.onAttach,
                              ),
                            ),
                          ),
                        if (widget.onSticker != null && !_isEditing)
                          Padding(
                            padding: EdgeInsets.only(right: tokens.spaceXs),
                            child: Opacity(
                              opacity: _busy ? 0.4 : 1,
                              child: DesignIconButton(
                                size: _composerButtonSize,
                                icon: Icons.sticky_note_2_rounded,
                                semanticLabel: 'Sticker auswählen',
                                onPressed: _busy ? null : widget.onSticker,
                              ),
                            ),
                          ),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            excludeFromSemantics: true,
                            onTap: _focusNode.requestFocus,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: _composerMinHeight,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Focus(
                                    canRequestFocus: false,
                                    skipTraversal: true,
                                    includeSemantics: false,
                                    onKeyEvent: _handleKeyEvent,
                                    child: Material(
                                      type: MaterialType.transparency,
                                      child: TextField(
                                        controller: _controller,
                                        focusNode: _focusNode,
                                        textCapitalization:
                                            TextCapitalization.sentences,
                                        textInputAction: TextInputAction.send,
                                        contentInsertionConfiguration: widget
                                            .contentInsertionConfiguration,
                                        maxLines: null,
                                        maxLength: _maxLength,
                                        style: tokens.bodyStyle(
                                          tokens.textHigh,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: widget.hintText,
                                          hintStyle: tokens.bodyStyle(
                                            tokens.textLow,
                                          ),
                                          border: InputBorder.none,
                                          isCollapsed: true,
                                          counterText: '',
                                        ),
                                        onChanged: (_) =>
                                            widget.onTyping?.call(),
                                        onEditingComplete: () {
                                          // Fokus behalten, damit die Tastatur beim
                                          // Senden offen bleibt.
                                        },
                                        onSubmitted: (_) => _send(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: tokens.spaceSm),
                        if (_busy)
                          SizedBox(
                            width: _composerMinHeight,
                            height: _composerMinHeight,
                            child: Center(
                              child: DesignSpinner(
                                size: 20,
                                strokeWidth: 2,
                                color: tokens.primary,
                              ),
                            ),
                          )
                        else
                          DesignIconButton(
                            size: _composerButtonSize,
                            icon: _isEditing
                                ? Icons.check_rounded
                                : Icons.send_rounded,
                            tinted: true,
                            semanticLabel: _isEditing
                                ? 'Änderung speichern'
                                : 'Nachricht senden',
                            onPressed: _send,
                          ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Kantenlänge der Anhang-Vorschau im Composer.
const double _attachmentSize = 64;

/// Visuelle Kantenlänge der Composer-Buttons; das Touch-Ziel bleibt 44×44.
const double _composerButtonSize = 40;

/// Mindesthöhe der Eingabezeile und Touch-Ziel der Composer-Buttons.
const double _composerMinHeight = 44;

/// Einzelne Vorschau eines noch nicht gesendeten Stickers ohne Box-Füllung.
class _StickerPreviewRow extends StatelessWidget {
  final String source;
  final bool busy;
  final VoidCallback? onCancel;
  final VoidCallback onSend;

  const _StickerPreviewRow({
    required this.source,
    required this.busy,
    this.onCancel,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final provider = resolveImageProvider(source);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 132,
                    maxHeight: 132,
                  ),
                  child: provider == null
                      ? Icon(
                          Icons.broken_image_rounded,
                          size: 40,
                          color: tokens.textLow,
                        )
                      : Image(
                          image: provider,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                        ),
                ),
                if (onCancel != null && !busy)
                  Positioned(
                    top: -6,
                    right: -6,
                    child: Semantics(
                      button: true,
                      label: 'Sticker entfernen',
                      child: PressScale(
                        onTap: onCancel,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: tokens.surface.withValues(alpha: 0.92),
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: tokens.textHigh,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SizedBox(width: tokens.spaceSm),
        if (busy)
          SizedBox(
            width: _composerMinHeight,
            height: _composerMinHeight,
            child: Center(
              child: DesignSpinner(
                size: 20,
                strokeWidth: 2,
                color: tokens.primary,
              ),
            ),
          )
        else
          DesignIconButton(
            size: _composerButtonSize,
            icon: Icons.send_rounded,
            tinted: true,
            semanticLabel: 'Sticker senden',
            onPressed: onSend,
          ),
      ],
    );
  }
}

/// Einzelne Vorschau eines noch nicht gesendeten Bildes mit Entfernen-Badge.
class _AttachmentThumb extends StatelessWidget {
  final String source;

  /// `null` deaktiviert das Entfernen (z. B. während gesendet wird).
  final VoidCallback? onRemove;

  const _AttachmentThumb({required this.source, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final provider = resolveImageProvider(source);
    return SizedBox(
      width: _attachmentSize,
      height: _attachmentSize,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              child: provider == null
                  ? ColoredBox(color: tokens.surfaceVariant)
                  : Image(image: provider, fit: BoxFit.cover),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: 2,
              right: 2,
              child: Semantics(
                button: true,
                label: 'Bild entfernen',
                child: PressScale(
                  onTap: onRemove,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.surface.withValues(alpha: 0.9),
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: tokens.textHigh,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kontext-Banner über dem Eingabefeld (Edit- oder Antwort-Modus).
class _ComposerBanner extends StatelessWidget {
  final IconData icon;
  final String? thumbnail;
  final String label;
  final String? snippet;

  /// `null` deaktiviert den Abbrechen-Button (z. B. während gesendet wird).
  final VoidCallback? onCancel;

  const _ComposerBanner({
    required this.icon,
    this.thumbnail,
    required this.label,
    this.snippet,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final text = snippet;
    final thumbProvider = thumbnail != null
        ? resolveImageProvider(thumbnail)
        : null;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceMd,
        vertical: tokens.spaceSm,
      ),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant.withValues(alpha: 0.5),
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusLg),
        ),
      ),
      child: Row(
        children: [
          if (thumbProvider != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              child: Image(
                image: thumbProvider,
                width: 28,
                height: 38,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            )
          else
            Icon(icon, size: 16, color: tokens.primary),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DesignText(
                  label,
                  style: DesignTextStyle.label,
                  color: tokens.primary,
                ),
                if (text != null && text.isNotEmpty)
                  DesignText(
                    text,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          Opacity(
            opacity: onCancel == null ? 0.4 : 1,
            child: DesignIconButton(
              icon: Icons.close_rounded,
              onPressed: onCancel,
            ),
          ),
        ],
      ),
    );
  }
}
