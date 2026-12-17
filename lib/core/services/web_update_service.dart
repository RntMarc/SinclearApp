import 'dart:async';

import 'package:flutter/foundation.dart';

import 'web_update_service_stub.dart'
    if (dart.library.js_interop) 'web_update_service_web.dart'
    as platform;

/// Extracts content-hashed entrypoint and manifest paths from `index.html` so
/// they can be pre-warmed into the browser's `immutable` HTTP cache before the
/// user clicks reload.
Set<String> extractPrewarmAssetPaths(String indexHtml, {required bool isWasm}) {
  final paths = <String>{};
  final entrypointPattern = isWasm
      ? RegExp(r'main\.dart\.[0-9a-f]{8}\.(?:wasm|mjs)\b')
      : RegExp(r'main\.dart\.[0-9a-f]{8}\.js\b');
  for (final match in entrypointPattern.allMatches(indexHtml)) {
    paths.add(match.group(0)!);
  }

  final manifestPattern = RegExp(
    r'(?:assets/)?(?:AssetManifest(?:\.bin)?|FontManifest)\.[0-9a-f]{8}\.(?:bin|json)\b',
  );
  for (final match in manifestPattern.allMatches(indexHtml)) {
    final raw = match.group(0)!;
    paths.add(raw.startsWith('assets/') ? raw : 'assets/$raw');
  }
  return paths;
}

/// Checks for web builds that are newer than the currently running build.
class WebUpdateService {
  static const _pollInterval = Duration(minutes: 5);
  static const _minVisibilityCheckGap = Duration(seconds: 60);

  /// Creates a service that compares remote metadata with [currentBuildNumber].
  WebUpdateService({
    required this.currentBuildNumber,
    Future<platform.RootVersion?> Function()? fetchRootVersion,
    Future<void> Function(String buildNumber)? prewarmBuild,
  }) : _fetchRootVersion = fetchRootVersion ?? platform.fetchRootVersion,
       _prewarmBuild = prewarmBuild ?? platform.prewarmLatestBuild;

  /// Build number compiled into the currently running app session.
  final String currentBuildNumber;

  final Future<platform.RootVersion?> Function() _fetchRootVersion;
  final Future<void> Function(String buildNumber) _prewarmBuild;

  /// Emits `true` when the root `version.json` describes a newer build.
  final ValueNotifier<bool> updateAvailable = ValueNotifier(false);

  /// Human-readable version from the root `version.json`, shown in the banner.
  String? latestVersion;

  Timer? _timer;
  void Function()? _removeVisibilityListener;
  DateTime? _lastCheckedAt;
  String? _prewarmedBuildNumber;
  bool _checking = false;

  /// Starts periodic and foreground-visibility checks without forcing a reload.
  Future<void> init() async {
    _removeVisibilityListener = platform.registerVisibilityListener(
      _onTabVisible,
    );
    await checkForUpdate();
    _timer = Timer.periodic(_pollInterval, (_) => checkForUpdate());
  }

  void _onTabVisible() {
    final last = _lastCheckedAt;
    if (last != null &&
        DateTime.now().difference(last) < _minVisibilityCheckGap) {
      return;
    }
    unawaited(checkForUpdate());
  }

  /// Checks `/version.json` once and pre-warms new hashed assets when found.
  Future<void> checkForUpdate() async {
    if (_checking) return;
    _checking = true;
    try {
      _lastCheckedAt = DateTime.now();
      final rootVersion = await _fetchRootVersion();
      if (rootVersion == null) return;

      if (rootVersion.buildNumber == currentBuildNumber) return;

      latestVersion = rootVersion.version;
      updateAvailable.value = true;

      if (_prewarmedBuildNumber != rootVersion.buildNumber) {
        _prewarmedBuildNumber = rootVersion.buildNumber;
        unawaited(_prewarmBuild(rootVersion.buildNumber));
      }
    } catch (_) {
      // Silently ignore; update checks must never interrupt the app session.
    } finally {
      _checking = false;
    }
  }

  /// Reloads the current page only after the user explicitly requests it.
  void reload() {
    platform.reloadPage();
  }

  /// Hides the banner for the current app session.
  void dismiss() {
    updateAvailable.value = false;
  }

  /// Stops update polling and releases listeners.
  void dispose() {
    _timer?.cancel();
    _removeVisibilityListener?.call();
    _removeVisibilityListener = null;
    updateAvailable.dispose();
  }
}
