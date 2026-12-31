import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_activity_heatmap.dart';
import '../../../design/widgets/composite/design_bar_chart.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_progress_bar.dart';
import '../models/license_plate_models.dart';
import '../utils/license_plate_stats.dart';
import 'license_plate_badge.dart';

/// Hero-Karte im Übersicht-Tab:
/// Flagge, großer Zähler, Fortschritt zum nächsten Meilenstein und Bundesländer.
class LicensePlateHeroCard extends StatelessWidget {
  const LicensePlateHeroCard({
    required this.countryCode,
    required this.stats,
    this.countriesCount = 1,
    this.onTapProgress,
    super.key,
  });

  final String countryCode;
  final LicensePlateStats stats;
  final int countriesCount;
  final VoidCallback? onTapProgress;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final milestoneText = stats.nextMilestone != null
        ? 'noch ${stats.remainingToNextMilestone} bis ${stats.nextMilestone} Kennzeichen'
        : stats.totalPlates > 0 && stats.caughtCount >= stats.totalPlates
        ? 'Alle Kennzeichen vollständig gesammelt!'
        : '${stats.percent} % gesammelt';
    final progressValue = stats.nextMilestone != null
        ? (stats.caughtCount / stats.nextMilestone!).clamp(0.0, 1.0)
        : stats.fraction;

