/// Public flame status for any user (from `GET /on-fire/status`).
class OnFireStatus {
  const OnFireStatus({required this.level, this.expiresAt});

  final int level;
  final DateTime? expiresAt;

  bool isActiveAt(DateTime now) =>
      level > 0 && (expiresAt == null || expiresAt!.isAfter(now));

  factory OnFireStatus.fromJson(Map<String, dynamic> json) {
    final rawLevel = json['level'];
    final level = rawLevel is int
        ? rawLevel
        : int.tryParse(rawLevel?.toString() ?? '') ?? 0;
    final rawExpires = json['expiresAt']?.toString();
    return OnFireStatus(
      level: level.clamp(0, 10),
      expiresAt: rawExpires != null && rawExpires.isNotEmpty
          ? DateTime.tryParse(rawExpires)?.toUtc()
          : null,
    );
  }
}

/// Configurable interaction rule (used by both `/on-fire/me` and Admin API).
class OnFireRule {
  const OnFireRule({
    required this.actionKey,
    required this.label,
    required this.category,
    required this.description,
    required this.enabled,
    required this.points,
    required this.dailyMaxCount,
    required this.scope,
    required this.cooldownSeconds,
    this.todayCount = 0,
    this.todayPoints = 0,
  });

  final String actionKey;
  final String label;
  final String category;
  final String description;
  final bool enabled;
  final int points;
  final int dailyMaxCount;
  final String scope;
  final int cooldownSeconds;
  final int todayCount;
  final int todayPoints;

  factory OnFireRule.fromJson(Map<String, dynamic> json) {
    return OnFireRule(
      actionKey: json['actionKey']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      enabled: json['enabled'] == true || json['enabled'] == 1,
      points: _toInt(json['points'] ?? json['pointsPerAction']),
      dailyMaxCount: _toInt(json['dailyMaxCount']),
      scope: json['scope']?.toString() ?? 'global',
      cooldownSeconds: _toInt(json['cooldownSeconds']),
      todayCount: _toInt(json['todayCount']),
      todayPoints: _toInt(json['todayPoints']),
    );
  }

  OnFireRule copyWith({
    bool? enabled,
    int? points,
    int? dailyMaxCount,
    String? scope,
    int? cooldownSeconds,
  }) {
    return OnFireRule(
      actionKey: actionKey,
      label: label,
      category: category,
      description: description,
      enabled: enabled ?? this.enabled,
      points: points ?? this.points,
      dailyMaxCount: dailyMaxCount ?? this.dailyMaxCount,
      scope: scope ?? this.scope,
      cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
      todayCount: todayCount,
      todayPoints: todayPoints,
    );
  }

  Map<String, dynamic> toAdminUpdateJson() => {
    'enabled': enabled,
    'points': points,
    'dailyMaxCount': dailyMaxCount,
    'scope': scope,
    'cooldownSeconds': cooldownSeconds,
  };
}

/// Detailed own progress (from `GET /on-fire/me` and `POST /on-fire/visit`).
class OnFireMe {
  const OnFireMe({
    required this.enabled,
    required this.activeLevel,
    required this.todayPoints,
    required this.todayLevel,
    required this.currentThreshold,
    required this.levelThresholds,
    required this.dayDate,
    required this.timezone,
    required this.minActiveMode,
    required this.rules,
    this.nextLevel,
    this.nextThreshold,
    this.expiresAt,
    this.recorded = false,
  });

  final bool enabled;
  final int activeLevel;
  final int todayPoints;
  final int todayLevel;
  final int? nextLevel;
  final int? nextThreshold;
  final int currentThreshold;
  final List<int> levelThresholds;
  final DateTime? expiresAt;
  final String dayDate;
  final String timezone;
  final String minActiveMode;
  final List<OnFireRule> rules;
  final bool recorded;

  /// Progress fraction (`0..1`) towards the next level (or `1.0` at level 10).
  double get progressToNext {
    final target = nextThreshold;
    if (target == null) return 1.0;
    final start = currentThreshold;
    final span = target - start;
    if (span <= 0) return todayPoints >= target ? 1.0 : 0.0;
    return ((todayPoints - start) / span).clamp(0.0, 1.0);
  }

