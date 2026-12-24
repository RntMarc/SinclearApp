import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/features/forum/models/forum_models.dart';
import 'package:sinclear_beyond/features/forum/widgets/forum_detail_widgets.dart';
import 'package:sinclear_beyond/features/forum/widgets/post_card.dart';

Widget wrap(Widget child) {
  return DesignScope(
    variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
    child: MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

FeedPost post({String userId = 'owner', String? forumName}) {
  return FeedPost(
    id: 'p1',
    forumId: 'f1',
    forumName: forumName,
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

  testWidgets(
    'PostCard zeigt Forum-Badge nur mit showForumBadge und reagiert',
    (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        wrap(
          PostCard(
            post: post(forumName: 'Musik-Tausch'),
            currentUserId: 'someone',
            showForumBadge: true,
            onForumTap: () => tapped = true,
            onTap: () {},
            onVote: () {},
          ),
        ),
      );

      expect(find.text('Musik-Tausch'), findsOneWidget);
      await tester.tap(find.text('Musik-Tausch'));
      expect(tapped, isTrue);

      await tester.pumpWidget(
        wrap(
          PostCard(
            post: post(forumName: 'Musik-Tausch'),
            currentUserId: 'someone',
            onTap: () {},
            onVote: () {},
          ),
        ),
      );

      expect(find.text('Musik-Tausch'), findsNothing);
    },
  );

  testWidgets('ForumHeaderCard zeigt Verlassen nicht und Beitreten nur offen', (
    tester,
  ) async {
    const memberForum = ForumDetail(
      id: 'f1',
      name: 'Musik',
      description: 'Alles rund um Musik',
      memberCount: 7,
      isMember: true,
      createdAt: '2026-01-01T00:00:00Z',
      updatedAt: '2026-01-01T00:00:00Z',
    );
    await tester.pumpWidget(
      wrap(ForumHeaderCard(forum: memberForum, onJoin: () {})),
    );

    expect(find.text('Forum verlassen'), findsNothing);
    expect(find.text('Forum beitreten'), findsNothing);
    expect(find.text('7 Mitglieder'), findsOneWidget);

    const openForum = ForumDetail(
      id: 'f2',
      name: 'Reisen',
      memberCount: 3,
      isMember: false,
      createdAt: '2026-01-01T00:00:00Z',
      updatedAt: '2026-01-01T00:00:00Z',
    );
    await tester.pumpWidget(
      wrap(ForumHeaderCard(forum: openForum, onJoin: () {})),
    );

    expect(find.text('Forum beitreten'), findsOneWidget);
  });
}
