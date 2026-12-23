import 'dart:typed_data';

/// Kompakte Reise-Zusammenfassung aus `GET /trips/ongoing`.
class OngoingTripSummary {
  final String id;
  final String name;
  final bool allDay;
  final String timezone;
  final String? startDate;
  final String? endDate;
  final String? startAt;
  final String? endAt;

  const OngoingTripSummary({
    required this.id,
    required this.name,
    this.allDay = true,
    this.timezone = 'UTC',
    this.startDate,
    this.endDate,
    this.startAt,
    this.endAt,
  });

  factory OngoingTripSummary.fromJson(Map<String, dynamic> json) {
    return OngoingTripSummary(
      id: json['id'] as String,
      name: json['name'] as String,
      allDay: json['allDay'] == true || json['allDay'] == 1,
      timezone: json['timezone'] as String? ?? 'UTC',
      startDate: json['startDate'] as String?,
      endDate: json['endDate'] as String?,
      startAt: json['startAt'] as String?,
      endAt: json['endAt'] as String?,
    );
  }
}

/// Eine als Erinnerung einer Reise gespeicherte Story.
class TripMemory {
  final String id;
  final String tripId;
  final String userId;
  final String displayName;
  final String? avatar;
  final String image;
  final String? caption;
  final String createdAt;
  final String expiresAt;
  final bool isExpired;

  /// Ziviler Tag (`YYYY-MM-DD`) in der Reise-Zeitzone.
  final String displayDay;

  /// Ob der aktuelle Nutzer die Story aus den Erinnerungen lösen darf
  /// (Ersteller, Reiseleiter oder Admin).
  final bool canDetach;

  const TripMemory({
    required this.id,
    required this.tripId,
    required this.userId,
    this.displayName = '',
    this.avatar,
    required this.image,
    this.caption,
    required this.createdAt,
    required this.expiresAt,
    this.isExpired = false,
    required this.displayDay,
    this.canDetach = false,
  });

  factory TripMemory.fromJson(Map<String, dynamic> json) {
    final user = json['user'];
    final userMap = user is Map<String, dynamic> ? user : null;
    return TripMemory(
      id: json['id'] as String,
      tripId: json['tripId'] as String,
      userId: json['userId'] as String? ?? '',
      displayName: userMap?['displayName'] as String? ?? '',
      avatar: userMap?['avatar'] as String?,
      image: json['image'] as String? ?? '',
      caption: json['caption'] as String?,
      createdAt: json['createdAt'] as String? ?? '',
      expiresAt: json['expiresAt'] as String? ?? '',
      isExpired: json['isExpired'] == true || json['isExpired'] == 1,
      displayDay: json['displayDay'] as String? ?? '',
      canDetach: json['canDetach'] == true || json['canDetach'] == 1,
    );
  }
}

/// Antwort von `GET /trips/{id}/memories`.
class TripMemoriesResponse {
  final String tripId;
  final String tripName;
  final String timezone;
  final List<TripMemory> data;

  const TripMemoriesResponse({
    required this.tripId,
    required this.tripName,
    required this.timezone,
    required this.data,
  });

  factory TripMemoriesResponse.fromJson(Map<String, dynamic> json) {
    final trip = json['trip'] as Map<String, dynamic>? ?? const {};
    return TripMemoriesResponse(
      tripId: trip['id'] as String? ?? '',
      tripName: trip['name'] as String? ?? '',
      timezone: trip['timezone'] as String? ?? 'UTC',
      data: (json['data'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TripMemory.fromJson)
          .toList(),
    );
  }
}

/// Gruppiert Erinnerungen nach `displayDay` (chronologisch aufsteigend).
List<({String day, List<TripMemory> items})> groupMemoriesByDay(
  List<TripMemory> memories,
) {
  final byDay = <String, List<TripMemory>>{};
  for (final memory in memories) {
    byDay.putIfAbsent(memory.displayDay, () => []).add(memory);
  }
  final sortedDays = byDay.keys.toList()..sort();
  return [for (final day in sortedDays) (day: day, items: byDay[day]!)];
}

/// Heruntergeladene ZIP-Exportdatei.
class DownloadedMemoryArchive {
  final Uint8List bytes;
  final String filename;

  const DownloadedMemoryArchive({required this.bytes, required this.filename});
}
