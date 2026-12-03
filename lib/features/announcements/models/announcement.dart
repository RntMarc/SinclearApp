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

/// Eine Admin-Ankündigung aus `GET /announcements`.
///
/// Der Client rendert nur; verwaltet wird ausschließlich im Admin-Bereich der
/// API. `validFrom`/`validUntil` sind UTC-Instants; die API liefert bereits
/// nur aktuell gültige Meldungen.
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
  });

  final String id;
  final String title;
  final String text;
  final AnnouncementSeverity severity;
  final String? linkUrl;
  final String? linkLabel;
  final DateTime? validFrom;
  final DateTime? validUntil;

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
