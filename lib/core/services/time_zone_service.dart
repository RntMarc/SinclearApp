import 'dart:async' show unawaited;

import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Verwaltet die effektive IANA-Zeitzone des Nutzers.
///
/// Reihenfolge: gespeicherte Praeferenz (`UserPreferences.timezone`) vor
/// Geraetezeitzone vor UTC. Die tz-Datenbank wird einmalig in [init] geladen
/// und muss vor jeder Nutzung der Zeitzonen-Helfer bereitstehen.
class TimeZoneService {
  static const String fallback = 'UTC';

  /// Key, unter dem die effektive Zeitzone für das Hintergrund-Polling
  /// (Widget-Synchronisation) in `shared_preferences` abgelegt wird.
  static const String storedTimezoneKey = 'beyond.timezone';

  /// Key, unter dem die explizite Nutzerpräferenz (`UserPreferences.timezone`)
  /// lokal gecacht wird, damit der App-Start nicht auf `/user/preferences`
  /// warten muss.
  static const String storedPreferenceTimezoneKey =
      'beyond.preference_timezone';

  String _device = fallback;
  String _preference = '';
  bool _initialized = false;

  /// IANA-Zeitzone des Geraets (Fallback, wenn keine Praeferenz gesetzt ist).
  String get device => _device;

  /// Effektive Zeitzone fuer neue Eintraege und Anzeigen ohne Eintragszeitzone.
  String get effective => _preference.isNotEmpty ? _preference : _device;

  /// Laedt die Zeitzonen-Datenbank, liest eine gecachte Nutzerpraeferenz vor
  /// und ermittelt die Geraetezeitzone.
  Future<void> init() async {
    tzdata.initializeTimeZones();
    _initialized = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedPref = prefs.getString(storedPreferenceTimezoneKey);
      if (cachedPref != null && cachedPref.trim().isNotEmpty) {
        _preference = normalize(cachedPref);
      }
    } catch (_) {
      // Kein lokaler Cache verfuegbar (z. B. isolierter Test).
    }
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      _device = normalize(info.identifier);
    } catch (_) {
      _device = fallback;
    }
    unawaited(_persist());
  }

  /// Uebernimmt die gespeicherte Nutzerpraeferenz; null/leer bedeutet
  /// Geraetezeitzone.
  void setPreference(String? timezone) {
    _preference = timezone == null || timezone.trim().isEmpty
        ? ''
        : normalize(timezone);
    unawaited(_persist());
  }

  /// Persistiert die effektive Zeitzone sowie die explizite Nutzerpraeferenz,
  /// damit Hintergrund-Polling und Kaltstarts ohne Netzwerk-Wartezeit sofort
  /// die richtige Zeitzone kennen.
  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storedTimezoneKey, effective);
      if (_preference.isNotEmpty) {
        await prefs.setString(storedPreferenceTimezoneKey, _preference);
      } else {
        await prefs.remove(storedPreferenceTimezoneKey);
      }
    } catch (_) {
      // Persistenz ist ein Nice-to-have; das Polling faellt auf UTC zurueck.
    }
  }

  /// Liefert den kanonischen IANA-Namen oder [fallback].
  String normalize(String? name) {
    if (name == null || name.trim().isEmpty) return fallback;
    final candidate = name.trim();
    if (!_initialized) return candidate;
    try {
      return tz.getLocation(candidate).name;
    } catch (_) {
      return fallback;
    }
  }

  /// Alle auswaehlbaren IANA-Zeitzonen (sortiert).
  List<String> get availableZones {
    if (!_initialized) return const [fallback];
    final names = tz.timeZoneDatabase.locations.keys.toList()..sort();
    return names;
  }
}
