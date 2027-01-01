import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../design/theme/design_theme.dart';
import '../design/widgets/foundation/design_surface.dart';
import '../design/widgets/foundation/design_text.dart';
import '../design/widgets/primitives/design_button.dart';
import '../features/auth/services/auth_service.dart';
import '../features/admin/screens/admin_hub_screen.dart';
import '../features/admin/screens/admin_on_fire_screen.dart';
import '../features/admin/screens/admin_announcements_screen.dart';
import '../features/admin/screens/admin_forum_detail_screen.dart';
import '../features/admin/screens/admin_forums_screen.dart';
import '../features/admin/screens/admin_moderation_detail_screen.dart';
import '../features/admin/screens/admin_moderation_screen.dart';
import '../features/admin/screens/admin_submission_detail_screen.dart';
import '../features/admin/screens/admin_submissions_screen.dart';
import '../features/admin/screens/admin_user_detail_screen.dart';
import '../features/admin/screens/admin_users_screen.dart';
import '../features/admin/screens/admin_doomlings_screen.dart';
import '../features/welcome/welcome_screen.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/verify_screen.dart';
import '../features/onboarding/screens/onboarding_screen.dart';
import '../features/notifications/screens/notification_setup_screen.dart';
import '../features/calendar/screens/calendar_screen.dart';
import '../features/calendar/screens/event_detail_screen.dart';
import '../features/home/home_screen.dart';
import '../features/explore/screens/explore_screen.dart';
import '../features/explore/screens/category_screen.dart';
import '../features/explore/screens/detail_screen.dart';
import '../features/explore/screens/create_place_screen.dart';
import '../features/explore/screens/submit_place_screen.dart';
import '../features/explore/screens/place_confirm_screen.dart';
import '../features/explore/screens/submissions_list_screen.dart';
import '../features/explore/screens/submission_detail_screen.dart';
import '../features/explore/screens/library_screen.dart';
import '../features/explore/models/explore_models.dart';

