import '../../../core/image/image_provider_helper.dart';
import '../../../core/utils/date_utils.dart';

/// Allowlist der Reaktions-Emojis. Spiegelt exakt
/// `MessageReactionService::ALLOWED_EMOJIS` der API (normalisiert, ohne
/// Unicode-Variation-Selectoren).
const List<String> kReactionEmojis = [
  '👍',
  '❤',
  '😂',
  '😮',
  '😢',
  '🎉',
  '🔥',
  '👏',
];

/// Maximale Zeichenzahl des serverseitig gekürzten Zitats. Spiegelt
/// `DirectMessageService::REPLY_PREVIEW_LENGTH`.
const int kReplyPreviewLength = 150;

/// Maximale Anzahl an Bild-Anhängen pro Nachricht. Spiegelt
/// `DirectMessageService::MAX_ATTACHMENTS`.
const int kMaxAttachments = 5;

/// Zeitfenster, in dem die API eine Bearbeitung eigener Nachrichten erlaubt.
/// Spiegelt `DirectMessageService::EDIT_WINDOW_SECONDS`.
const Duration kMessageEditWindow = Duration(minutes: 10);

/// Zeitfenster, in dem aufeinanderfolgende Nachrichten desselben Absenders
/// gebündelt dargestellt werden.
const Duration kMessageGroupWindow = Duration(minutes: 2);

/// Ob [newerCreatedAt] mit [createdAt] zu einer Nachrichtengruppe gehört.
///
/// Gebündelt wird nur bei gleichem Absender, gleichem Kalendertag und einem
/// Abstand bis einschließlich [kMessageGroupWindow]; ein Datumswechsel trennt
/// die Gruppe unabhängig vom Zeitabstand.
bool isSameMessageGroup({
  required String senderId,
  required DateTime createdAt,
  required String newerSenderId,
  required DateTime newerCreatedAt,
}) {
  if (senderId != newerSenderId) return false;
  if (daysBetween(createdAt, newerCreatedAt) != 0) return false;
  return newerCreatedAt.difference(createdAt) <= kMessageGroupWindow;
}

/// Nutzer-Kurzform, wie sie die Chat-Endpunkte liefern (`id`,
/// `displayName`, `avatar`).
class ChatUser {
  final String id;
  final String displayName;
  final String? avatar;

  const ChatUser({required this.id, this.displayName = '', this.avatar});

  factory ChatUser.fromJson(Map<String, dynamic> json) => ChatUser(
    id: json['id'] as String? ?? '',
    displayName: json['displayName'] as String? ?? '',
    avatar: json['avatar'] as String?,
  );
}

/// Bild-Anhang einer Nachricht.
///
/// [image] ist im Normalfall das Original als Base64 (ohne `data:`-Präfix);
/// im Low-Data-Modus und **immer** in Echtzeit-Events ein Vorschau-Data-URI
/// ([isPreview]). Das Original lädt der Client über
/// `GET /chat/attachments/{id}/full` nach.
class ChatAttachment {
  final String id;
  final String kind;
  final String? image;
  final String mimeType;
  final int width;
  final int height;
  final int sizeBytes;
  final int position;

  const ChatAttachment({
    required this.id,
    this.kind = 'image',
    this.image,
    this.mimeType = '',
    this.width = 0,
    this.height = 0,
    this.sizeBytes = 0,
    this.position = 0,
  });

  factory ChatAttachment.fromJson(Map<String, dynamic> json) => ChatAttachment(
    id: json['id'] as String? ?? '',
    kind: json['kind'] as String? ?? 'image',
    image: json['image'] as String?,
    mimeType: json['mimeType'] as String? ?? '',
    width: (json['width'] as num?)?.toInt() ?? 0,
    height: (json['height'] as num?)?.toInt() ?? 0,
    sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    position: (json['position'] as num?)?.toInt() ?? 0,
  );

  bool get isImage => kind == 'image';

  bool get isSticker => kind == 'sticker';

  /// Seitenverhältnis für die Bubble-Darstellung; 1 bei fehlenden Maßen.
  double get aspectRatio => width > 0 && height > 0 ? width / height : 1.0;

  /// Ob [image] nur eine Low-Data-Vorschau ist.
  bool get isPreview => parseImageSource(image).isPreview;

