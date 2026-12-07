import '../../../core/utils/date_utils.dart';

/// Schweregrad einer Ankündigung; steuert Farbe und Icon im Dashboard.
enum AnnouncementSeverity {
  info,
  warning,
  critical;

  static AnnouncementSeverity fromApi(String? value) {
    return switch (value) {
      'warning' => AnnouncementSeverity.warning,
      'critical' => AnnouncementSeverity.critical,
      _ => AnnouncementSeverity.info,
    };
  }
}

/// Anzeige-Status einer Ankündigung (nur Admin-Sicht).
enum AnnouncementState {
  active,
  scheduled,
  expired,
  inactive;

  static AnnouncementState fromApi(String? value) {
    return switch (value) {
      'active' => AnnouncementState.active,
      'scheduled' => AnnouncementState.scheduled,
      'expired' => AnnouncementState.expired,
      _ => AnnouncementState.inactive,
    };
  }

  String get label => switch (this) {
    AnnouncementState.active => 'Aktiv',
    AnnouncementState.scheduled => 'Geplant',
    AnnouncementState.expired => 'Abgelaufen',
    AnnouncementState.inactive => 'Inaktiv',
  };
}

/// Eine Admin-Ankündigung aus `GET /announcements`.
///
/// Der Client rendert die öffentlichen Meldungen im Dashboard; verwaltet
/// werden sie im Admin-Bereich (`/admin-api/announcements`).
/// `validFrom`/`validUntil` sind UTC-Instants; die API liefert am
/// Lese-Endpoint bereits nur aktuell gültige Meldungen.
class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.text,
    this.severity = AnnouncementSeverity.info,
    this.linkUrl,
    this.linkLabel,
    this.validFrom,
    this.validUntil,
    this.isActive = true,
    this.state = AnnouncementState.active,
    this.notifiedAt,
  });

  final String id;
  final String title;
  final String text;
  final AnnouncementSeverity severity;
  final String? linkUrl;
  final String? linkLabel;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final bool isActive;
  final AnnouncementState state;

  /// Zeitpunkt der Notification-Zustellung; `null` = ausstehend oder
  /// dauerhaft unterdrückt (nur Admin-Sicht).
  final DateTime? notifiedAt;

  factory Announcement.fromJson(Map<String, dynamic> json) {
    return Announcement(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      text: json['text'] as String? ?? '',
      severity: AnnouncementSeverity.fromApi(json['severity'] as String?),
      linkUrl: _nonEmpty(json['linkUrl'] as String?),
      linkLabel: _nonEmpty(json['linkLabel'] as String?),
      validFrom: _parseInstant(json['validFrom'] as String?),
      validUntil: _parseInstant(json['validUntil'] as String?),
      isActive: json['isActive'] != false,
      state: AnnouncementState.fromApi(json['state'] as String?),
      notifiedAt: _parseInstant(json['notifiedAt'] as String?),
    );
  }

  /// Ob die Meldung zum Zeitpunkt [now] sichtbar sein darf.
  ///
  /// Die API filtert bereits serverseitig; der Check schützt nur vor
  /// zwischengespeicherten oder leicht veralteten Antworten.
  bool isVisibleAt(DateTime now) {
    if (validFrom != null && now.isBefore(validFrom!)) return false;
    if (validUntil != null && !now.isBefore(validUntil!)) return false;
    return true;
  }

  /// Ob [linkUrl] eine interne App-Route ist (sonst externe HTTPS-URL).
  bool get hasInternalLink => linkUrl?.startsWith('/') ?? false;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'text': text,
    'severity': severity.name,
    if (linkUrl != null) 'linkUrl': linkUrl,
    if (linkLabel != null) 'linkLabel': linkLabel,
    if (validFrom != null) 'validFrom': validFrom!.toUtc().toIso8601String(),
    if (validUntil != null) 'validUntil': validUntil!.toUtc().toIso8601String(),
  };

  static String? _nonEmpty(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  static DateTime? _parseInstant(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    try {
      return parseApiInstant(value);
    } catch (_) {
      return null;
    }
  }
}
