import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../auth/services/auth_service.dart';
import '../models/on_fire_models.dart';

/// Holds cached On Fire flame levels (1..10) for visible avatars, batches
/// bulk status lookups automatically, tracks own progress, and sends explicit
/// foreground visit heartbeats (`POST /on-fire/visit`).
class OnFireService extends ChangeNotifier {
  OnFireService({
    required this._api,
    required this._auth,
    this.cacheTtl = const Duration(minutes: 5),
    this.batchDelay = const Duration(milliseconds: 60),
    this.visitDebounce = const Duration(seconds: 60),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ApiClient _api;
  final AuthService _auth;
  final Duration cacheTtl;
  final Duration batchDelay;
  final Duration visitDebounce;
  final DateTime Function() _clock;

  final Map<String, OnFireStatus> _statuses = {};
  final Map<String, DateTime> _fetchedAt = {};
  final Set<String> _pendingIds = {};
  final Set<String> _inFlightIds = {};
  Timer? _flushTimer;
  DateTime? _lastVisitSentAt;
  String? _currentUserId;

  OnFireMe? _me;
  bool _loadingMe = false;

  OnFireMe? get me => _me;
  bool get isLoadingMe => _loadingMe;

  /// Sets the signed-in user's ID so `fetchMe`/`recordVisit` can mirror the
  /// own flame status straight into the avatar cache.
  void setCurrentUserId(String? userId) {
    _currentUserId = userId;
  }

  /// Synchronously returns the cached active level (`0..10`) for [userId]
  /// and queues a debounced batch fetch when the cache entry is missing/stale.
  int levelFor(String userId) {
    final trimmed = userId.trim();
    if (trimmed.isEmpty) return 0;

    final now = _clock().toUtc();
    final fetched = _fetchedAt[trimmed];
    if (fetched == null || now.difference(fetched) > cacheTtl) {
      _scheduleFetch(trimmed);
    }

    final status = _statuses[trimmed];
    if (status == null || !status.isActiveAt(now)) {
      return 0;
    }
    return status.level;
  }

  /// Explicitly requests statuses for a list of user IDs.
  void prefetch(Iterable<String> userIds) {
    final now = _clock().toUtc();
    var added = false;
    for (final raw in userIds) {
      final id = raw.trim();
      if (id.isEmpty) continue;
      final fetched = _fetchedAt[id];
      if ((fetched == null || now.difference(fetched) > cacheTtl) &&
          !_inFlightIds.contains(id)) {
        _pendingIds.add(id);
        added = true;
      }
    }
    if (added) {
      _ensureFlushTimer();
    }
  }

  /// Fetches the authenticated user's own progress and rules breakdown.
  Future<OnFireMe?> fetchMe() async {
    final token = await _auth.getAccessToken();
    if (token.isEmpty) return null;

    _loadingMe = true;
    notifyListeners();
    try {
      final res = await _api.get('/on-fire/me', token: token);
      final data = res['data'];
      if (data is Map<String, dynamic>) {
        final parsed = OnFireMe.fromJson(data);
        _applyMe(parsed);
        return parsed;
      }
    } catch (_) {
      // Best-effort: keep existing cached data.
    } finally {
      _loadingMe = false;
      notifyListeners();
    }
    return _me;
  }

  /// Sends an explicit foreground app visit heartbeat (`POST /on-fire/visit`).
  Future<void> recordVisit() async {
    final now = _clock().toUtc();
    if (_lastVisitSentAt != null &&
        now.difference(_lastVisitSentAt!) < visitDebounce) {
      return;
    }
    final token = await _auth.getAccessToken();
    if (token.isEmpty) return;

    _lastVisitSentAt = now;
    try {
      final res = await _api.post('/on-fire/visit', body: {}, token: token);
      final data = res['data'];
      if (data is Map<String, dynamic>) {
        _applyMe(OnFireMe.fromJson(data));
        notifyListeners();
      }
    } catch (_) {
      // Best-effort: never disrupt app startup/resume.
    }
  }

  /// Applies a real-time update (e.g. from Centrifugo `on_fire_updated`).
  void applyRemoteUpdate(String userId, int level, DateTime? expiresAt) {
    final id = userId.trim();
    if (id.isEmpty) return;
    _statuses[id] = OnFireStatus(
      level: level.clamp(0, 10),
      expiresAt: expiresAt,
    );
    _fetchedAt[id] = _clock().toUtc();
    notifyListeners();
  }

  /// Clears all cached state on logout.
  void clear() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _pendingIds.clear();
    _inFlightIds.clear();
    _statuses.clear();
    _fetchedAt.clear();
    _me = null;
    _lastVisitSentAt = null;
    _currentUserId = null;
    notifyListeners();
  }

  void _applyMe(OnFireMe parsed) {
    _me = parsed;
    final uid = _currentUserId;
    if (uid != null && uid.isNotEmpty) {
      _statuses[uid] = OnFireStatus(
        level: parsed.enabled ? parsed.activeLevel : 0,
        expiresAt: parsed.expiresAt,
      );
      _fetchedAt[uid] = _clock().toUtc();
    }
  }

  void _scheduleFetch(String userId) {
    if (_inFlightIds.contains(userId) || _pendingIds.contains(userId)) return;
    _pendingIds.add(userId);
    _ensureFlushTimer();
  }

  void _ensureFlushTimer() {
    if (_flushTimer?.isActive == true) return;
    _flushTimer = Timer(batchDelay, () => unawaited(_flushPending()));
  }

  Future<void> _flushPending() async {
    if (_pendingIds.isEmpty) return;
    final batch = _pendingIds.toList();
    _pendingIds.clear();

    final token = await _auth.getAccessToken();
    if (token.isEmpty) {
      return;
    }

    final now = _clock().toUtc();
    for (var i = 0; i < batch.length; i += 100) {
      final chunk = batch.sublist(i, (i + 100).clamp(0, batch.length));
      _inFlightIds.addAll(chunk);
      try {
        final query = chunk
            .map((id) => 'ids[]=${Uri.encodeQueryComponent(id)}')
            .join('&');
        final res = await _api.get('/on-fire/status?$query', token: token);
        final data = res['data'];
        var changed = false;

        for (final id in chunk) {
          _fetchedAt[id] = now;
          final raw = data is Map<String, dynamic> ? data[id] : null;
          if (raw is Map<String, dynamic>) {
            final next = OnFireStatus.fromJson(raw);
            final prev = _statuses[id];
            if (prev == null ||
                prev.level != next.level ||
                prev.expiresAt != next.expiresAt) {
              _statuses[id] = next;
              changed = true;
            }
          } else if (_statuses.remove(id) != null) {
            changed = true;
          }
        }

        if (changed) {
          notifyListeners();
        }
      } catch (_) {
        // Record fetch attempt briefly to avoid tight retry loops.
        for (final id in chunk) {
          _fetchedAt[id] = now;
        }
      } finally {
        _inFlightIds.removeAll(chunk);
      }
    }
  }

  @override
  void dispose() {
    _flushTimer?.cancel();
    super.dispose();
  }
}
