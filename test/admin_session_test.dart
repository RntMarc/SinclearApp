import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/features/admin/services/admin_session_service.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';

class _FakeApi extends ApiClient {
  _FakeApi() : super(baseUrl: 'http://localhost');

  final List<String> paths = [];
  Map<String, dynamic> response = {};

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    paths.add(path);
    return response;
  }
}

class _FakeAuth extends AuthService {
  _FakeAuth(ApiClient api) : super(api: api, storage: TokenStorage());

  bool loggedIn = true;
  bool admin = true;

  @override
  bool get isLoggedIn => loggedIn;

  @override
  bool get isAdmin => admin;

  @override
  String? get email => 'admin@example.com';

  @override
  Future<String> getAccessToken() async => 'normal-token';

  void signOut() {
    loggedIn = false;
    notifyListeners();
  }

  void dropAdmin() {
    admin = false;
    notifyListeners();
  }
}

void main() {
  late _FakeApi api;
  late _FakeAuth auth;
  late DateTime now;
  late AdminSessionService session;

  setUp(() {
    api = _FakeApi();
    auth = _FakeAuth(api);
    now = DateTime(2026, 1, 1, 12);
    session = AdminSessionService(api: api, auth: auth, clock: () => now);
    addTearDown(session.dispose);
  });

  test('ist initial gesperrt', () {
    expect(session.isUnlocked, isFalse);
    expect(session.token, isNull);
  });

  test('fordert den OTP-Code über den Admin-Endpunkt an', () async {
    api.response = {'message': 'otp_sent'};

    await session.requestOtp();

    expect(api.paths, ['/admin-api/auth/otp/request']);
    expect(session.isUnlocked, isFalse);
  });

  test('verifyOtp übernimmt Token und Ablauf', () async {
    api.response = {
      'access_token': 'admin-token',
      'expires_in': 1200,
      'token_type': 'Bearer',
    };

    await session.verifyOtp('482731');

    expect(api.paths, ['/admin-api/auth/otp/verify']);
    expect(session.isUnlocked, isTrue);
    expect(session.token, 'admin-token');
    expect(session.remaining.inMinutes, 20);
  });

  test('Token läuft nach 20 Minuten ab', () async {
    api.response = {'access_token': 'admin-token', 'expires_in': 1200};
    await session.verifyOtp('482731');

    now = now.add(const Duration(minutes: 19));
    expect(session.isUnlocked, isTrue);

    now = now.add(const Duration(minutes: 2));
    expect(session.isUnlocked, isFalse);
    expect(session.token, isNull);
  });

  test('lock löscht den Token', () async {
    api.response = {'access_token': 'admin-token', 'expires_in': 1200};
    await session.verifyOtp('482731');

    session.lock();

    expect(session.isUnlocked, isFalse);
    expect(session.token, isNull);
  });

  test('Logout sperrt den Admin-Modus', () async {
    api.response = {'access_token': 'admin-token', 'expires_in': 1200};
    await session.verifyOtp('482731');

    auth.signOut();

    expect(session.isUnlocked, isFalse);
  });

  test('verlorene Admin-Rechte sperren den Admin-Modus', () async {
    api.response = {'access_token': 'admin-token', 'expires_in': 1200};
    await session.verifyOtp('482731');

    auth.dropAdmin();

    expect(session.isUnlocked, isFalse);
  });

  test('ungültige Token-Antwort wird abgelehnt', () async {
    api.response = {'access_token': '', 'expires_in': 0};

    expect(session.verifyOtp('482731'), throwsA(isA<ApiException>()));
  });
}