import '../features/shell/main_shell.dart';
import '../features/travel/models/pt_models.dart';
import '../features/travel/screens/travel_screen.dart';
import '../features/travel/screens/event_detail_screen.dart';
import '../features/travel/screens/trip_detail_screen.dart';
import '../features/travel/screens/trip_form_screen.dart';
import '../features/travel/screens/planning_create_screen.dart';
import '../features/travel/screens/planning_detail_screen.dart';
import '../features/travel/screens/event_form_screen.dart';
import '../features/travel/screens/accommodation_detail_screen.dart';
import '../features/travel/screens/accommodation_form_screen.dart';
import '../features/travel/screens/pt_journey_detail_screen.dart';
import '../features/travel/screens/pt_search_screen.dart';
import '../features/travel/screens/pt_search_results_screen.dart';
import '../features/weather/screens/weather_screen.dart';
import '../features/user/screens/contacts_screen.dart';
import '../features/photos/screens/photos_screen.dart';
import '../features/user/screens/user_detail_screen.dart';
import '../features/settings/screens/settings_screen.dart';
import '../features/settings/screens/license_plate_settings_screen.dart';
import '../features/settings/screens/notification_settings_screen.dart';
import '../features/settings/screens/edit_profile_screen.dart';
import '../features/settings/screens/edit_social_screen.dart';
import '../features/settings/screens/edit_contact_screen.dart';
import '../features/settings/screens/email_change_screen.dart';
import '../features/settings/screens/discord_relink_screen.dart';
import '../features/settings/screens/mcp_keys_screen.dart';
import '../features/settings/screens/dav_tokens_screen.dart';
import '../features/settings/screens/lametric_screen.dart';
import '../features/settings/screens/map_app_screen.dart';
import '../features/settings/screens/media_quality_screen.dart';
import '../features/settings/screens/time_zone_screen.dart';
import '../features/settings/screens/location_sharing_settings_screen.dart';
import '../features/settings/screens/location_sharing_create_screen.dart';
import '../features/location_sharing/screens/location_sharing_screen.dart';
import '../features/location_sharing/screens/location_sharing_session_detail_screen.dart';
import '../features/feedback/screens/feedback_screen.dart';
import '../features/feedback/screens/feedback_detail_screen.dart';
import '../features/recipes/screens/recipe_list_screen.dart';
import '../features/recipes/screens/recipe_catalog_screen.dart';
import '../features/recipes/screens/recipe_create_screen.dart';
import '../features/recipes/screens/recipe_detail_screen.dart';
import '../features/forum/screens/forum_list_screen.dart';
import '../features/forum/screens/forum_detail_screen.dart';
import '../features/forum/screens/post_detail_screen.dart';
import '../features/forum/screens/create_post_screen.dart';
import '../features/polls/screens/poll_create_screen.dart';
import '../features/polls/screens/poll_detail_screen.dart';
import '../features/polls/screens/poll_invites_screen.dart';
import '../features/polls/screens/poll_list_screen.dart';
import '../features/polls/screens/poll_results_screen.dart';
import '../features/moderation/screens/moderation_requests_screen.dart';
import '../features/stories/screens/story_deep_link_screen.dart';
import '../features/subscription/screens/subscription_list_screen.dart';
import '../features/chat/screens/conversation_screen.dart';
import '../features/games/screens/games_screen.dart';
import '../features/games/screens/game_stats_screen.dart';
import '../features/games/screens/deadlock_match_detail_screen.dart';
import '../features/games/screens/deadlock_screen.dart';
import '../features/games/screens/siege_match_detail_screen.dart';
import '../features/games/screens/siege_screen.dart';
import '../features/games/screens/bowling_screen.dart';
import '../features/games/screens/bowling_match_detail_screen.dart';
import '../features/games/screens/bowling_match_editor_screen.dart';
import '../features/games/screens/game_compare_screen.dart';
import '../features/games/screens/minecraft_screen.dart';
import '../features/games/screens/manage_games_screen.dart';
import '../features/arcade/models/arcade_models.dart';
import '../features/arcade/screens/arcade_leaderboard_screen.dart';
import '../features/arcade/screens/arcade_screen.dart';
import '../features/license_plates/screens/license_plate_compare_screen.dart';
import '../features/license_plates/screens/license_plate_detail_screen.dart';
import '../features/license_plates/screens/license_plate_player_screen.dart';
import '../features/license_plates/screens/license_plate_screen.dart';
import '../features/color_hunt/screens/color_hunt_hub_screen.dart';
import '../features/color_hunt/screens/color_hunt_round_screen.dart';
import '../features/doomlings/screens/doomlings_career_screen.dart';
import '../features/doomlings/screens/doomlings_hub_screen.dart';
import '../features/doomlings/screens/doomlings_match_screen.dart';

