import 'package:material_ui/material_ui.dart';

/// Ein einzelner, serialisierbarer Anzeige-Datensatz eines Dashboard-Widgets.
abstract class DashboardRow {
  Map<String, dynamic> toJson();
}

/// Verhalten eines Widgets, wenn es keine Daten anzuzeigen hat.
enum WidgetEmptyState {
  /// Kompakte Leerkarte in voller Höhe – Layout springt nie.
  card,

  /// Nur im Bearbeitungsmodus sichtbar, im Normal-Modus ausgeblendet.
  hide,
}

/// Die im Dashboard verfügbaren Widget-Typen (Registry).
enum DashboardWidgetType {
  announcements(
    'Ankündigungen',
    Icons.campaign_rounded,
    'Mitteilungen der Administration.',
    emptyText: 'Keine Ankündigungen.',
    countFixed: 3,
    emptyDefault: WidgetEmptyState.hide,
    pinned: true,
  ),
  adminQueue(
    'Admin-Aufgaben',
    Icons.admin_panel_settings_rounded,
    'Offene Moderation und Einreichungen.',
    emptyText: 'Keine offene Admin-Arbeit.',
    countFixed: 2,
    emptyDefault: WidgetEmptyState.hide,
    pinned: true,
    adminOnly: true,
  ),
  recipes(
    'Neue Rezepte',
    Icons.restaurant_rounded,
    'Die neuesten Rezepte der Community.',
    emptyText: 'Noch keine Rezepte.',
    countDefault: 3,
    countMin: 2,
    countMax: 5,
    emptyDefault: WidgetEmptyState.hide,
  ),
  calendarAgenda(
    'Kommende Events',
    Icons.calendar_month_rounded,
    'Die nächsten Kalender-Events.',
    emptyText: 'Keine kommenden Events.',
    countDefault: 3,
    countMin: 1,
    countMax: 5,
    emptyDefault: WidgetEmptyState.hide,
  ),
  nextTrip(
    'Nächster Ausflug',
    Icons.flight_rounded,
    'Deine nächste Reise oder dein nächstes Event.',
    emptyText: 'Keine anstehenden Ausflüge.',
    countFixed: 1,
    emptyDefault: WidgetEmptyState.hide,
  ),
  forumPosts(
    'Neue Beiträge',
    Icons.forum_rounded,
    'Die neuesten Beiträge aus deinen Foren.',
    emptyText: 'Noch keine Beiträge.',
    countDefault: 3,
    countMin: 2,
    countMax: 5,
    emptyDefault: WidgetEmptyState.hide,
  ),
  openPayments(
    'Offene Zahlungen',
    Icons.payments_rounded,
    'Abos, die noch nicht bezahlt wurden.',
    emptyText: 'Keine offenen Zahlungen.',
    countFixed: 3,
    emptyDefault: WidgetEmptyState.hide,
  ),
  weather(
    'Wetter',
    Icons.wb_sunny_rounded,
    'Aktuelles Wetter für deinen gewählten Ort.',
    emptyText: 'Noch kein Ort gewählt.',
    countFixed: 1,
    emptyDefault: WidgetEmptyState.hide,
  ),
  minecraftPlayers(
    'Spieler online',
    Icons.sports_esports_rounded,
    'Wer ist gerade auf dem Minecraft-Server online?',
    emptyText: 'Noch kein Server gewählt.',
    countFixed: 1,
    emptyDefault: WidgetEmptyState.hide,
  ),
  deadlockStats(
    'Deadlock',
    Icons.military_tech_rounded,
    'Dein aktueller Rang, deine Form und das letzte Match.',
    emptyText: 'Kein Deadlock-Account verknüpft.',
    countFixed: 1,
    emptyDefault: WidgetEmptyState.hide,
  ),
  onFire(
    'On Fire',
    Icons.local_fire_department_rounded,
    'Deine aktuelle Flammen-Stufe und dein Tagesfortschritt.',
    emptyText: 'On Fire ist derzeit nicht aktiv.',
    countFixed: 1,
    emptyDefault: WidgetEmptyState.hide,
  ),
  licensePlateCapture(
    'Kennzeichen scannen',
    Icons.directions_car_rounded,
    'Schnellzugriff auf die Kamera zum Erfassen von Kennzeichen.',
    emptyText: 'Keine Kennzeichendaten verfügbar.',
    countFixed: 1,
    emptyDefault: WidgetEmptyState.card,
  );

  const DashboardWidgetType(
    this.title,
    this.icon,
    this.description, {
    required this.emptyText,
    this.countDefault,
    this.countMin,
    this.countMax,
    this.countFixed,
    required this.emptyDefault,
    this.pinned = false,
    this.adminOnly = false,
  }) : assert(
         countFixed != null ||
             (countDefault != null && countMin != null && countMax != null),
         'Entweder countFixed oder countDefault/countMin/countMax setzen',
       );

  final String title;
  final IconData icon;
  final String description;
  final String emptyText;
  final WidgetEmptyState emptyDefault;