    return DesignCard(
      margin: EdgeInsets.zero,
      onTap: onTapProgress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              LicensePlateCountryEmblem(countryCode: countryCode, size: 40),
              SizedBox(width: tokens.spaceMd),
              DesignText(
                '${stats.caughtCount}',
                style: DesignTextStyle.display,
                color: tokens.primary,
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const DesignText(
                      'Kennzeichen gesammelt',
                      style: DesignTextStyle.subtitle,
                      maxLines: 2,
                    ),
                    DesignText(
                      'von ${stats.totalPlates} (${stats.percent} %)',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          DesignProgressBar(
            value: progressValue,
            color:
                stats.caughtCount >= stats.totalPlates && stats.totalPlates > 0
                ? tokens.success
                : tokens.primary,
            semanticLabel: milestoneText,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            milestoneText,
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          const DesignDivider(),
          SizedBox(height: tokens.spaceMd),
          Wrap(
            spacing: tokens.spaceLg,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              _InlineMetric(
                icon: Icons.map_rounded,
                color: tokens.primary,
                value:
                    '${stats.startedSubdivisions}/${stats.totalSubdivisions}',
                label: 'Bundesländer begonnen',
              ),
              _InlineMetric(
                icon: Icons.verified_rounded,
                color: tokens.success,
                value: '${stats.completedSubdivisions}',
                label: 'komplett',
              ),
              if (countriesCount > 1)
                _InlineMetric(
                  icon: Icons.public_rounded,
                  color: tokens.accentA,
                  value: '$countriesCount',
                  label: 'Länder',
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InlineMetric extends StatelessWidget {
  const _InlineMetric({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 16, color: color),
        SizedBox(width: tokens.spaceXs),
        DesignText(value, style: DesignTextStyle.label, color: tokens.textHigh),
        SizedBox(width: tokens.spaceXs),
        DesignText(label, style: DesignTextStyle.label, color: tokens.textLow),
      ],
    );
  }
}

/// Kompakte Highlights-Zeile: „Am aktivsten (30 Tage)“ & „Bundesländer“.
class LicensePlateHighlightsRow extends StatelessWidget {
  const LicensePlateHighlightsRow({required this.stats, super.key});

  final LicensePlateStats stats;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final subFrac = stats.totalSubdivisions > 0
        ? (stats.startedSubdivisions / stats.totalSubdivisions).clamp(0.0, 1.0)
        : 0.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: DesignCard(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.all(tokens.spaceMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.map_rounded, size: 18, color: tokens.primary),
                    SizedBox(width: tokens.spaceXs),
                    const Expanded(
                      child: DesignText(
                        'Bundesländer',
                        style: DesignTextStyle.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceSm),
                DesignProgressBar(
                  value: subFrac,
                  color:
                      stats.completedSubdivisions == stats.totalSubdivisions &&
                          stats.totalSubdivisions > 0
                      ? tokens.success
                      : tokens.primary,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  '${stats.startedSubdivisions}/${stats.totalSubdivisions} · ${stats.completedSubdivisions} komplett',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: tokens.spaceMd),
        Expanded(
          child: DesignCard(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.all(tokens.spaceMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.explore_rounded,
                      size: 18,
                      color: tokens.accentA,
                    ),
                    SizedBox(width: tokens.spaceXs),
                    const Expanded(
                      child: DesignText(
                        'Am aktivsten',
                        style: DesignTextStyle.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceSm),
                DesignText(
                  stats.mostActiveSubdivision ?? 'Noch keine Funde',
                  style: DesignTextStyle.body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                DesignText(
                  stats.mostActiveCount30d > 0
                      ? '${stats.mostActiveCount30d} in 30 Tagen'
                      : 'Letzte 30 Tage',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Schlanke Fortschritts-Karte mit Balken (ohne Kreisdiagramm / Ring).
class LicensePlateProgressCard extends StatelessWidget {
  const LicensePlateProgressCard({required this.stats, super.key});

  final LicensePlateStats stats;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: DesignText(
                  'Fortschritt',
                  style: DesignTextStyle.subtitle,
                ),
              ),
              DesignText(
                '${stats.caughtCount} / ${stats.totalPlates} (${stats.percent} %)',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          DesignProgressBar(
            value: stats.fraction,
            height: 8,
            color: stats.fraction >= 1.0 && stats.totalPlates > 0
                ? tokens.success
                : tokens.primary,
          ),
          SizedBox(height: tokens.spaceMd),
          Wrap(
            spacing: tokens.spaceLg,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              _InlineMetric(
                icon: Icons.directions_car_rounded,
                color: tokens.primary,
                value: '${stats.regularCaught}/${stats.regularTotal}',
                label: 'Regulär',
              ),
              _InlineMetric(
                icon: Icons.history_rounded,
                color: tokens.accentB,
                value: '${stats.altCaught}/${stats.altTotal}',
                label: 'Altkennzeichen',
              ),
              if (stats.specialTotal > 0)
                _InlineMetric(
                  icon: Icons.shield_rounded,
                  color: tokens.accentA,
                  value: '${stats.specialCaught}/${stats.specialTotal}',
                  label: 'Behörden',
                ),
              _InlineMetric(
                icon: Icons.verified_rounded,
                color: tokens.success,
                value:
                    '${stats.completedSubdivisions}/${stats.totalSubdivisions}',
                label: 'Bundesländer komplett',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Horizontal scrollbare Abzeichen-/Meilenstein-Karten (mit Shadow-Schutz).
class LicensePlateBadgesRow extends StatelessWidget {
  const LicensePlateBadgesRow({required this.badges, super.key});

  final List<LicensePlateBadge> badges;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final unlocked = badges.where((b) => b.unlocked).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Row(
            children: <Widget>[
              const Expanded(
                child: DesignText('Abzeichen', style: DesignTextStyle.subtitle),
              ),
              DesignText(
                '$unlocked von ${badges.length} verdient',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ],
          ),
        ),
        SizedBox(height: tokens.spaceSm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Row(
            children: <Widget>[
              for (final (idx, badge) in badges.indexed) ...<Widget>[
                if (idx > 0) SizedBox(width: tokens.spaceMd),
                SizedBox(
                  width: 128,
                  child: DesignCard(
                    margin: EdgeInsets.zero,
                    padding: EdgeInsets.all(tokens.spaceMd),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: badge.unlocked
                                ? tokens.success.withValues(alpha: 0.16)
                                : tokens.surfaceVariant,
                          ),
                          child: Icon(
                            _iconForBadge(badge.iconName),
                            color: badge.unlocked
                                ? tokens.success
                                : tokens.textLow,
                            size: 24,
                          ),
                        ),
                        SizedBox(height: tokens.spaceSm),
                        DesignText(
                          badge.title,
                          style: DesignTextStyle.label,
                          color: badge.unlocked
                              ? tokens.textHigh
                              : tokens.textLow,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: tokens.spaceXs),
                        DesignProgressBar(
                          value: badge.fraction,
                          height: 6,
                          color: badge.unlocked
                              ? tokens.success
                              : tokens.primary,
                        ),
                        SizedBox(height: tokens.spaceXs),
                        DesignText(
                          badge.unlocked ? 'Erreicht' : '${badge.percent} %',
                          style: DesignTextStyle.label,
                          color: badge.unlocked
                              ? tokens.success
                              : tokens.textLow,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  IconData _iconForBadge(String key) => switch (key) {
    'looks_one' => Icons.looks_one_rounded,
    'map' => Icons.map_rounded,
    'workspace_premium' => Icons.workspace_premium_rounded,
    'military_tech' => Icons.military_tech_rounded,
    'history' => Icons.history_rounded,
    'verified' => Icons.verified_rounded,
    'explore' => Icons.explore_rounded,
    'public' => Icons.public_rounded,
    'shield' => Icons.shield_rounded,
    _ => Icons.emoji_events_rounded,
  };
}

/// Aktivitäts-Heatmap & Monats-Balkendiagramm.
class LicensePlateActivityCard extends StatefulWidget {
  const LicensePlateActivityCard({required this.stats, super.key});

  final LicensePlateStats stats;

  @override
  State<LicensePlateActivityCard> createState() =>
      _LicensePlateActivityCardState();
}

class _LicensePlateActivityCardState extends State<LicensePlateActivityCard> {
  int _mode = 0;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: DesignText('Aktivität', style: DesignTextStyle.subtitle),
              ),
              DesignTabBar(
                size: DesignTabBarSize.compact,
                expand: false,
                index: _mode,
                onChanged: (i) => setState(() => _mode = i),
                items: const <DesignTabBarItem>[
                  DesignTabBarItem(
                    icon: Icons.grid_view_rounded,
                    label: 'Heatmap',
                    iconOnly: true,
                  ),
                  DesignTabBarItem(
                    icon: Icons.bar_chart_rounded,
                    label: 'Monate',
                    iconOnly: true,
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          if (_mode == 0)
            DesignActivityHeatmap(
              startDate: widget.stats.heatmapStart,
              endDate: widget.stats.heatmapEnd,
              days: widget.stats.heatmapDays,
              emptyDayLabel: 'Keine Funde',
            )
          else
            DesignBarChart(
              bars: widget.stats.monthlyBars,
              emptyLabel: 'Noch keine Funde erfasst.',
            ),
        ],
      ),
    );
  }
}

/// „Kürzlich erfasst“-Sektion mit realistischen Mini-Kennzeichen & Herkunft.
class LicensePlateRecentSection extends StatelessWidget {
  const LicensePlateRecentSection({
    required this.catches,
    required this.onTapPlate,
    super.key,
  });

  final List<LicensePlateUserCatch> catches;
  final ValueChanged<String> onTapPlate;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (catches.isEmpty) {
      return DesignCard(
        margin: EdgeInsets.zero,
        child: DesignText(
          'Noch keine Kennzeichen gesammelt. Tippe auf „Erfassen“, um '
          'dein erstes Kennzeichen zu fotografieren!',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const DesignText('Kürzlich erfasst', style: DesignTextStyle.subtitle),
        SizedBox(height: tokens.spaceSm),
        for (final (idx, item) in catches.take(6).indexed) ...<Widget>[
          if (idx > 0) SizedBox(height: tokens.spaceSm),
          DesignCard(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.symmetric(
              horizontal: tokens.spaceMd,
              vertical: tokens.spaceSm,
            ),
            onTap: () => onTapPlate(item.plateId),
            child: Row(
              children: <Widget>[
                LicensePlateMiniBadge(
                  code: item.code,
                  countryCode: item.countryCode,
                  caught: true,
                ),
                SizedBox(width: tokens.spaceMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      DesignText(
                        item.displayTitle,
                        style: DesignTextStyle.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        linkify: false,
                      ),
                      DesignText(
                        item.displaySubtitle,
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                SizedBox(width: tokens.spaceSm),
                DesignText(
                  _relativeTime(item.caughtAt),
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                SizedBox(width: tokens.spaceXs),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _relativeTime(String iso) {
    final dt = parseApiInstant(iso);
    final diff = DateTime.now().toUtc().difference(dt);
    if (diff.inMinutes < 1) return 'gerade';
    if (diff.inHours < 1) return '${diff.inMinutes} Min.';
    if (diff.inHours < 24) return '${diff.inHours} Std.';
    if (diff.inDays < 30) return '${diff.inDays} T.';
    return formatDate(dt);
  }
}
