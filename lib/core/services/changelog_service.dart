import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_update_info.dart';

/// Fetches app changelogs on all platforms and tracks the last seen build.
class ChangelogService {
  /// SharedPreferences key storing the last seen numeric build number.
  static const lastSeenVersionCodeKey = 'last_seen_version_code';

  final String baseUrl;
  final int currentVersionCode;
  final SharedPreferences prefs;
  final http.Client _client;
  final Logger _log = Logger('ChangelogService');

  /// Creates a changelog service for the currently running [currentVersionCode].
  ChangelogService({
    required this.baseUrl,
    required this.currentVersionCode,
    required this.prefs,
    http.Client? client,
  }) : _client = client ?? http.Client();

  /// Loads changelog entries from the API, newest first.
  Future<List<AppChangelogEntry>> fetchChangelogs({
    int? sinceVersionCode,
    int limit = 20,
  }) async {
    final query = <String, String>{'limit': limit.toString()};
    if (sinceVersionCode != null) {
      query['sinceVersionCode'] = sinceVersionCode.toString();
    }
    final uri = Uri.parse(
      '$baseUrl/app/changelogs',
    ).replace(queryParameters: query);

    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw StateError('Changelog request failed: ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      return const [];
    }
    final rawEntries = decoded['entries'];
    if (rawEntries is! List) {
      return const [];
    }

    return rawEntries
        .whereType<Map<String, dynamic>>()
        .map(AppChangelogEntry.fromJson)
        .where((entry) => entry.changelog.isNotEmpty)
        .toList();
  }

  /// Returns unseen changelogs after an upgrade on any platform.
  ///
  /// On a fresh install (no stored version code), the current build is stored
  /// silently so users are not greeted with old release notes.
  Future<List<AppChangelogEntry>> fetchUnseenChangelogs() async {
    if (currentVersionCode <= 0) return const [];

    final lastSeen = prefs.getInt(lastSeenVersionCodeKey);
    if (lastSeen == null) {
      await markCurrentVersionSeen();
      return const [];
    }
    if (currentVersionCode <= lastSeen) {
      return const [];
    }

    final entries = await fetchChangelogs(sinceVersionCode: lastSeen);
    if (entries.isEmpty) {
      await markCurrentVersionSeen();
    }
    return entries;
  }

  /// Persists the currently running version code as already seen.
  Future<void> markCurrentVersionSeen() async {
    if (currentVersionCode <= 0) return;
    await prefs.setInt(lastSeenVersionCodeKey, currentVersionCode);
    _log.fine('Marked versionCode $currentVersionCode as seen');
  }
}
