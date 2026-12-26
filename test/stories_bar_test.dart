import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/home/dashboard_cache.dart';
import 'package:sinclear_beyond/features/home/dashboard_controller.dart';
import 'package:sinclear_beyond/features/home/dashboard_layout_store.dart';
import 'package:sinclear_beyond/features/home/dashboard_widget.dart';
import 'package:sinclear_beyond/features/stories/services/stories_service.dart';
import 'package:sinclear_beyond/features/stories/widgets/stories_bar.dart';

const String _pixelBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

class _StubApi extends ApiClient {
  _StubApi(this.feedPayload) : super(baseUrl: 'http://localhost');

  final Map<String, dynamic> feedPayload;

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? queryParams,
    String? token,
  }) async {
    if (path == '/stories') return feedPayload;
    return {'data': <Map<String, dynamic>>[]};
  }
}

class _StubAuth extends AuthService {
  _StubAuth(ApiClient api) : super(api: api, storage: TokenStorage());

  @override
  Future<String> getAccessToken() async => 'token';
}

void main() {
  testWidgets(
    'StoriesBar ordnet Deine Story -> ungelesen -> gesehen und überläuft nicht bei 320px / 2.0x',
    (tester) async {
      final api = _StubApi({
        'data': [
          {
            'userId': 'seen-u',
            'displayName': 'Gesehen',
            'avatar': null,
            'stories': [
              {
                'id': 's-seen',
                'image': _pixelBase64,
                'caption': null,
                'createdAt': '2026-08-15 10:00:00',
                'expiresAt': '2099-08-22 10:00:00',
                'viewed': true,
              },
            ],
          },
          {
            'userId': 'me',
            'displayName': 'Ich',
            'avatar': null,
            'stories': [
              {
                'id': 's-me',
                'image': _pixelBase64,
                'caption': null,
                'createdAt': '2026-08-15 11:00:00',
                'expiresAt': '2099-08-22 11:00:00',
                'viewed': false,
              },
            ],
          },
          {
            'userId': 'unread-u',
            'displayName': 'Ungelesen',
            'avatar': null,
            'stories': [
              {
                'id': 's-unread',
                'image': _pixelBase64,
                'caption': null,
                'createdAt': '2026-08-15 09:00:00',
                'expiresAt': '2099-08-22 09:00:00',
                'viewed': false,
              },
            ],
          },
        ],
      });
      final service = StoriesService(api: api, auth: _StubAuth(api));
      final controller = DashboardController(
        initialLayout: DashboardLayout.defaults,
        store: SharedPreferencesDashboardLayoutStore(),
        cache: DashboardCache(),
      );
      await service.refreshFeed();

      var createdCalls = 0;

      await tester.pumpWidget(
        DesignScope(
          variant: ValueNotifier(DesignVariant.materiaPop),
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 640),
                textScaler: TextScaler.linear(2.0),
              ),
              child: Scaffold(
                body: SizedBox(
                  width: 320,
                  child: StoriesBar(
                    controller: controller,
                    service: service,
                    ownUserId: 'me',
                    onCreateStory: (_) async {
                      createdCalls++;
                      return false;
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      final ownPos = tester.getTopLeft(find.text('Deine Story')).dx;
      final unreadPos = tester.getTopLeft(find.text('Ungelesen')).dx;
      final seenPos = tester.getTopLeft(find.text('Gesehen')).dx;
      expect(ownPos, lessThan(unreadPos));
      expect(unreadPos, lessThan(seenPos));

      // +-Badge erlaubt direktes Nachlegen einer weiteren eigenen Story
      await tester.tap(find.bySemanticsLabel('Weitere Story hinzufügen'));
      await tester.pump();
      expect(createdCalls, 1);

      controller.dispose();
      service.dispose();
    },
  );
}