  factory OnFireMe.fromJson(Map<String, dynamic> json) {
    final rawThresholds = json['levelThresholds'];
    final thresholds = rawThresholds is List
        ? rawThresholds.map(_toInt).toList()
        : const <int>[10, 14, 18, 23, 29, 36, 44, 53, 64, 76];
    final rawRules = json['rules'];
    final rules = rawRules is List
        ? rawRules
              .whereType<Map<String, dynamic>>()
              .map(OnFireRule.fromJson)
              .toList()
        : const <OnFireRule>[];
    final rawExpires = json['expiresAt']?.toString();

    return OnFireMe(
      enabled: json['enabled'] != false,
      activeLevel: _toInt(json['activeLevel']).clamp(0, 10),
      todayPoints: _toInt(json['todayPoints']),
      todayLevel: _toInt(json['todayLevel']).clamp(0, 10),
      nextLevel: json['nextLevel'] != null ? _toInt(json['nextLevel']) : null,
      nextThreshold: json['nextThreshold'] != null
          ? _toInt(json['nextThreshold'])
          : null,
      currentThreshold: _toInt(json['currentThreshold']),
      levelThresholds: thresholds,
      expiresAt: rawExpires != null && rawExpires.isNotEmpty
          ? DateTime.tryParse(rawExpires)?.toUtc()
          : null,
      dayDate: json['dayDate']?.toString() ?? '',
      timezone: json['timezone']?.toString() ?? 'Europe/Berlin',
      minActiveMode: json['minActiveMode']?.toString() ?? 'end_of_next_day',
      rules: rules,
      recorded: json['recorded'] == true,
    );
  }
}

/// Global admin configuration (`OnFireConfig`).
class OnFireConfig {
  const OnFireConfig({
    required this.enabled,
    required this.minActiveMode,
    required this.defaultTimezone,
    required this.eventRetentionDays,
    required this.levelThresholds,
  });

  final bool enabled;
  final String minActiveMode;
  final String defaultTimezone;
  final int eventRetentionDays;
  final List<int> levelThresholds;

  factory OnFireConfig.fromJson(Map<String, dynamic> json) {
    final rawThresholds = json['levelThresholds'];
    final thresholds = rawThresholds is List
        ? rawThresholds.map(_toInt).toList()
        : const <int>[10, 14, 18, 23, 29, 36, 44, 53, 64, 76];
    return OnFireConfig(
      enabled: json['enabled'] == true || json['enabled'] == 1,
      minActiveMode: json['minActiveMode']?.toString() ?? 'end_of_next_day',
      defaultTimezone: json['defaultTimezone']?.toString() ?? 'Europe/Berlin',
      eventRetentionDays: _toInt(json['eventRetentionDays'], fallback: 30),
      levelThresholds: thresholds,
    );
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'minActiveMode': minActiveMode,
    'defaultTimezone': defaultTimezone,
    'eventRetentionDays': eventRetentionDays,
    'levelThresholds': levelThresholds,
  };
}

/// Active user row displayed in the Admin overview.
class OnFireActiveUser {
  const OnFireActiveUser({
    required this.userId,
    required this.name,
    this.image,
    required this.activeLevel,
    required this.todayPoints,
    this.expiresAt,
  });

  final String userId;
  final String name;
  final String? image;
  final int activeLevel;
  final int todayPoints;
  final DateTime? expiresAt;

  factory OnFireActiveUser.fromJson(Map<String, dynamic> json) {
    final rawExpires = json['expiresAt']?.toString();
    return OnFireActiveUser(
      userId: json['userId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      image: json['image']?.toString(),
      activeLevel: _toInt(json['activeLevel']).clamp(0, 10),
      todayPoints: _toInt(json['todayPoints']),
      expiresAt: rawExpires != null && rawExpires.isNotEmpty
          ? DateTime.tryParse(rawExpires)?.toUtc()
          : null,
    );
  }
}

/// Full admin overview response from `GET /admin-api/on-fire`.
class OnFireAdminOverview {
  const OnFireAdminOverview({
    required this.config,
    required this.rules,
    required this.activeUsers,
  });

  final OnFireConfig config;
  final List<OnFireRule> rules;
  final List<OnFireActiveUser> activeUsers;

  factory OnFireAdminOverview.fromJson(Map<String, dynamic> json) {
    final cfg = json['config'] is Map<String, dynamic>
        ? OnFireConfig.fromJson(json['config'] as Map<String, dynamic>)
        : const OnFireConfig(
            enabled: true,
            minActiveMode: 'end_of_next_day',
            defaultTimezone: 'Europe/Berlin',
            eventRetentionDays: 30,
            levelThresholds: [10, 14, 18, 23, 29, 36, 44, 53, 64, 76],
          );
    final rawRules = json['rules'];
    final rules = rawRules is List
        ? rawRules
              .whereType<Map<String, dynamic>>()
              .map(OnFireRule.fromJson)
              .toList()
        : const <OnFireRule>[];
    final rawActive = json['activeUsers'];
    final active = rawActive is List
        ? rawActive
              .whereType<Map<String, dynamic>>()
              .map(OnFireActiveUser.fromJson)
              .toList()
        : const <OnFireActiveUser>[];

    return OnFireAdminOverview(config: cfg, rules: rules, activeUsers: active);
  }
}

int _toInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}
