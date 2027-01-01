import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'design/design_variant.dart';
import 'design/theme/design_preferences.dart';
import 'design/theme/design_theme.dart';
import 'core/di/app_scope.dart';
import 'core/network/api_client.dart';
import 'core/network/network_quality_service.dart';
import 'core/media/media_service.dart';
import 'core/services/android_update_service.dart';
import 'core/services/changelog_service.dart';
import 'core/services/web_update_service.dart';
import 'core/services/time_zone_service.dart';
import 'core/widgets/web_update_banner.dart';
import 'features/auth/services/auth_service.dart';
import 'features/admin/services/admin_service.dart';
import 'features/admin/services/admin_session_service.dart';
import 'features/announcements/services/announcement_service.dart';
import 'features/on_fire/services/on_fire_service.dart';
import 'core/on_fire/on_fire_lifecycle_observer.dart';
import 'features/calendar/services/calendar_service.dart';
import 'features/explore/services/explore_service.dart';
import 'features/feedback/services/feedback_service.dart';
import 'features/forum/services/forum_service.dart';
import 'features/games/services/games_service.dart';
import 'features/arcade/services/arcade_service.dart';
import 'features/license_plates/services/license_plate_service.dart';
import 'features/color_hunt/services/color_hunt_service.dart';
import 'features/doomlings/services/doomlings_service.dart';
import 'features/chat/services/chat_service.dart';
import 'features/location_sharing/services/location_sharing_service.dart';
import 'features/moderation/services/moderation_service.dart';
import 'features/photos/services/photos_service.dart';
import 'features/polls/services/polls_service.dart';
import 'features/recipes/services/recipes_service.dart';
import 'features/stories/services/stories_service.dart';
import 'features/settings/services/dav_sync_service.dart';
import 'features/settings/services/dav_token_service.dart';
import 'features/settings/services/lametric_token_service.dart';
import 'features/settings/services/mcp_key_service.dart';
import 'features/subscription/services/subscription_service.dart';
import 'features/travel/services/travel_service.dart';
import 'features/travel/services/travel_planning_service.dart';
import 'features/travel/services/pt_service.dart';
import 'features/user/services/user_service.dart';
import 'features/weather/services/weather_service.dart';
import 'features/weather/services/user_weather_location_service.dart';
import 'features/home/dashboard_controller.dart';
import 'features/home/dashboard_widget_repository.dart';
import 'features/notifications/services/fcm_push_service.dart';
import 'features/notifications/services/notification_content_resolver.dart';
import 'features/notifications/services/notification_method_coordinator.dart';
import 'features/notifications/services/notification_service.dart';
import 'features/notifications/services/foreground_polling_service.dart';
import 'features/notifications/services/unified_push_service.dart';
import 'features/notifications/services/web_push_service.dart';
import 'features/settings/models/notification_preference.dart';
import 'features/settings/models/map_app_preference.dart';
import 'features/settings/models/media_quality_preference.dart';
import 'features/settings/models/minecraft_preferences.dart';
import 'core/notifications/notification_lifecycle_observer.dart';

/// Globaler Zugriff auf den SnackBar-Host der App.
///
/// Wird für Fehlermeldungen benötigt, die vor dem ersten Frame entstehen
/// (z. B. fehlgeschlagenes FCM-Setup beim Kaltstart).
final appScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

class SinclearApp extends StatelessWidget {
  final ApiClient api;
  final MediaService media;
  final NetworkQualityService networkQuality;
  final AuthService auth;
  final AdminSessionService adminSession;
  final AdminService admin;
  final AnnouncementService announcements;
  final OnFireService onFire;
  final ExploreService explore;
  final TravelService travel;
  final TravelPlanningService planning;
  final PublicTransportService publicTransport;
  final UserService user;
  final CalendarService calendar;
  final FeedbackService feedback;
  final ForumService forum;
  final GamesService games;
  final ArcadeService arcade;
  final LicensePlateService licensePlates;
  final ColorHuntService colorHunt;
  final DoomlingsService doomlings;
  final ChatService chat;
  final LocationSharingService locationSharing;
  final RecipesService recipes;
  final PhotosService photos;
  final ModerationService moderation;
  final SubscriptionService subscription;
  final PollsService polls;
  final StoriesService stories;
  final McpKeyService mcpKeys;
  final DavTokenService davTokens;
  final DavSyncService davSync;
  final LaMetricTokenService lametricToken;
  final AndroidUpdateService androidUpdate;
  final ChangelogService changelog;
  final WebUpdateService webUpdate;
  final DashboardController dashboardController;
  final DashboardWidgetRepository dashboardWidgets;
  final NotificationService notification;
  final NotificationContentResolver notificationContent;
  final UnifiedPushService unifiedPush;
  final FcmPushService? fcmPush;
  final WebPushService webPush;
  final ForegroundPollingService foregroundPolling;
  final NotificationMethodCoordinator notificationCoordinator;
  final WeatherService weather;
  final UserWeatherLocationService weatherLocations;
  final TimeZoneService timeZones;
  final GoRouter router;

