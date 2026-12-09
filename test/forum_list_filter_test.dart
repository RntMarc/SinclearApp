import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/features/forum/models/forum_models.dart';
import 'package:sinclear_beyond/features/forum/screens/forum_list_screen.dart';

Forum forum(String id, {required bool isMember, int memberCount = 0}) {
  return Forum(
    id: id,
    name: 'Forum $id',
    memberCount: memberCount,
    isMember: isMember,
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
}
