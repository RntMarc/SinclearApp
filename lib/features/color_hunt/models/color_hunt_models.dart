import 'dart:typed_data';
import 'dart:ui';

import '../../../core/utils/date_utils.dart';

/// Eine Farbe aus der kuratierten Color-Hunt-Palette.
class ColorHuntColor {
  const ColorHuntColor({
    required this.key,
    required this.name,
    required this.hex,
  });

  final String key;
  final String name;
  final String hex;

  Color get color {
    final cleaned = hex.replaceFirst('#', '');
    final value = int.tryParse(cleaned, radix: 16) ?? 0x2563EB;
    return Color(0xFF000000 | value);
  }

  factory ColorHuntColor.fromJson(Map<String, dynamic> json) {
    return ColorHuntColor(
      key: json['key']?.toString() ?? 'blue',
      name: json['name']?.toString() ?? 'Blau',
      hex: json['hex']?.toString() ?? '#2563EB',
    );
  }
}

/// Spieler-Zeile im Leaderboard oder der Runden-Vorschau.
class ColorHuntPlayer {
  const ColorHuntPlayer({
    required this.userId,
    required this.displayName,
    this.avatar,
    this.rank = 0,
    this.isMe = false,
    this.color,
    required this.totalPoints,
    required this.filledCount,
    required this.filledSlots,
  });

  final String userId;
  final String displayName;
  final String? avatar;
  final int rank;
  final bool isMe;
  final ColorHuntColor? color;
  final int totalPoints;
  final int filledCount;
  final List<int> filledSlots;

  factory ColorHuntPlayer.fromJson(Map<String, dynamic> json) {
    return ColorHuntPlayer(
      userId: json['userId']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? '',
      avatar: json['avatar'] as String?,
      rank: (json['rank'] as num?)?.toInt() ?? 0,
      isMe: json['isMe'] == true,
      color: json['color'] is Map<String, dynamic>
          ? ColorHuntColor.fromJson(json['color'] as Map<String, dynamic>)
          : null,
      totalPoints: (json['totalPoints'] as num?)?.toInt() ?? 0,
      filledCount: (json['filledCount'] as num?)?.toInt() ?? 0,
      filledSlots: (json['filledSlots'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => (e as num).toInt())
          .toList(),
    );
  }
}

/// Metadaten eines einzelnen Foto-Feldes (ohne Bilddaten).
class ColorHuntEntry {
  const ColorHuntEntry({
    required this.id,
    required this.slotIndex,
    required this.colorMatchPercent,
    required this.points,
    this.capturedAt,
    required this.timezone,
    required this.hasPhoto,
  });

  final String id;
  final int slotIndex;
  final int colorMatchPercent;
  final int points;
  final DateTime? capturedAt;
  final String timezone;
  final bool hasPhoto;

  factory ColorHuntEntry.fromJson(Map<String, dynamic> json) {
    return ColorHuntEntry(
      id: json['id']?.toString() ?? '',
      slotIndex: (json['slotIndex'] as num?)?.toInt() ?? 0,
      colorMatchPercent: (json['colorMatchPercent'] as num?)?.toInt() ?? 0,
      points: (json['points'] as num?)?.toInt() ?? 0,
      capturedAt: json['capturedAt'] is String
          ? parseApiInstant(json['capturedAt'] as String)
          : null,
      timezone: json['timezone']?.toString() ?? 'UTC',
      hasPhoto: json['hasPhoto'] != false,
    );
  }
}

/// Zusammenfassung oder Detailansicht einer Color-Hunt-Runde.
class ColorHuntRound {
  const ColorHuntRound({
    required this.id,
    required this.title,
    required this.creatorId,
    required this.creatorDisplayName,
    required this.mode,
    required this.colorMode,
    this.sharedColor,
    required this.gridSize,
    required this.status,
    this.startsAt,
    this.endsAt,
    this.endedAt,
    required this.timezone,
    this.photosPurgedAt,
    this.photosDeleteAt,
    required this.joinedCount,
    this.myStatus,
    this.myColor,
    required this.myRerollUsed,
    required this.myPoints,
    required this.myFilledCount,
    required this.myFilledSlots,
    required this.playersPreview,
    this.myEntries = const <ColorHuntEntry>[],
    this.leaderboard = const <ColorHuntPlayer>[],
  });

  final String id;
  final String title;
  final String creatorId;
  final String creatorDisplayName;
  final String mode;
  final String colorMode;
  final ColorHuntColor? sharedColor;
  final int gridSize;
  final String status;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final DateTime? endedAt;
  final String timezone;
  final DateTime? photosPurgedAt;
  final DateTime? photosDeleteAt;
  final int joinedCount;
  final String? myStatus;
  final ColorHuntColor? myColor;
  final bool myRerollUsed;
  final int myPoints;
  final int myFilledCount;
  final List<int> myFilledSlots;
  final List<ColorHuntPlayer> playersPreview;
  final List<ColorHuntEntry> myEntries;
  final List<ColorHuntPlayer> leaderboard;

  bool get isEnded => status == 'ended';
  bool get isInvited => myStatus == 'invited';
  bool get isJoined => myStatus == 'joined';
  bool get isSolo => mode == 'solo';
  bool get photosPurged => photosPurgedAt != null;
  int get totalSlots => gridSize * gridSize;

  bool get canRerollColor =>
      !isEnded &&
      isJoined &&
      colorMode == 'individual' &&
      !myRerollUsed &&
      myFilledCount == 0;

