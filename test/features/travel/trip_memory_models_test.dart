import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/features/travel/models/travel_models.dart';
import 'package:sinclear_beyond/features/travel/models/trip_memory_models.dart';

void main() {
  test('TravelTrip parses memoryCount with fallback 0', () {
    final withCount = TravelTrip.fromJson({
      'id': 't1',
      'name': 'Wien',
      'hastickets': '0',
      'memoryCount': 5,
    });
    final withoutCount = TravelTrip.fromJson({
      'id': 't2',
      'name': 'Prag',
      'hastickets': '0',
    });

    expect(withCount.memoryCount, 5);
    expect(withoutCount.memoryCount, 0);
  });

  test('groupMemoriesByDay groups and sorts ascending by displayDay', () {
    const m1 = TripMemory(
      id: '1',
      tripId: 't1',
      userId: 'u1',
      image: '',
      createdAt: '2026-08-12 10:00:00',
      expiresAt: '2026-08-19 10:00:00',
      displayDay: '2026-08-12',
    );
    const m2 = TripMemory(
      id: '2',
      tripId: 't1',
      userId: 'u2',
      image: '',
      createdAt: '2026-08-10 09:00:00',
      expiresAt: '2026-08-17 09:00:00',
      displayDay: '2026-08-10',
    );
    const m3 = TripMemory(
      id: '3',
      tripId: 't1',
      userId: 'u1',
      image: '',
      createdAt: '2026-08-10 18:00:00',
      expiresAt: '2026-08-17 18:00:00',
      displayDay: '2026-08-10',
    );

    final groups = groupMemoriesByDay([m1, m2, m3]);

    expect(groups.length, 2);
    expect(groups[0].day, '2026-08-10');
    expect(groups[0].items.map((m) => m.id), ['2', '3']);
    expect(groups[1].day, '2026-08-12');
    expect(groups[1].items.map((m) => m.id), ['1']);
  });
}
