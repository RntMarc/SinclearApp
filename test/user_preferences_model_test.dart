import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/features/user/models/user_preferences_model.dart';

Map<String, dynamic> preferencesJson({Object? minecraftChatEnabled}) {
  final json = <String, dynamic>{
    'id': 'pref-1',
    'userId': 'user-1',
    'createdAt': '2026-12-19 12:00:00',
    'updatedAt': '2026-12-19 12:00:00',
  };
  if (minecraftChatEnabled != null) {
    json['minecraftChatEnabled'] = minecraftChatEnabled;
  }
  return json;
}

void main() {
  group('UserPreferences.minecraftChatEnabled', () {
    test('defaults to enabled when the field is missing', () {
      final preferences = UserPreferences.fromJson(preferencesJson());
      expect(preferences.minecraftChatEnabled, isTrue);
    });

    test('parses explicit false and numeric API values', () {
      expect(
        UserPreferences.fromJson(
          preferencesJson(minecraftChatEnabled: false),
        ).minecraftChatEnabled,
        isFalse,
      );
      expect(
        UserPreferences.fromJson(
          preferencesJson(minecraftChatEnabled: 0),
        ).minecraftChatEnabled,
        isFalse,
      );
      expect(
        UserPreferences.fromJson(
          preferencesJson(minecraftChatEnabled: 1),
        ).minecraftChatEnabled,
        isTrue,
      );
    });

    test('serializes only the opt-out value', () {
      final enabled = UserPreferences.fromJson(preferencesJson());
      expect(enabled.toJson().containsKey('minecraftChatEnabled'), isFalse);

      final disabled = UserPreferences.fromJson(
        preferencesJson(minecraftChatEnabled: false),
      );
      expect(disabled.toJson()['minecraftChatEnabled'], isFalse);
    });
  });
}
