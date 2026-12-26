import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/features/admin/models/admin_models.dart';
import 'package:sinclear_beyond/features/moderation/models/moderation_models.dart';

Map<String, dynamic> _moderationJson() => {
  'id': 'request-1',
  'userId': 'user-1',
  'userDisplayName': 'max',
  'userImage': null,
  'requestType': 'report',
  'objectType': 'recipe',
  'objectId': 'recipe-1',
  'message': 'Allergenangaben falsch',
  'status': 'unread',
  'adminComment': null,
  'createdAt': '2026-08-01 12:00:00',
  'updatedAt': '2026-08-01 12:00:00',
};

Map<String, dynamic> _submissionJson() => {
  'id': 'submission-1',
  'userId': 'user-1',
  'name': 'Cafe Beispiel',
  'address': 'Beispielstraße 1',
  'latitude': 52.5,
  'longitude': 13.4,
  'photo': null,
  'mapLink': null,
  'website': null,
  'rating': 4,
  'comment': null,
  'note': null,
  'status': 'pending',
  'adminNote': null,
  'targetPlaceId': null,
  'createdAt': '2026-08-01 12:00:00',
  'updatedAt': '2026-08-01 12:00:00',
};

void main() {
  group('AdminModerationListResponse', () {
    test('parst Daten, Meta und Zähler', () {
      final response = AdminModerationListResponse.fromJson({
        'data': [_moderationJson()],
        'meta': {'page': 1, 'limit': 20, 'total': 21, 'totalPages': 2},
        'counts': {'unread': 2, 'read': 1, 'in_work': 3, 'accepted': 40},
      });

      expect(response.data, hasLength(1));
      expect(response.data.first.status, ModerationRequestStatus.unread);
      expect(response.data.first.objectType, ModerationObjectType.recipe);
      expect(response.meta.total, 21);
      expect(response.meta.hasMore, isTrue);
      expect(response.counts['in_work'], 3);
    });
  });

  group('AdminSubmissionListResponse', () {
    test('parst Daten, Meta und Zähler', () {
      final response = AdminSubmissionListResponse.fromJson({
        'data': [_submissionJson()],
        'meta': {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 1},
        'counts': {'pending': 5, 'approved': 2},
      });

      expect(response.data, hasLength(1));
      expect(response.data.first.name, 'Cafe Beispiel');
      expect(response.data.first.isPending, isTrue);
      expect(response.meta.hasMore, isFalse);
      expect(response.counts['pending'], 5);
    });

    test('fehlende Meta fällt auf eine einzelne Seite zurück', () {
      final response = AdminSubmissionListResponse.fromJson({
        'data': [_submissionJson()],
        'counts': {'pending': 1},
      });

      expect(response.meta.page, 1);
      expect(response.meta.total, 1);
      expect(response.meta.hasMore, isFalse);
    });
  });

  test('openModerationFrom summiert unread, read und in_work', () {
    expect(
      AdminWorkCounts.openModerationFrom({
        'unread': 2,
        'read': 1,
        'in_work': 3,
        'accepted': 40,
      }),
      6,
    );
  });

  test('parseAdminCounts ignoriert ungültige Werte', () {
    final counts = parseAdminCounts({
      'valid': 3,
      'alsoValid': 2.9,
      'invalid': '4',
      7: 1,
    });

    expect(counts, {'valid': 3, 'alsoValid': 2});
  });

  test('AdminWorkCounts erkennt offene Arbeit', () {
    expect(AdminWorkCounts.empty.hasOpenWork, isFalse);
    expect(
      const AdminWorkCounts(
        openModeration: 1,
        pendingSubmissions: 0,
      ).hasOpenWork,
      isTrue,
    );
  });

  test('AdminStepUpToken validiert die Antwort', () {
    final token = AdminStepUpToken.fromJson({
      'access_token': 'abc',
      'expires_in': 1200,
    });
    expect(token.isValid, isTrue);
    expect(token.expiresIn, 1200);

    expect(AdminStepUpToken.fromJson(const {}).isValid, isFalse);
  });

  group('AdminUser / AdminUserListResponse', () {
    test('parst Summary inklusive Zeitstempeln', () {
      final response = AdminUserListResponse.fromJson({
        'data': [
          {
            'id': 'user-1',
            'email': 'a@example.org',
            'displayName': 'Ada',
            'image': 'https://example.org/a.png',
            'discordId': '123456789012345678',
            'isAdmin': true,
            'createdAt': '2026-01-01T00:00:00Z',
            'lastActiveAt': null,
          },
        ],
        'meta': {'page': 1, 'limit': 20, 'total': 42, 'totalPages': 3},
      });

      final user = response.data.single;
      expect(user.displayName, 'Ada');
      expect(user.discordId, '123456789012345678');
      expect(user.isAdmin, isTrue);
      expect(user.image, isNotNull);
      expect(user.createdAt, DateTime.utc(2026, 1, 1));
      expect(user.lastActiveAt, isNull);
      expect(response.meta.total, 42);
      expect(response.meta.hasMore, isTrue);
    });

    test('fehlende Meta fällt auf eine einzelne Seite zurück', () {
      final response = AdminUserListResponse.fromJson({
        'data': [
          {'id': 'u1', 'email': 'a@b.c', 'displayName': 'A', 'isAdmin': false},
        ],
      });
      expect(response.meta.page, 1);
      expect(response.meta.total, 1);
      expect(response.meta.hasMore, isFalse);
    });
  });

  group('AdminUserDetail', () {
    Map<String, dynamic> detailJson() => {
      'id': 'user-1',
      'email': 'a@example.org',
      'displayName': 'Ada',
      'image': null,
      'discordId': '123',
      'isAdmin': true,
      'birthday': '1990-05-01',
      'createdAt': '2026-01-01T00:00:00Z',
      'activity': {
        'lastActiveAt': '2026-12-01T10:00:00Z',
        'lastActiveEndpoint': '/home',
      },
      'preferences': {
        'language': 'de',
        'timezone': 'Europe/Berlin',
        'syncAvatarFromDiscord': false,
        'onboardingCompleted': true,
        'emailVisibility': 0,
        'twitchVisibility': 2,
      },
      'social': {'instagramHandle': 'ada', 'blueskyHandle': null},
      'contact': {'matrixUser': '@ada:matrix.org'},
      'gameAccounts': [
        {
          'id': 'ga-1',
          'game': 'minecraft',
          'accountId': 'uuid-1',
          'displayName': 'Ada',
          'profile': {'level': 3},
        },
      ],
      'tokens': {
        'refresh': {
          'count': 3,
          'items': [
            {'id': 'rt-1', 'familyId': 'fam-1'},
          ],
        },
        'pushSubscriptions': {'count': 0, 'items': []},
      },
    };

    test('parst verschachtelte Gruppen und Visibility-Werte', () {
      final detail = AdminUserDetail.fromJson(detailJson());

      expect(detail.birthday, '1990-05-01');
      expect(detail.activity?.lastActiveEndpoint, '/home');
      expect(detail.preferences.timezone, 'Europe/Berlin');
      expect(detail.preferences.syncAvatarFromDiscord, isFalse);
      expect(detail.preferences.visibility, {
        'emailVisibility': 0,
        'twitchVisibility': 2,
      });
      expect(detail.social['instagramHandle'], 'ada');
      expect(detail.contact['matrixUser'], '@ada:matrix.org');
      expect(detail.gameAccounts.single.profile?['level'], 3);
      expect(detail.tokens['refresh']?.count, 3);
      expect(detail.tokens['refresh']?.items, hasLength(1));
      expect(detail.tokens['pushSubscriptions']?.items, isEmpty);
    });

    test('fehlende optionale Gruppen bleiben leer', () {
      final detail = AdminUserDetail.fromJson({
        'id': 'u1',
        'email': 'a@b.c',
        'displayName': 'A',
      });

      expect(detail.activity, isNull);
      expect(detail.preferences.visibility, isEmpty);
      expect(detail.social, isEmpty);
      expect(detail.contact, isEmpty);
      expect(detail.gameAccounts, isEmpty);
      expect(detail.tokens, isEmpty);
    });
  });

  group('AdminForum / AdminForumDetail', () {
    test('parst Forum-Zusammenfassung inkl. Reise-Flag', () {
      final forum = AdminForum.fromJson({
        'id': 'forum-1',
        'name': 'Musik-Tausch',
        'description': '  Songs teilen  ',
        'image': null,
        'memberCount': 7,
        'isTripLinked': true,
        'createdAt': '2026-06-01T10:00:00Z',
        'updatedAt': '2026-06-02T12:00:00Z',
      });

      expect(forum.id, 'forum-1');
      expect(forum.name, 'Musik-Tausch');
      expect(forum.description, 'Songs teilen');
      expect(forum.memberCount, 7);
      expect(forum.isTripLinked, isTrue);
      expect(forum.createdAt, isNotNull);
      expect(forum.updatedAt, isNotNull);
    });

    test('parst Forum-Detail mit Mitgliedern und verknüpfter Reise', () {
      final detail = AdminForumDetail.fromJson({
        'id': 'forum-1',
        'name': 'Italien',
        'description': '',
        'image': null,
        'memberCount': 1,
        'isTripLinked': true,
        'linkedTrip': {'id': 'trip-1', 'name': 'Italien 2026'},
        'createdAt': '2026-06-01T10:00:00Z',
        'members': [
          {
            'id': 'fm-1',
            'userId': 'user-1',
            'displayName': 'Ada',
            'email': 'ada@example.org',
            'image': null,
            'createdAt': '2026-06-01T10:05:00Z',
          },
        ],
      });

      expect(detail.description, isNull);
      expect(detail.isTripLinked, isTrue);
      expect(detail.linkedTrip?.id, 'trip-1');
      expect(detail.linkedTrip?.name, 'Italien 2026');
      expect(detail.members, hasLength(1));
      expect(detail.members.single.userId, 'user-1');
      expect(detail.members.single.email, 'ada@example.org');
    });
  });
}
