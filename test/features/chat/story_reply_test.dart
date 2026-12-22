import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_chat_composer.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_message_bubble.dart';
import 'package:sinclear_beyond/features/chat/models/chat_models.dart';
import 'package:sinclear_beyond/features/stories/models/stories_models.dart';

const String _sampleDataUri =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

Widget _wrap(Widget child) => MaterialApp(
  home: DesignScope(
    variant: ValueNotifier(DesignVariant.materiaPop),
    child: Scaffold(body: child),
  ),
);

void main() {
  test('DirectMessage parses active and unavailable story replies', () {
    final active = DirectMessage.fromJson({
      'id': 'msg-1',
      'seq': 1,
      'conversationId': 'conv-1',
      'senderId': 'bob',
      'sender': {'id': 'bob', 'displayName': 'Bob', 'avatar': null},
      'type': 'text',
      'content': 'Mega Bild!',
      'replyToStoryId': 'story-1',
      'replyToStory': {
        'id': 'story-1',
        'authorId': 'alice',
        'author': {'id': 'alice', 'displayName': 'Alice', 'avatar': null},
        'caption': 'Sonnenuntergang',
        'thumbnail': _sampleDataUri,
        'available': true,
      },
      'createdAt': '2026-12-22 12:00:00',
    });

    expect(active.replyToStoryId, 'story-1');
    expect(active.replyToStory?.available, isTrue);
    expect(active.replyToStory?.id, 'story-1');
    expect(active.replyToStory?.author?.displayName, 'Alice');
    expect(active.replyToStory?.caption, 'Sonnenuntergang');

    final unavailable = DirectMessage.fromJson({
      'id': 'msg-2',
      'seq': 2,
      'conversationId': 'conv-1',
      'senderId': 'bob',
      'sender': {'id': 'bob', 'displayName': 'Bob', 'avatar': null},
      'type': 'text',
      'content': 'Alt!',
      'replyToStoryId': null,
      'replyToStory': {
        'id': null,
        'authorId': null,
        'author': null,
        'caption': '',
        'thumbnail': null,
        'available': false,
      },
      'createdAt': '2026-12-22 12:05:00',
    });

    expect(unavailable.replyToStoryId, isNull);
    expect(unavailable.replyToStory, isNotNull);
    expect(unavailable.replyToStory?.available, isFalse);
  });

  test('StoryDetail parses API user object shape', () {
    final detail = StoryDetail.fromJson({
      'id': 'story-1',
      'userId': 'alice',
      'user': {'id': 'alice', 'displayName': 'Alice', 'avatar': null},
      'image': _sampleDataUri,
      'caption': 'Hi!',
      'createdAt': '2026-12-22 10:00:00',
      'expiresAt': '2026-12-29 10:00:00',
      'viewed': false,
      'viewCount': 3,
    });

    expect(detail.author.userId, 'alice');
    expect(detail.author.displayName, 'Alice');
    expect(detail.viewCount, 3);
  });

  testWidgets('DesignMessageBubble renders unavailable story placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const DesignMessageBubble(
          text: 'Schönes Bild',
          replySenderName: 'Story',
          replyStoryUnavailable: true,
        ),
      ),
    );

    expect(find.text('Story'), findsOneWidget);
    expect(find.text('Story nicht mehr verfügbar'), findsOneWidget);
    expect(find.text('Schönes Bild'), findsOneWidget);
  });

  testWidgets('DesignChatComposer shows story banner without attach button', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        DesignChatComposer(
          onSend: (_) async => true,
          replyLabel: 'Antwort auf Story von Alice',
          replySnippet: 'Urlaub!',
          replyThumbnail: _sampleDataUri,
          onAttach: null,
          autoFocus: true,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Antwort auf Story von Alice'), findsOneWidget);
    expect(find.text('Urlaub!'), findsOneWidget);
    expect(find.byIcon(Icons.add_photo_alternate_rounded), findsNothing);
  });
}
