import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/config/notification_config.dart';
import 'core/deep_link_handler.dart';
import 'design/theme/design_preferences.dart';
import 'core/config/osm_config.dart';
import 'core/logging.dart';
import 'core/notifications/local_notification_helper.dart';
import 'core/url_strategy.dart';
import 'core/network/api_client.dart';
import 'core/network/network_quality_service.dart';
import 'core/media/media_service.dart';
import 'core/services/android_update_service.dart';
import 'core/services/changelog_service.dart';
import 'core/services/web_update_service.dart';
import 'core/services/time_zone_service.dart';
import 'core/storage/token_storage.dart';
import 'features/auth/services/auth_service.dart';
import 'features/admin/services/admin_service.dart';
import 'features/admin/services/admin_session_service.dart';
import 'features/announcements/services/announcement_service.dart';
import 'features/on_fire/services/on_fire_service.dart';
import 'features/calendar/services/calendar_service.dart';
import 'features/explore/services/explore_service.dart';
import 'features/feedback/services/feedback_service.dart';
import 'features/forum/services/forum_service.dart';
import 'features/games/services/games_service.dart';
import 'features/arcade/services/arcade_service.dart';
import 'features/license_plates/services/license_plate_service.dart';
import 'features/color_hunt/services/color_hunt_service.dart';
import 'features/doomlings/services/doomlings_card_cache_service.dart';
import 'features/doomlings/services/doomlings_service.dart';
import 'features/chat/services/chat_service.dart';
import 'features/location_sharing/services/location_sharing_service.dart';
import 'features/moderation/services/moderation_service.dart';
import 'features/notifications/services/background_poller.dart';
import 'features/notifications/services/fcm_push_service.dart';
import 'features/notifications/services/foreground_polling_service.dart';
import 'features/notifications/services/notification_method_coordinator.dart';
import 'features/notifications/services/polling_background_store.dart';
import 'features/notifications/services/unified_push_service.dart';
import 'features/notifications/services/web_push_service.dart';
import 'features/photos/services/photos_service.dart';
import 'features/polls/services/polls_service.dart';
import 'features/recipes/services/recipes_service.dart';
import 'features/stories/services/stories_service.dart';
import 'features/settings/models/api_environment.dart';
import 'features/settings/models/notification_preference.dart';
import 'features/settings/models/map_app_preference.dart';
import 'features/settings/models/media_quality_preference.dart';
import 'features/settings/models/minecraft_preferences.dart';
import 'features/settings/services/dav_token_service.dart';
import 'features/settings/services/dav_sync_service.dart';
import 'features/settings/services/lametric_token_service.dart';
import 'features/settings/services/mcp_key_service.dart';
import 'features/subscription/services/subscription_service.dart';
import 'features/travel/services/travel_service.dart';
import 'features/travel/services/travel_planning_service.dart';
import 'features/travel/services/pt_service.dart';
import 'features/user/services/user_service.dart';
import 'features/weather/services/weather_service.dart';
import 'features/weather/services/user_weather_location_service.dart';
import 'features/home/dashboard_cache.dart';
import 'features/home/dashboard_controller.dart';
import 'features/home/dashboard_layout_store.dart';
import 'features/notifications/services/notification_content_resolver.dart';
import 'features/notifications/services/notification_service.dart';
import 'features/notifications/models/notification_item.dart';
import 'features/widgets/widget_data_sync.dart';
import 'features/widgets/widget_launch_handler.dart';
import 'features/widgets/widget_sync_observer.dart';
import 'router/router.dart';

/// Pending cold-start notification route. Set when the notification tap
/// fires before the router exists (Cold-Start). Sie wird dann die
/// Start-Route (`initialLocation`) des Routers, damit die Story erst
/// geöffnet wird, wenn die App fertig geladen ist. Cleared after the
/// route is executed exactly once.
String? _pendingNotificationRoute;

/// Der aktive Router; gesetzt nach der Erstellung in `_bootstrap`.
/// Taps, die danach eintreffen (App läuft), navigieren direkt.
GoRouter? _router;

/// Hält den Widget-Tap-Handler am Leben (verwaltet eine Stream-Subscription).
// ignore: unused_element
WidgetLaunchHandler? _widgetLaunchHandler;

