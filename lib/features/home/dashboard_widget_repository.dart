import 'widgets/agenda_widget.dart';
import 'widgets/announcements_widget.dart';
import 'widgets/deadlock_widget.dart';
import 'widgets/forum_widget.dart';
import 'widgets/license_plate_widget.dart';
import 'widgets/minecraft_widget.dart';
import 'widgets/on_fire_widget.dart';
import 'widgets/payments_widget.dart';
import 'widgets/recipes_widget.dart';
import 'widgets/trip_widget.dart';
import 'widgets/weather_widget.dart';
import '../admin/services/admin_service.dart';
import '../admin/widgets/admin_queue_widget.dart';
import '../announcements/services/announcement_service.dart';
import '../calendar/services/calendar_service.dart';
import '../forum/services/forum_service.dart';
import '../games/services/games_service.dart';
import '../license_plates/services/license_plate_service.dart';
import '../on_fire/services/on_fire_service.dart';
import '../recipes/services/recipes_service.dart';
import '../subscription/services/subscription_service.dart';
import '../travel/services/travel_service.dart';
import '../weather/services/weather_service.dart';
import '../weather/services/user_weather_location_service.dart';
import 'dashboard_widget.dart';
import 'dashboard_widget_spec.dart';

/// Baut die [DashboardWidgetSpec] für jeden Widget-Typ aus den Services.
class DashboardWidgetRepository {
  const DashboardWidgetRepository({
    required this.recipes,
    required this.calendar,
    required this.travel,
    required this.forum,
    required this.subscription,
    required this.weather,
    required this.weatherLocations,
    required this.games,
    required this.announcements,
    required this.admin,
    required this.onFire,
    required this.licensePlates,
  });

  final RecipesService recipes;
  final CalendarService calendar;
  final TravelService travel;
  final ForumService forum;
  final SubscriptionService subscription;
  final WeatherService weather;
  final UserWeatherLocationService weatherLocations;
  final GamesService games;
  final AnnouncementService announcements;
  final AdminService admin;
  final OnFireService onFire;
  final LicensePlateService licensePlates;

  DashboardWidgetSpec specFor(DashboardWidgetType type) {
    return switch (type) {
      DashboardWidgetType.announcements => AnnouncementsWidgetSpec(
        announcements,
      ),
      DashboardWidgetType.adminQueue => AdminQueueWidgetSpec(admin),
      DashboardWidgetType.recipes => RecipesWidgetSpec(recipes),
      DashboardWidgetType.calendarAgenda => AgendaWidgetSpec(calendar),
      DashboardWidgetType.nextTrip => TripWidgetSpec(travel),
      DashboardWidgetType.forumPosts => ForumWidgetSpec(forum),
      DashboardWidgetType.openPayments => PaymentsWidgetSpec(subscription),
      DashboardWidgetType.weather => WeatherWidgetSpec(
        weatherLocations,
        weather,
      ),
      DashboardWidgetType.minecraftPlayers => MinecraftWidgetSpec(games),
      DashboardWidgetType.deadlockStats => DeadlockWidgetSpec(games),
      DashboardWidgetType.onFire => OnFireWidgetSpec(onFire),
      DashboardWidgetType.licensePlateCapture => LicensePlateWidgetSpec(
        licensePlates,
      ),
    };
  }
}