  /// Ob das Original gezielt nachgeladen werden muss.
  bool get needsFullQuality => image == null || image!.isEmpty || isPreview;
}

/// Noch nicht vom Server bestätigte Nachricht mit Bild-Anhängen.
///
/// Existiert nur im Speicher und dient der optimistischen Bubble, bis der
/// `POST …/messages`-Response (bzw. das `message_created`-Event) die echte
/// [DirectMessage] liefert.
class PendingChatMessage {
  final String clientId;
  final String conversationId;
  final String content;

  /// Bereits komprimierte Bilder als Base64.
  final List<String> images;

  /// Optionaler Sticker als Base64 (exklusiv zu [images] und [content]).
  final String? stickerBase64;
  final String? stickerMimeType;
  final String? replyToMessageId;
  final String? replyToStoryId;
  final DateTime createdAt;

  const PendingChatMessage({
    required this.clientId,
    required this.conversationId,
    this.content = '',
    this.images = const [],
    this.stickerBase64,
    this.stickerMimeType,
    this.replyToMessageId,
    this.replyToStoryId,
    required this.createdAt,
  });

  bool get isSticker => stickerBase64 != null && stickerBase64!.isNotEmpty;
}

/// Aggregierte Reaktionen einer Nachricht, gruppiert nach Emoji.
class MessageReaction {
  final String emoji;
  final int count;
  final List<ChatUser> users;

  const MessageReaction({
    required this.emoji,
    required this.count,
    required this.users,
  });

  /// Ob [userId] mit diesem Emoji reagiert hat.
  bool isMine(String? userId) =>
      userId != null && users.any((u) => u.id == userId);

  factory MessageReaction.fromJson(Map<String, dynamic> json) =>
      MessageReaction(
        emoji: json['emoji'] as String? ?? '',
        count: json['count'] as int? ?? 0,
        users: (json['users'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ChatUser.fromJson)
            .toList(),
      );
}

/// Eingebettetes Zitat der Nachricht, auf die geantwortet wurde.
///
/// Der Text ist serverseitig auf 150 Zeichen gekürzt; bei einer gelöschten
/// Elternnachricht ist [deleted] `true` und [content] leer.
class MessageReply {
  final String id;
  final int seq;
  final String senderId;
  final ChatUser sender;
  final String type;
  final String content;

  /// Anzahl der Anhänge der Elternnachricht (0 bei gelöschten Nachrichten);
  /// die UI zeigt damit ein Bild-Symbol im Zitat.
  final int attachmentCount;
  final bool deleted;

  const MessageReply({
    required this.id,
    required this.seq,
    required this.senderId,
    required this.sender,
    this.type = 'text',
    this.content = '',
    this.attachmentCount = 0,
    this.deleted = false,
  });

  factory MessageReply.fromJson(Map<String, dynamic> json) {
    final rawSender = json['sender'];
    return MessageReply(
      id: json['id'] as String? ?? '',
      seq: json['seq'] as int? ?? 0,
      senderId: json['senderId'] as String? ?? '',
      sender: rawSender is Map<String, dynamic>
          ? ChatUser.fromJson(rawSender)
          : ChatUser(id: json['senderId'] as String? ?? ''),
      type: json['type'] as String? ?? 'text',
      content: json['content'] as String? ?? '',
      attachmentCount: (json['attachmentCount'] as num?)?.toInt() ?? 0,
      deleted: json['deleted'] == true,
    );
  }
}

/// Eingebettetes Zitat einer beantworteten Story.
///
/// Ist die Story abgelaufen (> 7 Tage) oder gelöscht, liefert die API
/// [available] = `false` ohne [id], [caption] und [thumbnail].
class StoryReply {
  final String? id;
  final String? authorId;
  final ChatUser? author;
  final String caption;
  final String? thumbnail;
  final bool available;

  const StoryReply({
    this.id,
    this.authorId,
    this.author,
    this.caption = '',
    this.thumbnail,
    this.available = false,
  });

  factory StoryReply.fromJson(Map<String, dynamic> json) {
    final rawAuthor = json['author'];
    return StoryReply(
      id: json['id'] as String?,
      authorId: json['authorId'] as String?,
      author: rawAuthor is Map<String, dynamic>
          ? ChatUser.fromJson(rawAuthor)
          : null,
      caption: json['caption'] as String? ?? '',
      thumbnail: json['thumbnail'] as String?,
      available: json['available'] == true,
    );
  }
}

/// Vorschau der letzten Nachricht einer Konversation.
class ChatMessageSummary {
  final String content;

