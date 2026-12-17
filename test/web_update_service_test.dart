import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/services/time_zone_service.dart';
import 'package:sinclear_beyond/core/services/web_update_service.dart';
import 'package:sinclear_beyond/core/services/web_update_service_stub.dart'
    if (dart.library.js_interop) 'package:sinclear_beyond/core/services/web_update_service_web.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';

class _DelayedApiClient extends ApiClient {
  _DelayedApiClient({required this.refreshCompleter, this.failWith401 = false})
    : super(baseUrl: 'https://test.local');

  final Completer<Map<String, dynamic>> refreshCompleter;
  final bool failWith401;
  int userMeCalls = 0;

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    if (path == '/auth/refresh') {
      if (failWith401) {
        await refreshCompleter.future;
        throw const ApiException(errorCode: 'invalid_token', statusCode: 401);
      }
      return refreshCompleter.future;
    }
    return {};
  }

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? queryParams,
    String? token,
  }) async {
    if (path == '/user/me') {
      userMeCalls++;
      return {
        'data': {'onboardingCompleted': true},
      };
    }
    return {'data': {}};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('extractPrewarmAssetPaths', () {
    const sampleHtml = '''
      <script>
      _flutter.buildConfig = {
        "builds": [
          {
            "compileTarget": "dart2wasm",
            "mainWasmPath": "main.dart.a1b2c3d4.wasm",
            "jsSupportRuntimePath": "main.dart.f0e1d2c3.mjs"
          },
          {
            "compileTarget": "dart2js",
            "mainJsPath": "main.dart.99887766.js"
          }
        ],
        "assetManifest": "AssetManifest.bin.5678ef01.json",
        "fontManifest": "FontManifest.deadbeef.json",
        "extraAssets": {
          "AssetManifest.bin": "AssetManifest.1234abcd.bin"
        }
      };
      </script>
    ''';

    test('wählt im Wasm-Modus nur Wasm/MJS-Entrypoints und Manifeste', () {
      final paths = extractPrewarmAssetPaths(sampleHtml, isWasm: true);

      expect(
        paths,
        equals({
          'main.dart.a1b2c3d4.wasm',
          'main.dart.f0e1d2c3.mjs',
          'assets/AssetManifest.1234abcd.bin',
          'assets/AssetManifest.bin.5678ef01.json',
          'assets/FontManifest.deadbeef.json',
        }),
      );
    });

    test('wählt im JS-Modus nur den JS-Entrypoint und Manifeste', () {
      final paths = extractPrewarmAssetPaths(sampleHtml, isWasm: false);

      expect(
        paths,
        equals({
          'main.dart.99887766.js',
          'assets/AssetManifest.1234abcd.bin',
          'assets/AssetManifest.bin.5678ef01.json',
          'assets/FontManifest.deadbeef.json',
        }),
      );
    });
  });

  group('WebUpdateService', () {
    test('meldet neue Version und wärmt pro Build genau einmal vor', () async {
      final prewarmed = <String>[];
      var remoteVersion = const RootVersion(
        buildNumber: '100',
        version: '0.12.0',
      );
      final service = WebUpdateService(
        currentBuildNumber: '100',
        fetchRootVersion: () async => remoteVersion,
        prewarmBuild: (b) async => prewarmed.add(b),
      );
      addTearDown(service.dispose);

      await service.checkForUpdate();
      expect(service.updateAvailable.value, isFalse);
      expect(prewarmed, isEmpty);

      remoteVersion = const RootVersion(buildNumber: '101', version: '0.12.1');
      await service.checkForUpdate();
      await service.checkForUpdate();

      expect(service.updateAvailable.value, isTrue);
      expect(service.latestVersion, '0.12.1');
      expect(prewarmed, ['101']);
    });
  });

  group('Optimistischer Web-Kaltstart', () {
    test(
      'AuthService.init(deferNetworkVerification: true) kehrt ohne '
      'Netzwerk-Blockade sofort zurück und spart /user/me bei gecachtem Onboarding',
      () async {
        SharedPreferences.setMockInitialValues({
          'refresh_token': 'refresh-1',
          'refresh_expires_at': 0,
          'onboarding_completed': true,
        });
        final refreshCompleter = Completer<Map<String, dynamic>>();
        final api = _DelayedApiClient(refreshCompleter: refreshCompleter);
        final auth = AuthService(api: api, storage: TokenStorage());

        await auth.init(deferNetworkVerification: true);
        expect(auth.isLoggedIn, isTrue);
        expect(auth.onboardingCompleted, isTrue);

        refreshCompleter.complete({
          'access_token': 'fresh-access',
          'expires_in': 3600,
          'refresh_token': 'refresh-2',
        });
        await Future<void>.delayed(Duration.zero);
        expect(api.userMeCalls, 0);
      },
    );

    test('AuthService.init(deferNetworkVerification: true) loggt bei 401 im '
        'Hintergrund sauber aus und benachrichtigt Listener', () async {
      SharedPreferences.setMockInitialValues({
        'refresh_token': 'revoked-refresh',
        'refresh_expires_at': 0,
      });
      final refreshCompleter = Completer<Map<String, dynamic>>();
      final api = _DelayedApiClient(
        refreshCompleter: refreshCompleter,
        failWith401: true,
      );
      final auth = AuthService(api: api, storage: TokenStorage());
      var notifications = 0;
      auth.addListener(() => notifications++);

      await auth.init(deferNetworkVerification: true);
      expect(auth.isLoggedIn, isTrue);

      refreshCompleter.complete({});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(auth.isLoggedIn, isFalse);
      expect(notifications, greaterThanOrEqualTo(2));
    });

    test(
      'TimeZoneService.init lädt gecachte Nutzerpräferenz sofort vor',
      () async {
        SharedPreferences.setMockInitialValues({
          TimeZoneService.storedPreferenceTimezoneKey: 'Europe/Berlin',
        });
        final service = TimeZoneService();
        await service.init();

        expect(service.effective, 'Europe/Berlin');
      },
    );
  });
}
