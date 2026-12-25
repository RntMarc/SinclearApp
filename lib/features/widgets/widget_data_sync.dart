import 'dart:convert';
import 'dart:developer' as developer;

import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import '../../core/network/api_client.dart';
import '../../core/network/token_refresh.dart';
import '../../core/services/time_zone_service.dart';
import '../../core/storage/token_storage.dart';
import '../../core/utils/date_utils.dart';
import '../../design/theme/design_preferences.dart';
import '../calendar/models/calendar_models.dart';
import '../games/models/minecraft_overview.dart';
import '../games/models/minecraft_server_status.dart';
import '../games/services/minecraft_status_service.dart';
import '../notifications/models/notification_item.dart';
import '../travel/models/travel_models.dart';
import 'widget_payloads.dart';
import 'widget_theme.dart';

/// Voll qualifizierte Klassennamen der Glance-Widget-Receiver.
const _activityProvider = 'de.sinclear.beyond.widgets.ActivityWidgetReceiver';
const _todayProvider = 'de.sinclear.beyond.widgets.TodayWidgetReceiver';
const _tripProvider = 'de.sinclear.beyond.widgets.TripWidgetReceiver';
const _minecraftProvider = 'de.sinclear.beyond.widgets.MinecraftWidgetReceiver';

/// Data-Keys unter `HomeWidgetPreferences` (nativ via
/// `HomeWidgetPlugin.getData` gelesen).
const _keyActivity = 'activity';
const _keyToday = 'today';
const _keyTrip = 'trip';
const _keyMinecraft = 'minecraft';
const _keyTheme = 'theme';

/// Mindestabstand zwischen zwei Widget-Synchronisationen im Hintergrund. Das
/// Benachrichtigungs-Polling läuft alle 5 Min; Kalender/Reisen ändern sich
/// selten — der Abstand hält Akku- und API-Last gering.
const Duration _minSyncInterval = Duration(minutes: 15);
const String _keyLastSync = 'beyond.widget_sync_last';

bool _syncInFlight = false;

/// Aktualisiert alle vier Widgets aus der API — läuft sowohl im
/// Haupt-Isolate (App aktiv) als auch im Hintergrund-Polling-Isolate.
///
/// Jedes Widget wird unabhängig aktualisiert: schlägt ein einzelner Endpoint
/// fehl, bleiben die zuletzt gültigen Daten dieses Widgets erhalten und die
/// übrigen Widgets werden trotzdem aktualisiert.
Future<void> syncWidgetsHeadless({
  required ApiClient api,
  required TokenStorage storage,
  Duration minInterval = _minSyncInterval,
  bool force = false,
}) async {
  if (_syncInFlight) return;
  _syncInFlight = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    try {
      await prefs.reload();
    } catch (_) {}

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final last = prefs.getInt(_keyLastSync) ?? 0;
    if (!force && nowMs - last < minInterval.inMilliseconds) return;

    // Theme benötigt kein Netzwerk und darf auch offline aktualisiert werden.
    final variant = await DesignPreferences.load();
    final customAccent = await DesignPreferences.loadCustomAccent();
    final theme = WidgetTheme.fromVariant(variant, customAccent: customAccent);
    await HomeWidget.saveWidgetData<String>(
      _keyTheme,
      jsonEncode(theme.toJson()),
    );

    final token = await refreshAccessToken(api, storage);
    if (token == null) return;

    // Zeitzonen-Datenbank laden, damit `instantToWallTime`/`formatTimeInZone`
    // im Hintergrund-Isolate korrekt auflösen (kein TimeZoneService dort).
    tzdata.initializeTimeZones();
    final timezone =
        prefs.getString(TimeZoneService.storedTimezoneKey) ??
        TimeZoneService.fallback;
    final now = DateTime.now();
    final todayInZone = instantToWallTime(now.toUtc(), timezone);
    final todayKey = toApiDateOnly(todayInZone);

    final updated = <Future<dynamic>>[];
    var allSucceeded = true;

    Future<void> syncOne({
      required String name,
      required String key,
      required String provider,
      required Future<Map<String, dynamic>> Function() load,
    }) async {
      try {
        final json = await load();
        await HomeWidget.saveWidgetData<String>(key, jsonEncode(json));
        updated.add(HomeWidget.updateWidget(qualifiedAndroidName: provider));
      } catch (e, st) {
        allSucceeded = false;
        developer.log(
          'Widget sync failed for $name',
          error: e,
          stackTrace: st,
          name: 'widget_sync',
        );
      }
    }

    await Future.wait(<Future<void>>[
      syncOne(
        name: 'activity',
        key: _keyActivity,
        provider: _activityProvider,
        load: () async =>
            ActivityPayload.fromUnread(await _fetchUnread(api, token)).toJson(),
      ),
      syncOne(
        name: 'today',
        key: _keyToday,
        provider: _todayProvider,
        load: () async => TodayPayload.fromEntries(
          await _fetchToday(api, token, timezone, todayKey),
          date: todayKey,
        ).toJson(),
      ),
      syncOne(
        name: 'trip',
        key: _keyTrip,
        provider: _tripProvider,
        load: () async => TripPayload.fromTrips(
          await _fetchTrips(api, token),
          todayInZone,
        ).toJson(),
      ),
      syncOne(
        name: 'minecraft',
        key: _keyMinecraft,
        provider: _minecraftProvider,
        load: () async => (await _fetchMinecraft(api, token)).toJson(),
      ),
    ]);

    if (updated.isNotEmpty) {
      await Future.wait(updated);
    }

    // Nur bei komplett erfolgreichem Durchlauf den Zeitstempel setzen, damit
    // fehlgeschlagene Quellen beim nächsten Poll erneut versucht werden.
    if (allSucceeded) {
      await prefs.setInt(_keyLastSync, nowMs);
    }
  } catch (e, st) {
    developer.log(
      'Widget sync failed',
      error: e,
      stackTrace: st,
      name: 'widget_sync',
    );
  } finally {
    _syncInFlight = false;
  }
}

