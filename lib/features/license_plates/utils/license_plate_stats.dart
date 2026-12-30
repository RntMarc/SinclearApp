import '../../../core/utils/date_utils.dart';
import '../../../design/widgets/composite/design_activity_heatmap.dart';
import '../../../design/widgets/composite/design_bar_chart.dart';
import '../models/license_plate_models.dart';

/// Fortschritt eines Bundeslands / einer Verwaltungseinheit.
class SubdivisionProgress {
  const SubdivisionProgress({
    required this.name,
    required this.caught,
    required this.total,
    required this.regularCaught,
    required this.regularTotal,
    required this.altCaught,
    required this.altTotal,
  });

  final String name;
  final int caught;
  final int total;
  final int regularCaught;
  final int regularTotal;
  final int altCaught;
  final int altTotal;

  double get fraction => total > 0 ? (caught / total).clamp(0.0, 1.0) : 0.0;
  int get percent => (fraction * 100).round();
  bool get isComplete => total > 0 && caught >= total;
  bool get isStarted => caught > 0;
}

/// Meilenstein-/Abzeichen-Definition (rein aus Katalog + Funden berechnet).
class LicensePlateBadge {
  const LicensePlateBadge({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.current,
    required this.target,
    required this.iconName,
  });

  final String id;
  final String title;
  final String subtitle;
  final int current;
  final int target;
  final String iconName;

  bool get unlocked => target > 0 && current >= target;
  double get fraction => target > 0 ? (current / target).clamp(0.0, 1.0) : 0.0;
  int get percent => (fraction * 100).round();
}

/// Aggregierte Kennzeichensammler-Statistiken für Übersicht, Profil & Vergleich.
class LicensePlateStats {
  const LicensePlateStats({
    required this.totalPlates,
    required this.caughtCount,
    required this.regularCaught,
    required this.regularTotal,
    required this.altCaught,
    required this.altTotal,
    required this.subdivisions,
    required this.completedSubdivisions,
    required this.startedSubdivisions,
    required this.currentStreakDays,
    required this.bestStreakDays,
    required this.mostActiveSubdivision,
    required this.mostActiveCount30d,
    required this.gpsCatchCount,
    required this.heatmapDays,
    required this.heatmapStart,
    required this.heatmapEnd,
    required this.monthlyBars,
    required this.badges,
    required this.recentCatches,
    this.firstCatch,
    this.lastCatch,
    this.nextMilestone,
    required this.remainingToNextMilestone,
  });

  final int totalPlates;
  final int caughtCount;
  final int regularCaught;
  final int regularTotal;
  final int altCaught;
  final int altTotal;
  final List<SubdivisionProgress> subdivisions;
  final int completedSubdivisions;
  final int startedSubdivisions;
  final int currentStreakDays;
  final int bestStreakDays;
  final String? mostActiveSubdivision;
  final int mostActiveCount30d;
  final int gpsCatchCount;
  final List<DesignHeatmapDay> heatmapDays;
  final DateTime heatmapStart;
  final DateTime heatmapEnd;
  final List<DesignBar> monthlyBars;
  final List<LicensePlateBadge> badges;
  final List<LicensePlateUserCatch> recentCatches;
  final LicensePlateUserCatch? firstCatch;
  final LicensePlateUserCatch? lastCatch;
  final int? nextMilestone;
  final int remainingToNextMilestone;

  int get totalSubdivisions => subdivisions.length;
  double get fraction =>
      totalPlates > 0 ? (caughtCount / totalPlates).clamp(0.0, 1.0) : 0.0;
  int get percent => (fraction * 100).round();
  int get unlockedBadgesCount => badges.where((b) => b.unlocked).length;

  SubdivisionProgress? progressForSubdivision(String name) {
    for (final s in subdivisions) {
      if (s.name == name) return s;
    }
    return null;
  }

