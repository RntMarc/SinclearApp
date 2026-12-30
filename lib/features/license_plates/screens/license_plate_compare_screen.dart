import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_comparison_table.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/license_plate_models.dart';
import '../utils/license_plate_search.dart';
import '../utils/license_plate_stats.dart';
import '../widgets/license_plate_badge.dart';
import '../widgets/license_plate_player_picker.dart';

enum _OverlapFilter { both, onlyLeft, onlyRight }

/// Vergleicht zwei Kennzeichensammler-Spieler analog zum Karriere-Vergleich:
/// Kennzahlen-Tabelle, Bundesländer-Vergleich und gemeinsame/exklusive Funde.
class LicensePlateCompareScreen extends StatefulWidget {
  const LicensePlateCompareScreen({
    required this.userIds,
    this.country = 'DE',
    super.key,
  });

  final List<String> userIds;
  final String country;

  @override
  State<LicensePlateCompareScreen> createState() =>
      _LicensePlateCompareScreenState();
}

class _LicensePlateCompareScreenState extends State<LicensePlateCompareScreen> {
  final TextEditingController _search = TextEditingController();

  LicensePlateUserProfile? _left;
  LicensePlateUserProfile? _right;
  List<LicensePlateCatalogItem> _catalog = const <LicensePlateCatalogItem>[];
  List<LicensePlateLeaderboardEntry> _allPlayers =
      const <LicensePlateLeaderboardEntry>[];