  /// Gepinnte Widgets stehen immer an erster Stelle, lassen sich weder
  /// entfernen noch verschieben und tauchen nicht im Katalog auf.
  final bool pinned;

  /// Nur für Administratoren sichtbar; die View rendert sonst nichts.
  final bool adminOnly;

  /// Konfigurierbare Zeilenanzahl (nur gesetzt, wenn [countFixed] null ist).
  final int? countDefault;
  final int? countMin;
  final int? countMax;

  /// Feste Zeilenanzahl für Widgets ohne Nutzer-Konfiguration.
  final int? countFixed;

  bool get countConfigurable => countFixed == null;

  int initialCount() => countFixed ?? countDefault!;

  int clampCount(int value) => countFixed ?? value.clamp(countMin!, countMax!);
}

/// Konfiguration eines platzierten Widgets.
class DashboardWidgetConfig {
  final DashboardWidgetType type;
  final int count;
  final WidgetEmptyState emptyState;
  final String? selectedLocationId;
  final String? selectedServerId;

  const DashboardWidgetConfig({
    required this.type,
    required this.count,
    required this.emptyState,
    this.selectedLocationId,
    this.selectedServerId,
  });

  factory DashboardWidgetConfig.initial(DashboardWidgetType type) {
    return DashboardWidgetConfig(
      type: type,
      count: type.initialCount(),
      emptyState: type.emptyDefault,
    );
  }

  DashboardWidgetConfig copyWith({
    int? count,
    WidgetEmptyState? emptyState,
    String? selectedLocationId,
    String? selectedServerId,
    bool clearLocationId = false,
    bool clearServerId = false,
  }) {
    return DashboardWidgetConfig(
      type: type,
      count: type.clampCount(count ?? this.count),
      emptyState: emptyState ?? this.emptyState,
      selectedLocationId: clearLocationId
          ? null
          : (selectedLocationId ?? this.selectedLocationId),
      selectedServerId: clearServerId
          ? null
          : (selectedServerId ?? this.selectedServerId),
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'count': count,
    'emptyState': emptyState.name,
    if (selectedLocationId != null) 'selectedLocationId': selectedLocationId,
    if (selectedServerId != null) 'selectedServerId': selectedServerId,
  };
}

/// Das komplette Dashboard-Layout: Reihenfolge der platzierten Widgets.
class DashboardLayout {
  final List<DashboardWidgetConfig> widgets;

  const DashboardLayout({required this.widgets});

  /// Setzt alle gepinnten Widgets (in Registry-Reihenfolge) an den Anfang und
  /// entfernt doppelte Einträge.
  static List<DashboardWidgetConfig> normalize(
    List<DashboardWidgetConfig> widgets,
  ) {
    final seen = <DashboardWidgetType>{};
    final pinned = <DashboardWidgetConfig>[];
    final rest = <DashboardWidgetConfig>[];

    for (final type in DashboardWidgetType.values) {
      if (!type.pinned) continue;
      DashboardWidgetConfig? existing;
      for (final config in widgets) {
        if (config.type == type) {
          existing = config;
          break;
        }
      }
      pinned.add(existing ?? DashboardWidgetConfig.initial(type));
      seen.add(type);
    }

    for (final config in widgets) {
      if (seen.contains(config.type)) continue;
      seen.add(config.type);
      rest.add(config);
    }

    return [...pinned, ...rest];
  }

  /// Standardlayout in fester Startreihenfolge.
  /// Weather und Recipes sind absichtlich ausgeblendet – nur im Katalog
  /// verfügbar, damit Nutzer sie bei Bedarf selbst hinzufügen können.
  static DashboardLayout get defaults {
    return DashboardLayout(
      widgets: normalize([
        DashboardWidgetConfig.initial(DashboardWidgetType.openPayments),
        DashboardWidgetConfig.initial(DashboardWidgetType.nextTrip),
        DashboardWidgetConfig.initial(DashboardWidgetType.calendarAgenda),
        DashboardWidgetConfig.initial(DashboardWidgetType.forumPosts),
      ]),
    );
  }

  factory DashboardLayout.fromJson(Map<String, dynamic> json) {
    final widgets = <DashboardWidgetConfig>[];
    for (final raw in (json['widgets'] as List? ?? const [])) {
      final map = raw as Map<String, dynamic>;
      final type = DashboardWidgetType.values.asNameMap()[map['type']];
      if (type == null) continue;
      if (widgets.any((config) => config.type == type)) continue;
      final count = (map['count'] as num?)?.toInt();
      final emptyState =
          WidgetEmptyState.values.asNameMap()[map['emptyState']] ??
          type.emptyDefault;
      widgets.add(
        DashboardWidgetConfig(
          type: type,
          count: type.clampCount(count ?? type.initialCount()),
          emptyState: emptyState,
          selectedLocationId: map['selectedLocationId'] as String?,
          selectedServerId: map['selectedServerId'] as String?,
        ),
      );
    }
    return DashboardLayout(widgets: normalize(widgets));
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'widgets': [for (final config in widgets) config.toJson()],
  };
}