  /// Typ der Nachricht (`text`, `image`, `location`).
  final String type;

  /// Anzahl der Anhänge (0 bei gelöschten Nachrichten).
  final int attachmentCount;
  final String senderId;
  final DateTime createdAt;
  final bool deleted;

  const ChatMessageSummary({
    required this.content,
    this.type = 'text',
    this.attachmentCount = 0,
    required this.senderId,
    required this.createdAt,
    this.deleted = false,
  });

  factory ChatMessageSummary.fromJson(Map<String, dynamic> json) =>
      ChatMessageSummary(
        content: json['content'] as String? ?? '',
        type: json['type'] as String? ?? 'text',
        attachmentCount: (json['attachmentCount'] as num?)?.toInt() ?? 0,
        senderId: json['senderId'] as String? ?? '',
        createdAt: parseApiDate(json['createdAt'] as String),
        deleted: json['deleted'] == true,
      );
}

/// Eine Konversation (1:1 oder Gruppe).
class ChatConversation {
  final String id;
  final String type;
  final String? name;

  /// Icon/Avatar der Gruppenkonversation (base64-encoded Bild); null bei
  /// 1:1 und wenn nicht gesetzt.
  final String? image;
  final ChatUser? otherUser;
  final ChatMessageSummary? lastMessage;
  final int unreadCount;
  final DateTime? lastSeenAt;
  final int lastReadSeq;
  final int otherLastReadSeq;