  /// Berechnet alle Kennzahlen aus Katalog + Fundliste eines Spielers.
  ///
  /// [now] kann für deterministische Tests übergeben werden.
  static LicensePlateStats compute({
    required List<LicensePlateCatalogItem> catalog,
    required List<LicensePlateUserCatch> catches,
    int countriesDiscovered = 0,
    DateTime? now,
    String? displayTimezone,
  }) {
    final caughtIds = <String>{for (final c in catches) c.plateId};
    var regularTotal = 0;
    var regularCaught = 0;
    var altTotal = 0;
    var altCaught = 0;

    final subAccum =
        <String, ({int c, int t, int rc, int rt, int ac, int at})>{};

    for (final item in catalog) {
      final isAlt = item.category == LicensePlateCategory.altkennzeichen;
      final isCaught = caughtIds.contains(item.id);
      if (isAlt) {
        altTotal++;
        if (isCaught) altCaught++;
      } else {
        regularTotal++;
        if (isCaught) regularCaught++;
      }

      final prev =
          subAccum[item.subdivision] ??
          (c: 0, t: 0, rc: 0, rt: 0, ac: 0, at: 0);
      subAccum[item.subdivision] = (
        c: prev.c + (isCaught ? 1 : 0),
        t: prev.t + 1,
        rc: prev.rc + (!isAlt && isCaught ? 1 : 0),
        rt: prev.rt + (!isAlt ? 1 : 0),
        ac: prev.ac + (isAlt && isCaught ? 1 : 0),
        at: prev.at + (isAlt ? 1 : 0),
      );
    }

    final subdivisions = <SubdivisionProgress>[
      for (final entry in subAccum.entries)
        SubdivisionProgress(
          name: entry.key,
          caught: entry.value.c,
          total: entry.value.t,
          regularCaught: entry.value.rc,
          regularTotal: entry.value.rt,
          altCaught: entry.value.ac,
          altTotal: entry.value.at,
        ),
    ];
    subdivisions.sort((a, b) {
      if (a.isComplete != b.isComplete) return a.isComplete ? -1 : 1;
      final fracCmp = b.fraction.compareTo(a.fraction);
      if (fracCmp != 0) return fracCmp;
      final cCmp = b.caught.compareTo(a.caught);
      if (cCmp != 0) return cCmp;
      return a.name.compareTo(b.name);
    });

    final completedSub = subdivisions.where((s) => s.isComplete).length;
    final startedSub = subdivisions.where((s) => s.isStarted).length;

    // Sort catches newest first for recent/last/first calculation.
    final sortedCatches = List<LicensePlateUserCatch>.from(catches);
    sortedCatches.sort((a, b) {
      final da = parseApiInstant(a.caughtAt);
      final db = parseApiInstant(b.caughtAt);
      return db.compareTo(da);
    });

    final gpsCount = catches.where((c) => c.hasCoordinates).length;
    final nowUtc = (now ?? DateTime.now()).toUtc();
    final tz = displayTimezone ?? 'Europe/Berlin';
    final todayLocal = _localDay(instantToWallTime(nowUtc, tz));
    final thirtyDaysAgo = todayLocal.subtract(const Duration(days: 29));

    final dayCounts = <DateTime, int>{};
    final monthCounts = <DateTime, int>{};
    final last30BySub = <String, int>{};

    for (final c in sortedCatches) {
      final instant = parseApiInstant(c.caughtAt);
      final wall = instantToWallTime(instant, c.timezone);
      final day = _localDay(wall);
      dayCounts[day] = (dayCounts[day] ?? 0) + 1;
      final month = DateTime(wall.year, wall.month, 1);
      monthCounts[month] = (monthCounts[month] ?? 0) + 1;
      if (!day.isBefore(thirtyDaysAgo)) {
        last30BySub[c.subdivision] = (last30BySub[c.subdivision] ?? 0) + 1;
      }
    }

    String? mostActiveSub;
    var mostActiveCount = 0;
    for (final entry in last30BySub.entries) {
      if (entry.value > mostActiveCount) {
        mostActiveCount = entry.value;
        mostActiveSub = entry.key;
      }
    }

    final streaks = _computeStreaks(dayCounts.keys.toList(), todayLocal);

    final heatmapStart = todayLocal.subtract(const Duration(days: 111));
    final heatmapDays = <DesignHeatmapDay>[
      for (final entry in dayCounts.entries)
        if (!entry.key.isBefore(heatmapStart) && !entry.key.isAfter(todayLocal))
          DesignHeatmapDay(
            date: entry.key,
            value: entry.value.toDouble(),
            detailText: entry.value == 1
                ? '1 Kennzeichen erfasst'
                : '${entry.value} Kennzeichen erfasst',
          ),
    ];

    const monthLabels = <String>[
      'Jan',
      'Feb',
      'Mär',
      'Apr',
      'Mai',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Okt',
      'Nov',
      'Dez',
    ];
    final monthlyBars = <DesignBar>[];
    for (var offset = 5; offset >= 0; offset--) {
      final m = DateTime(todayLocal.year, todayLocal.month - offset, 1);
      final count = monthCounts[m] ?? 0;
      monthlyBars.add(
        DesignBar(
          label: monthLabels[m.month - 1],
          value: count.toDouble(),
          semanticLabel: '${monthLabels[m.month - 1]}: $count',
        ),
      );
    }

    final totalPlates = catalog.length;
    final caughtCount = caughtIds.length;
    final effectiveCountries = countriesDiscovered > 0
        ? countriesDiscovered
        : (catches.isNotEmpty ? 1 : 0);

    final milestoneTargets = <int>[
      10,
      25,
      50,
      100,
      200,
      350,
      500,
      if (totalPlates > 0) totalPlates,
    ]..sort();
    int? nextMilestone;
    for (final target in milestoneTargets) {
      if (target > caughtCount &&
          target <= (totalPlates > 0 ? totalPlates : target)) {
        nextMilestone = target;
        break;
      }
    }
    final remaining = nextMilestone != null ? (nextMilestone - caughtCount) : 0;

    final badges = <LicensePlateBadge>[
      LicensePlateBadge(
        id: 'plates_10',
        title: 'Erste 10',
        subtitle: '10 Kennzeichen',
        current: caughtCount,
        target: 10,
        iconName: 'looks_one',
      ),
      LicensePlateBadge(
        id: 'plates_50',
        title: '50 Kennzeichen',
        subtitle: 'Gute Ausbeute',
        current: caughtCount,
        target: 50,
        iconName: 'map',
      ),
      LicensePlateBadge(
        id: 'plates_100',
        title: '100er-Club',
        subtitle: 'Dreistellig!',
        current: caughtCount,
        target: 100,
        iconName: 'workspace_premium',
      ),
      LicensePlateBadge(
        id: 'plates_250',
        title: 'Sammler-Profi',
        subtitle: '250 Kennzeichen',
        current: caughtCount,
        target: 250,
        iconName: 'military_tech',
      ),
      LicensePlateBadge(
        id: 'streak_3',
        title: '3-Tage-Serie',
        subtitle: 'Dranbleiben',
        current: streaks.best,
        target: 3,
        iconName: 'flame',
      ),
      LicensePlateBadge(
        id: 'streak_7',
        title: 'Wochen-Serie',
        subtitle: '7 Tage in Folge',
        current: streaks.best,
        target: 7,
        iconName: 'flame',
      ),
      LicensePlateBadge(
        id: 'alt_10',
        title: 'Nostalgiker',
        subtitle: '10 Altkennzeichen',
        current: altCaught,
        target: 10,
        iconName: 'history',
      ),
      LicensePlateBadge(
        id: 'alt_50',
        title: 'Archivar',
        subtitle: '50 Altkennzeichen',
        current: altCaught,
        target: 50,
        iconName: 'history',
      ),
      LicensePlateBadge(
        id: 'state_1',
        title: 'Erstes Land',
        subtitle: '1 Bundesland 100 %',
        current: completedSub,
        target: 1,
        iconName: 'verified',
      ),
      LicensePlateBadge(
        id: 'state_5',
        title: 'Entdecker',
        subtitle: '5 Bundesländer begonnen',
        current: startedSub,
        target: 5,
        iconName: 'explore',
      ),
      LicensePlateBadge(
        id: 'state_16',
        title: 'Deutschland-Tour',
        subtitle: 'Alle 16 begonnen',
        current: startedSub,
        target: subdivisions.isNotEmpty ? subdivisions.length : 16,
        iconName: 'public',
      ),
      if (effectiveCountries > 1)
        LicensePlateBadge(
          id: 'countries_3',
          title: 'Weltenbummler',
          subtitle: '3 Länder entdeckt',
          current: effectiveCountries,
          target: 3,
          iconName: 'public',
        ),
    ];

    return LicensePlateStats(
      totalPlates: totalPlates,
      caughtCount: caughtCount,
      regularCaught: regularCaught,
      regularTotal: regularTotal,
      altCaught: altCaught,
      altTotal: altTotal,
      subdivisions: subdivisions,
      completedSubdivisions: completedSub,
      startedSubdivisions: startedSub,
      currentStreakDays: streaks.current,
      bestStreakDays: streaks.best,
      mostActiveSubdivision: mostActiveSub,
      mostActiveCount30d: mostActiveCount,
      gpsCatchCount: gpsCount,
      heatmapDays: heatmapDays,
      heatmapStart: heatmapStart,
      heatmapEnd: todayLocal,
      monthlyBars: monthlyBars,
      badges: badges,
      recentCatches: sortedCatches.take(10).toList(),
      firstCatch: sortedCatches.isNotEmpty ? sortedCatches.last : null,
      lastCatch: sortedCatches.isNotEmpty ? sortedCatches.first : null,
      nextMilestone: nextMilestone,
      remainingToNextMilestone: remaining,
    );
  }