  /// Initial, lokal gespeicherte Benachrichtigungs-Methode.
  final NotificationMethod initialNotificationMethod;

  /// Initial, lokal gespeicherte Karten-App-Präferenz.
  final MapApp initialMapApp;

  /// Initial, lokal gespeicherte Bildqualitäts-Präferenz.
  final MediaQuality initialMediaQuality;

  /// Initial, lokal gespeicherte Sprache der Minecraft-Erfolgstexte.
  final MinecraftLanguage initialMinecraftLanguage;

  /// Initial, lokal gespeicherter Spoiler-Modus für verborgene Erfolge.
  final bool initialMinecraftHiddenAdvancements;

  /// Aktive Zustell-Methode; Änderungen werden in der UI sofort wirksam
  /// (z. B. Lifecycle-Observer pollt nur bei [NotificationMethod.polling]).
  final ValueNotifier<NotificationMethod> notificationMethod;

  /// Aktive Karten-App; Änderungen werden sofort persistiert.
  final ValueNotifier<MapApp> mapApp;

  /// Aktive Bildqualität; Änderungen werden sofort persistiert.
  final ValueNotifier<MediaQuality> mediaQuality;

  /// Aktive Sprache der Minecraft-Erfolgstexte; lokal persistiert.
  final ValueNotifier<MinecraftLanguage> minecraftLanguage;

  /// Aktiver Spoiler-Modus verborgener Erfolge; lokal persistiert.
  final ValueNotifier<bool> minecraftHiddenAdvancements;

  /// Initial, locally persisted design variant (survives logout/login).
  final DesignVariant initialDesignVariant;

  /// Active design selection; changes are persisted via [DesignController].
  final ValueNotifier<DesignVariant> designVariant;

  /// Initial, locally persisted grain opacity fraction (0..1).
  final double initialGrainOpacity;

  /// Active grain intensity; changes are persisted via [GrainController].
  final ValueNotifier<double> grainOpacity;

  /// Initial, locally persisted theme mode.
  final ThemeMode initialThemeMode;

  /// Active theme mode; changes are persisted via [ThemeModeController].
  final ValueNotifier<ThemeMode> themeMode;

  /// Initial, locally persisted custom accent color.
  final Color initialCustomAccent;

  /// Active custom accent color; changes are persisted via
  /// [CustomAccentController].
  final ValueNotifier<Color> customAccent;
  final String appBaseUrl;
  final String apiBaseUrl;

