// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../auth/services/auth_service.dart';
import '../models/admin_models.dart';

/// Hält den kurzlebigen Step-up-Admin-Token für Schreibzugriffe.
///
/// Der Token liegt bewusst **nur im RAM**: Ein Neustart, ein Logout oder ein
/// Ablauf (20 Minuten) sperrt den Admin-Modus wieder. Für Lesezugriffe reicht
/// der normale Access-Token mit `isAdmin`-Claim.
class AdminSessionService extends ChangeNotifier {
  AdminSessionService({
    required ApiClient api,
    required AuthService auth,
    DateTime Function()? clock,
  }) : _api = api,
       _auth = auth,
       _clock = clock ?? DateTime.now {
    _auth.addListener(_onAuthChanged);
  }

  final ApiClient _api;
  final AuthService _auth;
  final DateTime Function() _clock;

  String? _token;
  DateTime? _expiresAt;
  Timer? _expiryTimer;
  bool _requesting = false;
  bool _verifying = false;

  /// Zieldresse des OTP-Codes (aus dem JWT).
  String? get email => _auth.email;

  DateTime? get expiresAt => _expiresAt;

  bool get isUnlocked {
    final token = _token;
    final expiresAt = _expiresAt;
    if (token == null || expiresAt == null) return false;
    return _clock().isBefore(expiresAt);
  }

  /// Aktueller Step-up-Token; `null`, solange gesperrt oder abgelaufen.
  String? get token => isUnlocked ? _token : null;

  Duration get remaining {
    final expiresAt = _expiresAt;
    if (expiresAt == null) return Duration.zero;
    final diff = expiresAt.difference(_clock());
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Fordert einen 6-stelligen Code per E-Mail an.
  Future<void> requestOtp() async {
    if (_requesting) return;
    _requesting = true;
    notifyListeners();
    try {
      await _api.post(
        '/admin-api/auth/otp/request',
        token: await _auth.getAccessToken(),
      );
    } finally {
      _requesting = false;
      notifyListeners();
    }
  }

  /// Verifiziert den Code und übernimmt den Step-up-Token.
  Future<void> verifyOtp(String code) async {
    if (_verifying) return;
    _verifying = true;
    notifyListeners();
    try {
      final data = await _api.post(
        '/admin-api/auth/otp/verify',
        body: {'code': code},
        token: await _auth.getAccessToken(),
      );
      final token = AdminStepUpToken.fromJson(data);
      if (!token.isValid) {
        throw const ApiException(
          errorCode: 'invalid_admin_token',
          statusCode: 500,
        );
      }
      _token = token.accessToken;
      _expiresAt = _clock().add(Duration(seconds: token.expiresIn));
      _scheduleExpiry();
      notifyListeners();
    } finally {
      _verifying = false;
      notifyListeners();
    }
  }

  /// Sperrt den Admin-Modus sofort.
  void lock() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    if (_token == null && _expiresAt == null) return;
    _token = null;
    _expiresAt = null;
    notifyListeners();
  }

  void _scheduleExpiry() {
    _expiryTimer?.cancel();
    final expiresAt = _expiresAt;
    if (expiresAt == null) return;
    final delay = expiresAt.difference(_clock());
    _expiryTimer = Timer(delay.isNegative ? Duration.zero : delay, lock);
  }

  void _onAuthChanged() {
    if (!_auth.isLoggedIn || !_auth.isAdmin) lock();
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    _expiryTimer?.cancel();
    super.dispose();
  }
}