void main() {
  runZonedGuarded(
    _bootstrap,
    (error, stackTrace) => reportUncaughtError(error, stackTrace),
  );
}

Future<void> _bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  setupUrlStrategy();
  setupLogging();
  setupGlobalErrorHandling();

  if (!kIsWeb) {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final size = view.physicalSize / view.devicePixelRatio;
    if (size.shortestSide < 600) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
  }

  await initializeDateFormatting('de');

  // `--dart-define=...` liefert Build-Metadaten ohne zusätzlichen Asset-/HTTP-
  // Roundtrip beim Web-Kaltstart. Fehlt ein Wert (z. B. `flutter run --debug`),
  // wird wie gewohnt `assets/env` bzw. `PackageInfo` als Fallback geladen.
  const definedBaseUrl = String.fromEnvironment('API_BASE_URL');
  const definedPreviewUrl = String.fromEnvironment('PREVIEW_API_BASE_URL');
  const definedAppId = String.fromEnvironment('APP_ID');
  const definedAppVersion = String.fromEnvironment('APP_VERSION');
  const definedBuildNumber = String.fromEnvironment('APP_BUILD_NUMBER');

  final needsDotenv =
      definedBaseUrl.isEmpty ||
      definedAppId.isEmpty ||
      (apiEnvironmentSwitchEnabled && definedPreviewUrl.isEmpty);
  if (needsDotenv) {
    // Nur die öffentliche Client-Konfiguration wird ausgeliefert. Die lokale
    // `.env` mit Deploy-Zugangsdaten bleibt ausschließlich bei `deploy.py` und
    // darf niemals als Asset im App- oder Web-Build landen.
    await dotenv.load(fileName: 'assets/env');
  }

  final configuredReleaseUrl = dotenv.isInitialized
      ? dotenv.env['API_BASE_URL']
      : null;
  final releaseUrl = definedBaseUrl.isNotEmpty
      ? definedBaseUrl
      : (configuredReleaseUrl != null && configuredReleaseUrl.isNotEmpty
            ? configuredReleaseUrl
            : 'http://localhost:8000/api/v2');
  final configuredPreviewUrl = dotenv.isInitialized
      ? dotenv.env['PREVIEW_API_BASE_URL']
      : null;
  final previewUrl = definedPreviewUrl.isNotEmpty
      ? definedPreviewUrl
      : (configuredPreviewUrl != null && configuredPreviewUrl.isNotEmpty
            ? configuredPreviewUrl
            : releaseUrl);
  final apiEnvironment = apiEnvironmentSwitchEnabled
      ? await ApiEnvironmentPreference.load()
      : ApiEnvironment.release;
  final baseUrl = resolveApiBaseUrl(
    selected: apiEnvironment,
    releaseUrl: releaseUrl,
    previewUrl: previewUrl,
    allowSelection: apiEnvironmentSwitchEnabled,
  );
  final configuredAppId = dotenv.isInitialized ? dotenv.env['APP_ID'] : null;
  final appId = definedAppId.isNotEmpty
      ? definedAppId
      : (configuredAppId != null && configuredAppId.isNotEmpty
            ? configuredAppId
            : 'de.example.beyond');
  final apiUri = Uri.tryParse(baseUrl);
  final appBaseUrl = apiUri != null
      ? '${apiUri.scheme}://${apiUri.host}'
      : 'http://localhost:8000';

  final String appVersion;
  final String appBuildNumber;
  if (definedAppVersion.isNotEmpty && definedBuildNumber.isNotEmpty) {
    appVersion = definedAppVersion;
    appBuildNumber = definedBuildNumber;
  } else {
    final packageInfo = await PackageInfo.fromPlatform();
    appVersion = definedAppVersion.isNotEmpty
        ? definedAppVersion
        : packageInfo.version;
    appBuildNumber = definedBuildNumber.isNotEmpty
        ? definedBuildNumber
        : packageInfo.buildNumber;
  }
  OsmConfig.init(appId: appId, version: 'v$appVersion');

  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('api_base_url', baseUrl);

  // Bildqualität: Präferenz laden und dem Netzwerk-Stack bereitstellen. Der
  // ApiClient nutzt den Service, um bei schlechter Verbindung automatisch auf
  // Vorschaubilder umzuschalten.
  final initialMediaQuality = await MediaQualityPreference.load();
  final mediaQuality = MediaQualityController(initialMediaQuality);
  final networkQuality = NetworkQualityService(mediaQuality);

  final api = ApiClient(baseUrl: baseUrl, networkQuality: networkQuality);
  final storage = TokenStorage();
  final auth = AuthService(api: api, storage: storage);
  await auth.init(deferNetworkVerification: kIsWeb);
  final adminSession = AdminSessionService(api: api, auth: auth);
  final admin = AdminService(api: api, auth: auth);
  final announcements = AnnouncementService(api: api, auth: auth);
  final onFire = OnFireService(api: api, auth: auth);
  auth.addListener(() {
    if (!auth.isLoggedIn) {
      onFire.clear();
    } else {
      unawaited(onFire.recordVisit());
    }
  });

  // Lädt volle Bildqualität für Vorschaubild-Hashes nach (lokal gecacht).
  final media = MediaService(api: api, auth: auth);

  // Zeitzonen-Datenbank + gecachte Präferenz laden; API-Sync läuft auf Web
  // nicht-blockierend im Hintergrund.
  final timeZones = TimeZoneService();
  await timeZones.init();

  final explore = ExploreService(api: api, auth: auth);
  final travel = TravelService(api: api, auth: auth);
  final planning = TravelPlanningService(api: api, auth: auth);
  final publicTransport = PublicTransportService(api: api, auth: auth);
  final user = UserService(api: api, auth: auth);
  Future<void> syncTimezonePreference() async {
    try {
      final userPrefs = await user.getPreferences();
      timeZones.setPreference(userPrefs.timezone);
    } catch (e, st) {
      developer.log(
        'Failed to load timezone preference',
        error: e,
        stackTrace: st,
        name: 'bootstrap',
      );
    }
  }

  if (auth.isLoggedIn) {
    if (kIsWeb) {
      unawaited(syncTimezonePreference());
    } else {
      await syncTimezonePreference();
    }
  }
  final calendar = CalendarService(api: api, auth: auth, timeZones: timeZones);
  final feedback = FeedbackService(api: api, auth: auth);
  final forum = ForumService(api: api, auth: auth);
  final games = GamesService(api: api, auth: auth);
  final arcade = ArcadeService(api: api, auth: auth);
  final licensePlates = LicensePlateService(api: api, auth: auth);
  final colorHunt = ColorHuntService(api: api, auth: auth);
  final doomlingsCache = DoomlingsCardCacheService(
    apiBaseUrl: baseUrl,
    auth: auth,
  );
  final doomlings = DoomlingsService(
    api: api,
    auth: auth,
    cardCache: doomlingsCache,
  );
  final locationSharing = LocationSharingService(api: api, auth: auth);
  final recipes = RecipesService(api: api, auth: auth);
  final photos = PhotosService(api: api, auth: auth);
  final stories = StoriesService(api: api, auth: auth);
  final moderation = ModerationService(api: api, auth: auth);
  final subscription = SubscriptionService(api: api, auth: auth);
  final polls = PollsService(api: api, auth: auth);
  final weather = WeatherService(api: api, auth: auth);
  final weatherLocations = UserWeatherLocationService(api: api, auth: auth);
  final mcpKeys = McpKeyService(api: api, auth: auth);
  final davTokens = DavTokenService(api: api, auth: auth);
  final davSync = DavSyncService(
    davTokens: davTokens,
    user: user,
    apiBaseUrl: baseUrl,
    prefs: prefs,
  );
  final lametricToken = LaMetricTokenService(api: api, auth: auth);
  final notificationContent = NotificationContentResolver(
    user: user,
    forum: forum,
    polls: polls,
    announcements: announcements,
  );
  final pollingStore = PollingBackgroundStore();
  final notification = NotificationService(
    api: api,
    contentResolver: notificationContent,
    backgroundStore: pollingStore,
  );
  final chat = ChatService(api: api, auth: auth, notification: notification);
  final unifiedPush = UnifiedPushService(api: api);
  final fcmPush = FcmPushService(api: api);
  final foregroundPolling = ForegroundPollingService(store: pollingStore);
  final notificationCoordinator = NotificationMethodCoordinator(
    unifiedPush: unifiedPush,
    fcmPush: fcmPush,
    notification: notification,
    foregroundPolling: foregroundPolling,
    getToken: auth.getAccessToken,
    onPushMessage: (item) => unawaited(notificationContent.showLocal(item)),
  );
  final webPush = WebPushService(api: api);
  final androidUpdate = AndroidUpdateService(baseUrl: baseUrl);
  final changelog = ChangelogService(
    baseUrl: baseUrl,
    currentVersionCode: int.tryParse(appBuildNumber) ?? 0,
    prefs: prefs,
  );
  final webUpdate = WebUpdateService(currentBuildNumber: appBuildNumber);
  if (kIsWeb) {
    unawaited(webUpdate.init());
  }

  final (
    initialNotificationMethod,
    initialMapApp,
    initialMinecraftLanguage,
    initialMinecraftHiddenAdvancements,
  ) = await (
    NotificationPreference.load(),
    MapAppPreference.load(),
    MinecraftLanguagePreference.load(),
    MinecraftHiddenAdvancementsPreference.load(),
  ).wait;

  if (!kIsWeb) {
    // Handler VOR der Router-Erstellung registrieren: Ein Cold-Start-Tap
    // feuert während init() und merkt die Ziel-Route vor, die dann die
    // Start-Route des Routers wird. So öffnet die Story erst, wenn die App
    // fertig geladen ist — statt ihr nachträglich und evtl. zu früh per
    // router.go() hinterherzunavigieren.
    LocalNotificationHelper.setNotificationTapHandler(
      (payload) => _handleNotificationTap(
        payload,
        auth: auth,
        notification: notification,
      ),
    );
    await LocalNotificationHelper.init();
    foregroundPolling.initialize();
    await initBackgroundPolling();

    // Gespeicherte Zustell-Methode beim App-Start aktivieren (Cold-Start
    // liefert sonst erst nach einem Resume wieder Benachrichtigungen).
    if (auth.isLoggedIn) {
      try {
        final token = await auth.getAccessToken();
        switch (initialNotificationMethod) {
          case NotificationMethod.polling:
            // Ohne Berechtigungsdialog (nur prüfen) — hat der Nutzer Polling
            // gewählt, ist die Berechtigung bereits erteilt; sonst greift der
            // WorkManager-Fallback.
            await foregroundPolling.start(requestPermission: false);
            notification.startPolling(getToken: auth.getAccessToken);
          case NotificationMethod.unifiedPush:
            await unifiedPush.init(
              token: token,
              onMessage: (item) {
                unawaited(() async {
                  final shouldShow = await notification.registerIncoming(item);
                  if (shouldShow) {
                    await notificationContent.showLocal(item);
                  }
                }());
              },
            );
          case NotificationMethod.fcm:
            final fcmResult = await fcmPush.setup(
              getToken: auth.getAccessToken,
              onWakeup: () =>
                  notification.pollOnce(getToken: auth.getAccessToken),
            );
            switch (fcmResult) {
              case FcmSetupResult.ready:
                break;
              case FcmSetupResult.permissionDenied:
                _showNotificationSetupError(
                  'Benachrichtigungen sind nicht erlaubt. Bitte in den '
                  'Systemeinstellungen aktivieren.',
                );
              case FcmSetupResult.unavailable:
                _showNotificationSetupError(
                  'Google Firebase (FCM) ist auf diesem Gerät nicht verfügbar. '
                  'Bitte wähle in den Einstellungen unter Benachrichtigungen '
                  'eine andere Zustell-Methode.',
                );
              case FcmSetupResult.failed:
                _showNotificationSetupError(
                  'Google-FCM konnte nicht eingerichtet werden. Bitte wähle in '
                  'den Einstellungen unter Benachrichtigungen eine andere '
                  'Zustell-Methode.',
                );
            }
        }
      } catch (e, st) {
        developer.log(
          'Failed to start notification method at bootstrap',
          error: e,
          stackTrace: st,
          name: 'bootstrap',
        );
      }
    }
  }

  // Ein Cold-Start-Tap hat die Ziel-Route vorgemerkt: Sie wird direkt die
  // erste Route des Routers (redirect-gesichert über auth/onboarding).
  var effectiveInitialLocation = _pendingNotificationRoute;
  _pendingNotificationRoute = null;

  // Auf Android: Wenn das Benachrichtigungs-Setup noch nicht ausgeführt wurde,
  // den Setup-Screen als erste Route setzen – auch nach einem Update, bei dem
  // der Nutzer bereits eingeloggt war.
  if (effectiveInitialLocation == null &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      auth.isLoggedIn &&
      !(prefs.getBool('notification_setup_completed') ?? false)) {
    effectiveInitialLocation = '/benachrichtigungen/einrichten';
  }

  final router = createRouter(auth, initialLocation: effectiveInitialLocation);
  _router = router;

  if (!kIsWeb) {
    DeepLinkHandler().init(router);
  }

  // Widgets (nur Android): Taps auf Widgets routen, beim App-Start und beim
  // Wechsel in den Hintergrund aktualisieren sowie beim Logout bereinigen.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    _widgetLaunchHandler = WidgetLaunchHandler()..init(router);
    WidgetsBinding.instance.addObserver(
      WidgetSyncObserver(
        sync: () => syncWidgetsHeadless(
          api: api,
          storage: TokenStorage(),
          minInterval: const Duration(minutes: 1),
        ),
      ),
    );
    var wasLoggedIn = auth.isLoggedIn;
    if (wasLoggedIn) {
      unawaited(syncWidgetsHeadless(api: api, storage: TokenStorage()));
    }
    auth.addListener(() {
      final loggedIn = auth.isLoggedIn;
      if (wasLoggedIn && !loggedIn) {
        unawaited(clearWidgetsHeadless());
      } else if (!wasLoggedIn && loggedIn) {
        unawaited(
          syncWidgetsHeadless(api: api, storage: TokenStorage(), force: true),
        );
      }
      wasLoggedIn = loggedIn;
    });
  }

  final dashboardLayoutStore = SharedPreferencesDashboardLayoutStore();
  final (
    initialDesign,
    initialGrainOpacity,
    initialThemeMode,
    initialCustomAccent,
    initialDashboardLayout,
  ) = await (
    DesignPreferences.load(),
    DesignPreferences.loadGrainOpacity(),
    DesignPreferences.loadThemeMode(),
    DesignPreferences.loadCustomAccent(),
    dashboardLayoutStore.load(),
  ).wait;

  final dashboardController = DashboardController(
    initialLayout: initialDashboardLayout,
    store: dashboardLayoutStore,
    cache: DashboardCache(),
  );

  runApp(
    SinclearApp(
      api: api,
      media: media,
      networkQuality: networkQuality,
      auth: auth,
      adminSession: adminSession,
      admin: admin,
      announcements: announcements,
      onFire: onFire,
      explore: explore,
      travel: travel,
      planning: planning,
      publicTransport: publicTransport,
      user: user,
      calendar: calendar,
      feedback: feedback,
      forum: forum,
      games: games,
      arcade: arcade,
      licensePlates: licensePlates,
      colorHunt: colorHunt,
      doomlings: doomlings,
      chat: chat,
      locationSharing: locationSharing,
      recipes: recipes,
      stories: stories,
      photos: photos,
      moderation: moderation,
      subscription: subscription,
      polls: polls,
      weather: weather,
      weatherLocations: weatherLocations,
      timeZones: timeZones,
      mcpKeys: mcpKeys,
      davTokens: davTokens,
      davSync: davSync,
      lametricToken: lametricToken,
      androidUpdate: androidUpdate,
      changelog: changelog,
      webUpdate: webUpdate,
      dashboardController: dashboardController,
      notification: notification,
      notificationContent: notificationContent,
      unifiedPush: unifiedPush,
      fcmPush: fcmPush,
      webPush: webPush,
      foregroundPolling: foregroundPolling,
      notificationCoordinator: notificationCoordinator,
      initialNotificationMethod: initialNotificationMethod,
      initialMapApp: initialMapApp,
      initialMediaQuality: initialMediaQuality,
      initialMinecraftLanguage: initialMinecraftLanguage,
      initialMinecraftHiddenAdvancements: initialMinecraftHiddenAdvancements,
      initialDesignVariant: initialDesign,
      initialGrainOpacity: initialGrainOpacity,
      initialThemeMode: initialThemeMode,
      initialCustomAccent: initialCustomAccent,
      router: router,
      appBaseUrl: appBaseUrl,
      apiBaseUrl: baseUrl,
    ),
  );

  // Sicherheitsnetz: Taps, die nach der Router-Erstellung, aber vor dem
  // ersten Frame eintreffen, landen in _pendingNotificationRoute und werden
  // hier ausgeführt, sobald der Navigator-Context verfügbar ist. (Der
  // Cold-Start-Tap selbst ist bereits als initialLocation im Router.)
  _tryNavigatePendingNavigation(router);
}

