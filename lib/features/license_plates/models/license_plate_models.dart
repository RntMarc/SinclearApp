import 'dart:convert';
import 'dart:typed_data';

/// GPS-Genauigkeitsstufe für den Kennzeichensammler.
enum LicensePlateGpsMode {
  none('none', 'Aus'),
  approx('approx', 'Vergröbert (~1 km)'),
  exact('exact', 'Exakt');

  const LicensePlateGpsMode(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static LicensePlateGpsMode fromApi(Object? value) => switch (value) {
    'none' => LicensePlateGpsMode.none,
    'exact' => LicensePlateGpsMode.exact,
    _ => LicensePlateGpsMode.approx,
  };
}

/// Sichtbarkeit von GPS-Koordinaten anderer Nutzer.
enum LicensePlateGpsVisibility {
  private('private', 'Nur ich'),
  closeFriends('close_friends', 'Enge Freunde'),
  all('all', 'Alle');

  const LicensePlateGpsVisibility(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static LicensePlateGpsVisibility fromApi(Object? value) => switch (value) {
    'private' => LicensePlateGpsVisibility.private,
    'close_friends' => LicensePlateGpsVisibility.closeFriends,
    _ => LicensePlateGpsVisibility.all,
  };
}

/// Kategorie eines Kennzeichens im Katalog.
enum LicensePlateCategory {
  regular('regular', 'Regulär'),
  altkennzeichen('altkennzeichen', 'Altkennzeichen'),
  special('special', 'Behörden');

  const LicensePlateCategory(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static LicensePlateCategory fromApi(Object? value) => switch (value) {
    'altkennzeichen' => LicensePlateCategory.altkennzeichen,
    'special' => LicensePlateCategory.special,
    _ => LicensePlateCategory.regular,
  };
}

/// Anzeigemodus für reguläre Kennzeichen mit abweichendem Ortsnamen.
enum LicensePlateDisplayMode {
  districtFirst('district_first', 'Kreis zuerst'),
  originFirst('origin_first', 'Ort zuerst');

  const LicensePlateDisplayMode(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static LicensePlateDisplayMode fromApi(Object? value) => switch (value) {
    'origin_first' => LicensePlateDisplayMode.originFirst,
    _ => LicensePlateDisplayMode.districtFirst,
  };
}

/// Benachrichtigungsmodus für den Kennzeichensammler (Default: `disabled`).
enum LicensePlateNotificationMode {
  disabled('disabled', 'Aus'),
  instant('instant', 'Sofort'),
  dailyDigest('daily_digest', 'Tageszusammenfassung');

  const LicensePlateNotificationMode(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static LicensePlateNotificationMode fromApi(Object? value) => switch (value) {
    'instant' => LicensePlateNotificationMode.instant,
    'daily_digest' => LicensePlateNotificationMode.dailyDigest,
    _ => LicensePlateNotificationMode.disabled,
  };
}

/// Standard-Starttab beim Öffnen des Kennzeichensammlers.
enum LicensePlateDefaultTab {
  overview('overview', 'Übersicht', 0),
  collection('collection', 'Sammlung', 1),
  map('map', 'Karte', 2),
  leaderboard('leaderboard', 'Rangliste', 3);

  const LicensePlateDefaultTab(this.apiValue, this.label, this.tabIndex);

  final String apiValue;
  final String label;
  final int tabIndex;

  static LicensePlateDefaultTab fromApi(Object? value) => switch (value) {
    'collection' => LicensePlateDefaultTab.collection,
    'map' => LicensePlateDefaultTab.map,
    'leaderboard' => LicensePlateDefaultTab.leaderboard,
    _ => LicensePlateDefaultTab.overview,
  };
}

/// Standard-Ansicht im Sammlung-Tab (`Alle | Bundesländer | Community`).
enum LicensePlateDefaultCollectionView {
  all('all', 'Alle', 0),
  subdivisions('subdivisions', 'Bundesländer', 1),
  community('community', 'Community', 2);

  const LicensePlateDefaultCollectionView(
    this.apiValue,
    this.label,
    this.viewIndex,
  );

  final String apiValue;
  final String label;
  final int viewIndex;

