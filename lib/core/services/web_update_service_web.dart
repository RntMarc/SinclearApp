import 'dart:convert';
import 'dart:js_interop';

import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import 'web_update_service.dart' show extractPrewarmAssetPaths;

const bool _isWasmBuild = bool.fromEnvironment('dart.tool.dart2wasm');

/// Version metadata loaded from the web root.
class RootVersion {
  /// Creates immutable metadata for the deployed root build.
  const RootVersion({required this.buildNumber, required this.version});

  /// Build number from `/version.json`.
  final String buildNumber;

  /// Human-readable version from `/version.json`.
  final String? version;
}

/// Fetches only the root `/version.json?t=<timestamp>` metadata file.
Future<RootVersion?> fetchRootVersion() async {
  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final origin = web.window.location.origin;
  final uri = Uri.parse('$origin/version.json?t=$timestamp');

  final response = await http.get(uri).timeout(const Duration(seconds: 10));
  if (response.statusCode != 200) return null;

  final json = jsonDecode(response.body) as Map<String, dynamic>;
  final buildNumber = json['build_number'] as String?;
  if (buildNumber == null || buildNumber.isEmpty) return null;

  return RootVersion(
    buildNumber: buildNumber,
    version: json['version'] as String?,
  );
}

/// Invokes [onVisible] whenever the browser tab or PWA returns to foreground.
void Function() registerVisibilityListener(void Function() onVisible) {
  final callback = ((web.Event _) {
    if (web.document.visibilityState == 'visible') {
      onVisible();
    }
  }).toJS;
  web.document.addEventListener('visibilitychange', callback);
  return () => web.document.removeEventListener('visibilitychange', callback);
}

/// Silently warms the browser's immutable HTTP cache with the new build's
/// entrypoints so a subsequent click on "Aktualisieren" reloads almost
/// instantaneously.
Future<void> prewarmLatestBuild(String buildNumber) async {
  try {
    final origin = web.window.location.origin;
    final indexUri = Uri.parse('$origin/index.html?_prewarm=$buildNumber');
    final indexResponse = await http
        .get(indexUri)
        .timeout(const Duration(seconds: 10));
    if (indexResponse.statusCode != 200) return;

    final paths = extractPrewarmAssetPaths(
      indexResponse.body,
      isWasm: _isWasmBuild,
    );
    for (final path in paths) {
      final assetUri = Uri.parse('$origin/$path');
      await http.get(assetUri).timeout(const Duration(seconds: 20));
    }
  } catch (_) {
    // Best-effort background optimization; failures are harmless.
  }
}

/// Performs the only update activation action: a user-triggered page reload.
void reloadPage() {
  web.window.location.reload();
}