/// Entfernt nutzergebundene Widget-Daten beim Logout, damit keine fremden
/// Termine, Beiträge oder Reisen auf dem Homescreen zurückbleiben.
Future<void> clearWidgetsHeadless() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyLastSync);

    await Future.wait(<Future<dynamic>>[
      HomeWidget.saveWidgetData<String>(_keyActivity, null),
      HomeWidget.saveWidgetData<String>(_keyToday, null),
      HomeWidget.saveWidgetData<String>(_keyTrip, null),
      HomeWidget.saveWidgetData<String>(_keyMinecraft, null),
    ]);
    await Future.wait(<Future<dynamic>>[
      HomeWidget.updateWidget(qualifiedAndroidName: _activityProvider),
      HomeWidget.updateWidget(qualifiedAndroidName: _todayProvider),
      HomeWidget.updateWidget(qualifiedAndroidName: _tripProvider),
      HomeWidget.updateWidget(qualifiedAndroidName: _minecraftProvider),
    ]);
  } catch (e, st) {
    developer.log(
      'Failed to clear widget data',
      error: e,
      stackTrace: st,
      name: 'widget_sync',
    );
  }
}

Future<List<NotificationItem>> _fetchUnread(ApiClient api, String token) async {
  final data = await api.get('/notifications', token: token);
  final list = data['notifications'] as List? ?? const <dynamic>[];
  return list
      .map((e) => NotificationItem.fromJson(e as Map<String, dynamic>))
      .toList();
}

Future<List<CalendarEntry>> _fetchToday(
  ApiClient api,
  String token,
  String timezone,
  String day,
) async {
  final data = await api.get(
    '/calendar/all',
    queryParams: <String, String>{
      'start': day,
      'end': day,
      'timezone': timezone,
    },
    token: token,
  );
  return CalendarAllResponse.fromJson(data).data;
}

Future<List<TravelTrip>> _fetchTrips(ApiClient api, String token) async {
  // `/trips` liefert absteigend nach Startdatum — mit limit=100 verpassen wir
  // die nächste bevorstehende Reise nicht, wenn > 20 Reisen existieren.
  final data = await api.get(
    '/trips',
    queryParams: <String, String>{'page': '1', 'limit': '100'},
    token: token,
  );
  return TravelTripListResponse.fromJson(data).data;
}

/// Serverliste + letzter Live-Status fürs Homescreen-Widget.
///
/// Lässt API-Fehler bewusst durch, damit `syncWidgetsHeadless` den bisherigen
/// Payload nicht mit einer leeren Serverliste überschreibt. Fehler einzelner
/// Status-Pings behalten den zuletzt gespeicherten Status dieses Servers.
Future<MinecraftWidgetPayload> _fetchMinecraft(
  ApiClient api,
  String token,
) async {
  final previousRaw = await HomeWidget.getWidgetData<String>(_keyMinecraft);
  final previousStatuses = MinecraftWidgetPayload.parsePreviousStatuses(
    previousRaw,
  );

  final data = await api.get(
    '/minecraft/sources',
    queryParams: <String, String>{'limit': '1'},
    token: token,
  );
  final raw = data['data'];
  final overview = MinecraftOverview.fromJson(
    raw is Map<String, dynamic> ? raw : const <String, dynamic>{},
  );

  final statuses = <String, MinecraftServerStatus?>{};
  final service = MinecraftStatusService();
  await Future.wait(<Future<void>>[
    for (final server in overview.servers)
      if ((server.address ?? '').trim().isNotEmpty)
        service
            .fetch(server.address!.trim())
            .then((status) => statuses[server.serverId] = status),
  ]);

  return MinecraftWidgetPayload.fromOverview(
    overview,
    statuses: statuses,
    fetchedAt: DateTime.now(),
    previousStatuses: previousStatuses,
  );
}
