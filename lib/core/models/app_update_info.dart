import '../utils/date_utils.dart';

class AppUpdateInfo {
  final String version;
  final int versionCode;
  final String downloadUrl;
  final List<String> changelog;

  const AppUpdateInfo({
    required this.version,
    required this.versionCode,
    required this.downloadUrl,
    required this.changelog,
  });

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    return AppUpdateInfo(
      version: json['version'] as String,
      versionCode: json['versionCode'] as int,
      downloadUrl: json['downloadUrl'] as String,
      changelog: (json['changelog'] as List).map((e) => e as String).toList(),
    );
  }
}

class AppChangelogEntry {
  final String version;
  final int versionCode;
  final DateTime? releasedAt;
  final List<String> changelog;

  const AppChangelogEntry({
    required this.version,
    required this.versionCode,
    required this.releasedAt,
    required this.changelog,
  });

  factory AppChangelogEntry.fromJson(Map<String, dynamic> json) {
    final rawReleasedAt = json['releasedAt'];
    final releasedAt =
        rawReleasedAt is String && rawReleasedAt.trim().isNotEmpty
        ? parseApiDate(rawReleasedAt)
        : null;
    final rawChangelog = json['changelog'];
    final changelog = rawChangelog is List
        ? rawChangelog.whereType<String>().toList()
        : const <String>[];

    return AppChangelogEntry(
      version: json['version'] as String,
      versionCode: (json['versionCode'] as num).toInt(),
      releasedAt: releasedAt,
      changelog: changelog,
    );
  }
}
