import '../../../core/utils/date_utils.dart' as app_date;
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

/// Nutzer-Zusammenfassung aus `GET /admin-api/users` und `POST /admin-api/users`.
class AdminUser {
  const AdminUser({
    required this.id,
    required this.email,
    required this.displayName,
    this.image,
    this.discordId,
    this.isAdmin = false,
    this.createdAt,
    this.lastActiveAt,
  });

  final String id;
  final String email;
  final String displayName;
  final String? image;
  final String? discordId;
  final bool isAdmin;
  final DateTime? createdAt;
  final DateTime? lastActiveAt;

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    return AdminUser(
      id: json['id'] as String? ?? '',
      email: json['email'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      image: _nonEmpty(json['image'] as String?),
      discordId: _nonEmpty(json['discordId'] as String?),
      isAdmin: json['isAdmin'] == true,
      createdAt: _parseInstant(json['createdAt'] as String?),
      lastActiveAt: _parseInstant(json['lastActiveAt'] as String?),
    );
  }
}

/// Antwort von `GET /admin-api/users`.
class AdminUserListResponse {
  const AdminUserListResponse({required this.data, required this.meta});

  final List<AdminUser> data;
  final PaginationMeta meta;

  factory AdminUserListResponse.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AdminUser.fromJson)
        .toList();
    final rawMeta = json['meta'];
    return AdminUserListResponse(
      data: data,
      meta: rawMeta is Map<String, dynamic>
          ? PaginationMeta.fromJson(rawMeta)
          : PaginationMeta(
              page: 1,
              limit: data.length,
              total: data.length,
              totalPages: 1,
            ),
    );
  }
}

/// Vollständige Admin-Sicht auf einen Nutzer (`GET /admin-api/users/{id}`).
class AdminUserDetail {
  const AdminUserDetail({
    required this.id,
    required this.email,
    required this.displayName,
    this.image,
    this.discordId,
    this.discordAvatarHash,
    this.isAdmin = false,
    this.birthday,
    this.createdAt,
    this.activity,
    this.preferences = const AdminUserPreferences(),
    this.social = const {},
    this.contact = const {},
    this.gameAccounts = const [],
    this.tokens = const {},
  });

  final String id;
  final String email;
  final String displayName;
  final String? image;
  final String? discordId;
  final String? discordAvatarHash;
  final bool isAdmin;

  /// Ziviler Geburtstag (`YYYY-MM-DD`), wie ihn die API liefert.
  final String? birthday;
  final DateTime? createdAt;
  final AdminUserActivity? activity;
  final AdminUserPreferences preferences;

  /// Social-/Kontaktfelder als generische `Schlüssel → Wert`-Map. Die API
  /// ergänzt hier künftig Felder, ohne dass der Client brechen soll.
  final Map<String, String?> social;
  final Map<String, String?> contact;
  final List<AdminGameAccount> gameAccounts;

  /// Token-/Push-Metadaten, gruppiert nach `refresh`, `dav`, `laMetric`,
  /// `mcp` und `pushSubscriptions`.
  final Map<String, AdminTokenList> tokens;