  static LicensePlateDefaultCollectionView fromApi(Object? value) =>
      switch (value) {
        'subdivisions' => LicensePlateDefaultCollectionView.subdivisions,
        'community' => LicensePlateDefaultCollectionView.community,
        _ => LicensePlateDefaultCollectionView.all,
      };
}

/// Seltenheitsstufe auf Basis des KBA-Fahrzeugbestands (FZ 1.1, Stand 2024)
/// je Zulassungsbezirk.
enum LicensePlateRarity {
  veryRare('very_rare', 'Sehr selten', '< 60.000 Kfz'),
  rare('rare', 'Selten', '60.000 – 119.999 Kfz'),
  uncommon('uncommon', 'Mittel', '120.000 – 199.999 Kfz'),
  common('common', 'Häufig', '200.000 – 349.999 Kfz'),
  veryCommon('very_common', 'Sehr häufig', '≥ 350.000 Kfz'),
  unknown('unknown', 'Sonder / Unbekannt', 'Kein Bezirkswert');

  const LicensePlateRarity(this.apiValue, this.label, this.rangeLabel);

  final String apiValue;
  final String label;
  final String rangeLabel;

  static LicensePlateRarity fromApi(Object? value) => switch (value) {
    'very_rare' => LicensePlateRarity.veryRare,
    'rare' => LicensePlateRarity.rare,
    'uncommon' => LicensePlateRarity.uncommon,
    'common' => LicensePlateRarity.common,
    'very_common' => LicensePlateRarity.veryCommon,
    _ => LicensePlateRarity.unknown,
  };

  static LicensePlateRarity fromVehicleCount(int? count) {
    if (count == null) return LicensePlateRarity.unknown;
    if (count < 60000) return LicensePlateRarity.veryRare;
    if (count < 120000) return LicensePlateRarity.rare;
    if (count < 200000) return LicensePlateRarity.uncommon;
    if (count < 350000) return LicensePlateRarity.common;
    return LicensePlateRarity.veryCommon;
  }
}

/// Formatiert eine Kfz-Bestandszahl kompakt auf Deutsch (z. B. `23.788 Kfz`).
String formatVehicleCount(int? count) {
  if (count == null) return '—';
  if (count >= 1000000) {
    final mio = (count / 1000000).toStringAsFixed(2).replaceAll('.', ',');
    return '$mio Mio. Kfz';
  }
  final s = count.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final posFromEnd = s.length - i;
    if (i > 0 && posFromEnd % 3 == 0) {
      buf.write('.');
    }
    buf.write(s[i]);
  }
  buf.write(' Kfz');
  return buf.toString();
}

/// Einheitliche Anzeige-Logik für Haupttitel und minimale Unterzeile:
/// - Altkennzeichen (z. B. CAS): Haupttitel = eigentlicher Ortsname
///   („Castrop-Rauxel“), Unterzeile = „Kreis Recklinghausen · NRW“.
/// - Regulär mit abweichendem Ortsnamen (z. B. AA): je nach [displayMode]
///   entweder offizieller Kreisname („Ostalbkreis“) oder Ort („Aalen“) groß.
/// - Sonstige / Behörden: Haupttitel = regionName, Unterzeile = Bundesland · Kategorie.
String formatPlateDisplayTitle({
  required String regionName,
  required String? originName,
  required LicensePlateCategory category,
  LicensePlateDisplayMode displayMode = LicensePlateDisplayMode.districtFirst,
}) {
  final origin = originName?.trim();
  if (origin != null && origin.isNotEmpty) {
    if (category == LicensePlateCategory.altkennzeichen) {
      return origin;
    }
    if (category == LicensePlateCategory.regular &&
        displayMode == LicensePlateDisplayMode.originFirst) {
      return origin;
    }
  }
  return regionName;
}

String formatPlateDisplaySubtitle({
  required String regionName,
  required String? originName,
  required String subdivision,
  required LicensePlateCategory category,
  LicensePlateDisplayMode displayMode = LicensePlateDisplayMode.districtFirst,
}) {
  final origin = originName?.trim();
  if (origin != null && origin.isNotEmpty) {
    if (category == LicensePlateCategory.altkennzeichen) {
      return '$regionName · $subdivision';
    }
    if (category == LicensePlateCategory.regular) {
      return displayMode == LicensePlateDisplayMode.originFirst
          ? '$regionName · $subdivision'
          : '$origin · $subdivision';
    }
  }
  return '$subdivision · ${category.label}';
}

/// Land im Kennzeichensammler inkl. Fortschrittszählern.
class LicensePlateCountry {
  const LicensePlateCountry({
    required this.code,
    required this.name,
    required this.totalPlates,
    required this.myCaughtCount,
    required this.communityCaughtCount,
  });

