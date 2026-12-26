import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/travel/models/pt_models.dart';
import 'package:sinclear_beyond/features/travel/models/travel_models.dart';
import 'package:sinclear_beyond/features/travel/models/travel_planning_models.dart';
import 'package:sinclear_beyond/features/travel/services/pt_service.dart';
import 'package:sinclear_beyond/features/travel/services/travel_service.dart';
import 'package:sinclear_beyond/features/travel/services/trip_data_controller.dart';
import 'package:sinclear_beyond/features/travel/widgets/planning_widgets.dart';
import 'package:sinclear_beyond/features/travel/widgets/travel_ticket_widgets.dart';
import 'package:sinclear_beyond/features/travel/widgets/travel_timing_fields.dart';
import 'package:sinclear_beyond/features/travel/widgets/trip_detail_widgets.dart';

class _CaptureApi extends ApiClient {
  final List<Map<String, dynamic>?> bodies = [];
  final List<String> paths = [];

  _CaptureApi() : super(baseUrl: 'http://localhost');

  @override
  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    paths.add(path);
    bodies.add(body);
    if (path.startsWith('/public-transport/journeys/')) {
      return {
        'data': {
          'id': 'j1',
          'tripId': body?['tripId'],
          'creatorId': 'u1',
          'fromStationId': 's1',
          'fromStationName': 'Berlin Hbf',
          'toStationId': 's2',
          'toStationName': 'Hamburg Hbf',
          'departureTime': '2026-07-02 10:00:00',
          'arrivalTime': '2026-07-02 11:45:00',
          'duration': 6300,
          'transfers': 0,
          'chosenAt': '2026-07-01 10:00:00',
          'createdAt': '2026-07-01 10:00:00',
        },
      };
    }
    return {
      'data': {
        'ID': 'e1',
        'name': body?['name'] ?? '',
        'allDay': true,
        'timezone': 'Europe/Berlin',
        'startDate': '2026-07-02',
        'endDate': '2026-07-02',
        'hastickets': '0',
      },
    };
  }
}

class _FakeAuth extends AuthService {
  _FakeAuth() : super(api: _CaptureApi(), storage: TokenStorage());

  @override
  Future<String> getAccessToken() async => 'test-token';
}

class _StubTripDataController extends TripDataController {
  _StubTripDataController()
    : super(
        service: TravelService(api: _CaptureApi(), auth: _FakeAuth()),
        tripId: 't1',
      );

  @override
  Future<List<TravelAccommodation>> get accommodations =>
      Future.value(const []);

  @override
  Future<List<TravelParticipant>> get participants => Future.value(const []);
}

