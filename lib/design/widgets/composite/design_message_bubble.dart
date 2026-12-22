import 'package:material_ui/material_ui.dart';

import '../../../core/image/image_provider_helper.dart';
import '../../../core/utils/date_utils.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/design_chip.dart';
import '../primitives/design_spinner.dart';

/// Model-freie Reaktions-Summary für [DesignMessageBubble].
///
/// Feature-Ebenen mappen ihre Modelle (z. B. `MessageReaction`) auf diese
/// Parameter; `lib/design/` bleibt frei von Feature-Modellen.
class DesignReaction {
  final String emoji;
  final int count;
  final bool selected;

  const DesignReaction({
    required this.emoji,
    required this.count,
    this.selected = false,
  });
}

/// Model-freies Bild einer Chat-Nachricht für [DesignMessageBubble].
///
/// [source] ist das Original als Base64 oder ein `data:`-URI (auch die
/// Low-Data-Vorschau); beide Formen löst [resolveImageProvider] auf.
class DesignMessageImage {
  final String source;
  final double width;
  final double height;

  const DesignMessageImage({
    required this.source,
    this.width = 0,
    this.height = 0,
  });

  /// Seitenverhältnis für die Einzelbild-Darstellung; 1 ohne Maße.
  double get aspectRatio => width > 0 && height > 0 ? width / height : 1.0;
}

/// Kantenlänge einer Kachel im Bild-Raster (2–5 Bilder).
const double _gridTile = 150;

/// Chat-Sprachblase, die eine einzelne Nachricht darstellt.
///
/// Eigene Nachrichten liegen rechts (Primärfarbe), fremde links
/// (Oberflächenfarbe). Gelöschte Nachrichten zeigen einen Platzhalter.
/// [linkPreview] (z. B. eine URL-Vorschau) wird unter dem Text gerendert.
/// [images] werden über dem Text als Raster gezeigt (1 Bild in voller Breite,
/// 2–5 als quadratisches Raster); [onImageTap] liefert den Index für einen
/// Vollbild-Viewer. In Gruppenchats kann [senderName] gesetzt werden, um den
/// Absendernamen über dem Text anzuzeigen (bei eigenen Nachrichten wird er
/// weggelassen). [reactions] werden als Chip-Reihe unter der Blase gezeigt.
class DesignMessageBubble extends StatelessWidget {
  /// Anzeigetext; bei [deleted] wird ein Platzhalter gezeigt.
  final String text;

  final bool isOwn;

  /// Zeitstempel, unterhalb der Blase angezeigt.
  final DateTime? time;

  final bool deleted;

  /// `true`, wenn die Nachricht nachträglich bearbeitet wurde.
  final bool edited;

  /// Kennzeichnet Nachrichten, die über die Minecraft-DM-Bridge gesendet
  /// wurden (`payload.source == "minecraft"`). Zeigt ein dezentes
  /// „via Minecraft"-Badge oberhalb des Inhalts.
  final bool viaMinecraft;

  /// Optionaler Inhalt unter dem Text (z. B. `OgPreviewCard`).
  final Widget? linkPreview;

  /// Wird bei Long-Press auf die Blase ausgelöst (z. B. Bearbeiten/Löschen).
  final VoidCallback? onLongPress;

  /// `true`, wenn die Nachricht vom Gegenüber gelesen wurde
  /// (anderer `lastReadSeq` >= `seq`). Zeigt Doppelhaken an.
  final bool read;

  /// Absendername in Gruppenchats. Wird oberhalb des Texts angezeigt,
  /// aber nicht bei eigenen oder gelöschten Nachrichten.
  final String? senderName;

  /// Name des Absenders der zitierten Nachricht (Antwort-Kontext).
  final String? replySenderName;

  /// Typ der zitierten Nachricht (`text`, `image`, `sticker`).
  final String? replyType;

  /// Gekürzter Text der zitierten Nachricht (leer/`null` ohne Antwort).
  final String? replySnippet;

  /// Anzahl der Anhänge der zitierten Nachricht (0 = keine); zeigt ein
  /// Bild-Symbol im Zitat.
  final int replyAttachmentCount;

  /// `true`, wenn die zitierte Nachricht gelöscht wurde.
  final bool replyDeleted;

  /// Optionales Vorschau-Thumbnail für Story-Zitate (`data:`-URI oder Base64).
  final String? replyStoryThumbnail;

  /// `true`, wenn eine beantwortete Story abgelaufen oder gelöscht wurde.
  final bool replyStoryUnavailable;