  final String code;
  final String name;
  final int totalPlates;
  final int myCaughtCount;
  final int communityCaughtCount;

  factory LicensePlateCountry.fromJson(Map<String, dynamic> json) {
    return LicensePlateCountry(
      code: json['code'] as String,
      name: json['name'] as String,
      totalPlates: (json['totalPlates'] as num?)?.toInt() ?? 0,
      myCaughtCount: (json['myCaughtCount'] as num?)?.toInt() ?? 0,
      communityCaughtCount:
          (json['communityCaughtCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Kompakter Katalogeintrag (ohne Beweisfoto).
class LicensePlateCatalogItem {
  const LicensePlateCatalogItem({
    required this.id,
    required this.countryCode,
    required this.code,
    required this.regionName,
    this.originName,
    required this.subdivision,
    required this.category,
    this.registeredVehicles,
    this.registeredVehiclesYear,
    this.myCatchId,
    this.myCaughtAt,
    required this.communityFinderCount,
  });

  final String id;
  final String countryCode;
  final String code;
  final String regionName;
  final String? originName;
  final String subdivision;
  final LicensePlateCategory category;
  final int? registeredVehicles;
  final int? registeredVehiclesYear;
  final String? myCatchId;
  final String? myCaughtAt;
  final int communityFinderCount;

  LicensePlateRarity get rarity =>
      LicensePlateRarity.fromVehicleCount(registeredVehicles);

  bool get isCaughtByMe => myCatchId != null;
  bool get isCaughtByCommunity => communityFinderCount > 0;

  /// Primärer Anzeigename (bei Altkennzeichen der eigentliche Ortsname).
  String get displayTitle => titleFor(LicensePlateDisplayMode.districtFirst);

  String titleFor(LicensePlateDisplayMode mode) => formatPlateDisplayTitle(
    regionName: regionName,
    originName: originName,
    category: category,
    displayMode: mode,
  );

  /// Minimale Kontext-Unterzeile (heutiger Kreis bzw. namensgebender Ort + Land).
  String get displaySubtitle =>
      subtitleFor(LicensePlateDisplayMode.districtFirst);

  String subtitleFor(LicensePlateDisplayMode mode) =>
      formatPlateDisplaySubtitle(
        regionName: regionName,
        originName: originName,
        subdivision: subdivision,
        category: category,
        displayMode: mode,
      );

  factory LicensePlateCatalogItem.fromJson(Map<String, dynamic> json) {
    final originRaw = json['originName'] as String?;
    return LicensePlateCatalogItem(
      id: json['id'] as String,
      countryCode: json['countryCode'] as String,
      code: json['code'] as String,
      regionName: json['regionName'] as String,
      originName: originRaw != null && originRaw.trim().isNotEmpty
          ? originRaw.trim()
          : null,
      subdivision: json['subdivision'] as String,
      category: LicensePlateCategory.fromApi(json['category']),
      registeredVehicles: (json['registeredVehicles'] as num?)?.toInt(),
      registeredVehiclesYear: (json['registeredVehiclesYear'] as num?)?.toInt(),
      myCatchId: json['myCatchId'] as String?,
      myCaughtAt: json['myCaughtAt'] as String?,
      communityFinderCount:
          (json['communityFinderCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Katalog-Antwort inkl. Bundesländer-/Regionsliste für Filter.
class LicensePlateCatalogResponse {
  const LicensePlateCatalogResponse({
    required this.items,
    required this.subdivisions,
  });

  final List<LicensePlateCatalogItem> items;
  final List<String> subdivisions;
}

/// Kompakter Nutzerbezug für Finder und Karten-Pins.
class LicensePlateUser {
  const LicensePlateUser({
    required this.id,
    required this.displayName,
    this.image,
  });

  final String id;
  final String displayName;
  final String? image;

  factory LicensePlateUser.fromJson(Map<String, dynamic> json) {
    return LicensePlateUser(
      id: json['id'] as String,
      displayName: json['displayName'] as String? ?? '',
      image: json['image'] as String?,
    );
  }
}

/// Ein einzelner Fund in der Detailansicht (ohne Foto).
class LicensePlateFinder {
  const LicensePlateFinder({
    required this.catchId,
    required this.user,
    required this.caughtAt,
    required this.timezone,
    this.latitude,
    this.longitude,
    required this.gpsPrecision,
    required this.isOwn,
  });

  final String catchId;
  final LicensePlateUser user;
  final String caughtAt;
  final String timezone;
  final double? latitude;
  final double? longitude;
  final LicensePlateGpsMode gpsPrecision;
  final bool isOwn;

  bool get hasCoordinates =>
      latitude != null &&
      longitude != null &&
      gpsPrecision != LicensePlateGpsMode.none;

  factory LicensePlateFinder.fromJson(Map<String, dynamic> json) {
    return LicensePlateFinder(
      catchId: json['catchId'] as String,
      user: LicensePlateUser.fromJson(json['user'] as Map<String, dynamic>),
      caughtAt: json['caughtAt'] as String,
      timezone: json['timezone'] as String? ?? 'Europe/Berlin',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      gpsPrecision: LicensePlateGpsMode.fromApi(json['gpsPrecision']),
      isOwn: json['isOwn'] as bool? ?? false,
    );
  }
}

/// Stammdaten eines Kennzeichens in der Detailansicht.
class LicensePlateMeta {
  const LicensePlateMeta({
    required this.id,
    required this.countryCode,
    required this.code,
    required this.regionName,
    this.originName,
    required this.subdivision,
    required this.category,
    this.registeredVehicles,
    this.registeredVehiclesYear,
  });

  final String id;
  final String countryCode;
  final String code;
  final String regionName;
  final String? originName;
  final String subdivision;
  final LicensePlateCategory category;
  final int? registeredVehicles;
  final int? registeredVehiclesYear;

  LicensePlateRarity get rarity =>
      LicensePlateRarity.fromVehicleCount(registeredVehicles);

  String get displayTitle => titleFor(LicensePlateDisplayMode.districtFirst);

  String titleFor(LicensePlateDisplayMode mode) => formatPlateDisplayTitle(
    regionName: regionName,
    originName: originName,
    category: category,
    displayMode: mode,
  );

  String get displaySubtitle =>
      subtitleFor(LicensePlateDisplayMode.districtFirst);

  String subtitleFor(LicensePlateDisplayMode mode) =>
      formatPlateDisplaySubtitle(
        regionName: regionName,
        originName: originName,
        subdivision: subdivision,
        category: category,
        displayMode: mode,
      );

  factory LicensePlateMeta.fromJson(Map<String, dynamic> json) {
    final originRaw = json['originName'] as String?;
    return LicensePlateMeta(
      id: json['id'] as String,
      countryCode: json['countryCode'] as String,
      code: json['code'] as String,
      regionName: json['regionName'] as String,
      originName: originRaw != null && originRaw.trim().isNotEmpty
          ? originRaw.trim()
          : null,
      subdivision: json['subdivision'] as String,
      category: LicensePlateCategory.fromApi(json['category']),
      registeredVehicles: (json['registeredVehicles'] as num?)?.toInt(),
      registeredVehiclesYear: (json['registeredVehiclesYear'] as num?)?.toInt(),
    );
  }
}

/// Vollständige Detailansicht eines Kennzeichens inkl. Finder-Liste.
class LicensePlateDetail {
  const LicensePlateDetail({
    required this.plate,
    this.myCatch,
    required this.finders,
  });

  final LicensePlateMeta plate;
  final LicensePlateFinder? myCatch;
  final List<LicensePlateFinder> finders;

  factory LicensePlateDetail.fromJson(Map<String, dynamic> json) {
    final myCatchRaw = json['myCatch'];
    final findersRaw = json['finders'] as List<dynamic>? ?? const <dynamic>[];
    return LicensePlateDetail(
      plate: LicensePlateMeta.fromJson(json['plate'] as Map<String, dynamic>),
      myCatch: myCatchRaw is Map<String, dynamic>
          ? LicensePlateFinder.fromJson(myCatchRaw)
          : null,
      finders: findersRaw
          .map((e) => LicensePlateFinder.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// On-demand geladenes Beweisfoto.
class LicensePlateCatchPhoto {
  const LicensePlateCatchPhoto({
    required this.bytes,
    required this.mimeType,
    required this.width,
    required this.height,
    required this.sizeBytes,
  });

  final Uint8List bytes;
  final String mimeType;
  final int width;
  final int height;
  final int sizeBytes;

  factory LicensePlateCatchPhoto.fromJson(Map<String, dynamic> json) {
    return LicensePlateCatchPhoto(
      bytes: base64Decode(json['image'] as String),
      mimeType: json['mimeType'] as String? ?? 'image/jpeg',
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Pin auf der Fund-Karte.
class LicensePlateMapPin {
  const LicensePlateMapPin({
    required this.catchId,
    required this.plateId,
    required this.countryCode,
    required this.code,
    required this.regionName,
    this.originName,
    required this.subdivision,
    required this.category,
    required this.user,
    required this.caughtAt,
    required this.timezone,
    required this.latitude,
    required this.longitude,
    required this.gpsPrecision,
    required this.isOwn,
  });

  final String catchId;
  final String plateId;
  final String countryCode;
  final String code;
  final String regionName;
  final String? originName;
  final String subdivision;
  final LicensePlateCategory category;
  final LicensePlateUser user;
  final String caughtAt;
  final String timezone;
  final double latitude;
  final double longitude;
  final LicensePlateGpsMode gpsPrecision;
  final bool isOwn;

  String get displayTitle => formatPlateDisplayTitle(
    regionName: regionName,
    originName: originName,
    category: category,
  );

  String get displaySubtitle => formatPlateDisplaySubtitle(
    regionName: regionName,
    originName: originName,
    subdivision: subdivision,
    category: category,
  );

  factory LicensePlateMapPin.fromJson(Map<String, dynamic> json) {
    final originRaw = json['originName'] as String?;
    return LicensePlateMapPin(
      catchId: json['catchId'] as String,
      plateId: json['plateId'] as String,
      countryCode: json['countryCode'] as String,
      code: json['code'] as String,
      regionName: json['regionName'] as String,
      originName: originRaw != null && originRaw.trim().isNotEmpty
          ? originRaw.trim()
          : null,
      subdivision: json['subdivision'] as String,
      category: LicensePlateCategory.fromApi(json['category']),
      user: LicensePlateUser.fromJson(json['user'] as Map<String, dynamic>),
      caughtAt: json['caughtAt'] as String,
      timezone: json['timezone'] as String? ?? 'Europe/Berlin',
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      gpsPrecision: LicensePlateGpsMode.fromApi(json['gpsPrecision']),
      isOwn: json['isOwn'] as bool? ?? false,
    );
  }
}

/// Eintrag der Kennzeichensammler-Rangliste.
class LicensePlateLeaderboardEntry {
  const LicensePlateLeaderboardEntry({
    required this.rank,
    required this.userId,
    required this.name,
    this.image,
    required this.score,
    this.reachedAt,
  });

  final int rank;
  final String userId;
  final String name;
  final String? image;
  final int score;
  final String? reachedAt;

  factory LicensePlateLeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LicensePlateLeaderboardEntry(
      rank: (json['rank'] as num).toInt(),
      userId: json['userId'] as String,
      name: json['name'] as String? ?? '',
      image: json['image'] as String?,
      score: (json['score'] as num).toInt(),
      reachedAt: json['reachedAt'] as String?,
    );
  }
}

/// Paginierte Ranglisten-Antwort.
class LicensePlateLeaderboard {
  const LicensePlateLeaderboard({
    required this.entries,
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
    required this.country,
    this.meRank,
    this.meUserId,
    this.meScore,
  });

  final List<LicensePlateLeaderboardEntry> entries;
  final int page;
  final int limit;
  final int total;
  final int totalPages;
  final String country;
  final int? meRank;
  final String? meUserId;
  final int? meScore;

  factory LicensePlateLeaderboard.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as List<dynamic>? ?? const <dynamic>[];
    final meta =
        json['meta'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final me = json['me'] as Map<String, dynamic>?;
    return LicensePlateLeaderboard(
      entries: data
          .map(
            (e) => LicensePlateLeaderboardEntry.fromJson(
              e as Map<String, dynamic>,
            ),
          )
          .toList(),
      page: (meta['page'] as num?)?.toInt() ?? 1,
      limit: (meta['limit'] as num?)?.toInt() ?? 20,
      total: (meta['total'] as num?)?.toInt() ?? 0,
      totalPages: (meta['totalPages'] as num?)?.toInt() ?? 0,
      country: meta['country'] as String? ?? 'DE',
      meRank: (me?['rank'] as num?)?.toInt(),
      meUserId: me?['userId'] as String?,
      meScore: (me?['score'] as num?)?.toInt(),
    );
  }
}

/// Persönliche Kennzeichensammler-Einstellungen.
class LicensePlateSettings {
  const LicensePlateSettings({
    required this.gpsMode,
    required this.gpsVisibility,
    required this.onboardingCompleted,
    this.displayMode = LicensePlateDisplayMode.districtFirst,
    this.notificationMode = LicensePlateNotificationMode.disabled,
    this.defaultTab = LicensePlateDefaultTab.overview,
    this.defaultCollectionView = LicensePlateDefaultCollectionView.all,
    this.notificationOnboardingCompleted = false,
    this.ocrAvailable = false,
  });

  final LicensePlateGpsMode gpsMode;
  final LicensePlateGpsVisibility gpsVisibility;
  final bool onboardingCompleted;
  final LicensePlateDisplayMode displayMode;
  final LicensePlateNotificationMode notificationMode;
  final LicensePlateDefaultTab defaultTab;
  final LicensePlateDefaultCollectionView defaultCollectionView;
  final bool notificationOnboardingCompleted;
  final bool ocrAvailable;

  factory LicensePlateSettings.fromJson(Map<String, dynamic> json) {
    return LicensePlateSettings(
      gpsMode: LicensePlateGpsMode.fromApi(json['gpsMode']),
      gpsVisibility: LicensePlateGpsVisibility.fromApi(json['gpsVisibility']),
      onboardingCompleted: json['onboardingCompleted'] as bool? ?? false,
      displayMode: LicensePlateDisplayMode.fromApi(json['displayMode']),
      notificationMode: LicensePlateNotificationMode.fromApi(
        json['notificationMode'],
      ),
      defaultTab: LicensePlateDefaultTab.fromApi(json['defaultTab']),
      defaultCollectionView: LicensePlateDefaultCollectionView.fromApi(
        json['defaultCollectionView'],
      ),
      notificationOnboardingCompleted:
          json['notificationOnboardingCompleted'] as bool? ?? false,
      ocrAvailable: json['ocrAvailable'] as bool? ?? false,
    );
  }
}

/// OCR-Vorschlag aus `POST /arcade/license-plates/recognize`.
class LicensePlateOcrCandidate {
  const LicensePlateOcrCandidate({
    required this.plateId,
    required this.code,
    required this.regionName,
    this.originName,
    required this.subdivision,
    required this.score,
    required this.alreadyCaught,
  });

  final String plateId;
  final String code;
  final String regionName;
  final String? originName;
  final String subdivision;
  final double score;
  final bool alreadyCaught;

  factory LicensePlateOcrCandidate.fromJson(Map<String, dynamic> json) {
    final originRaw = json['originName'] as String?;
    return LicensePlateOcrCandidate(
      plateId: json['plateId'] as String,
      code: json['code'] as String,
      regionName: json['regionName'] as String,
      originName: originRaw != null && originRaw.trim().isNotEmpty
          ? originRaw.trim()
          : null,
      subdivision: json['subdivision'] as String? ?? '',
      score: (json['score'] as num?)?.toDouble() ?? 0.0,
      alreadyCaught: json['alreadyCaught'] as bool? ?? false,
    );
  }
}

/// Ergebnis eines on-demand OCR-Aufrufs.
class LicensePlateOcrResult {
  const LicensePlateOcrResult({this.rawPlate, required this.candidates});

  final String? rawPlate;
  final List<LicensePlateOcrCandidate> candidates;

  factory LicensePlateOcrResult.fromJson(Map<String, dynamic> json) {
    final raw = json['candidates'] as List<dynamic>? ?? const <dynamic>[];
    return LicensePlateOcrResult(
      rawPlate: json['rawPlate'] as String?,
      candidates: raw
          .map(
            (e) => LicensePlateOcrCandidate.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
    );
  }
}

/// Rang-Information eines Spielers (Land oder global).
class LicensePlateRankInfo {
  const LicensePlateRankInfo({
    required this.rank,
    required this.score,
    this.reachedAt,
  });

  final int rank;
  final int score;
  final String? reachedAt;

  factory LicensePlateRankInfo.fromJson(Map<String, dynamic> json) {
    return LicensePlateRankInfo(
      rank: (json['rank'] as num).toInt(),
      score: (json['score'] as num).toInt(),
      reachedAt: json['reachedAt'] as String?,
    );
  }
}

/// Länderbezogener Fortschritt innerhalb eines Spielerprofils.
class LicensePlateUserCountryStat {
  const LicensePlateUserCountryStat({
    required this.code,
    required this.name,
    required this.totalPlates,
    required this.caughtCount,
  });

  final String code;
  final String name;
  final int totalPlates;
  final int caughtCount;

  factory LicensePlateUserCountryStat.fromJson(Map<String, dynamic> json) {
    return LicensePlateUserCountryStat(
      code: json['code'] as String,
      name: json['name'] as String,
      totalPlates: (json['totalPlates'] as num?)?.toInt() ?? 0,
      caughtCount: (json['caughtCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Ein Fund in der Profil-/Vergleichsansicht (ohne Foto und ohne GPS-Daten).
class LicensePlateUserCatch {
  const LicensePlateUserCatch({
    required this.id,
    required this.plateId,
    required this.countryCode,
    required this.code,
    required this.regionName,
    this.originName,
    required this.subdivision,
    required this.category,
    required this.caughtAt,
    required this.timezone,
    this.hasCoordinates = false,
  });

  final String id;
  final String plateId;
  final String countryCode;
  final String code;
  final String regionName;
  final String? originName;
  final String subdivision;
  final LicensePlateCategory category;
  final String caughtAt;
  final String timezone;
  final bool hasCoordinates;

  String get displayTitle => formatPlateDisplayTitle(
    regionName: regionName,
    originName: originName,
    category: category,
  );

  String get displaySubtitle => formatPlateDisplaySubtitle(
    regionName: regionName,
    originName: originName,
    subdivision: subdivision,
    category: category,
  );

  factory LicensePlateUserCatch.fromJson(Map<String, dynamic> json) {
    final originRaw = json['originName'] as String?;
    return LicensePlateUserCatch(
      id: json['id'] as String,
      plateId: json['plateId'] as String,
      countryCode: json['countryCode'] as String,
      code: json['code'] as String,
      regionName: json['regionName'] as String,
      originName: originRaw != null && originRaw.trim().isNotEmpty
          ? originRaw.trim()
          : null,
      subdivision: json['subdivision'] as String,
      category: LicensePlateCategory.fromApi(json['category']),
      caughtAt: json['caughtAt'] as String,
      timezone: json['timezone'] as String? ?? 'Europe/Berlin',
      hasCoordinates: json['hasCoordinates'] as bool? ?? false,
    );
  }
}

/// Öffentliches Spielerprofil inkl. Länderfortschritt und Sammlung (ohne Fotos).
class LicensePlateUserProfile {
  const LicensePlateUserProfile({
    required this.user,
    required this.country,
    required this.isMe,
    required this.canViewMap,
    this.rank,
    this.globalRank,
    required this.countries,
    required this.catches,
  });

  final LicensePlateUser user;
  final String country;
  final bool isMe;
  final bool canViewMap;
  final LicensePlateRankInfo? rank;
  final LicensePlateRankInfo? globalRank;
  final List<LicensePlateUserCountryStat> countries;
  final List<LicensePlateUserCatch> catches;

  factory LicensePlateUserProfile.fromJson(Map<String, dynamic> json) {
    final rankRaw = json['rank'];
    final globalRankRaw = json['globalRank'];
    final countriesRaw =
        json['countries'] as List<dynamic>? ?? const <dynamic>[];
    final catchesRaw = json['catches'] as List<dynamic>? ?? const <dynamic>[];
    return LicensePlateUserProfile(
      user: LicensePlateUser.fromJson(json['user'] as Map<String, dynamic>),
      country: json['country'] as String? ?? 'DE',
      isMe: json['isMe'] as bool? ?? false,
      canViewMap: json['canViewMap'] as bool? ?? false,
      rank: rankRaw is Map<String, dynamic>
          ? LicensePlateRankInfo.fromJson(rankRaw)
          : null,
      globalRank: globalRankRaw is Map<String, dynamic>
          ? LicensePlateRankInfo.fromJson(globalRankRaw)
          : null,
      countries: countriesRaw
          .map(
            (e) =>
                LicensePlateUserCountryStat.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      catches: catchesRaw
          .map((e) => LicensePlateUserCatch.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
