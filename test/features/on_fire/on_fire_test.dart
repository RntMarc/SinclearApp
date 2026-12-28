import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/effects/avatar_flame.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_avatar.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/on_fire/models/on_fire_models.dart';
import 'package:sinclear_beyond/features/on_fire/services/on_fire_service.dart';

class _FakeApiClient extends ApiClient {
  _FakeApiClient() : super(baseUrl: 'https://example.invalid/api/v2');

  final List<String> getPaths = [];
  final List<String> postPaths = [];
  Map<String, dynamic> statusResponse = const {'data': <String, dynamic>{}};
  Map<String, dynamic> meResponse = const {'data': <String, dynamic>{}};

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    String? token,
    Map<String, String>? queryParams,
  }) async {
    getPaths.add(path);
    if (path.startsWith('/on-fire/status')) {
      return statusResponse;
    }
    return meResponse;
  }

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    postPaths.add(path);
    return meResponse;
  }
}

class _FakeAuthService extends AuthService {
  _FakeAuthService(ApiClient api) : super(api: api, storage: TokenStorage());

  @override
  Future<String> getAccessToken() async => 'test-token';
}

void main() {
  test('OnFireMe computes progress fraction accurately across levels', () {
    final me = OnFireMe.fromJson({
      'enabled': true,
      'activeLevel': 2,
      'todayPoints': 16,
      'todayLevel': 2,
      'currentThreshold': 14,
      'nextLevel': 3,
      'nextThreshold': 18,
      'levelThresholds': [10, 14, 18, 23, 29, 36, 44, 53, 64, 76],
      'dayDate': '2026-12-28',
      'timezone': 'Europe/Berlin',
      'minActiveMode': 'end_of_next_day',
      'rules': <Map<String, dynamic>>[],
    });

    expect(me.progressToNext, closeTo(0.5, 0.001));
  });

  test('OnFireService batches avatar requests and debounces visits', () async {
    final api = _FakeApiClient();
    final now = DateTime.utc(2026, 12, 28, 12, 0);
    api.statusResponse = {
      'data': {
        'u1': {'level': 4, 'expiresAt': '2026-12-29T22:59:59Z'},
        'u2': {'level': 9, 'expiresAt': '2026-12-29T22:59:59Z'},
      },
    };
    api.meResponse = {
      'data': {
        'enabled': true,
        'activeLevel': 4,
        'todayPoints': 23,
        'todayLevel': 4,
        'currentThreshold': 23,
        'nextLevel': 5,
        'nextThreshold': 29,
        'dayDate': '2026-12-28',
        'timezone': 'Europe/Berlin',
        'minActiveMode': 'end_of_next_day',
        'rules': <Map<String, dynamic>>[],
        'recorded': true,
      },
    };

    final service = OnFireService(
      api: api,
      auth: _FakeAuthService(api),
      batchDelay: const Duration(milliseconds: 10),
      clock: () => now,
    );
    addTearDown(service.dispose);

    // Queue multiple IDs in the same frame.
    expect(service.levelFor('u1'), 0);
    expect(service.levelFor('u2'), 0);
    expect(service.levelFor('u3'), 0);

    await Future<void>.delayed(const Duration(milliseconds: 40));

    expect(api.getPaths.length, 1);
    expect(service.levelFor('u1'), 4);
    expect(service.levelFor('u2'), 9);
    expect(service.levelFor('u3'), 0);

    // Visit heartbeat is debounced.
    await service.recordVisit();
    await service.recordVisit();
    expect(api.postPaths, ['/on-fire/visit']);
  });

  test('AvatarFlameSpec scales smoothly from level 1 to 10', () {
    final l1 = AvatarFlameSpec.forLevel(1);
    final l5 = AvatarFlameSpec.forLevel(5);
    final l10 = AvatarFlameSpec.forLevel(10);

    expect(l1.sparkCount, 0);
    expect(l5.topHeightFactor, greaterThan(l1.topHeightFactor));
    expect(l10.topHeightFactor, greaterThan(l5.topHeightFactor));
    expect(l10.sparkCount, 6);
    expect(l10.speed, greaterThan(l1.speed));
  });

  testWidgets('DesignAvatar renders flame overlay when level > 0', (
    tester,
  ) async {
    final variant = ValueNotifier<DesignVariant>(DesignVariant.solstice);
    addTearDown(variant.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: DesignScope(
          variant: variant,
          child: const Scaffold(
            body: Center(
              child: DesignAvatar(
                name: 'Max Mustermann',
                size: 48,
                flameLevelOverride: 7,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byType(AvatarFlameCanvas), findsOneWidget);
  });
}
