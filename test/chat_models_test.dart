import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/features/chat/models/chat_models.dart';

Map<String, dynamic> attachmentJson(
  String id, {
  String? image = 'AAAA',
  int position = 0,
}) => {
  'id': id,
  'kind': 'image',
  'image': image,
  'mimeType': 'image/jpeg',
  'width': 800,
  'height': 400,
  'sizeBytes': 3,
  'position': position,
};

Map<String, dynamic> messageJson({
  String type = 'image',
  String content = '',
  List<Map<String, dynamic>> attachments = const [],
  Map<String, dynamic>? replyTo,
}) => {
  'id': 'm1',
  'seq': 5,
  'conversationId': 'convA',
  'senderId': 'u1',
  'sender': {'id': 'u1', 'displayName': 'Ich', 'avatar': null},
  'type': type,
  'content': content,
  'attachments': attachments,
  'payload': null,
  'clientId': 'c1',
  'replyToMessageId': null,
  'replyTo': replyTo,
  'editedAt': null,
  'deleted': false,
  'reactions': const [],
  'createdAt': '2026-08-16 10:00:00',
};

void main() {
  test('DirectMessage parst Bild-Anhänge inklusive Position', () {
    final message = DirectMessage.fromJson(
      messageJson(
        attachments: [attachmentJson('a1'), attachmentJson('a2', position: 1)],
      ),
    );

    expect(message.isImage, isTrue);
    expect(message.hasAttachments, isTrue);
    expect(message.attachments.map((a) => a.id), ['a1', 'a2']);
    expect(message.attachments.last.position, 1);
    expect(message.attachments.first.mimeType, 'image/jpeg');
    expect(message.attachments.first.aspectRatio, 2.0);
    expect(message.attachments.first.isPreview, isFalse);
    expect(message.attachments.first.needsFullQuality, isFalse);
  });

  test('Vorschau-Data-URI und fehlendes Bild verlangen das Original', () {
    const preview =
        'data:image/webp;preview=1;hash=0123456789abcdef0123456789abcdef;'
        'base64,AAAA';
    final previewMessage = DirectMessage.fromJson(
      messageJson(attachments: [attachmentJson('a1', image: preview)]),
    );
    final emptyMessage = DirectMessage.fromJson(
      messageJson(attachments: [attachmentJson('a2', image: null)]),
    );

    expect(previewMessage.attachments.single.isPreview, isTrue);
    expect(previewMessage.attachments.single.needsFullQuality, isTrue);
    expect(emptyMessage.attachments.single.needsFullQuality, isTrue);
  });

  test('DirectMessage ohne attachments-Feld bleibt leer', () {
    final json = messageJson()..remove('attachments');
    final message = DirectMessage.fromJson(json);

    expect(message.attachments, isEmpty);
    expect(message.hasAttachments, isFalse);
  });

  test('copyWith behält die Anhänge', () {
    final message = DirectMessage.fromJson(
      messageJson(attachments: [attachmentJson('a1')]),
    );

    final copy = message.copyWith(reactions: const []);

    expect(copy.attachments.single.id, 'a1');
  });

  test('ChatMessageSummary parst type und attachmentCount', () {
    final summary = ChatMessageSummary.fromJson({
      'content': '',
      'type': 'image',
      'attachmentCount': 3,
      'senderId': 'u1',
      'createdAt': '2026-08-16 10:00:00',
      'deleted': false,
    });

    expect(summary.type, 'image');
    expect(summary.attachmentCount, 3);
  });

  test('ChatMessageSummary ohne neue Felder fällt auf text/0 zurück', () {
    final summary = ChatMessageSummary.fromJson({
      'content': 'Hallo',
      'senderId': 'u1',
      'createdAt': '2026-08-16 10:00:00',
      'deleted': false,
    });

    expect(summary.type, 'text');
    expect(summary.attachmentCount, 0);
  });

  test('MessageReply parst attachmentCount', () {
    final message = DirectMessage.fromJson(
      messageJson(
        replyTo: {
          'id': 'p1',
          'seq': 4,
          'senderId': 'u2',
          'sender': {'id': 'u2', 'displayName': 'Anna', 'avatar': null},
          'type': 'image',
          'content': '',
          'attachmentCount': 2,
          'deleted': false,
        },
      ),
    );

    expect(message.replyTo?.attachmentCount, 2);
  });

  group('isSameMessageGroup', () {
    test('gleicher Absender innerhalb von zwei Minuten', () {
      expect(
        isSameMessageGroup(
          senderId: 'u1',
          createdAt: DateTime(2026, 8, 17, 10, 0),
          newerSenderId: 'u1',
          newerCreatedAt: DateTime(2026, 8, 17, 10, 2),
        ),
        isTrue,
      );
    });

    test('mehr als zwei Minuten trennt', () {
      expect(
        isSameMessageGroup(
          senderId: 'u1',
          createdAt: DateTime(2026, 8, 17, 10, 0),
          newerSenderId: 'u1',
          newerCreatedAt: DateTime(2026, 8, 17, 10, 2, 1),
        ),
        isFalse,
      );
    });

    test('anderer Absender trennt', () {
      expect(
        isSameMessageGroup(
          senderId: 'u1',
          createdAt: DateTime(2026, 8, 17, 10, 0),
          newerSenderId: 'u2',
          newerCreatedAt: DateTime(2026, 8, 17, 10, 1),
        ),
        isFalse,
      );
    });

    test('Datumswechsel trennt auch unter zwei Minuten', () {
      expect(
        isSameMessageGroup(
          senderId: 'u1',
          createdAt: DateTime(2026, 8, 17, 23, 59, 30),
          newerSenderId: 'u1',
          newerCreatedAt: DateTime(2026, 8, 18, 0, 0, 30),
        ),
        isFalse,
      );
    });
  });
}
