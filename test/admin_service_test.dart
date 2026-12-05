import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/features/admin/services/admin_service.dart';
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
}