/// Zeigt eine Fehlermeldung, sobald der erste Frame steht.
///
/// Kaltstart-Fehler passieren vor `runApp`; der ScaffoldMessenger existiert
/// erst mit dem ersten Frame.
void _showNotificationSetupError(String message) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    appScaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(message)),
    );
  });
}

void _handleNotificationTap(
  String? payload, {
  required AuthService auth,
  required NotificationService notification,
}) async {
  NotificationItem? item;
  if (payload != null) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) {
        item = NotificationItem.fromJson(decoded);
      }
    } catch (e, st) {
      developer.log(
        'Notification tap payload invalid',
        error: e,
        stackTrace: st,
        name: 'notification_tap',
      );
    }
  }

  // Anonymer FCM-Fallback kennt nur die ID (`type: unknown`): die echte
  // Benachrichtigung nachladen, damit der Tap korrekt routet.
  if (item != null && item.type == 'unknown' && item.id.isNotEmpty) {
    try {
      item =
          await notification.fetchById(
            item.id,
            token: await auth.getAccessToken(),
          ) ??
          item;
    } catch (e, st) {
      developer.log(
        'Failed to fetch tapped notification',
        error: e,
        stackTrace: st,
        name: 'notification_tap',
      );
    }
  }

  // Route lokal aus Typ + Relation-IDs aufbauen. Ohne auflösbares Ziel
  // (unbekannter Typ, fehlende Relationen, ungültiges Payload) geht es zum
  // Fallback — bis eine Inbox existiert, ist das `/home`.
  final route = item == null
      ? null
      : NotificationTypeLabel.route(item.type, item.data);
  final router = _router;
  if (router == null) {
    // Router existiert noch nicht (Cold-Start): Route als Start-Route
    // vormerken — der Router nimmt sie als initialLocation entgegen.
    _pendingNotificationRoute = route ?? '/home';
  } else {
    _navigate(router, route ?? '/home');
  }

  final id = item?.id;
  if (id != null && id.isNotEmpty) {
    unawaited(_markNotificationRead(notification, auth, id));
  }
}

