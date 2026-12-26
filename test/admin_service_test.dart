import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/features/admin/services/admin_service.dart';
import 'package:sinclear_beyond/features/announcements/models/announcement.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/moderation/models/moderation_models.dart';

class _FakeApi extends ApiClient {
  _FakeApi() : super(baseUrl: 'http://localhost');

  final List<String> paths = [];
  String? lastToken;
  Map<String, String>? lastQuery;
  Map<String, dynamic>? lastBody;

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? queryParams,
    String? token,
  }) async {
    paths.add('GET $path');
    lastToken = token;
    lastQuery = queryParams;
    if (path == '/admin-api/moderation-requests') {
      return {
        'data': [],
        'meta': {'page': 1, 'limit': 1, 'total': 0, 'totalPages': 0},
        'counts': {'unread': 2, 'read': 1, 'in_work': 3},
      };
    }
    if (path == '/admin-api/explore/submissions') {
      return {
        'data': [],
        'meta': {'page': 1, 'limit': 1, 'total': 0, 'totalPages': 0},
        'counts': {'pending': 4},
      };
    }
    if (path == '/admin-api/users') {
      return {
        'data': [
          {
            'id': 'user-1',
            'email': 'a@example.org',
            'displayName': 'Ada',
            'image': null,
            'isAdmin': true,
            'createdAt': '2026-01-01T00:00:00Z',
            'lastActiveAt': '2026-12-01T10:00:00Z',
          },
        ],
        'meta': {'page': 1, 'limit': 20, 'total': 42, 'totalPages': 3},
      };
    }
    if (path == '/admin-api/users/user-1') {
      return {
        'data': {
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
            'emailVisibility': 0,
            'birthdayVisibility': 2,
            'syncAvatarFromDiscord': false,
            'onboardingCompleted': true,
          },
          'social': {'instagramHandle': 'ada', 'blueskyHandle': null},
          'contact': {'signalNumber': '+49123'},
          'gameAccounts': [
            {
              'id': 'ga-1',
              'game': 'minecraft',
              'accountId': 'uuid-1',
              'displayName': 'Ada',
              'profile': {'level': 3},
              'lastSyncedAt': '2026-12-01T09:00:00Z',
            },
          ],
          'tokens': {
            'refresh': {
              'count': 2,
              'items': [
                {
                  'id': 'rt-1',
                  'familyId': 'fam-1',
                  'createdAt': '2026-12-01T09:00:00Z',
                },
              ],
            },
            'pushSubscriptions': {'count': 0, 'items': []},
          },
        },
      };
    }
    if (path == '/admin-api/announcements') {
      return {
        'data': [
          {
            'id': 'ann-1',
            'title': 'Wartung',
            'text': 'Kurz offline.',
            'severity': 'warning',
            'isActive': true,
            'state': 'active',
            'createdAt': '2026-12-07T08:00:00Z',
            'updatedAt': '2026-12-07T08:00:00Z',
            'notifiedAt': '2026-12-07T08:10:00Z',
          },
          {
            'id': 'ann-2',
            'title': 'Geplant',
            'text': 'Später.',
            'severity': 'info',
            'isActive': true,
            'state': 'scheduled',
            'createdAt': '2026-12-07T08:00:00Z',
            'updatedAt': '2026-12-07T08:00:00Z',
          },
        ],
      };
    }
    if (path == '/admin-api/forums') {
      return {
        'data': [
          {
            'id': 'forum-1',
            'name': 'Musik',
            'description': 'Songs',
            'image': null,
            'memberCount': 3,
            'isTripLinked': false,
            'createdAt': '2026-06-01T10:00:00Z',
            'updatedAt': '2026-06-02T10:00:00Z',
          },
        ],
      };
    }
    if (path == '/admin-api/forums/forum-1') {
      return {
        'data': {
          'id': 'forum-1',
          'name': 'Musik',
          'description': 'Songs',
          'image': null,
          'memberCount': 1,
          'isTripLinked': true,
          'linkedTrip': {'id': 'trip-1', 'name': 'Sommer'},
          'createdAt': '2026-06-01T10:00:00Z',
          'updatedAt': '2026-06-02T10:00:00Z',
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
        },
      };
    }
    return {'data': <dynamic>[]};
  }

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    paths.add('POST $path');
    lastToken = token;
    lastBody = body;
    if (path == '/admin-api/users') {
      return {
        'data': {
          'id': 'user-new',
          'email': (body?['email'] as String? ?? 'new@example.org')
              .toLowerCase(),
          'displayName': 'new',
          'image': null,
          'discordId': body?['discordId'],
          'isAdmin': false,
          'createdAt': '2026-12-26T21:00:00Z',
          'lastActiveAt': null,
        },
      };
    }
    if (path == '/admin-api/forums') {
      return {
        'data': {
          'id': 'forum-new',
          'name': body?['name'] ?? 'Neu',
          'description': body?['description'],
          'image': body?['image'],
          'memberCount': 0,
          'createdAt': '2026-06-01T10:00:00Z',
        },
      };
    }
    if (path == '/admin-api/forums/forum-1/members') {
      return {
        'data': {
          'id': 'fm-2',
          'userId': body?['userId'] ?? 'user-2',
          'displayName': 'Grace',
          'email': 'grace@example.org',
          'image': null,
          'createdAt': '2026-06-02T10:00:00Z',
        },
      };
    }
    if (path.contains('/explore/submissions/')) {
      return {
        'data': {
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
          'status': 'approved',
          'adminNote': 'Ort bestätigt',
          'targetPlaceId': 'place-1',
          'createdAt': '2026-08-01 12:00:00',
          'updatedAt': '2026-08-01 12:00:00',
        },
      };
    }
    return {
      'data': {
        'id': 'request-1',
        'userId': 'user-1',
        'requestType': 'report',
        'objectType': 'recipe',
        'objectId': 'recipe-1',
        'message': 'Text',
        'status': 'accepted',
        'createdAt': '2026-08-01 12:00:00',
        'updatedAt': '2026-08-01 12:00:00',
      },
    };
  }

  @override
  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    paths.add('PUT $path');
    lastToken = token;
    lastBody = body;
    if (path.startsWith('/admin-api/forums/')) {
      return {
        'data': {
          'id': 'forum-1',
          'name': body?['name'] ?? 'Musik',
          'description': body?['description'],
          'image': body?['image'],
          'memberCount': 1,
          'createdAt': '2026-06-01T10:00:00Z',
        },
      };
    }
    return {
      'data': {
        'id': 'ann-1',
        'title': 'Wartung',
        'text': 'Kurz offline.',
        'severity': 'warning',
        'isActive': true,
        'state': 'scheduled',
        'createdAt': '2026-12-07T08:00:00Z',
        'updatedAt': '2026-12-07T08:00:00Z',
      },
    };
  }

  @override
  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    bool parseResponse = false,
  }) async {
    paths.add('DELETE $path');
    lastToken = token;
    lastBody = body;
    return <String, dynamic>{};
  }
}

