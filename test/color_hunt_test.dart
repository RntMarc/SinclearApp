import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/core/config/notification_config.dart';
import 'package:sinclear_beyond/features/color_hunt/models/color_hunt_models.dart';
import 'package:sinclear_beyond/features/color_hunt/services/color_hunt_color_analyzer.dart';
import 'package:sinclear_beyond/features/notifications/models/notification_item.dart';

void main() {
  group('ColorHuntColorAnalyzer', () {
    test('matches expected RGB colors and rejects gray', () {
      expect(
        ColorHuntColorAnalyzer.rgbMatchesColor(37, 99, 235, 'blue'),
        isTrue,
      );
      expect(
        ColorHuntColorAnalyzer.rgbMatchesColor(239, 68, 68, 'blue'),
        isFalse,
      );
      expect(
        ColorHuntColorAnalyzer.rgbMatchesColor(239, 68, 68, 'red'),
        isTrue,
      );
      expect(
        ColorHuntColorAnalyzer.rgbMatchesColor(34, 197, 94, 'green'),
        isTrue,
      );
      expect(
        ColorHuntColorAnalyzer.rgbMatchesColor(128, 128, 128, 'blue'),
        isFalse,
      );
    });

    test('maps match percent to 1..10 soft-check points', () {
      expect(ColorHuntColorAnalyzer.pointsForMatchPercent(0), 1);
      expect(ColorHuntColorAnalyzer.pointsForMatchPercent(5), 2);
      expect(ColorHuntColorAnalyzer.pointsForMatchPercent(18), 5);
      expect(ColorHuntColorAnalyzer.pointsForMatchPercent(40), 8);
      expect(ColorHuntColorAnalyzer.pointsForMatchPercent(55), 10);
      expect(ColorHuntColorAnalyzer.pointsForMatchPercent(100), 10);
    });
  });

  group('ColorHuntRound model', () {
    test('parses round and computes reroll eligibility', () {
      final round = ColorHuntRound.fromJson(<String, dynamic>{
        'id': 'round-1',
        'title': 'City Tour',
        'creatorId': 'u1',
        'creatorDisplayName': 'Marc',
        'mode': 'private',
        'colorMode': 'individual',
        'gridSize': 4,
        'status': 'active',
        'timezone': 'Europe/Berlin',
        'joinedCount': 2,
        'myStatus': 'joined',
        'myColor': <String, dynamic>{
          'key': 'blue',
          'name': 'Kobaltblau',
          'hex': '#2563EB',
        },
        'myRerollUsed': false,
        'myPoints': 0,
        'myFilledCount': 0,
        'myFilledSlots': <int>[],
        'playersPreview': <dynamic>[],
      });

      expect(round.totalSlots, 16);
      expect(round.canRerollColor, isTrue);
      expect(round.isEnded, isFalse);
    });
  });

  group('Color Hunt notifications', () {
    test('resolves deep link routes for invite and ended', () {
      const relations = <NotificationRelation>[
        NotificationRelation(
          relation: 'color_hunt_round',
          object: 'ColorHuntRound',
          identifier: 'r-123',
        ),
      ];

      expect(
        NotificationTypeLabel.route('color_hunt_invite', relations),
        '/arcade/color-hunt/r-123',
      );
      expect(
        NotificationTypeLabel.route('color_hunt_ended', relations),
        '/arcade/color-hunt/r-123',
      );
      expect(
        NotificationTypeLabel.route('color_hunt_ended', const []),
        '/arcade/color-hunt',
      );
    });
  });
}