  /// Baut synthetische [LicensePlateUserCatch]-Objekte aus dem eigenen Katalog,
  /// um Stats sofort anzeigen zu können bevor `/users/{me}` antwortet.
  static List<LicensePlateUserCatch> catchesFromCatalog(
    List<LicensePlateCatalogItem> catalog,
  ) {
    return <LicensePlateUserCatch>[
      for (final item in catalog)
        if (item.isCaughtByMe)
          LicensePlateUserCatch(
            id: item.myCatchId!,
            plateId: item.id,
            countryCode: item.countryCode,
            code: item.code,
            regionName: item.regionName,
            subdivision: item.subdivision,
            category: item.category,
            caughtAt:
                item.myCaughtAt ?? DateTime.now().toUtc().toIso8601String(),
            timezone: 'Europe/Berlin',
          ),
    ];
  }

  static DateTime _localDay(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static ({int current, int best}) _computeStreaks(
    List<DateTime> uniqueDays,
    DateTime today,
  ) {
    if (uniqueDays.isEmpty) return (current: 0, best: 0);
    final sorted = List<DateTime>.from(uniqueDays)..sort();

    var best = 1;
    var run = 1;
    for (var i = 1; i < sorted.length; i++) {
      final diff = sorted[i].difference(sorted[i - 1]).inDays;
      if (diff == 1) {
        run++;
        if (run > best) best = run;
      } else if (diff > 1) {
        run = 1;
      }
    }

    final daySet = sorted.toSet();
    final yesterday = today.subtract(const Duration(days: 1));
    DateTime? cursor;
    if (daySet.contains(today)) {
      cursor = today;
    } else if (daySet.contains(yesterday)) {
      cursor = yesterday;
    }

    var current = 0;
    while (cursor != null && daySet.contains(cursor)) {
      current++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    return (current: current, best: best);
  }
}
