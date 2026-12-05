// ignore_for_file: prefer_initializing_formals

import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../auth/services/auth_service.dart';
import '../../explore/models/explore_models.dart';
import '../../moderation/models/moderation_models.dart';
import '../models/admin_models.dart';

/// Lese- und Schreibzugriffe der Admin-JSON-API (`/admin-api/*`).
///
/// Lesen nutzt den normalen Access-Token (isAdmin), Schreiben verlangt den
/// Step-up-Token aus [AdminSessionService].
class AdminService {
  AdminService({required ApiClient api, required AuthService auth})
    : _api = api,
      _auth = auth;

  final ApiClient _api;
  final AuthService _auth;

  /// Letzte Arbeitszahlen für Hub, Home-Widget und PulseDot.
  final ValueNotifier<AdminWorkCounts?> workCounts =
      ValueNotifier<AdminWorkCounts?>(null);

  Future<void>? _countsRefresh;

  Future<String> _token() => _auth.getAccessToken();

  // -------------------------------------------------------------------------
  // Arbeit / Kennzahlen
  // -------------------------------------------------------------------------

  /// Aktualisiert offene Moderation und ausstehende Einreichungen.
  ///
  /// Beide Listen liefern ihre Zähler bereits mit; `limit=1` hält die Antwort
  /// klein. Nicht-Admins erhalten leere Zahlen ohne Netzwerkzugriff.
  Future<void> refreshWorkCounts() {
    return _countsRefresh ??= _doRefreshWorkCounts().whenComplete(() {
      _countsRefresh = null;
    });
  }

  /// Wie [refreshWorkCounts], aber ohne Fehler nach außen (für Hintergrund-
  /// Aktualisierungen nach Schreibaktionen oder beim Öffnen von Screens).
  Future<void> refreshWorkCountsSilently() async {
    try {
      await refreshWorkCounts();
    } catch (_) {
      // Der nächste Öffnen-/Refresh-Zyklus holt den Stand erneut.
    }
  }

  Future<void> _doRefreshWorkCounts() async {
    if (!_auth.isAdmin) {
      workCounts.value = AdminWorkCounts.empty;
      return;
    }
    final token = await _token();
    final responses = await Future.wait([
      _api.get(
        '/admin-api/moderation-requests',
        queryParams: const {'page': '1', 'limit': '1'},
        token: token,
      ),
      _api.get(
        '/admin-api/explore/submissions',
        queryParams: const {'page': '1', 'limit': '1'},
        token: token,
      ),
    ]);
    final moderationCounts = parseAdminCounts(responses[0]['counts']);
    final submissionCounts = parseAdminCounts(responses[1]['counts']);
    workCounts.value = AdminWorkCounts(
      openModeration: AdminWorkCounts.openModerationFrom(moderationCounts),
      pendingSubmissions: submissionCounts['pending'] ?? 0,
    );
  }

  // -------------------------------------------------------------------------
  // Moderation
  // -------------------------------------------------------------------------

  Future<AdminModerationListResponse> moderationRequests({
    String? status,
    int page = 1,
    int limit = 20,
  }) async {
    final data = await _api.get(
      '/admin-api/moderation-requests',
      queryParams: {
        if (status != null && status.isNotEmpty) 'status': status,
        'page': '$page',
        'limit': '$limit',
      },
      token: await _token(),
    );
    return AdminModerationListResponse.fromJson(data);
  }

  Future<ModerationRequest> moderationRequest(String id) async {
    final data = await _api.get(
      '/admin-api/moderation-requests/$id',
      token: await _token(),
    );
    return ModerationRequest.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<ModerationRequest> updateModerationRequest(
    String id, {
    required ModerationRequestStatus status,
    String? adminComment,
    required String stepUpToken,
  }) async {
    final comment = adminComment?.trim();
    final data = await _api.post(
      '/admin-api/moderation-requests/$id/update',
      body: {
        'status': status.apiValue,
        if (comment != null && comment.isNotEmpty) 'adminComment': comment,
      },
      token: stepUpToken,
    );
    return ModerationRequest.fromJson(data['data'] as Map<String, dynamic>);
  }

  // -------------------------------------------------------------------------
  // Orte-Einreichungen
  // -------------------------------------------------------------------------

  Future<AdminSubmissionListResponse> submissions({
    String? status,
    int page = 1,
    int limit = 20,
  }) async {
    final data = await _api.get(
      '/admin-api/explore/submissions',
      queryParams: {
        if (status != null && status.isNotEmpty) 'status': status,
        'page': '$page',
        'limit': '$limit',
      },
      token: await _token(),
    );
    return AdminSubmissionListResponse.fromJson(data);
  }

  Future<ExploreSubmission> submission(String id) async {
    final data = await _api.get(
      '/admin-api/explore/submissions/$id',
      token: await _token(),
    );
    return ExploreSubmission.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<ExploreSubmission> approveSubmission(
    String id, {
    required int osmId,
    required String osmType,
    String? adminNote,
    required String stepUpToken,
  }) async {
    final note = adminNote?.trim();
    final data = await _api.post(
      '/admin-api/explore/submissions/$id/approve',
      body: {
        'osmId': osmId,
        'osmType': osmType,
        if (note != null && note.isNotEmpty) 'adminNote': note,
      },
      token: stepUpToken,
    );
    return ExploreSubmission.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<ExploreSubmission> rejectSubmission(
    String id, {
    required String adminNote,
    required String stepUpToken,
  }) async {
    final data = await _api.post(
      '/admin-api/explore/submissions/$id/reject',
      body: {'adminNote': adminNote.trim()},
      token: stepUpToken,
    );
    return ExploreSubmission.fromJson(data['data'] as Map<String, dynamic>);
  }
}