  /// Wird beim Tippen auf das Zitat ausgelöst (Sprung zur Originalnachricht
  /// bzw. Öffnen der aktiven Story).
  final VoidCallback? onReplyTap;

  /// Hebt die Blase kurz hervor (z. B. als Sprungziel).
  final bool highlighted;

  /// Bild-Anhänge, als Raster über dem Text gerendert (max. 5).
  final List<DesignMessageImage> images;

  /// Einzelner Sticker ohne Sprechblase/Hintergrundbox.
  final DesignMessageImage? sticker;

  /// Wird mit dem Index des angetippten Bildes aufgerufen.
  final ValueChanged<int>? onImageTap;

  /// `true`, während die Nachricht noch zum Server unterwegs ist: Bilder
  /// werden abgedunkelt und ein Spinner liegt darüber.
  final bool pending;

  /// Aggregierte Reaktionen, unter der Blase als Chips gezeigt.
  final List<DesignReaction> reactions;

  /// Wird mit dem Emoji aufgerufen, wenn eine Reaktion angetippt wird
  /// (Toggle der eigenen Reaktion).
  final ValueChanged<String>? onReactionTap;

  /// `true` für die erste Bubble einer Nachrichtengruppe (Standard).
  ///
  /// Nur sie ist oben voll gerundet; innenliegende Kanten zur nächsten Bubble
  /// sind deutlich schwächer gerundet, damit die Gruppe zusammenhängt.
  final bool firstInGroup;

  /// `true` für die letzte Bubble einer Nachrichtengruppe (Standard).
  ///
  /// Nur sie zeigt Uhrzeit und Lesestatus, ist unten voll gerundet und behält
  /// den asymmetrischen „Schwanz"; gebündelte Vorgänger bleiben ohne Meta.
  final bool lastInGroup;

  const DesignMessageBubble({
    required this.text,
    this.isOwn = false,
    this.time,
    this.deleted = false,
    this.edited = false,
    this.viaMinecraft = false,
    this.linkPreview,
    this.onLongPress,
    this.read = false,
    this.senderName,
    this.replySenderName,
    this.replyType,
    this.replySnippet,
    this.replyAttachmentCount = 0,
    this.replyDeleted = false,
    this.replyStoryThumbnail,
    this.replyStoryUnavailable = false,
    this.onReplyTap,
    this.highlighted = false,
    this.images = const [],
    this.sticker,
    this.onImageTap,
    this.pending = false,
    this.reactions = const [],
    this.onReactionTap,
    this.firstInGroup = true,
    this.lastInGroup = true,
    super.key,
  });

