import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/travel/models/pt_models.dart';
import 'package:sinclear_beyond/features/travel/models/travel_models.dart';
import 'package:sinclear_beyond/features/travel/screens/pt_search_screen.dart';
import 'package:sinclear_beyond/features/travel/services/travel_service.dart';
import 'package:sinclear_beyond/features/travel/services/trip_data_controller.dart';
import 'package:sinclear_beyond/features/travel/widgets/pt_journey_card.dart';
import 'package:sinclear_beyond/features/travel/widgets/trip_detail_widgets.dart';

class _NoopApi extends ApiClient {
  _NoopApi() : super(baseUrl: 'http://localhost');
}

class _FakeAuth extends AuthService {
  _FakeAuth() : super(api: _NoopApi(), storage: TokenStorage());

  @override
  Future<String> getAccessToken() async => 'test-token';
}

class _StubTripController extends TripDataController {
  _StubTripController({this.journeys = const []})
    : super(
        service: TravelService(api: _NoopApi(), auth: _FakeAuth()),
        tripId: 't1',
      );

  final List<PtSavedJourney> journeys;

  @override
  Future<List<TravelAccommodation>> get accommodations =>
      Future.value(const []);

  @override
  Future<List<TravelParticipant>> get participants => Future.value(const []);

  @override
  Future<List<PtSavedJourney>> get ptJourneys => Future.value(journeys);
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

PtSavedJourney _sampleJourney({
  String id = 'j1',
  String? tripId = 't1',
  String? tripName = 'Sommertrip',
  String creatorId = 'u1',
  List<UserBrief> participants = const [
    UserBrief(id: 'u1', displayName: 'Lena'),
    UserBrief(id: 'u2', displayName: 'Ben'),
  ],
  List<PtLeg>? legs,
}) {
  return PtSavedJourney(
    id: id,
    tripId: tripId,
    tripName: tripName,
    creatorId: creatorId,
    fromStationId: 's1',
    fromStationName: 'Berlin Hbf',
    toStationId: 's2',
    toStationName: 'München Hbf',
    departureTime: DateTime(2027, 7, 17, 10, 15),
    arrivalTime: DateTime(2027, 7, 17, 14, 36),
    duration: 15660,
    transfers: 1,
    chosenAt: DateTime(2027, 7, 1, 9),
    createdAt: DateTime(2027, 7, 1, 9),
    participants: participants,
    legs:
        legs ??
        [
          PtLeg(
            mode: 'WALK',
            plannedDeparture: DateTime(2027, 7, 17, 10, 10),
            plannedArrival: DateTime(2027, 7, 17, 10, 15),
          ),
          PtLeg(
            mode: 'HIGHSPEED_RAIL',
            lineName: 'ICE 594',
            fromStationName: 'Berlin Hbf',
            toStationName: 'Nürnberg Hbf',
            plannedDeparture: DateTime(2027, 7, 17, 10, 15),
            plannedArrival: DateTime(2027, 7, 17, 13, 10),
            departureDelay: 480,
            departurePlatform: '7',
          ),
          PtLeg(
            mode: 'REGIONAL_RAIL',
            lineName: 'RE 1',
            fromStationName: 'Nürnberg Hbf',
            toStationName: 'München Hbf',
            plannedDeparture: DateTime(2027, 7, 17, 13, 25),
            plannedArrival: DateTime(2027, 7, 17, 14, 36),
          ),
        ],
  );
}

void main() {
  group('PtSavedJourney & PtLeg Modelle', () {
    test('parst tripName, actualDeparture und berechnet Status korrekt', () {
      final journey = PtSavedJourney.fromJson({
        'id': 'j1',
        'tripId': 't1',
        'tripName': 'Alpentour',
        'creatorId': 'u1',
        'fromStationId': 's1',
        'fromStationName': 'Berlin Hbf',
        'toStationId': 's2',
        'toStationName': 'München Hbf',
        'departureTime': '2027-07-17 08:15:00',
        'arrivalTime': '2027-07-17 12:36:00',
        'duration': 15660,
        'transfers': 1,
        'chosenAt': '2027-07-01 08:00:00',
        'createdAt': '2027-07-01 08:00:00',
        'legs': [
          {
            'mode': 'WALK',
            'plannedDeparture': '2027-07-17 08:10:00',
            'plannedArrival': '2027-07-17 08:15:00',
          },
          {
            'mode': 'BUS',
            'lineName': 'M41',
            'plannedDeparture': '2027-07-17 08:15:00',
            'plannedArrival': '2027-07-17 08:40:00',
            'actualDeparture': '2027-07-17 08:23:00',
            'departureDelay': 480,
          },
        ],
        'participants': [
          {'id': 'u1', 'displayName': 'Lena', 'image': null},
        ],
      });

      expect(journey.tripName, 'Alpentour');
      expect(journey.primaryMode, 'BUS');
      expect(journey.transitLegs.length, 1);
      expect(journey.maxDelayMinutes, 8);
      expect(journey.hasCancellation, isFalse);
      expect(journey.hasParticipant('u1'), isTrue);
      expect(journey.hasParticipant('u2'), isFalse);
      expect(journey.legs[1].actualDeparture, isNotNull);
    });
  });

  group('PtJourneyCard', () {
    testWidgets(
      'zeigt Linien-Badges, Verspätung, Reise-Badge und Mitfahrer ohne Overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrap(
            SingleChildScrollView(
              child: PtJourneyCard(
                journey: _sampleJourney(),
                showTripBadge: true,
                showParticipationBadge: true,
                currentUserId: 'u1',
              ),
            ),
            textScale: 2.0,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('ICE 594'), findsOneWidget);
        expect(find.text('RE 1'), findsOneWidget);
        expect(find.text('+8 Min.'), findsOneWidget);
        expect(find.text('Sommertrip'), findsOneWidget);
        expect(find.text('Dabei'), findsOneWidget);
        expect(find.text('Lena, Ben'), findsOneWidget);
      },
    );
  });

  group('TripPtSection & TripOverviewSection', () {
    testWidgets('zeigt Leerzustand ohne Inline-Button (Suche läuft über FAB)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          TripPtSection(
            controller: _StubTripController(),
            currentUserId: 'u1',
            hasFab: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Noch keine ÖPNV-Verbindungen an diese Reise angeheftet.'),
        findsOneWidget,
      );
      expect(find.text('Verbindung suchen'), findsNothing);
    });

    testWidgets('gruppiert in Deine Fahrten und Weitere Fahrten der Gruppe', (
      tester,
    ) async {
      final mine = _sampleJourney(
        id: 'j-mine',
        participants: const [UserBrief(id: 'u1', displayName: 'Lena')],
      );
      final other = _sampleJourney(
        id: 'j-other',
        creatorId: 'u2',
        participants: const [UserBrief(id: 'u2', displayName: 'Ben')],
      );

      await tester.pumpWidget(
        _wrap(
          TripPtSection(
            controller: _StubTripController(journeys: [mine, other]),
            currentUserId: 'u1',
            hasFab: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Deine Fahrten'), findsOneWidget);
      expect(find.text('Weitere Fahrten der Gruppe'), findsOneWidget);
      expect(find.text('Dabei'), findsOneWidget);
    });

    testWidgets(
      'TripOverviewSection zeigt kompakten ÖPNV-Hinweis und springt zum Tab',
      (tester) async {
        var tapped = false;
        final trip = TravelTrip(
          id: 't1',
          name: 'Sommertrip',
          hastickets: '0',
          allDay: true,
          timezone: 'Europe/Berlin',
          startDate: DateTime(2027, 7, 17),
          endDate: DateTime(2027, 7, 20),
        );

        await tester.pumpWidget(
          _wrap(
            TripOverviewSection(
              trip: trip,
              controller: _StubTripController(journeys: [_sampleJourney()]),
              currentUserId: 'u1',
              onSelectPtTab: () => tapped = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ÖPNV-Verbindungen'), findsOneWidget);
        await tester.tap(find.text('ÖPNV-Verbindungen'));
        await tester.pumpAndSettle();
        expect(tapped, isTrue);
      },
    );
  });

  group('PtSearchScreen', () {
    testWidgets(
      'wechselt zwischen Abfahrt/Ankunft und zeigt Inline-Fehler ohne Stationen',
      (tester) async {
        await tester.pumpWidget(_wrap(const PtSearchScreen()));
        await tester.pumpAndSettle();

        expect(find.text('Abfahrt ab'), findsOneWidget);
        await tester.tap(find.text('Ankunft'));
        await tester.pumpAndSettle();
        expect(find.text('Ankunft bis'), findsOneWidget);

        final searchBtn = find.text('Verbindungen suchen');
        await tester.ensureVisible(searchBtn);
        await tester.tap(searchBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('Bitte eine Start-Station aus den Vorschlägen wählen.'),
          findsOneWidget,
        );
        expect(
          find.text('Bitte eine Ziel-Station aus den Vorschlägen wählen.'),
          findsOneWidget,
        );
      },
    );
  });
}