/// Navigiert Cold-Start-sicher: Ist der Navigator noch nicht bereit (Tap
/// vor dem ersten Frame), wird die Route vorgemerkt und nach dem ersten
/// Frame via [_tryNavigatePendingNavigation] ausgeführt.
void _navigate(GoRouter router, String route) {
  if (router.routerDelegate.navigatorKey.currentContext != null) {
    router.go(route);
    return;
  }
  // Router ist noch nicht bereit (Cold-Start). Route speichern; wird nach
  // dem ersten Frame via [_tryNavigatePendingNavigation] ausgeführt.
  _pendingNotificationRoute = route;
  developer.log(
    'Router context not ready, pending route stored: $route',
    name: 'notification_tap',
  );
}

/// Wird einmalig nach `runApp()` aufgerufen. Wartet mittels
/// [addPostFrameCallback]-Kette, bis der Navigator-Context verfügbar ist,
/// und führt dann die Pending-Route aus. Maximal 10 Frames (~160 ms).
void _tryNavigatePendingNavigation(GoRouter router, [int attempt = 0]) {
  if (_pendingNotificationRoute == null || attempt >= 10) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final pending = _pendingNotificationRoute;
    if (pending == null) return;
    if (router.routerDelegate.navigatorKey.currentContext != null) {
      _pendingNotificationRoute = null;
      developer.log(
        'Executing pending notification route: $pending '
        '(attempt $attempt)',
        name: 'notification_tap',
      );
      router.go(pending);
    } else {
      _tryNavigatePendingNavigation(router, attempt + 1);
    }
  });
}

Future<void> _markNotificationRead(
  NotificationService notification,
  AuthService auth,
  String id,
) async {
  try {
    await notification.markRead([id], token: await auth.getAccessToken());
  } catch (e, st) {
    developer.log(
      'markRead after tap failed',
      error: e,
      stackTrace: st,
      name: 'notification_tap',
    );
  }
}