  Widget _buildReplyQuote(DesignTokens tokens) {
    final accent = isOwn ? tokens.onPrimary : tokens.primary;
    final bg = accent.withValues(alpha: 0.12);
    final nameColor = isOwn
        ? tokens.onPrimary.withValues(alpha: 0.9)
        : tokens.primary;
    final textColor = isOwn
        ? tokens.onPrimary.withValues(alpha: 0.85)
        : tokens.textHigh;
    final isReplySticker = replyType == 'sticker' && !replyDeleted;
    final hasImages =
        replyAttachmentCount > 0 && !replyDeleted && !isReplySticker;
    final unavailable = replyStoryUnavailable;
    final thumbProvider = !unavailable && replyStoryThumbnail != null
        ? resolveImageProvider(replyStoryThumbnail)
        : null;
    final snippet = unavailable
        ? 'Story nicht mehr verfügbar'
        : (replyDeleted
              ? 'Nachricht gelöscht'
              : (replySnippet?.trim().isNotEmpty == true
                    ? replySnippet!
                    : (isReplySticker
                          ? 'Sticker'
                          : (hasImages
                                ? _attachmentLabel(replyAttachmentCount)
                                : ''))));
    final sender = replySenderName;

    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spaceSm),
      child: GestureDetector(
        onTap: onReplyTap,
        behavior: HitTestBehavior.opaque,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          child: ColoredBox(
            color: bg,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 3, color: accent),
                  if (thumbProvider != null)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        tokens.spaceSm,
                        tokens.spaceXs,
                        0,
                        tokens.spaceXs,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                        child: Image(
                          image: thumbProvider,
                          width: 36,
                          height: 48,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.spaceSm,
                        vertical: tokens.spaceXs,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (sender != null && sender.isNotEmpty)
                            DesignText(
                              sender,
                              style: DesignTextStyle.label,
                              color: nameColor,
                            ),
                          if (snippet.isNotEmpty)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (hasImages || isReplySticker)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      right: tokens.spaceXs,
                                      top: 1,
                                    ),
                                    child: Icon(
                                      isReplySticker
                                          ? Icons.sticky_note_2_rounded
                                          : Icons.image_rounded,
                                      size: 14,
                                      color: textColor,
                                    ),
                                  ),
                                Expanded(
                                  child: DesignText(
                                    snippet,
                                    style: DesignTextStyle.label,
                                    color: (replyDeleted || unavailable)
                                        ? textColor.withValues(alpha: 0.7)
                                        : textColor,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _attachmentLabel(int count) =>
      count == 1 ? 'Bild' : '$count Bilder';

  /// Bild-Raster: ein Bild in voller Breite, 2–5 als quadratisches Raster.
  Widget _buildImages(DesignTokens tokens) {
    final gap = tokens.spaceXs;

    Widget tile(int index) {
      final provider = resolveImageProvider(images[index].source);
      return GestureDetector(
        onTap: onImageTap == null ? null : () => onImageTap!(index),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          child: provider == null
              ? ColoredBox(
                  color: tokens.textHigh.withValues(alpha: 0.08),
                  child: Center(
                    child: Icon(
                      Icons.broken_image_rounded,
                      size: 22,
                      color: isOwn ? tokens.onPrimary : tokens.textLow,
                    ),
                  ),
                )
              : Image(
                  image: provider,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
        ),
      );
    }

    final content = images.length == 1
        ? ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: AspectRatio(
              aspectRatio: images.first.aspectRatio.clamp(0.8, 1.9),
              child: tile(0),
            ),
          )
        : Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < images.length; i++)
                SizedBox(width: _gridTile, height: _gridTile, child: tile(i)),
            ],
          );

    if (!pending) return content;
    return Stack(
      children: [
        Opacity(opacity: 0.6, child: content),
        Positioned.fill(
          child: Center(
            child: DesignSpinner(
              size: 22,
              strokeWidth: 2,
              color: isOwn ? tokens.onPrimary : tokens.primary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSticker(DesignTokens tokens, DesignMessageImage stickerImage) {
    final provider = resolveImageProvider(stickerImage.source);
    final Widget visual = provider == null
        ? SizedBox(
            width: 96,
            height: 96,
            child: Center(
              child: Icon(
                Icons.broken_image_rounded,
                size: 36,
                color: tokens.textLow,
              ),
            ),
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 184, maxHeight: 184),
            child: Image(
              image: provider,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          );

    if (!pending) return visual;
    return Stack(
      alignment: Alignment.center,
      children: [
        Opacity(opacity: 0.6, child: visual),
        DesignSpinner(size: 22, strokeWidth: 2, color: tokens.primary),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final bg = isOwn ? tokens.primary : tokens.surfaceVariant;
    final fg = isOwn ? tokens.onPrimary : tokens.textHigh;
    // Angrenzende Kanten einer Gruppe bleiben leicht, aber deutlich schwächer
    // gerundet als die außenliegenden Ecken.
    final connectedRadius = tokens.radiusSm / 2;
    final activeSticker = !deleted ? sticker : null;
    final hasReply =
        replySnippet != null ||
        replyType == 'sticker' ||
        replyStoryThumbnail != null ||
        replyStoryUnavailable;

    final Widget bubble = activeSticker != null
        ? GestureDetector(
            onLongPress: onLongPress,
            behavior: HitTestBehavior.opaque,
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.78,
              ),
              decoration: highlighted
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(tokens.radiusLg),
                      border: Border.all(color: tokens.accentA, width: 2),
                    )
                  : null,
              child: Column(
                crossAxisAlignment: isOwn
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasReply)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.spaceSm,
                        vertical: tokens.spaceXs,
                      ),
                      decoration: BoxDecoration(
                        color: bg.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(tokens.radiusMd),
                      ),
                      child: _buildReplyQuote(tokens),
                    ),
                  if (viaMinecraft)
                    Padding(
                      padding: EdgeInsets.only(bottom: tokens.spaceXs),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.view_in_ar_rounded,
                            size: 12,
                            color: tokens.textLow,
                          ),
                          SizedBox(width: tokens.spaceXs),
                          DesignText(
                            'via Minecraft',
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                          ),
                        ],
                      ),
                    ),
                  if (senderName != null && !isOwn)
                    Padding(
                      padding: EdgeInsets.only(bottom: tokens.spaceXs),
                      child: DesignText(
                        senderName!,
                        style: DesignTextStyle.label,
                        color: tokens.primary,
                      ),
                    ),
                  _buildSticker(tokens, activeSticker),
                ],
              ),
            ),
          )
        : GestureDetector(
            onLongPress: onLongPress,
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.78,
              ),
              padding: EdgeInsets.symmetric(
                horizontal: tokens.spaceMd,
                vertical: tokens.spaceSm,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(
                    firstInGroup ? tokens.radiusLg : connectedRadius,
                  ),
                  topRight: Radius.circular(
                    firstInGroup ? tokens.radiusLg : connectedRadius,
                  ),
                  bottomLeft: Radius.circular(
                    !lastInGroup
                        ? connectedRadius
                        : (isOwn ? tokens.radiusLg : tokens.radiusSm),
                  ),
                  bottomRight: Radius.circular(
                    !lastInGroup
                        ? connectedRadius
                        : (isOwn ? tokens.radiusSm : tokens.radiusLg),
                  ),
                ),
                border: highlighted
                    ? Border.all(color: tokens.accentA, width: 2)
                    : null,
                boxShadow: isOwn ? tokens.glowShadow : tokens.surfaceShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (deleted)
                    DesignText(
                      'Nachricht gelöscht',
                      style: DesignTextStyle.label,
                      color: isOwn
                          ? tokens.onPrimary.withValues(alpha: 0.7)
                          : tokens.textLow,
                    )
                  else ...[
                    if (hasReply) _buildReplyQuote(tokens),
                    if (viaMinecraft)
                      Padding(
                        padding: EdgeInsets.only(bottom: tokens.spaceXs),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.view_in_ar_rounded,
                              size: 12,
                              color: isOwn
                                  ? tokens.onPrimary.withValues(alpha: 0.75)
                                  : tokens.textLow,
                            ),
                            SizedBox(width: tokens.spaceXs),
                            DesignText(
                              'via Minecraft',
                              style: DesignTextStyle.label,
                              color: isOwn
                                  ? tokens.onPrimary.withValues(alpha: 0.75)
                                  : tokens.textLow,
                            ),
                          ],
                        ),
                      ),
                    if (senderName != null && !isOwn)
                      Padding(
                        padding: EdgeInsets.only(bottom: tokens.spaceXs),
                        child: DesignText(
                          senderName!,
                          style: DesignTextStyle.label,
                          color: tokens.primary,
                        ),
                      ),
                    if (images.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: text.trim().isEmpty ? 0 : tokens.spaceXs,
                        ),
                        child: _buildImages(tokens),
                      ),
                    if (text.trim().isNotEmpty)
                      DesignText(
                        text,
                        style: DesignTextStyle.body,
                        color: fg,
                        linkColor: isOwn ? tokens.onPrimary : null,
                      ),
                    if (edited)
                      Padding(
                        padding: EdgeInsets.only(top: tokens.spaceXs),
                        child: DesignText(
                          'bearbeitet',
                          style: DesignTextStyle.label,
                          color: isOwn
                              ? tokens.onPrimary.withValues(alpha: 0.7)
                              : tokens.textLow,
                        ),
                      ),
                  ],
                  if (linkPreview != null) ...[
                    SizedBox(height: tokens.spaceSm),
                    linkPreview!,
                  ],
                ],
              ),
            ),
          );

    final time = this.time;
    return Column(
      crossAxisAlignment: isOwn
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        bubble,
        if (reactions.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(
              top: tokens.spaceSm,
              left: tokens.spaceSm,
              right: tokens.spaceSm,
            ),
            child: Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              alignment: isOwn ? WrapAlignment.end : WrapAlignment.start,
              children: [
                for (final reaction in reactions)
                  Semantics(
                    button: onReactionTap != null,
                    label: 'Reaktion ${reaction.emoji}, ${reaction.count} Mal',
                    child: DesignChip(
                      label: reaction.count > 1
                          ? '${reaction.emoji} ${reaction.count}'
                          : reaction.emoji,
                      selected: reaction.selected,
                      onTap: onReactionTap == null
                          ? null
                          : () => onReactionTap!(reaction.emoji),
                    ),
                  ),
              ],
            ),
          ),
        if (lastInGroup)
          Padding(
            padding: EdgeInsets.only(
              top: tokens.spaceXs,
              left: tokens.spaceSm,
              right: tokens.spaceSm,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (time != null)
                  DesignText(
                    formatTime(time),
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                if (isOwn && read) ...[
                  SizedBox(width: tokens.spaceXs),
                  Icon(Icons.done_all_rounded, size: 14, color: tokens.primary),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