GoRouter createRouter(AuthService auth, {String? initialLocation}) {
  return GoRouter(
    refreshListenable: auth,
    initialLocation: initialLocation ?? '/',
    errorBuilder: (context, state) => const _RouterErrorScreen(),
    redirect: (context, state) {
      final loggedIn = auth.isLoggedIn;
      final location = state.matchedLocation;

      // /reisen/wetter war die alte Position des Wetter-Screens (jetzt
      // Top-Level /wetter). Alte Deep Links/Share-URLs nicht als Reise
      // (/reisen/:id) interpretieren, sondern auf den Wetter-Screen mappen.
      if (location.startsWith('/reisen/wetter')) return '/wetter';

      final isAuth =
          location.startsWith('/home') ||
          location.startsWith('/kalender') ||
          (location.startsWith('/entdecken') && !_isGuestExplore(location)) ||
          location.startsWith('/reisen') ||
          location.startsWith('/wetter') ||
          location.startsWith('/kontakte') ||
          location.startsWith('/standort') ||
          location.startsWith('/einstellungen') ||
          location.startsWith('/feedback') ||
          location.startsWith('/mod-anfragen') ||
          location.startsWith('/forum') ||
          location.startsWith('/umfragen') ||
          location.startsWith('/fotos') ||
          (location.startsWith('/rezepte') && !_isGuestRecipes(location)) ||
          location.startsWith('/abos') ||
          location.startsWith('/stories') ||
          location.startsWith('/chat') ||
          location.startsWith('/arcade') ||
          location.startsWith('/admin');

      if (loggedIn &&
          !auth.onboardingCompleted &&
          location != '/onboarding' &&
          location != '/benachrichtigungen/einrichten') {
        return '/onboarding';
      }
      if (loggedIn && auth.onboardingCompleted && location == '/onboarding') {
        return '/home';
      }
      // Setup-Screen nur auf Android erlauben (Web hat Web-Push, Linux/Linux
      // brauchen kein Setup). Bei Deep-Links auf andere Plattformen → Start.
      if (!kIsWeb &&
          defaultTargetPlatform != TargetPlatform.android &&
          location == '/benachrichtigungen/einrichten') {
        return '/';
      }
      if (!loggedIn && location == '/benachrichtigungen/einrichten') return '/';
      if (loggedIn && location == '/') return '/home';
      if (!loggedIn && isAuth) return '/';
      // Admin-Bereich ist ausschließlich für Admins; der Eintrag ist für
      // normale Nutzer unsichtbar, direkte Links landen auf /home.
      if (location.startsWith('/admin') && !auth.isAdmin) return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const WelcomeScreen()),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/login/verify',
        builder: (context, state) => const VerifyScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/benachrichtigungen/einrichten',
        builder: (context, state) => const NotificationSetupScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => MainShell(child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => HomeScreen(
              announcementId: state.uri.queryParameters['ankuendigung'],
              initialTab: state.uri.queryParameters['tab'] == 'chat' ? 1 : 0,
            ),
          ),
          GoRoute(
            path: '/kalender',
            builder: (context, state) => const CalendarScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) =>
                    EventDetailScreen(id: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: '/reisen',
            builder: (context, state) => const TravelScreen(),
            routes: [
              GoRoute(
                path: 'neu',
                builder: (context, state) => const TripFormScreen(),
              ),
              GoRoute(
                path: 'einzelevent/neu',
                builder: (context, state) => const EventFormScreen(),
              ),
              GoRoute(
                path: 'einzelevent/:id',
                builder: (context, state) =>
                    TravelEventDetailScreen(id: state.pathParameters['id']!),
                routes: [
                  GoRoute(
                    path: 'bearbeiten',
                    builder: (context, state) =>
                        EventFormScreen(eventId: state.pathParameters['id']!),
                  ),
                ],
              ),
              GoRoute(
                path: 'planung/neu',
                builder: (context, state) => const PlanningCreateScreen(),
              ),
              GoRoute(
                path: 'planung/:id',
                builder: (context, state) =>
                    PlanningDetailScreen(id: state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'pt/suche',
                builder: (context, state) => PtSearchScreen(
                  initialTripId: state.uri.queryParameters['tripId'],
                ),
                routes: [
                  GoRoute(
                    path: 'ergebnisse',
                    redirect: (context, state) => state.extra is PtSearchQuery
                        ? null
                        : '/reisen/pt/suche',
                    builder: (context, state) {
                      final query = state.extra! as PtSearchQuery;
                      return PtSearchResultsScreen(
                        fromStation: query.fromStation,
                        toStation: query.toStation,
                        departure: query.departure,
                        arriveBy: query.arriveBy,
                        maxTransfers: query.maxTransfers,
                        results: query.results,
                        initialTripId: query.initialTripId,
                      );
                    },
                  ),
                ],
              ),
              GoRoute(
                path: 'pt/:id',
                builder: (context, state) => PtJourneyDetailScreen(
                  journeyId: state.pathParameters['id']!,
                ),
              ),
              GoRoute(
                path: ':id',
                builder: (context, state) =>
                    TripDetailScreen(id: state.pathParameters['id']!),
                routes: [
                  GoRoute(
                    path: 'bearbeiten',
                    builder: (context, state) =>
                        TripFormScreen(tripId: state.pathParameters['id']!),
                  ),
                  GoRoute(
                    path: 'events/neu',
                    builder: (context, state) =>
                        EventFormScreen(tripId: state.pathParameters['id']!),
                  ),
                  GoRoute(
                    path: 'events/:eventId',
                    builder: (context, state) => TravelEventDetailScreen(
                      id: state.pathParameters['eventId']!,
                    ),
                    routes: [
                      GoRoute(
                        path: 'bearbeiten',
                        builder: (context, state) => EventFormScreen(
                          tripId: state.pathParameters['id']!,
                          eventId: state.pathParameters['eventId']!,
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'unterkunft/neu',
                    builder: (context, state) => AccommodationFormScreen(
                      tripId: state.pathParameters['id']!,
                    ),
                  ),
                  GoRoute(
                    path: 'unterkunft/:accommodationId',
                    builder: (context, state) => AccommodationDetailScreen(
                      tripId: state.pathParameters['id']!,
                      accommodationId: state.pathParameters['accommodationId']!,
                      canEdit: state.extra is bool
                          ? state.extra! as bool
                          : null,
                    ),
                    routes: [
                      GoRoute(
                        path: 'bearbeiten',
                        builder: (context, state) => AccommodationFormScreen(
                          tripId: state.pathParameters['id']!,
                          accommodationId:
                              state.pathParameters['accommodationId']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/wetter',
            builder: (context, state) => const WeatherScreen(),
          ),
          GoRoute(
            path: '/entdecken',
            builder: (context, state) => const ExploreScreen(),
            routes: [
              GoRoute(
                path: 'sammlung',
                builder: (context, state) => const LibraryScreen(),
              ),
              GoRoute(
                path: 'gastronomie',
                builder: (context, state) =>
                    const CategoryScreen(category: 'gastronomy'),
              ),
              GoRoute(
                path: 'freizeit',
                builder: (context, state) =>
                    const CategoryScreen(category: 'leisure'),
              ),
              GoRoute(
                path: 'neu',
                builder: (context, state) => const CreatePlaceScreen(),
                routes: [
                  GoRoute(
                    path: 'bestaetigen',
                    builder: (context, state) => PlaceConfirmScreen(
                      result: state.extra as OsmSearchResult,
                    ),
                  ),
                  GoRoute(
                    path: 'melden',
                    builder: (context, state) => const SubmitPlaceScreen(),
                  ),
                  GoRoute(
                    path: 'einreichungen',
                    builder: (context, state) => const SubmissionsListScreen(),
                    routes: [
                      GoRoute(
                        path: ':submissionId',
                        builder: (context, state) => SubmissionDetailScreen(
                          id: state.pathParameters['submissionId']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              GoRoute(
                path: ':id',
                builder: (context, state) =>
                    DetailScreen(id: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: '/umfragen',
            builder: (context, state) => const PollListScreen(),
            routes: [
              GoRoute(
                path: 'neu',
                builder: (context, state) => const PollCreateScreen(),
              ),
              GoRoute(
                path: ':id',
                builder: (context, state) =>
                    PollDetailScreen(id: state.pathParameters['id']!),
                routes: [
                  GoRoute(
                    path: 'bearbeiten',
                    builder: (context, state) =>
                        PollCreateScreen(pollId: state.pathParameters['id']!),
                  ),
                  GoRoute(
                    path: 'ergebnisse',
                    builder: (context, state) =>
                        PollResultsScreen(pollId: state.pathParameters['id']!),
                  ),
                  GoRoute(
                    path: 'einladungen',
                    builder: (context, state) =>
                        PollInvitesScreen(pollId: state.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/fotos',
            builder: (context, state) => const PhotosScreen(),
          ),
          GoRoute(
            path: '/karriere',
            builder: (context, state) => const GamesScreen(),
            routes: [
              GoRoute(
                path: 'minecraft',
                builder: (context, state) =>
                    MinecraftScreen.fromQuery(state.uri.queryParameters),
                routes: [
                  GoRoute(
                    path: 'vergleich',
                    builder: (context, state) => GameCompareScreen(
                      game: 'minecraft',
                      userIds: (state.uri.queryParameters['userIds'] ?? '')
                          .split(',')
                          .map((id) => id.trim())
                          .where((id) => id.isNotEmpty)
                          .toList(),
                      initialServerId: state.uri.queryParameters['server'],
                      initialWorld: state.uri.queryParameters['welt'],
                    ),
                  ),
                  GoRoute(
                    path: 'server/:serverId',
                    builder: (context, state) => MinecraftScreen.fromQuery(
                      state.uri.queryParameters,
                      pathServerId: state.pathParameters['serverId'],
                      defaultScope: MinecraftViewScope.server,
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'deadlock',
                builder: (context, state) =>
                    DeadlockScreen.fromQuery(state.uri.queryParameters),
                routes: [
                  GoRoute(
                    path: 'match/:matchId',
                    builder: (context, state) => DeadlockMatchDetailScreen(
                      matchId: state.pathParameters['matchId']!,
                      focusUserId: state.uri.queryParameters['spieler'],
                    ),
                  ),
                  GoRoute(
                    path: 'vergleich',
                    builder: (context, state) => GameCompareScreen(
                      game: 'deadlock',
                      userIds: (state.uri.queryParameters['userIds'] ?? '')
                          .split(',')
                          .map((id) => id.trim())
                          .where((id) => id.isNotEmpty)
                          .toList(),
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'siege',
                builder: (context, state) =>
                    SiegeScreen.fromQuery(state.uri.queryParameters),
                routes: [
                  GoRoute(
                    path: 'match/:matchId',
                    builder: (context, state) => SiegeMatchDetailScreen(
                      matchId: state.pathParameters['matchId']!,
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'bowling',
                builder: (context, state) =>
                    BowlingScreen.fromQuery(state.uri.queryParameters),
                routes: [
                  GoRoute(
                    path: 'neu',
                    builder: (context, state) => BowlingMatchEditorScreen(
                      resumeDraft: state.uri.queryParameters['draft'] == '1',
                    ),
                  ),
                  GoRoute(
                    path: 'match/:matchId',
                    builder: (context, state) => BowlingMatchDetailScreen(
                      matchId: state.pathParameters['matchId']!,
                    ),
                    routes: [
                      GoRoute(
                        path: 'bearbeiten',
                        builder: (context, state) => BowlingMatchEditorScreen(
                          matchId: state.pathParameters['matchId']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              GoRoute(
                path: 'doomlings',
                builder: (context, state) => const DoomlingsCareerScreen(),
              ),
              GoRoute(
                path: ':game',
                builder: (context, state) => GameStatsScreen(
                  game: state.pathParameters['game']!,
                  userId: state.uri.queryParameters['spieler'],
                ),
                routes: [
                  GoRoute(
                    path: 'vergleich',
                    builder: (context, state) => GameCompareScreen(
                      game: state.pathParameters['game']!,
                      userIds: (state.uri.queryParameters['userIds'] ?? '')
                          .split(',')
                          .map((id) => id.trim())
                          .where((id) => id.isNotEmpty)
                          .toList(),
                      initialServerId: state.uri.queryParameters['server'],
                      initialWorld: state.uri.queryParameters['welt'],
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/arcade',
            builder: (context, state) => const ArcadeScreen(),
            routes: [
              GoRoute(
                path: 'color-hunt',
                builder: (context, state) => const ColorHuntHubScreen(),
                routes: [
                  GoRoute(
                    path: ':roundId',
                    builder: (context, state) => ColorHuntRoundScreen(
                      roundId: state.pathParameters['roundId']!,
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'doomlings',
                builder: (context, state) => DoomlingsHubScreen(
                  initialTab:
                      int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0,
                ),
                routes: [
                  GoRoute(
                    path: 'matches/:matchId',
                    builder: (context, state) => DoomlingsMatchScreen(
                      matchId: state.pathParameters['matchId']!,
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: 'kennzeichensammler',
                builder: (context, state) => LicensePlateScreen(
                  initialTab: state.uri.queryParameters['tab'],
                  initialMapUserId: state.uri.queryParameters['userId'],
                  autoCapture: state.uri.queryParameters['action'] == 'capture',
                ),
                routes: [
                  GoRoute(
                    path: 'plate/:plateId',
                    builder: (context, state) => LicensePlateDetailScreen(
                      plateId: state.pathParameters['plateId']!,
                    ),
                  ),
                  GoRoute(
                    path: 'spieler/:userId',
                    builder: (context, state) => LicensePlatePlayerScreen(
                      userId: state.pathParameters['userId']!,
                      initialCountry:
                          state.uri.queryParameters['country'] ?? 'DE',
                    ),
                  ),
                  GoRoute(
                    path: 'vergleich',
                    builder: (context, state) {
                      final raw = state.uri.queryParameters['userIds'] ?? '';
                      final ids = raw
                          .split(',')
                          .map((s) => s.trim())
                          .where((s) => s.isNotEmpty)
                          .toList();
                      return LicensePlateCompareScreen(
                        userIds: ids,
                        country: state.uri.queryParameters['country'] ?? 'DE',
                      );
                    },
                  ),
                ],
              ),
              GoRoute(
                path: ':slug',
                builder: (context, state) => ArcadeLeaderboardScreen(
                  slug: state.pathParameters['slug']!,
                  initialGame: state.extra is ArcadeGame
                      ? state.extra as ArcadeGame
                      : null,
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/kontakte',
            builder: (context, state) => const ContactsScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) =>
                    UserDetailScreen(id: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: '/standort',
            builder: (context, state) => const LocationSharingScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) => LocationSharingSessionDetailScreen(
                  sessionId: state.pathParameters['id']!,
                  ownerName: state.extra as String?,
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/feedback',
            builder: (context, state) => const FeedbackScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) =>
                    FeedbackDetailScreen(id: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: '/mod-anfragen',
            builder: (context, state) => const ModerationRequestsScreen(),
          ),
          GoRoute(
            path: '/forum',
            builder: (context, state) => const ForumListScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) =>
                    ForumDetailScreen(id: state.pathParameters['id']!),
                routes: [
                  GoRoute(
                    path: 'beitrag/:postId',
                    builder: (context, state) => PostDetailScreen(
                      forumId: state.pathParameters['id']!,
                      postId: state.pathParameters['postId']!,
                    ),
                  ),
                  GoRoute(
                    path: 'erstellen',
                    builder: (context, state) =>
                        CreatePostScreen(forumId: state.pathParameters['id']!),
                  ),
                  GoRoute(
                    path: 'bearbeiten/:postId',
                    builder: (context, state) => CreatePostScreen(
                      forumId: state.pathParameters['id']!,
                      postId: state.pathParameters['postId']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/rezepte',
            builder: (context, state) => const RecipeListScreen(),
            routes: [
              GoRoute(
                path: 'alle',
                builder: (context, state) => const RecipeCatalogScreen(),
              ),
              GoRoute(
                path: 'kategorie/:key',
                builder: (context, state) => RecipeCatalogScreen(
                  initialCategory: state.pathParameters['key'],
                ),
              ),
              GoRoute(
                path: 'neu',
                builder: (context, state) => const RecipeCreateScreen(),
              ),
              GoRoute(
                path: ':id',
                builder: (context, state) =>
                    RecipeDetailScreen(id: state.pathParameters['id']!),
                routes: [
                  GoRoute(
                    path: 'bearbeiten',
                    builder: (context, state) => RecipeCreateScreen(
                      recipeId: state.pathParameters['id']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/einstellungen',
            builder: (context, state) => const SettingsScreen(),
            routes: [
              GoRoute(
                path: 'benachrichtigungen',
                builder: (context, state) => const NotificationSettingsScreen(),
              ),
              GoRoute(
                path: 'kennzeichensammler',
                builder: (context, state) => const LicensePlateSettingsScreen(),
              ),
              GoRoute(
                path: 'profil',
                builder: (context, state) => const EditProfileScreen(),
              ),
              GoRoute(
                path: 'social',
                builder: (context, state) => const EditSocialScreen(),
              ),
              GoRoute(
                path: 'spiele',
                builder: (context, state) => const ManageGamesScreen(),
              ),
              GoRoute(
                path: 'kontakt',
                builder: (context, state) => const EditContactScreen(),
              ),
              GoRoute(
                path: 'email',
                builder: (context, state) => const EmailChangeScreen(),
              ),
              GoRoute(
                path: 'discord',
                builder: (context, state) => const DiscordRelinkScreen(),
              ),
              GoRoute(
                path: 'mcp',
                builder: (context, state) => const McpKeysScreen(),
              ),
              GoRoute(
                path: 'dav',
                builder: (context, state) => const DavTokensScreen(),
              ),
              GoRoute(
                path: 'lametric',
                builder: (context, state) => const LaMetricScreen(),
              ),
              GoRoute(
                path: 'karte',
                builder: (context, state) => const MapAppScreen(),
              ),
              GoRoute(
                path: 'daten',
                builder: (context, state) => const MediaQualityScreen(),
              ),
              GoRoute(
                path: 'zeitzone',
                builder: (context, state) => const TimeZoneScreen(),
              ),
              GoRoute(
                path: 'standort',
                builder: (context, state) =>
                    const LocationSharingSettingsScreen(),
                routes: [
                  GoRoute(
                    path: 'neu',
                    builder: (context, state) =>
                        const LocationSharingCreateScreen(),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: '/chat/:conversationId',
            builder: (context, state) => ConversationScreen(
              conversationId: state.pathParameters['conversationId']!,
              initialReplyStoryId: state.uri.queryParameters['storyId'],
            ),
          ),
          GoRoute(
            path: '/abos',
            builder: (context, state) => const SubscriptionListScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const AdminHubScreen(),
        routes: [
          GoRoute(
            path: 'meldungen',
            builder: (context, state) => const AdminModerationScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) => AdminModerationDetailScreen(
                  id: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'einreichungen',
            builder: (context, state) => const AdminSubmissionsScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) => AdminSubmissionDetailScreen(
                  id: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'nutzer',
            builder: (context, state) => const AdminUsersScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) =>
                    AdminUserDetailScreen(id: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: 'foren',
            builder: (context, state) => const AdminForumsScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (context, state) =>
                    AdminForumDetailScreen(id: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: 'on-fire',
            builder: (context, state) => const AdminOnFireScreen(),
          ),
          GoRoute(
            path: 'ankuendigungen',
            builder: (context, state) => const AdminAnnouncementsScreen(),
          ),
          GoRoute(
            path: 'doomlings',
            builder: (context, state) => const AdminDoomlingsScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/stories/:id',
        builder: (context, state) =>
            StoryDeepLinkScreen(storyId: state.pathParameters['id']!),
      ),
    ],
  );
}

/// Entdecken-Seiten, die auch ohne Login erreichbar sind (Liste, Kategorien,
/// Details). Die Erstellen-Flows unter `/entdecken/neu` und die Sammlung
/// (`/entdecken/sammlung`) bleiben angemeldeten Nutzern vorbehalten.
bool _isGuestExplore(String location) {
  return location.startsWith('/entdecken') &&
      !location.startsWith('/entdecken/neu') &&
      !location.startsWith('/entdecken/sammlung');
}

/// Rezepte-Seiten, die auch ohne Login erreichbar sind (Liste, Katalog,
/// Details). Die Erstellen-/Bearbeiten-Flows (`/rezepte/neu`,
/// `/rezepte/:id/bearbeiten`) bleiben angemeldeten Nutzern vorbehalten.
bool _isGuestRecipes(String location) {
  return location.startsWith('/rezepte') &&
      !location.startsWith('/rezepte/neu') &&
      !location.endsWith('/bearbeiten');
}

/// Simple error screen to avoid go_router's default error screen overflow.
class _RouterErrorScreen extends StatelessWidget {
  const _RouterErrorScreen();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Scaffold(
      body: DesignSurface(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(tokens.spaceXl),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(Icons.error_outline, size: 48, color: tokens.textLow),
                SizedBox(height: tokens.spaceLg),
                DesignText(
                  'Seite nicht gefunden',
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                ),
                SizedBox(height: tokens.spaceMd),
                DesignButton(
                  label: 'Zur Startseite',
                  variant: DesignButtonVariant.text,
                  onPressed: () => context.go('/'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
