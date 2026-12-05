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
}