  _OverlapFilter _overlapFilter = _OverlapFilter.both;
  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
    }
  }

  @override
  void didUpdateWidget(covariant LicensePlateCompareScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.userIds, widget.userIds) ||
        oldWidget.country != widget.country) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final ids = widget.userIds.take(2).toList();
    if (ids.length < 2) {
      setState(() {
        _loading = false;
        _error = 'Bitte wähle zwei Spieler zum Vergleichen aus.';
      });
      return;
    }

    final service = AppScope.of(context).licensePlates;
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        service.getUserProfile(ids[0], country: widget.country),
        service.getUserProfile(ids[1], country: widget.country),
        service.listCatalog(country: widget.country),
        service.getLeaderboard(country: widget.country, page: 1, limit: 100),
      ]);
      if (!mounted) return;
      setState(() {
        _left = results[0] as LicensePlateUserProfile;
        _right = results[1] as LicensePlateUserProfile;
        _catalog = (results[2] as LicensePlateCatalogResponse).items;
        _allPlayers = (results[3] as LicensePlateLeaderboard).entries;
        _loading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load license plate comparison',
        error: e,
        stackTrace: st,
        name: 'license_plates',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Vergleich konnte nicht geladen werden.';
      });
    }
  }

  Future<void> _pickOpponent() async {
    final left = _left;
    if (left == null) return;
    final picked = await showLicensePlatePlayerPicker(
      context,
      players: _allPlayers,
      title: 'Gegner wechseln',
      excludedUserIds: <String>{left.user.id},
      selectedUserId: _right?.user.id,
    );
    if (picked == null || !mounted) return;
    context.replace(
      Uri(
        path: '/arcade/kennzeichensammler/vergleich',
        queryParameters: <String, String>{
          'userIds': '${left.user.id},${picked.userId}',
          'country': widget.country,
        },
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Zurück',
              semanticLabel: 'Zurück',
              onPressed: () => context.pop(),
            ),
            title: 'Vergleich',
            actions: <Widget>[
              if (_left != null)
                DesignIconButton(
                  icon: Icons.swap_horiz_rounded,
                  tooltip: 'Gegner wechseln',
                  semanticLabel: 'Gegner wechseln',
                  onPressed: _pickOpponent,
                ),
            ],
          ),
          Expanded(
            child: _loading
                ? Center(child: DesignSpinner(color: tokens.primary))
                : _error != null || _left == null || _right == null
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.spaceXl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          DesignText(
                            _error ?? 'Vergleich nicht verfügbar.',
                            style: DesignTextStyle.body,
                            textAlign: TextAlign.center,
                          ),
                          SizedBox(height: tokens.spaceMd),
                          DesignButton(
                            label: 'Erneut versuchen',
                            variant: DesignButtonVariant.outlined,
                            onPressed: _load,
                          ),
                        ],
                      ),
                    ),
                  )
                : _buildContent(context, _left!, _right!),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    LicensePlateUserProfile left,
    LicensePlateUserProfile right,
  ) {
    final tokens = DesignTheme.of(context);
    final tz = AppScope.of(context).timeZones.effective;
    final leftStats = LicensePlateStats.compute(
      catalog: _catalog,
      catches: left.catches,
      countriesDiscovered: left.countries
          .where((c) => c.caughtCount > 0)
          .length,
      displayTimezone: tz,
    );
    final rightStats = LicensePlateStats.compute(
      catalog: _catalog,
      catches: right.catches,
      countriesDiscovered: right.countries
          .where((c) => c.caughtCount > 0)
          .length,
      displayTimezone: tz,
    );

    final leftIds = <String>{for (final c in left.catches) c.plateId};
    final rightIds = <String>{for (final c in right.catches) c.plateId};
    final bothCount = leftIds.intersection(rightIds).length;
    final onlyLeftCount = leftIds.difference(rightIds).length;
    final onlyRightCount = rightIds.difference(leftIds).length;

    final filteredPlates = filterAndSortLicensePlates(
      _catalog.where((item) {
        final inL = leftIds.contains(item.id);
        final inR = rightIds.contains(item.id);
        return switch (_overlapFilter) {
          _OverlapFilter.both => inL && inR,
          _OverlapFilter.onlyLeft => inL && !inR,
          _OverlapFilter.onlyRight => !inL && inR,
        };
      }).toList(),
      _search.text,
    );

    final leftLabel = left.user.displayName;
    final rightLabel = right.user.displayName;
    final columns = <String>[leftLabel, rightLabel];

    final delta = leftStats.caughtCount - rightStats.caughtCount;
    final deltaText = delta == 0
        ? 'Gleichstand'
        : delta > 0
        ? '$leftLabel führt (+$delta)'
        : '$rightLabel führt (+${delta.abs()})';

    final kpiRows = <DesignComparisonRow>[
      DesignComparisonRow(
        label: 'Gesamt',
        values: <String>[
          '${leftStats.caughtCount}',
          '${rightStats.caughtCount}',
        ],
        sortValues: <double?>[
          leftStats.caughtCount.toDouble(),
          rightStats.caughtCount.toDouble(),
        ],
      ),
      DesignComparisonRow(
        label: 'Fortschritt',
        values: <String>['${leftStats.percent} %', '${rightStats.percent} %'],
        sortValues: <double?>[leftStats.fraction, rightStats.fraction],
      ),
      DesignComparisonRow(
        label: 'Regulär',
        values: <String>[
          '${leftStats.regularCaught}',
          '${rightStats.regularCaught}',
        ],
        sortValues: <double?>[
          leftStats.regularCaught.toDouble(),
          rightStats.regularCaught.toDouble(),
        ],
      ),
      DesignComparisonRow(
        label: 'Altkennzeichen',
        values: <String>['${leftStats.altCaught}', '${rightStats.altCaught}'],
        sortValues: <double?>[
          leftStats.altCaught.toDouble(),
          rightStats.altCaught.toDouble(),
        ],
      ),
      DesignComparisonRow(
        label: 'Bundesländer komplett',
        values: <String>[
          '${leftStats.completedSubdivisions}',
          '${rightStats.completedSubdivisions}',
        ],
        sortValues: <double?>[
          leftStats.completedSubdivisions.toDouble(),
          rightStats.completedSubdivisions.toDouble(),
        ],
      ),
      DesignComparisonRow(
        label: 'Bundesländer begonnen',
        values: <String>[
          '${leftStats.startedSubdivisions}',
          '${rightStats.startedSubdivisions}',
        ],
        sortValues: <double?>[
          leftStats.startedSubdivisions.toDouble(),
          rightStats.startedSubdivisions.toDouble(),
        ],
      ),
      DesignComparisonRow(
        label: 'Aktuelle Serie',
        values: <String>[
          '${leftStats.currentStreakDays} T.',
          '${rightStats.currentStreakDays} T.',
        ],
        sortValues: <double?>[
          leftStats.currentStreakDays.toDouble(),
          rightStats.currentStreakDays.toDouble(),
        ],
      ),
      DesignComparisonRow(
        label: 'Beste Serie',
        values: <String>[
          '${leftStats.bestStreakDays} T.',
          '${rightStats.bestStreakDays} T.',
        ],
        sortValues: <double?>[
          leftStats.bestStreakDays.toDouble(),
          rightStats.bestStreakDays.toDouble(),
        ],
      ),
      DesignComparisonRow(
        label: 'Abzeichen',
        values: <String>[
          '${leftStats.unlockedBadgesCount}',
          '${rightStats.unlockedBadgesCount}',
        ],
        sortValues: <double?>[
          leftStats.unlockedBadgesCount.toDouble(),
          rightStats.unlockedBadgesCount.toDouble(),
        ],
      ),
      DesignComparisonRow(
        label: 'GPS-Funde',
        values: <String>[
          '${leftStats.gpsCatchCount}',
          '${rightStats.gpsCatchCount}',
        ],
        sortValues: <double?>[
          leftStats.gpsCatchCount.toDouble(),
          rightStats.gpsCatchCount.toDouble(),
        ],
      ),
      DesignComparisonRow(
        label: 'Erster Fund',
        values: <String>[
          _formatCatchDay(leftStats.firstCatch),
          _formatCatchDay(rightStats.firstCatch),
        ],
      ),
      DesignComparisonRow(
        label: 'Letzter Fund',
        values: <String>[
          _formatCatchDay(leftStats.lastCatch),
          _formatCatchDay(rightStats.lastCatch),
        ],
      ),
    ];

    final allSubNames = <String>{
      for (final s in leftStats.subdivisions) s.name,
      for (final s in rightStats.subdivisions) s.name,
    }.toList()..sort();

    final subRows = <DesignComparisonRow>[
      for (final name in allSubNames)
        () {
          final l = leftStats.progressForSubdivision(name)?.caught ?? 0;
          final r = rightStats.progressForSubdivision(name)?.caught ?? 0;
          final t =
              leftStats.progressForSubdivision(name)?.total ??
              rightStats.progressForSubdivision(name)?.total ??
              0;
          return DesignComparisonRow(
            label: name,
            values: <String>['$l/$t', '$r/$t'],
            sortValues: <double?>[l.toDouble(), r.toDouble()],
          );
        }(),
    ];

    return DesignRefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        slivers: <Widget>[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              tokens.spaceXs,
              tokens.spaceLg,
              tokens.spaceMd,
            ),
            sliver: SliverList.list(
              children: <Widget>[
                DesignCard(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _PlayerHeader(
                              profile: left,
                              score: leftStats.caughtCount,
                              onTap: () => context.push(
                                '/arcade/kennzeichensammler/spieler/${left.user.id}',
                              ),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.spaceSm,
                            ),
                            child: DesignText(
                              'VS',
                              style: DesignTextStyle.subtitle,
                              color: tokens.textLow,
                            ),
                          ),
                          Expanded(
                            child: _PlayerHeader(
                              profile: right,
                              score: rightStats.caughtCount,
                              onTap: () => context.push(
                                '/arcade/kennzeichensammler/spieler/${right.user.id}',
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.spaceMd),
                      DesignBadge(
                        label: deltaText,
                        color: delta == 0
                            ? tokens.surfaceVariant
                            : tokens.primary,
                      ),
                    ],
                  ),
                ),
                SizedBox(height: tokens.spaceLg),
                DesignCard(
                  margin: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const DesignText(
                        'Kennzahlen',
                        style: DesignTextStyle.subtitle,
                      ),
                      SizedBox(height: tokens.spaceMd),
                      DesignComparisonTable(columns: columns, rows: kpiRows),
                    ],
                  ),
                ),
                SizedBox(height: tokens.spaceLg),
                DesignCard(
                  margin: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const DesignText(
                        'Bundesländer-Vergleich',
                        style: DesignTextStyle.subtitle,
                      ),
                      SizedBox(height: tokens.spaceMd),
                      DesignComparisonTable(columns: columns, rows: subRows),
                    ],
                  ),
                ),
                SizedBox(height: tokens.spaceLg),
                const DesignText(
                  'Kennzeichen-Übersicht',
                  style: DesignTextStyle.subtitle,
                ),
                SizedBox(height: tokens.spaceSm),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: Row(
                    children: <Widget>[
                      DesignChip(
                        label: 'Gemeinsam ($bothCount)',
                        selected: _overlapFilter == _OverlapFilter.both,
                        onTap: () => setState(
                          () => _overlapFilter = _OverlapFilter.both,
                        ),
                      ),
                      SizedBox(width: tokens.spaceXs),
                      DesignChip(
                        label: 'Nur $leftLabel ($onlyLeftCount)',
                        selected: _overlapFilter == _OverlapFilter.onlyLeft,
                        onTap: () => setState(
                          () => _overlapFilter = _OverlapFilter.onlyLeft,
                        ),
                      ),
                      SizedBox(width: tokens.spaceXs),
                      DesignChip(
                        label: 'Nur $rightLabel ($onlyRightCount)',
                        selected: _overlapFilter == _OverlapFilter.onlyRight,
                        onTap: () => setState(
                          () => _overlapFilter = _OverlapFilter.onlyRight,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: tokens.spaceSm),
                DesignTextField(
                  controller: _search,
                  hint: 'Kürzel oder Region filtern…',
                  prefixIcon: Icons.search_rounded,
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
          if (filteredPlates.isEmpty)
            SliverPadding(
              padding: EdgeInsets.all(tokens.spaceXl),
              sliver: SliverToBoxAdapter(
                child: DesignText(
                  'Keine Kennzeichen in dieser Kategorie.',
                  style: DesignTextStyle.body,
                  color: tokens.textLow,
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                tokens.spaceLg,
                0,
                tokens.spaceLg,
                tokens.spaceXl,
              ),
              sliver: SliverList.separated(
                itemCount: filteredPlates.length,
                separatorBuilder: (_, _) => SizedBox(height: tokens.spaceSm),
                itemBuilder: (ctx, idx) {
                  final item = filteredPlates[idx];
                  return DesignCard(
                    margin: EdgeInsets.zero,
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.spaceMd,
                      vertical: tokens.spaceSm,
                    ),
                    onTap: () => context.push(
                      '/arcade/kennzeichensammler/plate/${item.id}',
                    ),
                    child: Row(
                      children: <Widget>[
                        LicensePlateMiniBadge(
                          code: item.code,
                          countryCode: item.countryCode,
                          caught: _overlapFilter == _OverlapFilter.both,
                        ),
                        SizedBox(width: tokens.spaceMd),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              DesignText(
                                item.regionName,
                                style: DesignTextStyle.body,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                linkify: false,
                              ),
                              DesignText(
                                '${item.subdivision} · ${item.category.label}',
                                style: DesignTextStyle.label,
                                color: tokens.textLow,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: tokens.textLow,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  String _formatCatchDay(LicensePlateUserCatch? c) {
    if (c == null) return '–';
    return formatDateInZone(parseApiInstant(c.caughtAt), c.timezone);
  }
}

class _PlayerHeader extends StatelessWidget {
  const _PlayerHeader({
    required this.profile,
    required this.score,
    required this.onTap,
  });

  final LicensePlateUserProfile profile;
  final int score;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusMd),
      semanticLabel: '${profile.user.displayName} Profil öffnen',
      child: Padding(
        padding: EdgeInsets.all(tokens.spaceXs),
        child: Column(
          children: <Widget>[
            DesignAvatar(
              imageUrl: profile.user.image,
              name: profile.user.displayName,
              size: 52,
            ),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              profile.user.displayName,
              style: DesignTextStyle.body,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              linkify: false,
            ),
            DesignText(
              '$score Funde',
              style: DesignTextStyle.label,
              color: tokens.primary,
            ),
          ],
        ),
      ),
    );
  }
}
