import '../../explore/models/explore_models.dart' show ExploreSubmission;
import '../../moderation/models/moderation_models.dart'
    show ModerationRequest, PaginationMeta;

/// Arbeitszahlen des Admin-Bereichs für Hub, Home-Widget und PulseDot.
class AdminWorkCounts {
  const AdminWorkCounts({
    required this.openModeration,
    required this.pendingSubmissions,
  });

  static const empty = AdminWorkCounts(
    openModeration: 0,
    pendingSubmissions: 0,
  );

  final int openModeration;
  final int pendingSubmissions;

  bool get hasOpenWork => openModeration > 0 || pendingSubmissions > 0;

  /// Offene Moderation entspricht der Definition des API-Dashboards:
  /// `unread + read + in_work`.
  static int openModerationFrom(Map<String, int> counts) {
    return (counts['unread'] ?? 0) +
        (counts['read'] ?? 0) +
        (counts['in_work'] ?? 0);
  }
}

/// Parst die `counts`-Map einer Admin-Liste defensiv.
Map<String, int> parseAdminCounts(Object? raw) {
  if (raw is! Map) return const <String, int>{};
  final result = <String, int>{};
  for (final entry in raw.entries) {
    final key = entry.key;
    final value = entry.value;
    if (key is String && value is num) {
      result[key] = value.toInt();
    }
  }
  return result;
}

/// Antwort von `GET /admin-api/moderation-requests`.
class AdminModerationListResponse {
  final List<ModerationRequest> data;
  final PaginationMeta meta;
  final Map<String, int> counts;

  const AdminModerationListResponse({
    required this.data,
    required this.meta,
    required this.counts,
  });

  factory AdminModerationListResponse.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ModerationRequest.fromJson)
        .toList();
    final rawMeta = json['meta'];
    final meta = rawMeta is Map<String, dynamic>
        ? PaginationMeta.fromJson(rawMeta)
        : PaginationMeta(
            page: 1,
            limit: data.length,
            total: data.length,
            totalPages: 1,
          );
    return AdminModerationListResponse(
      data: data,
      meta: meta,
      counts: parseAdminCounts(json['counts']),
    );
  }
}

/// Antwort von `GET /admin-api/explore/submissions`.
class AdminSubmissionListResponse {
  final List<ExploreSubmission> data;
  final PaginationMeta meta;
  final Map<String, int> counts;

  const AdminSubmissionListResponse({
    required this.data,
    required this.meta,
    required this.counts,
  });

  factory AdminSubmissionListResponse.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ExploreSubmission.fromJson)
        .toList();
    final rawMeta = json['meta'];
    final meta = rawMeta is Map<String, dynamic>
        ? PaginationMeta.fromJson(rawMeta)
        : PaginationMeta(
            page: 1,
            limit: data.length,
            total: data.length,
            totalPages: 1,
          );
    return AdminSubmissionListResponse(
      data: data,
      meta: meta,
      counts: parseAdminCounts(json['counts']),
    );
  }
}

/// Step-up-Token aus `POST /admin-api/auth/otp/verify`.
class AdminStepUpToken {
  final String accessToken;
  final int expiresIn;

  const AdminStepUpToken({required this.accessToken, required this.expiresIn});

  factory AdminStepUpToken.fromJson(Map<String, dynamic> json) {
    return AdminStepUpToken(
      accessToken: json['access_token'] as String? ?? '',
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 0,
    );
  }

  bool get isValid => accessToken.isNotEmpty && expiresIn > 0;
}
