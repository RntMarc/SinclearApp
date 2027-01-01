import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sinclear_beyond/core/di/app_scope.dart';
import 'package:sinclear_beyond/core/media/media_service.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/network/network_quality_service.dart';
import 'package:sinclear_beyond/core/services/android_update_service.dart';
import 'package:sinclear_beyond/core/services/time_zone_service.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_card.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/admin/services/admin_service.dart';
import 'package:sinclear_beyond/features/admin/services/admin_session_service.dart';
import 'package:sinclear_beyond/features/announcements/services/announcement_service.dart';
import 'package:sinclear_beyond/features/on_fire/services/on_fire_service.dart';
import 'package:sinclear_beyond/features/calendar/services/calendar_service.dart';
import 'package:sinclear_beyond/features/chat/services/chat_service.dart';
import 'package:sinclear_beyond/features/explore/services/explore_service.dart';
import 'package:sinclear_beyond/features/feedback/services/feedback_service.dart';
import 'package:sinclear_beyond/features/forum/services/forum_service.dart';
import 'package:sinclear_beyond/features/games/services/games_service.dart';
import 'package:sinclear_beyond/features/arcade/services/arcade_service.dart';
import 'package:sinclear_beyond/features/license_plates/services/license_plate_service.dart';
import 'package:sinclear_beyond/features/color_hunt/services/color_hunt_service.dart';
import 'package:sinclear_beyond/features/doomlings/services/doomlings_card_cache_service.dart';
import 'package:sinclear_beyond/features/doomlings/services/doomlings_service.dart';
import 'package:sinclear_beyond/features/home/dashboard_cache.dart';
import 'package:sinclear_beyond/features/home/dashboard_controller.dart';
import 'package:sinclear_beyond/features/home/dashboard_layout_store.dart';
import 'package:sinclear_beyond/features/home/dashboard_widget.dart';
import 'package:sinclear_beyond/features/home/dashboard_widget_repository.dart';
import 'package:sinclear_beyond/features/home/dashboard_widget_spec.dart';
import 'package:sinclear_beyond/features/home/dashboard_widget_view.dart';
import 'package:sinclear_beyond/features/home/widgets/recipes_widget.dart';
import 'package:sinclear_beyond/features/location_sharing/services/location_sharing_service.dart';
import 'package:sinclear_beyond/features/moderation/services/moderation_service.dart';
import 'package:sinclear_beyond/features/notifications/services/notification_content_resolver.dart';
import 'package:sinclear_beyond/features/notifications/services/notification_method_coordinator.dart';
import 'package:sinclear_beyond/features/notifications/services/notification_service.dart';
import 'package:sinclear_beyond/features/notifications/services/foreground_polling_service.dart';
import 'package:sinclear_beyond/features/notifications/services/unified_push_service.dart';
import 'package:sinclear_beyond/features/notifications/services/web_push_service.dart';
import 'package:sinclear_beyond/features/photos/services/photos_service.dart';
import 'package:sinclear_beyond/features/recipes/services/recipes_service.dart';
import 'package:sinclear_beyond/features/settings/models/map_app_preference.dart';
import 'package:sinclear_beyond/features/settings/models/media_quality_preference.dart';
import 'package:sinclear_beyond/features/settings/models/minecraft_preferences.dart';
import 'package:sinclear_beyond/features/settings/models/notification_preference.dart';
import 'package:sinclear_beyond/features/settings/services/dav_sync_service.dart';
import 'package:sinclear_beyond/features/settings/services/dav_token_service.dart';
import 'package:sinclear_beyond/features/settings/services/lametric_token_service.dart';
import 'package:sinclear_beyond/features/settings/services/mcp_key_service.dart';
import 'package:sinclear_beyond/features/stories/services/stories_service.dart';
import 'package:sinclear_beyond/features/subscription/services/subscription_service.dart';
import 'package:sinclear_beyond/features/polls/services/polls_service.dart';
import 'package:sinclear_beyond/features/travel/services/pt_service.dart';
import 'package:sinclear_beyond/features/travel/services/travel_service.dart';
import 'package:sinclear_beyond/features/travel/services/travel_planning_service.dart';
import 'package:sinclear_beyond/features/user/services/user_service.dart';
import 'package:sinclear_beyond/features/weather/services/user_weather_location_service.dart';
import 'package:sinclear_beyond/features/weather/services/weather_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DashboardLayout', () {
    test('Defaults: zwei gepinnte Widgets zuerst, dann 4 Widgets', () {
      final layout = DashboardLayout.defaults;
      expect(layout.widgets.length, 6);
      expect(layout.widgets[0].type, DashboardWidgetType.announcements);
      expect(layout.widgets[1].type, DashboardWidgetType.adminQueue);
      expect(layout.widgets[2].type, DashboardWidgetType.openPayments);
      expect(layout.widgets[3].type, DashboardWidgetType.nextTrip);
      expect(layout.widgets[4].type, DashboardWidgetType.calendarAgenda);
      expect(layout.widgets[5].type, DashboardWidgetType.forumPosts);
      expect(
        layout.widgets.any((c) => c.type == DashboardWidgetType.weather),
        isFalse,
      );
      expect(
        layout.widgets.any((c) => c.type == DashboardWidgetType.recipes),
        isFalse,
      );
      for (final config in layout.widgets) {
        expect(config.count, inInclusiveRange(1, 5));
      }
    });

    test(
      'JSON: unbekannte und doppelte Typen übersprungen, count geklemmt',
      () {
        final layout = DashboardLayout.fromJson({
          'widgets': [
            {'type': 'recipes', 'count': 99, 'emptyState': 'hide'},
            {'type': 'recipes', 'count': 2},
            {'type': 'nonsense'},
            {'type': 'nextTrip', 'emptyState': 'weird'},
          ],
        });
        expect(layout.widgets.length, 4);
        expect(layout.widgets[0].type, DashboardWidgetType.announcements);
        expect(layout.widgets[1].type, DashboardWidgetType.adminQueue);
        expect(layout.widgets[2].count, 5);
        expect(layout.widgets[2].emptyState, WidgetEmptyState.hide);
        expect(layout.widgets[3].type, DashboardWidgetType.nextTrip);
        expect(layout.widgets[3].count, 1);
        expect(layout.widgets[3].emptyState, WidgetEmptyState.hide);
      },
    );

    test('JSON: fehlende Ankündigungen werden vorne eingefügt', () {
      final layout = DashboardLayout.fromJson({
        'widgets': [
          {'type': 'openPayments', 'count': 3, 'emptyState': 'hide'},
        ],
      });
      expect(layout.widgets.length, 3);
      expect(layout.widgets.first.type, DashboardWidgetType.announcements);
      expect(layout.widgets[1].type, DashboardWidgetType.adminQueue);
      expect(layout.widgets[2].type, DashboardWidgetType.openPayments);
    });

    test('Store: Roundtrip und korrupte Daten', () async {
      SharedPreferences.setMockInitialValues({});
      final store = SharedPreferencesDashboardLayoutStore();

      final layout = const DashboardLayout(
        widgets: [
          DashboardWidgetConfig(
            type: DashboardWidgetType.openPayments,
            count: 3,
            emptyState: WidgetEmptyState.hide,
          ),
          DashboardWidgetConfig(
            type: DashboardWidgetType.recipes,
            count: 2,
            emptyState: WidgetEmptyState.card,
          ),
        ],
      );
      await store.save(layout);

      final reloaded = await SharedPreferencesDashboardLayoutStore().load();
      expect(reloaded.widgets.length, 4);
      expect(reloaded.widgets[0].type, DashboardWidgetType.announcements);
      expect(reloaded.widgets[1].type, DashboardWidgetType.adminQueue);
      expect(reloaded.widgets[2].type, DashboardWidgetType.openPayments);
      expect(reloaded.widgets[2].emptyState, WidgetEmptyState.hide);
      expect(reloaded.widgets[3].count, 2);

      SharedPreferences.setMockInitialValues({
        'beyond.dashboard.layout': '{"kaputt":',
      });
      expect(
        (await SharedPreferencesDashboardLayoutStore().load()).widgets.length,
        6,
      );
    });
  });

  group('DashboardCache', () {
    test('schreibt und liest Zeilen pro Typ', () async {
      SharedPreferences.setMockInitialValues({});
      final cache = DashboardCache();
      final rows = [
        const RecipeRow(
          id: '1',
          title: 'T',
          category: 'C',
          createdAt: '2026-01-01',
        ),
      ];
      await cache.write(DashboardWidgetType.recipes, rows);

      final read = await cache.read(DashboardWidgetType.recipes);
      expect(read, isNotNull);
      expect(read!.length, 1);
      expect(read.first['title'], 'T');
      expect(await cache.read(DashboardWidgetType.forumPosts), isNull);
    });
  });

  group('DashboardController', () {
    DashboardController buildController() {
      SharedPreferences.setMockInitialValues({});
      return DashboardController(
        initialLayout: DashboardLayout.defaults,
        store: SharedPreferencesDashboardLayoutStore(),
        cache: DashboardCache(),
      );
    }

    test('Entfernen, Hinzufügen, Verschieben und Konfiguration', () async {
      final controller = buildController();
      addTearDown(controller.dispose);

      // Gepinnte Widgets lassen sich nicht entfernen.
      controller.removeWidget(0);
      expect(
        controller.layout.widgets.first.type,
        DashboardWidgetType.announcements,
      );

      controller.removeWidget(1);
      expect(controller.layout.widgets[1].type, DashboardWidgetType.adminQueue);

      controller.removeWidget(2);
      expect(controller.layout.widgets[2].type, DashboardWidgetType.nextTrip);

      controller.addWidget(DashboardWidgetType.recipes);
      expect(controller.layout.widgets.last.type, DashboardWidgetType.recipes);
      controller.addWidget(DashboardWidgetType.recipes);
      expect(
        controller.layout.widgets
            .where((c) => c.type == DashboardWidgetType.recipes)
            .length,
        1,
      );
      controller.addWidget(DashboardWidgetType.announcements);
      expect(
        controller.layout.widgets
            .where((c) => c.type == DashboardWidgetType.announcements)
            .length,
        1,
      );

      // Verschieben an die Spitze landet hinter den gepinnten Widgets.
      controller.moveWidget(controller.layout.widgets.length - 1, 0);
      expect(
        controller.layout.widgets.first.type,
        DashboardWidgetType.announcements,
      );
      expect(controller.layout.widgets[1].type, DashboardWidgetType.adminQueue);
      expect(controller.layout.widgets[2].type, DashboardWidgetType.recipes);
      controller.moveWidget(0, 2);
      expect(
        controller.layout.widgets.first.type,
        DashboardWidgetType.announcements,
      );

      controller.updateConfig(DashboardWidgetType.openPayments, count: 9);
      expect(
        controller.configFor(DashboardWidgetType.openPayments).count,
        3, // countFixed klemmt auf 3
      );
      controller.updateConfig(DashboardWidgetType.recipes, count: 1);
      expect(controller.configFor(DashboardWidgetType.recipes).count, 2);

      final reloaded = await controller.store.load();
      expect(reloaded.widgets.length, 6);
      expect(reloaded.widgets.first.type, DashboardWidgetType.announcements);
      expect(reloaded.widgets[1].type, DashboardWidgetType.adminQueue);
      expect(reloaded.widgets[2].type, DashboardWidgetType.recipes);
    });

    test('refreshAll lädt alle registrierten Refreshables', () async {
      final controller = buildController();
      addTearDown(controller.dispose);
      var calls = 0;
      final refreshable = _FakeRefreshable(() => calls++);
      controller.register(refreshable);
      await controller.refreshAll();
      expect(calls, 1);
      controller.unregister(refreshable);
      await controller.refreshAll();
      expect(calls, 1);
    });
  });

  group('DashboardWidgetView', () {
    testWidgets(
      'Höhe bleibt konstant: Skeleton == Daten == konfigurierte Anzahl',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final completer = Completer<List<DashboardRow>>();
        final controller = DashboardController(
          initialLayout: const DashboardLayout(
            widgets: [
              DashboardWidgetConfig(
                type: DashboardWidgetType.recipes,
                count: 3,
                emptyState: WidgetEmptyState.card,
              ),
            ],
          ),
          store: SharedPreferencesDashboardLayoutStore(),
          cache: DashboardCache(),
        );

        await tester.pumpWidget(
          _wrap(
            controller,
            _TestSpec(
              type: DashboardWidgetType.recipes,
              fetchFn: (count) => completer.future,
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        final skeletonHeight = tester.getSize(find.byType(DesignCard)).height;
        // Header (44) + 3 Zeilen (3 × 60) + Card-Padding (2 × 12) + Margin
        // (2 × 4) + Border (2 × 1) – das Skeleton folgt der Konfiguration.
        expect(skeletonHeight, 258);

        completer.complete([_TestRow('Ein Rezept')]);
        await tester.pump();
        await tester.pump();

        // Mit Daten nur so hoch wie nötig: Header + 1 Zeile.
        expect(tester.getSize(find.byType(DesignCard)).height, 138);
        expect(find.text('Ein Rezept'), findsOneWidget);

        controller.dispose();
      },
    );

    testWidgets('Scrollen erzeugt keinen neuen Datenabruf (Keep-Alive)', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      var fetchCalls = 0;
      final controller = DashboardController(
        initialLayout: const DashboardLayout(
          widgets: [
            DashboardWidgetConfig(
              type: DashboardWidgetType.recipes,
              count: 3,
              emptyState: WidgetEmptyState.card,
            ),
          ],
        ),
        store: SharedPreferencesDashboardLayoutStore(),
        cache: DashboardCache(),
      );

      // Leerer Cache (leere Antwort): ohne Keep-Alive würde jedes
      // Zurückscrollen einen neuen Abruf auslösen.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesignScope(
              variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => ListView(
                  children: [
                    DashboardWidgetView(
                      controller: controller,
                      spec: _TestSpec(
                        type: DashboardWidgetType.recipes,
                        fetchFn: (count) async {
                          fetchCalls++;
                          return <DashboardRow>[];
                        },
                      ),
                      index: 0,
                      total: 1,
                    ),
                    const SizedBox(height: 1200),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(fetchCalls, 1);

      // Wegscrollen (Widget verlässt Viewport) und zurück.
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 900));
      await tester.pumpAndSettle();

      expect(fetchCalls, 1);

      controller.dispose();
    });

    testWidgets('Refresh-Durchlauf lädt alle Widgets, nicht nur das erste', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      var recipesCalls = 0;
      var agendaCalls = 0;
      var fakeNow = DateTime(2026, 1, 1, 12);
      final controller = DashboardController(
        initialLayout: const DashboardLayout(
          widgets: [
            DashboardWidgetConfig(
              type: DashboardWidgetType.recipes,
              count: 2,
              emptyState: WidgetEmptyState.card,
            ),
            DashboardWidgetConfig(
              type: DashboardWidgetType.calendarAgenda,
              count: 2,
              emptyState: WidgetEmptyState.card,
            ),
          ],
        ),
        store: SharedPreferencesDashboardLayoutStore(),
        cache: DashboardCache(),
        clock: () => fakeNow,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesignScope(
              variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => ListView(
                  children: [
                    DashboardWidgetView(
                      controller: controller,
                      spec: _TestSpec(
                        type: DashboardWidgetType.recipes,
                        fetchFn: (count) async {
                          recipesCalls++;
                          return [_TestRow('R')];
                        },
                      ),
                      index: 0,
                      total: 2,
                    ),
                    DashboardWidgetView(
                      controller: controller,
                      spec: _TestSpec(
                        type: DashboardWidgetType.calendarAgenda,
                        fetchFn: (count) async {
                          agendaCalls++;
                          return [_TestRow('A')];
                        },
                      ),
                      index: 1,
                      total: 2,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(recipesCalls, 1);
      expect(agendaCalls, 1);

      // Ein erlaubter Refresh-Durchlauf lädt beide Widgets nach, nicht nur
      // das zuerst registrierte.
      fakeNow = fakeNow.add(const Duration(seconds: 21));
      await controller.refreshAll();
      await tester.pumpAndSettle();
      expect(recipesCalls, 2);
      expect(agendaCalls, 2);

      controller.dispose();
    });

    testWidgets(
      'Leer + hide: im Normal-Modus unsichtbar, im Edit-Modus sichtbar',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final controller = DashboardController(
          initialLayout: const DashboardLayout(
            widgets: [
              DashboardWidgetConfig(
                type: DashboardWidgetType.nextTrip,
                count: 1,
                emptyState: WidgetEmptyState.hide,
              ),
            ],
          ),
          store: SharedPreferencesDashboardLayoutStore(),
          cache: DashboardCache(),
        );

        await tester.pumpWidget(
          _wrap(
            controller,
            _TestSpec(
              type: DashboardWidgetType.nextTrip,
              fetchFn: (count) async => [],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DesignCard), findsNothing);

        controller.toggleEditing();
        await tester.pump();
        expect(find.byType(DesignCard), findsOneWidget);
        expect(find.text('Keine anstehenden Ausflüge.'), findsOneWidget);

        controller.dispose();
      },
    );

    testWidgets('Rate-Limit: max. 1 Datenabruf pro 20 s', (tester) async {
      SharedPreferences.setMockInitialValues({});
      var fetchCalls = 0;
      var fakeNow = DateTime(2026, 1, 1, 12);
      final controller = DashboardController(
        initialLayout: const DashboardLayout(
          widgets: [
            DashboardWidgetConfig(
              type: DashboardWidgetType.recipes,
              count: 3,
              emptyState: WidgetEmptyState.card,
            ),
          ],
        ),
        store: SharedPreferencesDashboardLayoutStore(),
        cache: DashboardCache(),
        clock: () => fakeNow,
      );

      await tester.pumpWidget(
        _wrap(
          controller,
          _TestSpec(
            type: DashboardWidgetType.recipes,
            fetchFn: (count) async {
              fetchCalls++;
              return [_TestRow('Ein Rezept')];
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(fetchCalls, 1);

      // Zweiter Abruf innerhalb von 20 s wird nicht ausgeführt, aber als
      // aufgeschobener Sammel-Refresh vorgemerkt.
      await controller.refreshAll();
      await tester.pump();
      expect(fetchCalls, 1);

      // Nach Ablauf des Limits holt der aufgeschobene Refresh nach.
      fakeNow = fakeNow.add(const Duration(seconds: 21));
      await tester.pump(const Duration(seconds: 21));
      await tester.pump();
      expect(fetchCalls, 2);

      // Frisch abgerufen: ein weiterer Abruf innerhalb des Fensters bleibt
      // aus, ein aufgeschobener ist nur einmalig geplant.
      fakeNow = fakeNow.add(const Duration(seconds: 5));
      await controller.refreshAll();
      await tester.pump();
      expect(fetchCalls, 2);

      controller.dispose();
    });

    testWidgets(
      'Config-Änderung (selectedLocationId) löst neuen Datenabruf aus',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        var fetchCalls = 0;
        var fakeNow = DateTime(2026, 1, 1, 12);
        final controller = DashboardController(
          initialLayout: const DashboardLayout(
            widgets: [
              DashboardWidgetConfig(
                type: DashboardWidgetType.weather,
                count: 1,
                emptyState: WidgetEmptyState.card,
              ),
            ],
          ),
          store: SharedPreferencesDashboardLayoutStore(),
          cache: DashboardCache(),
          clock: () => fakeNow,
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          _wrap(
            controller,
            _TestSpec(
              type: DashboardWidgetType.weather,
              fetchFn: (count) async {
                fetchCalls++;
                return <DashboardRow>[];
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(fetchCalls, 1);

        // Location-Änderung in den Einstellungen muss sofort neu laden.
        fakeNow = fakeNow.add(const Duration(seconds: 21));
        controller.updateConfig(
          DashboardWidgetType.weather,
          selectedLocationId: 'loc-1',
        );
        await tester.pumpAndSettle();
        expect(fetchCalls, 2);
      },
    );

    testWidgets(
      'Settings-Sheet: Weather-Ort wird aus der API geladen und angezeigt',
      (tester) async {
        SharedPreferences.setMockInitialValues({'refresh_token': 'refresh'});
        final prefs = await SharedPreferences.getInstance();
        final client = MockClient((request) async {
          if (request.url.path.endsWith('/auth/refresh')) {
            return http.Response(
              jsonEncode({
                'access_token': 'access',
                'expires_in': 3600,
                'refresh_token': 'refresh',
                'expires_at': 0,
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/user/me/weather-locations')) {
            return http.Response(
              jsonEncode({
                'data': [
                  {
                    'id': 'loc-1',
                    'name': 'Berlin',
                    'slug': 'berlin',
                    'lat': 52.52,
                    'lon': 13.40,
                    'source': 'infranode',
                    'sortOrder': 0,
                    'createdAt': '2026-01-01 00:00:00',
                    'updatedAt': '2026-01-01 00:00:00',
                  },
                ],
              }),
              200,
            );
          }
          return http.Response('{"error":"not_found"}', 404);
        });
        final api = ApiClient(
          baseUrl: 'http://localhost:8000/api/v2',
          client: client,
        );
        final auth = AuthService(api: api, storage: TokenStorage());
        final weatherLocations = UserWeatherLocationService(
          api: api,
          auth: auth,
        );
        final controller = DashboardController(
          initialLayout: const DashboardLayout(
            widgets: [
              DashboardWidgetConfig(
                type: DashboardWidgetType.weather,
                count: 1,
                emptyState: WidgetEmptyState.card,
              ),
            ],
          ),
          store: SharedPreferencesDashboardLayoutStore(),
          cache: DashboardCache(),
        );
        addTearDown(controller.dispose);
        controller.toggleEditing();

        await tester.pumpWidget(
          _buildScope(
            api: api,
            auth: auth,
            prefs: prefs,
            dashboard: controller,
            weatherLocations: weatherLocations,
            child: DesignScope(
              variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
              child: MaterialApp(
                home: Scaffold(
                  body: Center(
                    child: DashboardWidgetView(
                      controller: controller,
                      spec: _TestSpec(
                        type: DashboardWidgetType.weather,
                        fetchFn: (count) async => <DashboardRow>[],
                      ),
                      index: 0,
                      total: 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byType(DesignCard));
        await tester.pumpAndSettle();

        expect(find.text('Berlin'), findsOneWidget);
        expect(find.textContaining('Erst Orte'), findsNothing);
      },
    );
  });
}

Widget _wrap(DashboardController controller, DashboardWidgetSpec spec) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: DesignScope(
          variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => DashboardWidgetView(
              controller: controller,
              spec: spec,
              index: 0,
              total: 1,
            ),
          ),
        ),
      ),
    ),
  );
}

AppScope _buildScope({
  required ApiClient api,
  required AuthService auth,
  required SharedPreferences prefs,
  required DashboardController dashboard,
  required UserWeatherLocationService weatherLocations,
  required Widget child,
}) {
  final explore = ExploreService(api: api, auth: auth);
  final travel = TravelService(api: api, auth: auth);
  final planning = TravelPlanningService(api: api, auth: auth);
  final publicTransport = PublicTransportService(api: api, auth: auth);
  final user = UserService(api: api, auth: auth);
  final timeZones = TimeZoneService();
  final calendar = CalendarService(api: api, auth: auth, timeZones: timeZones);
  final feedback = FeedbackService(api: api, auth: auth);
  final forum = ForumService(api: api, auth: auth);
  final games = GamesService(api: api, auth: auth);
  final arcade = ArcadeService(api: api, auth: auth);
  final chat = ChatService(api: api, auth: auth);
  final locationSharing = LocationSharingService(api: api, auth: auth);
  final recipes = RecipesService(api: api, auth: auth);
  final photos = PhotosService(api: api, auth: auth);
  final moderation = ModerationService(api: api, auth: auth);
  final subscription = SubscriptionService(api: api, auth: auth);
  final polls = PollsService(api: api, auth: auth);
  final stories = StoriesService(api: api, auth: auth);
  final weather = WeatherService(api: api, auth: auth);
  final mcpKeys = McpKeyService(api: api, auth: auth);
  final davTokens = DavTokenService(api: api, auth: auth);
  final davSync = DavSyncService(
    davTokens: davTokens,
    user: user,
    apiBaseUrl: api.baseUrl,
    prefs: prefs,
  );
  final notificationContent = NotificationContentResolver(
    user: user,
    forum: forum,
    polls: polls,
    announcements: AnnouncementService(api: api, auth: auth),
  );
  final notification = NotificationService(
    api: api,
    contentResolver: notificationContent,
  );
  final unifiedPush = UnifiedPushService(api: api);
  final foregroundPolling = ForegroundPollingService();
  final notificationCoordinator = NotificationMethodCoordinator(
    unifiedPush: unifiedPush,
    notification: notification,
    foregroundPolling: foregroundPolling,
    getToken: auth.getAccessToken,
  );

  final admin = AdminService(api: api, auth: auth);
  final adminSession = AdminSessionService(api: api, auth: auth);

  return AppScope(
    api: api,
    media: MediaService(api: api, auth: auth),
    networkQuality: NetworkQualityService(
      ValueNotifier<MediaQuality>(MediaQuality.auto),
    ),
    auth: auth,
    adminSession: adminSession,
    admin: admin,
    announcements: AnnouncementService(api: api, auth: auth),
    onFire: OnFireService(api: api, auth: auth),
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
    licensePlates: LicensePlateService(api: api, auth: auth),
    colorHunt: ColorHuntService(api: api, auth: auth),
    doomlings: DoomlingsService(
      api: api,
      auth: auth,
      cardCache: DoomlingsCardCacheService(apiBaseUrl: api.baseUrl, auth: auth),
    ),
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
    lametricToken: LaMetricTokenService(api: api, auth: auth),
    androidUpdate: AndroidUpdateService(baseUrl: api.baseUrl),
    dashboard: dashboard,
    dashboardWidgets: DashboardWidgetRepository(
      recipes: recipes,
      calendar: calendar,
      travel: travel,
      forum: forum,
      subscription: subscription,
      weather: weather,
      weatherLocations: weatherLocations,
      games: games,
      announcements: AnnouncementService(api: api, auth: auth),
      admin: admin,
      onFire: OnFireService(api: api, auth: auth),
      licensePlates: LicensePlateService(api: api, auth: auth),
    ),
    notification: notification,
    weather: weather,
    weatherLocations: weatherLocations,
    timeZones: timeZones,
    notificationContent: notificationContent,
    unifiedPush: unifiedPush,
    webPush: WebPushService(api: api),
    foregroundPolling: foregroundPolling,
    notificationCoordinator: notificationCoordinator,
    notificationMethod: ValueNotifier<NotificationMethod>(
      NotificationMethod.polling,
    ),
    mapApp: ValueNotifier<MapApp>(MapApp.ask),
    mediaQuality: ValueNotifier<MediaQuality>(MediaQuality.auto),
    minecraftLanguage: ValueNotifier<MinecraftLanguage>(MinecraftLanguage.de),
    minecraftHiddenAdvancements: ValueNotifier<bool>(true),
    appBaseUrl: api.baseUrl,
    apiBaseUrl: api.baseUrl,
    child: child,
  );
}

class _FakeRefreshable implements DashboardRefreshable {
  _FakeRefreshable(this.onRefresh);

  final void Function() onRefresh;

  @override
  Future<void> refresh() async {
    onRefresh();
  }
}

class _TestRow implements DashboardRow {
  _TestRow(this.value);

  final String value;

  @override
  Map<String, dynamic> toJson() => {'value': value};
}

class _TestSpec extends DashboardWidgetSpec {
  _TestSpec({required this.type, required this.fetchFn});

  @override
  final DashboardWidgetType type;
  final Future<List<DashboardRow>> Function(int count) fetchFn;

  @override
  String get listRoute => '/rezepte';

  @override
  Future<List<DashboardRow>> fetch(
    int count, {
    DashboardWidgetConfig? config,
  }) => fetchFn(count);

  @override
  DashboardRow rowFromJson(Map<String, dynamic> json) =>
      _TestRow(json['value'] as String);

  @override
  Widget rowBuilder(
    BuildContext context,
    DashboardRow row,
    VoidCallback? onTap,
  ) {
    return Text((row as _TestRow).value);
  }
}
