import 'package:material_ui/material_ui.dart';
import '../network/api_client.dart';
import '../network/network_quality_service.dart';
import '../media/media_service.dart';
import '../services/android_update_service.dart';
import '../services/changelog_service.dart';
import '../services/web_update_service.dart';
import '../services/time_zone_service.dart';
import '../../features/auth/services/auth_service.dart';
import '../../features/admin/services/admin_service.dart';
import '../../features/admin/services/admin_session_service.dart';
import '../../features/announcements/services/announcement_service.dart';
import '../../features/on_fire/services/on_fire_service.dart';
import '../../features/calendar/services/calendar_service.dart';
import '../../features/explore/services/explore_service.dart';
import '../../features/feedback/services/feedback_service.dart';
import '../../features/forum/services/forum_service.dart';
import '../../features/games/services/games_service.dart';
import '../../features/arcade/services/arcade_service.dart';
import '../../features/license_plates/services/license_plate_service.dart';
import '../../features/color_hunt/services/color_hunt_service.dart';
import '../../features/doomlings/services/doomlings_service.dart';
import '../../features/chat/services/chat_service.dart';
import '../../features/location_sharing/services/location_sharing_service.dart';
import '../../features/moderation/services/moderation_service.dart';
import '../../features/notifications/services/fcm_push_service.dart';
import '../../features/notifications/services/notification_content_resolver.dart';
import '../../features/notifications/services/notification_method_coordinator.dart';
import '../../features/notifications/services/notification_service.dart';
import '../../features/notifications/services/foreground_polling_service.dart';
import '../../features/notifications/services/unified_push_service.dart';
import '../../features/notifications/services/web_push_service.dart';
import '../../features/photos/services/photos_service.dart';
import '../../features/polls/services/polls_service.dart';
import '../../features/recipes/services/recipes_service.dart';
import '../../features/settings/models/notification_preference.dart';
import '../../features/settings/models/map_app_preference.dart';
import '../../features/settings/models/media_quality_preference.dart';
import '../../features/settings/models/minecraft_preferences.dart';
import '../../features/settings/services/dav_token_service.dart';
import '../../features/settings/services/dav_sync_service.dart';
import '../../features/settings/services/lametric_token_service.dart';
import '../../features/settings/services/mcp_key_service.dart';
import '../../features/stories/services/stories_service.dart';
import '../../features/subscription/services/subscription_service.dart';
import '../../features/travel/services/travel_service.dart';
import '../../features/travel/services/travel_planning_service.dart';
import '../../features/travel/services/pt_service.dart';
import '../../features/user/services/user_service.dart';
import '../../features/weather/services/weather_service.dart';
import '../../features/weather/services/user_weather_location_service.dart';
import '../../features/home/dashboard_controller.dart';
import '../../features/home/dashboard_widget_repository.dart';

class AppScope extends InheritedWidget {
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
  final ChangelogService? changelog;
  final WebUpdateService? webUpdate;
  final DashboardController dashboard;
  final DashboardWidgetRepository dashboardWidgets;
  final NotificationService notification;
  final WeatherService weather;
  final UserWeatherLocationService weatherLocations;

  /// Effektive IANA-Zeitzone (Praeferenz vor Geraet) und tz-Datenbank.
  final TimeZoneService timeZones;

  /// Erzeugt aus rohen Benachrichtigungen (`type` + Relation-IDs) Titel,
  /// Text und Deep-Link — einheitlich für Polling, Push und Inbox.
  final NotificationContentResolver notificationContent;
  final UnifiedPushService unifiedPush;
  final FcmPushService? fcmPush;
  final WebPushService webPush;

  /// Steuert das Hintergrund-Polling (Foreground-Service + WorkManager).
  final ForegroundPollingService foregroundPolling;

  /// Einzige Stelle für Auswahl/Prüfung/Setup der Zustell-Methode.
  final NotificationMethodCoordinator notificationCoordinator;

  /// Aktuell gewählte Benachrichtigungs-Methode (lokal persistiert).
  final ValueNotifier<NotificationMethod> notificationMethod;

  /// Aktuell gewählte Karten-App (lokal persistiert).
  final ValueNotifier<MapApp> mapApp;

  /// Aktuell gewählte Bildqualität (lokal persistiert).
  final ValueNotifier<MediaQuality> mediaQuality;

  /// Sprache der Minecraft-Erfolgstexte (lokal persistiert, nur Minecraft).
  final ValueNotifier<MinecraftLanguage> minecraftLanguage;

  /// Blendet verborgene Minecraft-Erfolge im Spoiler-Modus ein (`true`).
  final ValueNotifier<bool> minecraftHiddenAdvancements;

  final String appBaseUrl;
  final String apiBaseUrl;

  const AppScope({
    super.key,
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
    this.changelog,
    required this.dashboard,
    required this.dashboardWidgets,
    required this.notification,
    required this.weather,
    required this.weatherLocations,
    required this.timeZones,
    required this.notificationContent,
    required this.unifiedPush,
    this.fcmPush,
    required this.webPush,
    required this.foregroundPolling,
    required this.notificationCoordinator,
    required this.notificationMethod,
    required this.mapApp,
    required this.mediaQuality,
    required this.minecraftLanguage,
    required this.minecraftHiddenAdvancements,
    this.webUpdate,
    required this.appBaseUrl,
    required this.apiBaseUrl,
    required super.child,
  });

  static AppScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'No AppScope found in context');
    return scope!;
  }

  static AppScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AppScope>();
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}