  factory ColorHuntRound.fromJson(Map<String, dynamic> json) {
    return ColorHuntRound(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      creatorId: json['creatorId']?.toString() ?? '',
      creatorDisplayName: json['creatorDisplayName']?.toString() ?? '',
      mode: json['mode']?.toString() ?? 'private',
      colorMode: json['colorMode']?.toString() ?? 'individual',
      sharedColor: json['sharedColor'] is Map<String, dynamic>
          ? ColorHuntColor.fromJson(json['sharedColor'] as Map<String, dynamic>)
          : null,
      gridSize: (json['gridSize'] as num?)?.toInt() ?? 4,
      status: json['status']?.toString() ?? 'active',
      startsAt: json['startsAt'] is String
          ? parseApiInstant(json['startsAt'] as String)
          : null,
      endsAt: json['endsAt'] is String
          ? parseApiInstant(json['endsAt'] as String)
          : null,
      endedAt: json['endedAt'] is String
          ? parseApiInstant(json['endedAt'] as String)
          : null,
      timezone: json['timezone']?.toString() ?? 'UTC',
      photosPurgedAt: json['photosPurgedAt'] is String
          ? parseApiInstant(json['photosPurgedAt'] as String)
          : null,
      photosDeleteAt: json['photosDeleteAt'] is String
          ? parseApiInstant(json['photosDeleteAt'] as String)
          : null,
      joinedCount: (json['joinedCount'] as num?)?.toInt() ?? 0,
      myStatus: json['myStatus'] as String?,
      myColor: json['myColor'] is Map<String, dynamic>
          ? ColorHuntColor.fromJson(json['myColor'] as Map<String, dynamic>)
          : null,
      myRerollUsed: json['myRerollUsed'] == true,
      myPoints: (json['myPoints'] as num?)?.toInt() ?? 0,
      myFilledCount: (json['myFilledCount'] as num?)?.toInt() ?? 0,
      myFilledSlots:
          (json['myFilledSlots'] as List<dynamic>? ?? const <dynamic>[])
              .map((e) => (e as num).toInt())
              .toList(),
      playersPreview:
          (json['playersPreview'] as List<dynamic>? ?? const <dynamic>[])
              .map((e) => ColorHuntPlayer.fromJson(e as Map<String, dynamic>))
              .toList(),
      myEntries: (json['myEntries'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => ColorHuntEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      leaderboard: (json['leaderboard'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => ColorHuntPlayer.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Fremdes Board nach Rundenende.
class ColorHuntPlayerBoard {
  const ColorHuntPlayerBoard({
    required this.roundId,
    required this.gridSize,
    required this.status,
    this.photosPurgedAt,
    required this.player,
    required this.entries,
  });

  final String roundId;
  final int gridSize;
  final String status;
  final DateTime? photosPurgedAt;
  final ColorHuntPlayer player;
  final List<ColorHuntEntry> entries;

  bool get photosPurged => photosPurgedAt != null;

  factory ColorHuntPlayerBoard.fromJson(Map<String, dynamic> json) {
    final playerJson = json['player'] as Map<String, dynamic>? ?? const {};
    return ColorHuntPlayerBoard(
      roundId: json['roundId']?.toString() ?? '',
      gridSize: (json['gridSize'] as num?)?.toInt() ?? 4,
      status: json['status']?.toString() ?? 'ended',
      photosPurgedAt: json['photosPurgedAt'] is String
          ? parseApiInstant(json['photosPurgedAt'] as String)
          : null,
      player: ColorHuntPlayer.fromJson(playerJson),
      entries: (json['entries'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => ColorHuntEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Ergebnis des Foto-Uploads.
class ColorHuntUploadResult {
  const ColorHuntUploadResult({
    required this.entryId,
    required this.slotIndex,
    required this.colorMatchPercent,
    required this.points,
    required this.lowMatchWarning,
    required this.totalPoints,
  });

  final String entryId;
  final int slotIndex;
  final int colorMatchPercent;
  final int points;
  final bool lowMatchWarning;
  final int totalPoints;

  factory ColorHuntUploadResult.fromJson(Map<String, dynamic> json) {
    final score = json['boardScore'] as Map<String, dynamic>? ?? const {};
    return ColorHuntUploadResult(
      entryId: json['entryId']?.toString() ?? '',
      slotIndex: (json['slotIndex'] as num?)?.toInt() ?? 0,
      colorMatchPercent: (json['colorMatchPercent'] as num?)?.toInt() ?? 0,
      points: (json['points'] as num?)?.toInt() ?? 1,
      lowMatchWarning: json['lowMatchWarning'] == true,
      totalPoints: (score['totalPoints'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Geladenes Foto (Thumbnail oder Vollbild).
class ColorHuntPhotoData {
  const ColorHuntPhotoData({
    required this.entryId,
    required this.mimeType,
    required this.variant,
    required this.bytes,
  });

  final String entryId;
  final String mimeType;
  final String variant;
  final Uint8List bytes;
}

/// Ergebnis der lokalen Sofort-Farbprüfung vor dem Upload.
class ColorHuntLocalAnalysis {
  const ColorHuntLocalAnalysis({
    required this.matchPercent,
    required this.estimatedPoints,
    required this.isLowMatch,
  });

  final int matchPercent;
  final int estimatedPoints;
  final bool isLowMatch;
}