class _FakeAuth extends AuthService {
  _FakeAuth(ApiClient api) : super(api: api, storage: TokenStorage());

  bool admin = true;

  @override
  bool get isAdmin => admin;

  @override
  Future<String> getAccessToken() async => 'normal-token';
}

void main() {
  late _FakeApi api;
  late _FakeAuth auth;
  late AdminService admin;

  setUpAll(tzdata.initializeTimeZones);

  setUp(() {
    api = _FakeApi();
    auth = _FakeAuth(api);
    admin = AdminService(api: api, auth: auth);
  });

  test('refreshWorkCounts kombiniert Moderation und Einreichungen', () async {
    await admin.refreshWorkCounts();

    expect(api.paths, [
      'GET /admin-api/moderation-requests',
      'GET /admin-api/explore/submissions',
    ]);
    expect(admin.workCounts.value?.openModeration, 6);
    expect(admin.workCounts.value?.pendingSubmissions, 4);
    expect(api.lastQuery, {'page': '1', 'limit': '1'});
  });

  test('refreshWorkCounts überspringt das Netzwerk für Nicht-Admins', () async {
    auth.admin = false;

    await admin.refreshWorkCounts();

    expect(api.paths, isEmpty);
    expect(admin.workCounts.value?.hasOpenWork, isFalse);
  });

  test('moderationRequests sendet Status und Pagination', () async {
    await admin.moderationRequests(status: 'unread', page: 2, limit: 20);

    expect(api.lastQuery, {'status': 'unread', 'page': '2', 'limit': '20'});
  });

  test('updateModerationRequest nutzt den Step-up-Token', () async {
    final updated = await admin.updateModerationRequest(
      'request-1',
      status: ModerationRequestStatus.accepted,
      adminComment: ' Erledigt ',
      stepUpToken: 'admin-token',
    );

    expect(api.paths, ['POST /admin-api/moderation-requests/request-1/update']);
    expect(api.lastToken, 'admin-token');
    expect(api.lastBody, {'status': 'accepted', 'adminComment': 'Erledigt'});
    expect(updated.status, ModerationRequestStatus.accepted);
  });

  test('approveSubmission validiert und schreibt OSM-Daten', () async {
    await admin.approveSubmission(
      'submission-1',
      osmId: 123,
      osmType: 'N',
      adminNote: 'Ort bestätigt',
      stepUpToken: 'admin-token',
    );

    expect(api.paths, [
      'POST /admin-api/explore/submissions/submission-1/approve',
    ]);
    expect(api.lastToken, 'admin-token');
    expect(api.lastBody, {
      'osmId': 123,
      'osmType': 'N',
      'adminNote': 'Ort bestätigt',
    });
  });

  test(
    'deleteModerationTarget nutzt den API-Pfad und den Step-up-Token',
    () async {
      await admin.deleteModerationTarget(
        '/admin-api/forums/f1/posts/p1/comments/c1',
        stepUpToken: 'admin-token',
      );

      expect(api.paths, ['DELETE /admin-api/forums/f1/posts/p1/comments/c1']);
      expect(api.lastToken, 'admin-token');
    },
  );

  group('users', () {
    test('sendet Suche, Admin-Filter und Pagination', () async {
      final response = await admin.users(
        query: ' ada ',
        isAdmin: true,
        page: 2,
        limit: 50,
      );

      expect(api.lastQuery, {
        'q': 'ada',
        'isAdmin': 'true',
        'page': '2',
        'limit': '50',
      });
      expect(response.data.single.displayName, 'Ada');
      expect(response.meta.total, 42);
    });

    test('ohne Filter wird kein isAdmin-Parameter gesendet', () async {
      await admin.users();

      expect(api.lastQuery, {'page': '1', 'limit': '20'});
    });

    test('userDetail parst Preferences, Kontakt und Token-Gruppen', () async {
      final detail = await admin.userDetail('user-1');

      expect(detail.email, 'a@example.org');
      expect(detail.isAdmin, isTrue);
      expect(detail.birthday, '1990-05-01');
      expect(detail.activity?.lastActiveEndpoint, '/home');
      expect(detail.preferences.visibility, {
        'emailVisibility': 0,
        'birthdayVisibility': 2,
      });
      expect(detail.preferences.syncAvatarFromDiscord, isFalse);
      expect(detail.social['instagramHandle'], 'ada');
      expect(detail.contact['signalNumber'], '+49123');
      expect(detail.gameAccounts.single.game, 'minecraft');
      expect(detail.tokens['refresh']?.count, 2);
      expect(detail.tokens['refresh']?.items.single['familyId'], 'fam-1');
    });

    test('createUser sendet nur E-Mail wenn Discord-ID leer ist', () async {
      final created = await admin.createUser(
        email: '  new@example.org  ',
        discordId: '   ',
        stepUpToken: 'admin-token',
      );

      expect(api.paths, ['POST /admin-api/users']);
      expect(api.lastToken, 'admin-token');
      expect(api.lastBody, {'email': 'new@example.org'});
      expect(created.id, 'user-new');
      expect(created.discordId, isNull);
    });

    test('createUser sendet getrimmte Discord-ID mit Step-up-Token', () async {
      final created = await admin.createUser(
        email: 'new@example.org',
        discordId: ' 123456789012345678 ',
        stepUpToken: 'admin-token',
      );

      expect(api.paths, ['POST /admin-api/users']);
      expect(api.lastToken, 'admin-token');
      expect(api.lastBody, {
        'email': 'new@example.org',
        'discordId': '123456789012345678',
      });
      expect(created.discordId, '123456789012345678');
    });
  });

  group('Ankündigungen', () {
    test('adminAnnouncements parst Status und Zustellzeitpunkt', () async {
      final items = await admin.adminAnnouncements();

      expect(items, hasLength(2));
      expect(items.first.severity, AnnouncementSeverity.warning);
      expect(items.first.state, AnnouncementState.active);
      expect(items.first.notifiedAt, isNotNull);
      expect(items.last.state, AnnouncementState.scheduled);
      expect(items.last.notifiedAt, isNull);
    });

    test(
      'createAnnouncement sendet RFC-3339-Zeitfenster und leere Links',
      () async {
        await admin.createAnnouncement(
          title: ' Wartung ',
          text: ' Kurz offline. ',
          severity: AnnouncementSeverity.warning,
          isActive: true,
          timezone: 'Europe/Berlin',
          linkUrl: '  ',
          linkLabel: 'Mehr',
          validFrom: DateTime.utc(2026, 12, 7, 9),
          stepUpToken: 'admin-token',
        );

        expect(api.paths, ['POST /admin-api/announcements']);
        expect(api.lastToken, 'admin-token');
        expect(api.lastBody, {
          'title': 'Wartung',
          'text': 'Kurz offline.',
          'severity': 'warning',
          'isActive': true,
          'linkUrl': null,
          'linkLabel': null,
          'validFrom': '2026-12-07T09:00:00+01:00',
          'validUntil': null,
        });
      },
    );

    test('updateAnnouncement nutzt PUT mit Step-up-Token', () async {
      final updated = await admin.updateAnnouncement(
        'ann-1',
        title: 'Wartung',
        text: 'Kurz offline.',
        severity: AnnouncementSeverity.info,
        isActive: false,
        timezone: 'UTC',
        linkUrl: '/home',
        linkLabel: 'Dashboard',
        stepUpToken: 'admin-token',
      );

      expect(api.paths, ['PUT /admin-api/announcements/ann-1']);
      expect(api.lastToken, 'admin-token');
      expect(api.lastBody?['isActive'], isFalse);
      expect(api.lastBody?['linkUrl'], '/home');
      expect(api.lastBody?['linkLabel'], 'Dashboard');
      expect(updated.id, 'ann-1');
    });

    test('deleteAnnouncement löscht mit Step-up-Token', () async {
      await admin.deleteAnnouncement('ann-1', stepUpToken: 'admin-token');

      expect(api.paths, ['DELETE /admin-api/announcements/ann-1']);
      expect(api.lastToken, 'admin-token');
    });
  });

  group('Foren', () {
    test('forums lädt Forenliste mit normalem Token', () async {
      final list = await admin.forums();

      expect(api.paths, ['GET /admin-api/forums']);
      expect(api.lastToken, 'normal-token');
      expect(list, hasLength(1));
      expect(list.single.name, 'Musik');
      expect(list.single.memberCount, 3);
    });

    test('forumDetail lädt Details inkl. Mitglieder und Reise', () async {
      final detail = await admin.forumDetail('forum-1');

      expect(api.paths, ['GET /admin-api/forums/forum-1']);
      expect(api.lastToken, 'normal-token');
      expect(detail.isTripLinked, isTrue);
      expect(detail.linkedTrip?.name, 'Sommer');
      expect(detail.members.single.email, 'ada@example.org');
    });

    test('createForum sendet getrimmte Felder mit Step-up-Token', () async {
      final created = await admin.createForum(
        name: ' Filme ',
        description: '  ',
        image: 'base64img',
        stepUpToken: 'admin-token',
      );

      expect(api.paths, ['POST /admin-api/forums']);
      expect(api.lastToken, 'admin-token');
      expect(api.lastBody, {
        'name': 'Filme',
        'description': null,
        'image': 'base64img',
      });
      expect(created.id, 'forum-new');
    });

    test('updateForum kann Beschreibung und Bild explizit leeren', () async {
      await admin.updateForum(
        'forum-1',
        name: ' Musik & mehr ',
        clearDescription: true,
        clearImage: true,
        stepUpToken: 'admin-token',
      );

      expect(api.paths, ['PUT /admin-api/forums/forum-1']);
      expect(api.lastToken, 'admin-token');
      expect(api.lastBody, {
        'name': 'Musik & mehr',
        'description': null,
        'image': null,
      });
    });

    test('addForumMember und removeForumMember nutzen Step-up-Token', () async {
      final member = await admin.addForumMember(
        'forum-1',
        userId: 'user-2',
        stepUpToken: 'admin-token',
      );

      expect(api.paths, ['POST /admin-api/forums/forum-1/members']);
      expect(api.lastToken, 'admin-token');
      expect(api.lastBody, {'userId': 'user-2'});
      expect(member.displayName, 'Grace');

      await admin.removeForumMember(
        'forum-1',
        'user-2',
        stepUpToken: 'admin-token',
      );

      expect(api.paths.last, 'DELETE /admin-api/forums/forum-1/members/user-2');
      expect(api.lastToken, 'admin-token');
    });

    test('deleteForum löscht mit Step-up-Token', () async {
      await admin.deleteForum('forum-1', stepUpToken: 'admin-token');

      expect(api.paths, ['DELETE /admin-api/forums/forum-1']);
      expect(api.lastToken, 'admin-token');
    });
  });
}
