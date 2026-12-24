import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/features/forum/models/forum_models.dart';
import 'package:sinclear_beyond/features/forum/screens/forum_list_screen.dart';

Forum forum(
  String id, {
  required bool isMember,
  int memberCount = 0,
  bool isTripLinked = false,
}) {
  return Forum(
    id: id,
    name: 'Forum $id',
    memberCount: memberCount,
    isMember: isMember,
    isTripLinked: isTripLinked,
    createdAt: '2026-01-01T00:00:00Z',
    updatedAt: '2026-01-01T00:00:00Z',
  );
}

void main() {
  test('joinedForums filtert auf isMember statt auf memberCount', () {
    final forums = [
      forum('a', isMember: true),
      forum('b', isMember: false, memberCount: 42),
      forum('c', isMember: true, memberCount: 3),
    ];

    expect(joinedForums(forums).map((f) => f.id), ['a', 'c']);
  });

  test('Forum.fromJson parst isTripLinked und copyWith erhält Felder', () {
    final parsed = Forum.fromJson({
      'id': 'f1',
      'name': 'Reise-Forum',
      'memberCount': 4,
      'isMember': true,
      'isTripLinked': true,
      'createdAt': '2026-01-01T00:00:00Z',
      'updatedAt': '2026-01-01T00:00:00Z',
    });

    expect(parsed.isTripLinked, isTrue);
    final updated = parsed.copyWith(memberCount: 5);
    expect(updated.memberCount, 5);
    expect(updated.isTripLinked, isTrue);
    expect(updated.isMember, isTrue);
  });

  test('FeedPost.copyWith erhält forumName und interactionScore', () {
    final post = FeedPost.fromJson({
      'id': 'p1',
      'forumId': 'f1',
      'forumName': 'Musik',
      'userId': 'u1',
      'type': 'text',
      'content': {'text': 'Hallo'},
      'upvoteCount': 3,
      'commentCount': 2,
      'interactionScore': 7,
      'hasVoted': false,
      'createdAt': '2026-01-01T00:00:00Z',
      'updatedAt': '2026-01-01T00:00:00Z',
    });

    final voted = post.copyWith(hasVoted: true, upvoteCount: 4);
    expect(voted.forumName, 'Musik');
    expect(voted.interactionScore, 7);
    expect(voted.hasVoted, isTrue);
    expect(voted.upvoteCount, 4);
  });
}