  /// Anzahl der Teilnehmer (nur bei Gruppen; `null` bei 1:1).
  final int? memberCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ChatConversation({
    required this.id,
    required this.type,
    this.name,
    this.image,
    this.otherUser,
    this.lastMessage,
    this.unreadCount = 0,
    this.lastSeenAt,
    this.lastReadSeq = 0,
    this.otherLastReadSeq = 0,
    this.memberCount,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ChatConversation.fromJson(Map<String, dynamic> json) {
    final rawOther = json['otherUser'];
    final rawLast = json['lastMessage'];
    return ChatConversation(
      id: json['id'] as String,
      type: json['type'] as String? ?? 'direct',
      name: json['name'] as String?,
      image: json['image'] as String?,
      otherUser: rawOther is Map<String, dynamic>
          ? ChatUser.fromJson(rawOther)
          : null,
      lastMessage: rawLast is Map<String, dynamic>
          ? ChatMessageSummary.fromJson(rawLast)
          : null,
      unreadCount: json['unreadCount'] as int? ?? 0,
      lastSeenAt: json['lastSeenAt'] != null
          ? parseApiDate(json['lastSeenAt'] as String)
          : null,
      lastReadSeq: json['lastReadSeq'] as int? ?? 0,
      otherLastReadSeq: json['otherLastReadSeq'] as int? ?? 0,
      memberCount: json['memberCount'] as int?,
      createdAt: parseApiDate(json['createdAt'] as String),
      updatedAt: parseApiDate(json['updatedAt'] as String),
    );
  }
}

/// Eine einzelne Nachricht.
class DirectMessage {
  final String id;
  final int seq;
  final String conversationId;
  final String senderId;
  final ChatUser sender;
  final String type;
  final String content;

  /// Bild-Anhänge, nach `position` sortiert (leer ohne Anhänge und bei
  /// gelöschten Nachrichten).
  final List<ChatAttachment> attachments;
  final Map<String, dynamic>? payload;
  final String? clientId;

  /// ID der beantworteten Nachricht (null, wenn keine Antwort).
  final String? replyToMessageId;

  /// Eingebettetes Zitat der beantworteten Nachricht (null ohne Antwort).
  final MessageReply? replyTo;

  /// ID der beantworteten Story (null bei normalen Nachrichten oder nach
  /// hartem Löschen der Story).
  final String? replyToStoryId;

  /// Eingebettetes Story-Zitat (`available: false` nach Ablauf/Löschen).
  final StoryReply? replyToStory;
  final DateTime? editedAt;
  final bool deleted;

  /// Aggregierte Reaktionen, nach Emoji gruppiert (leer bei gelöschten
  /// Nachrichten).
  final List<MessageReaction> reactions;
  final DateTime createdAt;

  const DirectMessage({
    required this.id,
    required this.seq,
    required this.conversationId,
    required this.senderId,
    required this.sender,
    this.type = 'text',
    this.content = '',
    this.attachments = const [],
    this.payload,
    this.clientId,
    this.replyToMessageId,
    this.replyTo,
    this.replyToStoryId,
    this.replyToStory,
    this.editedAt,
    this.deleted = false,
    this.reactions = const [],
    required this.createdAt,
  });

  /// Kopie mit ersetzten Reaktionen, Anhängen bzw. Zitat (alle anderen Felder
  /// bleiben gleich). `null` bedeutet „unverändert".
  DirectMessage copyWith({
    List<MessageReaction>? reactions,
    MessageReply? replyTo,
    StoryReply? replyToStory,
    List<ChatAttachment>? attachments,
  }) => DirectMessage(
    id: id,
    seq: seq,
    conversationId: conversationId,
    senderId: senderId,
    sender: sender,
    type: type,
    content: content,
    attachments: attachments ?? this.attachments,
    payload: payload,
    clientId: clientId,
    replyToMessageId: replyToMessageId,
    replyTo: replyTo ?? this.replyTo,
    replyToStoryId: replyToStoryId,
    replyToStory: replyToStory ?? this.replyToStory,
    editedAt: editedAt,
    deleted: deleted,
    reactions: reactions ?? this.reactions,
    createdAt: createdAt,
  );

  /// Ob die Nachricht Bild-Anhänge hat.
  bool get hasAttachments => attachments.isNotEmpty;

  /// Ob die Nachricht eine Bildnachricht ist (`type == 'image'`).
  bool get isImage => type == 'image';

  /// Ob die Nachricht ein Sticker ist (`type == 'sticker'`).
  bool get isSticker => type == 'sticker';

  factory DirectMessage.fromJson(Map<String, dynamic> json) {
    final rawSender = json['sender'];
    final rawReply = json['replyTo'];
    final rawStoryReply = json['replyToStory'];
    return DirectMessage(
      id: json['id'] as String,
      seq: json['seq'] as int,
      conversationId: json['conversationId'] as String,
      senderId: json['senderId'] as String? ?? '',
      sender: rawSender is Map<String, dynamic>
          ? ChatUser.fromJson(rawSender)
          : ChatUser(id: json['senderId'] as String? ?? ''),
      type: json['type'] as String? ?? 'text',
      content: json['content'] as String? ?? '',
      attachments: (json['attachments'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChatAttachment.fromJson)
          .toList(),
      payload: json['payload'] is Map<String, dynamic>
          ? json['payload'] as Map<String, dynamic>
          : null,
      clientId: json['clientId'] as String?,
      replyToMessageId: json['replyToMessageId'] as String?,
      replyTo: rawReply is Map<String, dynamic>
          ? MessageReply.fromJson(rawReply)
          : null,
      replyToStoryId: json['replyToStoryId'] as String?,
      replyToStory: rawStoryReply is Map<String, dynamic>
          ? StoryReply.fromJson(rawStoryReply)
          : null,
      editedAt: json['editedAt'] != null
          ? parseApiDate(json['editedAt'] as String)
          : null,
      deleted: json['deleted'] == true,
      reactions: (json['reactions'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MessageReaction.fromJson)
          .toList(),
      createdAt: parseApiDate(json['createdAt'] as String),
    );
  }
}

/// Prüft, ob die API eine Bearbeitung dieser Nachricht noch erlaubt: nur
/// innerhalb von [kMessageEditWindow] nach dem Erstellen.
///
/// Die API erzwingt das Fenster serverseitig; dieser Check ist nur eine
/// UI-Schätzung (Geräteuhr kann abweichen), bei Abweichungen antwortet
/// `PATCH /chat/messages/{id}` mit `edit_window_expired`.
bool canEditMessage(DirectMessage message, {DateTime? now}) {
  if (message.deleted || message.isSticker) return false;
  final reference = now ?? DateTime.now();
  return reference.difference(message.createdAt) <= kMessageEditWindow;
}