  factory AdminUserDetail.fromJson(Map<String, dynamic> json) {
    return AdminUserDetail(
      id: json['id'] as String? ?? '',
      email: json['email'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      image: _nonEmpty(json['image'] as String?),
      discordId: _nonEmpty(json['discordId'] as String?),
      discordAvatarHash: _nonEmpty(json['discordAvatarHash'] as String?),
      isAdmin: json['isAdmin'] == true,
      birthday: _nonEmpty(json['birthday'] as String?),
      createdAt: _parseInstant(json['createdAt'] as String?),
      activity: json['activity'] is Map<String, dynamic>
          ? AdminUserActivity.fromJson(json['activity'] as Map<String, dynamic>)
          : null,
      preferences: json['preferences'] is Map<String, dynamic>
          ? AdminUserPreferences.fromJson(
              json['preferences'] as Map<String, dynamic>,
            )
          : const AdminUserPreferences(),
      social: _stringMap(json['social']),
      contact: _stringMap(json['contact']),
      gameAccounts: (json['gameAccounts'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AdminGameAccount.fromJson)
          .toList(),
      tokens: _tokenLists(json['tokens']),
    );
  }
}

/// Aktivitäts-Metadaten (`UserActivity`).
class AdminUserActivity {
  const AdminUserActivity({this.lastActiveAt, this.lastActiveEndpoint});

  final DateTime? lastActiveAt;
  final String? lastActiveEndpoint;

  factory AdminUserActivity.fromJson(Map<String, dynamic> json) {
    return AdminUserActivity(
      lastActiveAt: _parseInstant(json['lastActiveAt'] as String?),
      lastActiveEndpoint: _nonEmpty(json['lastActiveEndpoint'] as String?),
    );
  }
}

/// Alle `UserPreferences` inklusive der `*Visibility`-Werte.
class AdminUserPreferences {
  const AdminUserPreferences({
    this.language,
    this.theme,
    this.primaryColor,
    this.timezone,
    this.syncAvatarFromDiscord = true,
    this.onboardingCompleted = false,
    this.visibility = const {},
  });

  final String? language;
  final String? theme;
  final String? primaryColor;
  final String? timezone;
  final bool syncAvatarFromDiscord;
  final bool onboardingCompleted;

  /// `*Visibility`-Werte (0 = nur ich, 1 = alle, 2 = enge Freunde), keyed
  /// nach API-Feldname (z. B. `emailVisibility`).
  final Map<String, int> visibility;

  factory AdminUserPreferences.fromJson(Map<String, dynamic> json) {
    final visibility = <String, int>{};
    for (final entry in json.entries) {
      if (!entry.key.endsWith('Visibility')) continue;
      final value = entry.value;
      if (value is num) visibility[entry.key] = value.toInt();
    }
    return AdminUserPreferences(
      language: _nonEmpty(json['language'] as String?),
      theme: _nonEmpty(json['theme'] as String?),
      primaryColor: _nonEmpty(json['primaryColor'] as String?),
      timezone: _nonEmpty(json['timezone'] as String?),
      syncAvatarFromDiscord: json['syncAvatarFromDiscord'] != false,
      onboardingCompleted: json['onboardingCompleted'] == true,
      visibility: visibility,
    );
  }
}

/// Verknüpfter Spiele-Account (`GameAccount`).
class AdminGameAccount {
  const AdminGameAccount({
    required this.id,
    required this.game,
    required this.accountId,
    this.displayName,
    this.avatarUrl,
    this.profile,
    this.lastSyncedAt,
  });

  final String id;
  final String game;
  final String accountId;
  final String? displayName;
  final String? avatarUrl;
  final Map<String, dynamic>? profile;
  final DateTime? lastSyncedAt;

  factory AdminGameAccount.fromJson(Map<String, dynamic> json) {
    final rawProfile = json['profile'];
    return AdminGameAccount(
      id: json['id'] as String? ?? '',
      game: json['game'] as String? ?? '',
      accountId: json['accountId'] as String? ?? '',
      displayName: _nonEmpty(json['displayName'] as String?),
      avatarUrl: _nonEmpty(json['avatarUrl'] as String?),
      profile: rawProfile is Map<String, dynamic> ? rawProfile : null,
      lastSyncedAt: _parseInstant(json['lastSyncedAt'] as String?),
    );
  }
}

/// Eine Token-Gruppe (`count` + maximal 50 Einträge).
class AdminTokenList {
  const AdminTokenList({this.count = 0, this.items = const []});

  final int count;
  final List<Map<String, dynamic>> items;

  factory AdminTokenList.fromJson(Map<String, dynamic> json) {
    return AdminTokenList(
      count: (json['count'] as num?)?.toInt() ?? 0,
      items: (json['items'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList(),
    );
  }
}

String? _nonEmpty(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

DateTime? _parseInstant(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  try {
    return app_date.parseApiInstant(value);
  } catch (_) {
    return null;
  }
}

/// Liest eine API-Map als `Schlüssel → Wert`-Map ohne `null`-Einträge.
Map<String, String?> _stringMap(Object? raw) {
  if (raw is! Map) return const {};
  final result = <String, String?>{};
  for (final entry in raw.entries) {
    final key = entry.key;
    final value = entry.value;
    if (key is String) result[key] = value is String ? value : null;
  }
  return result;
}

Map<String, AdminTokenList> _tokenLists(Object? raw) {
  if (raw is! Map) return const {};
  final result = <String, AdminTokenList>{};
  for (final entry in raw.entries) {
    final key = entry.key;
    final value = entry.value;
    if (key is String && value is Map<String, dynamic>) {
      result[key] = AdminTokenList.fromJson(value);
    }
  }
  return result;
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

/// Forum-Zusammenfassung aus `GET /admin-api/forums`.
class AdminForum {
  const AdminForum({
    required this.id,
    required this.name,
    this.description,
    this.image,
    this.memberCount = 0,
    this.isTripLinked = false,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String? description;
  final String? image;
  final int memberCount;
  final bool isTripLinked;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory AdminForum.fromJson(Map<String, dynamic> json) {
    return AdminForum(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      description: _nonEmpty(json['description'] as String?),
      image: _nonEmpty(json['image'] as String?),
      memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
      isTripLinked: json['isTripLinked'] == true || json['isTripLinked'] == 1,
      createdAt: _parseInstant(json['createdAt'] as String?),
      updatedAt: _parseInstant(json['updatedAt'] as String?),
    );
  }
}

/// Mitglied eines Forums in der Admin-Ansicht (`GET /admin-api/forums/{id}`).
class AdminForumMember {
  const AdminForumMember({
    required this.id,
    required this.userId,
    this.displayName,
    this.email,
    this.image,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String? displayName;
  final String? email;
  final String? image;
  final DateTime? createdAt;

  factory AdminForumMember.fromJson(Map<String, dynamic> json) {
    return AdminForumMember(
      id: json['id'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      displayName: _nonEmpty(json['displayName'] as String?),
      email: _nonEmpty(json['email'] as String?),
      image: _nonEmpty(json['image'] as String?),
      createdAt: _parseInstant(json['createdAt'] as String?),
    );
  }
}

/// Verknüpfte Reise eines Reise-Forums.
class AdminForumLinkedTrip {
  const AdminForumLinkedTrip({required this.id, required this.name});

  final String id;
  final String name;

  factory AdminForumLinkedTrip.fromJson(Map<String, dynamic> json) {
    return AdminForumLinkedTrip(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
    );
  }
}

/// Vollständige Admin-Forum-Ansicht inkl. Mitgliederliste (`GET /admin-api/forums/{id}`).
class AdminForumDetail {
  const AdminForumDetail({
    required this.id,
    required this.name,
    this.description,
    this.image,
    this.memberCount = 0,
    this.isTripLinked = false,
    this.linkedTrip,
    this.createdAt,
    this.updatedAt,
    this.members = const [],
  });

  final String id;
  final String name;
  final String? description;
  final String? image;
  final int memberCount;
  final bool isTripLinked;
  final AdminForumLinkedTrip? linkedTrip;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<AdminForumMember> members;

  factory AdminForumDetail.fromJson(Map<String, dynamic> json) {
    final rawTrip = json['linkedTrip'];
    final members = (json['members'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AdminForumMember.fromJson)
        .toList();
    return AdminForumDetail(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      description: _nonEmpty(json['description'] as String?),
      image: _nonEmpty(json['image'] as String?),
      memberCount: (json['memberCount'] as num?)?.toInt() ?? members.length,
      isTripLinked: json['isTripLinked'] == true || json['isTripLinked'] == 1,
      linkedTrip: rawTrip is Map<String, dynamic>
          ? AdminForumLinkedTrip.fromJson(rawTrip)
          : null,
      createdAt: _parseInstant(json['createdAt'] as String?),
      updatedAt: _parseInstant(json['updatedAt'] as String?),
      members: members,
    );
  }
}