Widget _wrap(Widget child, {double textScale = 1.0}) {
  return DesignScope(
    variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  group('API-Body-Verträge (clearImage & PT-Unlink)', () {
    test('updateTripEvent sendet image: null bei clearImage: true', () async {
      final api = _CaptureApi();
      final service = TravelService(api: api, auth: _FakeAuth());

      await service.updateTripEvent(
        't1',
        'e1',
        name: 'Museum',
        allDay: true,
        timezone: 'Europe/Berlin',
        startDate: DateTime(2026, 7, 2),
        endDate: DateTime(2026, 7, 2),
        clearImage: true,
      );

      final body = api.bodies.single!;
      expect(body.containsKey('image'), isTrue);
      expect(body['image'], isNull);
    });

    test('updateStandaloneEvent sendet image: null bei clearImage', () async {
      final api = _CaptureApi();
      final service = TravelService(api: api, auth: _FakeAuth());

      await service.updateStandaloneEvent(
        'e1',
        name: 'Konzert',
        allDay: true,
        timezone: 'Europe/Berlin',
        startDate: DateTime(2026, 7, 2),
        endDate: DateTime(2026, 7, 2),
        clearImage: true,
      );

      final body = api.bodies.single!;
      expect(body.containsKey('image'), isTrue);
      expect(body['image'], isNull);
    });

    test('PublicTransportService.updateJourney sendet tripId: null', () async {
      final api = _CaptureApi();
      final pt = PublicTransportService(api: api, auth: _FakeAuth());

      await pt.updateJourney('j1', tripId: null);

      expect(api.paths.single, '/public-transport/journeys/j1');
      final body = api.bodies.single!;
      expect(body.containsKey('tripId'), isTrue);
      expect(body['tripId'], isNull);
    });
  });

  group('Modelle & Hilfsfunktionen', () {
    test('Ganztägige endInstant deckt den Tag bis 23:59:59.999 ab', () {
      final trip = TravelTrip(
        id: 't1',
        name: 'Alpen',
        hastickets: '0',
        allDay: true,
        timezone: 'Europe/Berlin',
        startDate: DateTime(2026, 8, 10),
        endDate: DateTime(2026, 8, 12),
      );
      expect(trip.endInstant.hour, 23);
      expect(trip.endInstant.minute, 59);
      expect(trip.endInstant.second, 59);
      expect(trip.endInstant.millisecond, 999);
    });

    test('formatPtDuration formatiert Minuten und Stunden korrekt', () {
      expect(formatPtDuration(2700), '45min');
      expect(formatPtDuration(5400), '1h 30min');
    });

    test('PlanningPhase.explanation für participants ist konsistent', () {
      final text = PlanningPhase.explanation(PlanningPhase.participants);
      expect(text, contains('lädt Teilnehmende ein'));
    });
  });

  group('TravelTimingFields', () {
    testWidgets(
      'didUpdateWidget übernimmt asynchron nachgeladene Start-/Endwerte',
      (tester) async {
        final initial = TravelTimingInput(
          allDay: true,
          timezone: 'Europe/Berlin',
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 1, 2),
        );
        final loaded = TravelTimingInput(
          allDay: true,
          timezone: 'Europe/Berlin',
          startDate: DateTime(2026, 9, 14),
          endDate: DateTime(2026, 9, 20),
        );

        await tester.pumpWidget(
          _wrap(
            SingleChildScrollView(
              child: TravelTimingFields(initial: initial, onChanged: (_) {}),
            ),
          ),
        );
        expect(find.textContaining('01.01.2026'), findsOneWidget);

        await tester.pumpWidget(
          _wrap(
            SingleChildScrollView(
              child: TravelTimingFields(initial: loaded, onChanged: (_) {}),
            ),
          ),
        );
        await tester.pump();

        expect(find.textContaining('14.09.2026'), findsOneWidget);
        expect(find.textContaining('20.09.2026'), findsOneWidget);
      },
    );

    testWidgets('kein Overflow bei 320px Breite und 2.0x Textskalierung', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: TravelTimingFields(
              initial: TravelTimingInput(
                allDay: true,
                timezone: 'Europe/Berlin',
                startDate: DateTime(2026, 7, 1),
                endDate: DateTime(2026, 7, 3),
              ),
              onChanged: (_) {},
              errorText: 'Ende liegt vor Start.',
            ),
          ),
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Ende liegt vor Start.'), findsOneWidget);
    });
  });

  group('Planung: Stimmen-Details Sheet', () {
    testWidgets('Tippen auf Stimmenzeile zeigt Abstimmende nach Kategorie', (
      tester,
    ) async {
      final members = [
        const PlanMember(
          memberId: 'm1',
          tripId: 'p1',
          userId: 'u1',
          status: 'accepted',
          role: 'leader',
          displayName: 'Lena',
        ),
        const PlanMember(
          memberId: 'm2',
          tripId: 'p1',
          userId: 'u2',
          status: 'accepted',
          role: 'member',
          displayName: 'Ben',
        ),
      ];

      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: PlanningDateOptionsSection(
              options: [
                PlanDateOption(
                  id: 'd1',
                  tripId: 'p1',
                  label: 'August-Woche',
                  allDay: true,
                  timezone: 'Europe/Berlin',
                  startDate: DateTime(2026, 8, 1),
                  endDate: DateTime(2026, 8, 7),
                  responses: const [
                    PlanDateResponse(userId: 'u1', availability: 'yes'),
                    PlanDateResponse(userId: 'u2', availability: 'maybe'),
                  ],
                ),
              ],
              members: members,
              canManage: true,
              currentUserId: 'u1',
              onRespond: (_, _) {},
              onCreate: () {},
              onEdit: (_) {},
              onDelete: (_) {},
              onFinalize: (_) {},
            ),
          ),
        ),
      );

      await tester.tap(find.textContaining('1 Ja'));
      await tester.pumpAndSettle();

      expect(find.text('Rückmeldungen im Detail'), findsOneWidget);
      expect(find.text('Lena'), findsOneWidget);
      expect(find.text('Ben'), findsOneWidget);
    });
  });

  group('Ticket-Meldung & Unterkünfte-Header', () {
    testWidgets('TravelTicketCard zeigt Flaggen-Button für jedes Ticket', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const TravelTicketCard(
            ticket: TravelEventTicket(
              id: 'tk1',
              type: 'event',
              title: 'Eintrittskarte',
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.flag_rounded), findsOneWidget);
    });

    testWidgets(
      'TripOverviewSection zeigt Unterkünfte-Header und Hinzufügen-Button auch '
      'wenn noch keine Unterkunft existiert',
      (tester) async {
        final trip = TravelTrip(
          id: 't1',
          name: 'Sommerreise',
          hastickets: '0',
          allDay: true,
          timezone: 'Europe/Berlin',
          startDate: DateTime(2026, 8, 1),
          endDate: DateTime(2026, 8, 5),
        );

        await tester.pumpWidget(
          _wrap(
            TripOverviewSection(
              trip: trip,
              controller: _StubTripDataController(),
              onRefresh: () async {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Unterkünfte'), findsOneWidget);
        expect(find.text('Noch keine Unterkünfte hinterlegt.'), findsOneWidget);
        expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      },
    );
  });
}
