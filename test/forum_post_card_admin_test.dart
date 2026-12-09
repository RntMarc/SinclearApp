import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/features/forum/models/forum_models.dart';
import 'package:sinclear_beyond/features/forum/widgets/post_card.dart';

Widget wrap(Widget child) {
  return DesignScope(
    variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
    child: MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

FeedPost post({String userId = 'owner'}) {
  return FeedPost(
    id: 'p1',
    forumId: 'f1',
    userId: userId,
    userName: 'Owner',
    type: 'text',
    content: const {'text': 'Hallo Welt'},
    upvoteCount: 2,
    commentCount: 1,
    hasVoted: false,
    createdAt: '2026-01-01T00:00:00Z',
    updatedAt: '2026-01-01T00:00:00Z',
  );
}

void main() {
  testWidgets('Admin sieht das Löschmenü auch auf fremden Posts', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        PostCard(
          post: post(),
          currentUserId: 'admin',
          isAdmin: true,
          onTap: () {},
          onVote: () {},
          onDelete: () {},
          onReport: () {},
        ),
      ),
    );

    expect(find.byIcon(Icons.more_vert_rounded), findsOneWidget);
  });

  testWidgets('Normale Nutzer sehen auf fremden Posts kein Löschmenü', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        PostCard(
          post: post(),
          currentUserId: 'someone',
          onTap: () {},
          onVote: () {},
          onDelete: () {},
          onReport: () {},
        ),
      ),
    );

    expect(find.byIcon(Icons.more_vert_rounded), findsNothing);
    expect(find.byIcon(Icons.flag_rounded), findsOneWidget);
  });
}