  SinclearApp({
    super.key,
    required this.initialDesignVariant,
    required this.initialGrainOpacity,
    required this.initialThemeMode,
    required this.initialCustomAccent,
    required this.api,
    required this.media,
    required this.networkQuality,
    required this.auth,
    required this.adminSession,
    required this.admin,
    required this.announcements,
    required this.onFire,
    required this.explore,
    required this.travel,
    required this.planning,
    required this.publicTransport,
    required this.user,
    required this.calendar,
    required this.feedback,
    required this.forum,
    required this.games,
    required this.arcade,
    required this.licensePlates,
    required this.colorHunt,
    required this.doomlings,
    required this.chat,
    required this.locationSharing,
    required this.recipes,
    required this.photos,
    required this.moderation,
    required this.subscription,
    required this.polls,
    required this.stories,
    required this.mcpKeys,
    required this.davTokens,
    required this.davSync,
    required this.lametricToken,
    required this.androidUpdate,
    required this.changelog,
    required this.webUpdate,
    required this.dashboardController,
    required this.notification,
    required this.notificationContent,
    required this.unifiedPush,
    this.fcmPush,
    required this.webPush,
    required this.foregroundPolling,
    required this.notificationCoordinator,
    required this.weather,
    required this.weatherLocations,
    required this.timeZones,
    required this.initialNotificationMethod,
    required this.initialMapApp,
    required this.initialMediaQuality,
    required this.initialMinecraftLanguage,
    required this.initialMinecraftHiddenAdvancements,
    required this.router,
    required this.appBaseUrl,
    required this.apiBaseUrl,
  }) : dashboardWidgets = DashboardWidgetRepository(
         recipes: recipes,
         calendar: calendar,
         travel: travel,
         forum: forum,
         subscription: subscription,
         weather: weather,
         weatherLocations: weatherLocations,
         games: games,
         announcements: announcements,
         admin: admin,
         onFire: onFire,
         licensePlates: licensePlates,
       ),
       designVariant = DesignController(initialDesignVariant),
       grainOpacity = GrainController(initialGrainOpacity),
       themeMode = ThemeModeController(initialThemeMode),
       customAccent = CustomAccentController(initialCustomAccent),
       notificationMethod = ValueNotifier<NotificationMethod>(
         initialNotificationMethod,
       ),
       mapApp = MapAppController(initialMapApp),
       mediaQuality = MediaQualityController(initialMediaQuality),
       minecraftLanguage = MinecraftLanguageController(
         initialMinecraftLanguage,
       ),
       minecraftHiddenAdvancements = MinecraftHiddenAdvancementsController(
         initialMinecraftHiddenAdvancements,
       );

  @override
  Widget build(BuildContext context) {
    return AppScope(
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
      photos: photos,
      moderation: moderation,
      subscription: subscription,
      polls: polls,
      stories: stories,
      mcpKeys: mcpKeys,
      davTokens: davTokens,
      davSync: davSync,
      lametricToken: lametricToken,
      androidUpdate: androidUpdate,
      changelog: changelog,
      dashboard: dashboardController,
      dashboardWidgets: dashboardWidgets,
      notification: notification,
      notificationContent: notificationContent,
      unifiedPush: unifiedPush,
      fcmPush: fcmPush,
      webPush: webPush,
      foregroundPolling: foregroundPolling,
      notificationCoordinator: notificationCoordinator,
      weather: weather,
      weatherLocations: weatherLocations,
      timeZones: timeZones,
      notificationMethod: notificationMethod,
      mapApp: mapApp,
      mediaQuality: mediaQuality,
      minecraftLanguage: minecraftLanguage,
      minecraftHiddenAdvancements: minecraftHiddenAdvancements,
      webUpdate: webUpdate,
      appBaseUrl: appBaseUrl,
      apiBaseUrl: apiBaseUrl,
      child: WebUpdateBanner(
        service: webUpdate,
        child: DesignScope(
          variant: designVariant,
          grain: grainOpacity,
          themeMode: themeMode,
          customAccent: customAccent,
          mediaLoader: media.loadFullQuality,
          onFireLevelLookup: onFire.levelFor,
          onFireListenable: onFire,
          child: OnFireLifecycleObserver(
            onFireService: onFire,
            child: NotificationLifecycleObserver(
              notificationService: notification,
              getToken: () => auth.getAccessToken(),
              getNotificationMethod: () => notificationMethod.value,
              isForegroundPollingActive: () => foregroundPolling.isActive,
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  designVariant,
                  grainOpacity,
                  themeMode,
                  customAccent,
                ]),
                builder: (context, _) {
                  final tokens = DesignTheme.of(context);
                  return MaterialApp.router(
                    title: 'Sinclear Beyond',
                    scaffoldMessengerKey: appScaffoldMessengerKey,
                    debugShowCheckedModeBanner: false,
                    theme: ThemeData(
                      useMaterial3: true,
                      colorScheme: ColorScheme.fromSeed(
                        seedColor: tokens.primary,
                        brightness: Brightness.light,
                      ),
                    ),
                    darkTheme: ThemeData(
                      useMaterial3: true,
                      colorScheme: ColorScheme.fromSeed(
                        seedColor: tokens.primary,
                        brightness: Brightness.dark,
                      ).copyWith(surface: tokens.background),
                    ),
                    themeMode: themeMode.value,
                    routerConfig: router,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
