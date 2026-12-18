import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_metric_bar.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/game_models.dart';
import '../utils/deadlock_analytics.dart';
import '../utils/game_format.dart';
import 'game_result_badge.dart';

enum _DeadlockHeroSort {
  matches('Spiele'),
  time('Spielzeit'),
  winRate('Winrate'),
  kda('KDA'),
  netWorth('Netto/Min.'),
  damage('Schaden/Min.'),
  accuracy('Genauigkeit'),
  lastPlayed('Zuletzt');

  const _DeadlockHeroSort(this.label);

  final String label;
}

/// Erweiterter Helden-Browser für Deadlock mit Suche, Filtern (Min. Spiele,
/// Winrate ≥ 50 %, Rollen/Tags), 8 Sortierungen und Helden-Detail-Sheet.
class DeadlockHeroesTab extends StatefulWidget {
  const DeadlockHeroesTab({
    required this.heroes,
    required this.matches,
    required this.timezone,
    this.onOpenMatchDetail,
    super.key,
  });

  final List<DeadlockHeroStat> heroes;
  final List<DeadlockMatch> matches;
  final String timezone;
  final ValueChanged<String>? onOpenMatchDetail;

  @override
  State<DeadlockHeroesTab> createState() => _DeadlockHeroesTabState();
}

class _DeadlockHeroesTabState extends State<DeadlockHeroesTab> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  _DeadlockHeroSort _sort = _DeadlockHeroSort.matches;
  bool _minFiveMatches = false;
  bool _onlyPositiveWinRate = false;
  String? _selectedTag;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<String> get _availableTags {
    final set = <String>{};
    for (final hero in widget.heroes) {
      if (hero.heroRole != null && hero.heroRole!.isNotEmpty) {
        set.add(hero.heroRole!);
      }
      set.addAll(hero.heroTags);
    }
    final list = set.toList()..sort();
    return list;
  }

  List<DeadlockHeroStat> get _filtered {
    final q = _query.trim().toLowerCase();
    final result = widget.heroes.where((hero) {
      if (hero.matchesPlayed <= 0) return false;
      if (_minFiveMatches && hero.matchesPlayed < 5) return false;
      if (_onlyPositiveWinRate && hero.winRate < 0.5) return false;
      if (_selectedTag != null) {
        final hasRole = hero.heroRole == _selectedTag;
        final hasTag = hero.heroTags.contains(_selectedTag);
        if (!hasRole && !hasTag) return false;
      }
      if (q.isNotEmpty) {
        final inName = hero.displayName.toLowerCase().contains(q);
        final inRole = (hero.heroRole ?? '').toLowerCase().contains(q);
        final inTags = hero.heroTags.any((t) => t.toLowerCase().contains(q));
        if (!inName && !inRole && !inTags) return false;
      }
      return true;
    }).toList();

    result.sort(_compare);
    return result;
  }

  int _compare(DeadlockHeroStat a, DeadlockHeroStat b) {
    return switch (_sort) {
      _DeadlockHeroSort.matches => b.matchesPlayed.compareTo(a.matchesPlayed),
      _DeadlockHeroSort.time => b.timePlayedSeconds.compareTo(
        a.timePlayedSeconds,
      ),
      _DeadlockHeroSort.winRate => b.winRate.compareTo(a.winRate),
      _DeadlockHeroSort.kda => b.kda.compareTo(a.kda),
      _DeadlockHeroSort.netWorth => (b.networthPerMin ?? -1).compareTo(
        a.networthPerMin ?? -1,
      ),
      _DeadlockHeroSort.damage => (b.damagePerMin ?? -1).compareTo(
        a.damagePerMin ?? -1,
      ),
      _DeadlockHeroSort.accuracy => (b.accuracy ?? -1).compareTo(
        a.accuracy ?? -1,
      ),
      _DeadlockHeroSort.lastPlayed => (b.lastPlayed ?? '').compareTo(
        a.lastPlayed ?? '',
      ),
    };
  }

  void _openHeroDetail(DeadlockHeroStat hero) {
    final heroMatches = widget.matches
        .where((m) => m.heroId == hero.heroId)
        .take(8)
        .toList(growable: false);
    showDesignSheet<void>(
      context: context,
      child: _DeadlockHeroDetailSheet(
        hero: hero,
        recentMatches: heroMatches,
        timezone: widget.timezone,
        onOpenMatchDetail: widget.onOpenMatchDetail,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (widget.heroes.isEmpty) {
      return Padding(
        padding: EdgeInsets.all(tokens.spaceXl),
        child: DesignText(
          'Noch keine Helden-Statistiken.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
          textAlign: TextAlign.center,
        ),
      );
    }

    final tags = _availableTags;
    final heroes = _filtered;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesignTextField(
            hint: 'Held suchen',
            controller: _search,
            prefixIcon: Icons.search_rounded,
            onChanged: (value) => setState(() => _query = value),
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceXs,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              DesignChip(
                label: 'Min. 5 Spiele',
                selected: _minFiveMatches,
                onTap: () => setState(() => _minFiveMatches = !_minFiveMatches),
              ),
              DesignChip(
                label: 'Winrate ≥ 50 %',
                selected: _onlyPositiveWinRate,
                onTap: () => setState(
                  () => _onlyPositiveWinRate = !_onlyPositiveWinRate,
                ),
              ),
              for (final tag in tags.take(6))
                DesignChip(
                  label: tag,
                  selected: _selectedTag == tag,
                  onTap: () => setState(
                    () => _selectedTag = _selectedTag == tag ? null : tag,
                  ),
                ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          Align(
            alignment: Alignment.centerLeft,
            child: DesignTabBar(
              size: DesignTabBarSize.compact,
              scrollable: true,
              index: _DeadlockHeroSort.values.indexOf(_sort),
              onChanged: (index) =>
                  setState(() => _sort = _DeadlockHeroSort.values[index]),
              items: <DesignTabBarItem>[
                for (final sort in _DeadlockHeroSort.values)
                  DesignTabBarItem(label: sort.label),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          DesignText(
            '${heroes.length} von ${widget.heroes.length} Helden · '
            'Tippe für Detailwerte',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          if (heroes.isEmpty)
            DesignCard(
              margin: EdgeInsets.zero,
              child: DesignText(
                'Kein Held passt zu den aktuellen Filtern.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            )
          else
            for (var i = 0; i < heroes.length; i++) ...<Widget>[
              if (i > 0) SizedBox(height: tokens.spaceMd),
              _HeroCard(
                hero: heroes[i],
                timezone: widget.timezone,
                onTap: () => _openHeroDetail(heroes[i]),
              ),
            ],
        ],
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.hero,
    required this.timezone,
    required this.onTap,
  });

  final DeadlockHeroStat hero;
  final String timezone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final lastPlayed = hero.lastPlayed;
    return DesignCard(
      margin: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              DesignAvatar(
                imageUrl: hero.heroIconUrl,
                name: hero.displayName,
                size: 42,
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: DesignText(
                            hero.displayName,
                            style: DesignTextStyle.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (hero.heroRole != null &&
                            hero.heroRole!.isNotEmpty) ...<Widget>[
                          SizedBox(width: tokens.spaceXs),
                          DesignBadge(label: hero.heroRole!),
                        ],
                      ],
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      '${hero.matchesPlayed} Spiele · '
                      '${hero.wins} S / ${hero.losses} N'
                      '${lastPlayed != null ? ' · ${formatDateInZone(parseApiInstant(lastPlayed), timezone)}' : ''}',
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
          SizedBox(height: tokens.spaceMd),
          DesignMetricBar(
            label: 'Winrate',
            fraction: hero.winRate,
            valueText: formatPercent(hero.winRate, digits: 1),
            color: hero.winRate >= 0.5 ? tokens.success : tokens.danger,
          ),
          SizedBox(height: tokens.spaceMd),
          Row(
            children: <Widget>[
              Expanded(
                child: _metric(
                  tokens,
                  'KDA',
                  formatDecimal(hero.kda, digits: 2),
                ),
              ),
              Expanded(
                child: _metric(
                  tokens,
                  'Netto/Min.',
                  hero.networthPerMin == null
                      ? '–'
                      : formatInt(hero.networthPerMin!.round()),
                ),
              ),
              Expanded(
                child: _metric(
                  tokens,
                  'Schaden/Min.',
                  hero.damagePerMin == null
                      ? '–'
                      : formatInt(hero.damagePerMin!.round()),
                ),
              ),
              Expanded(
                child: _metric(
                  tokens,
                  'Genauigkeit',
                  hero.accuracy == null ? '–' : formatPercent(hero.accuracy!),
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Spielzeit ${formatPlayedDuration(hero.timePlayedSeconds)}'
            '${hero.endingLevel != null ? ' · Ø-Endlevel ${formatDecimal(hero.endingLevel!, digits: 1)}' : ''}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
        ],
      ),
    );
  }

  Widget _metric(DesignTokens tokens, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        DesignText(
          value,
          style: DesignTextStyle.body,
          color: tokens.textHigh,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        DesignText(
          label,
          style: DesignTextStyle.label,
          color: tokens.textLow,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _DeadlockHeroDetailSheet extends StatelessWidget {
  const _DeadlockHeroDetailSheet({
    required this.hero,
    required this.recentMatches,
    required this.timezone,
    this.onOpenMatchDetail,
  });

  final DeadlockHeroStat hero;
  final List<DeadlockMatch> recentMatches;
  final String timezone;
  final ValueChanged<String>? onOpenMatchDetail;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final maxDmg = math.max(
      1.0,
      math.max(hero.damagePerMin ?? 0, hero.damageTakenPerMin ?? 0),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            DesignAvatar(
              imageUrl: hero.heroCardUrl ?? hero.heroIconUrl,
              name: hero.displayName,
              size: 56,
            ),
            SizedBox(width: tokens.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  DesignText(hero.displayName, style: DesignTextStyle.title),
                  SizedBox(height: tokens.spaceXs),
                  DesignText(
                    '${hero.matchesPlayed} Spiele · '
                    '${hero.wins} S / ${hero.losses} N · '
                    '${formatPercent(hero.winRate, digits: 1)}',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                  if (hero.heroRole != null ||
                      hero.heroTags.isNotEmpty) ...<Widget>[
                    SizedBox(height: tokens.spaceXs),
                    Wrap(
                      spacing: tokens.spaceXs,
                      runSpacing: tokens.spaceXs,
                      children: <Widget>[
                        if (hero.heroRole != null)
                          DesignBadge(
                            label: hero.heroRole!,
                            color: tokens.primary,
                          ),
                        for (final tag in hero.heroTags.take(4))
                          DesignBadge(label: tag),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.spaceLg),
        const DesignText('Kampf & Präzision', style: DesignTextStyle.subtitle),
        SizedBox(height: tokens.spaceSm),
        _grid(tokens, <({String label, String value})>[
          (label: 'KDA', value: formatDecimal(hero.kda, digits: 2)),
          (
            label: 'K / D / A',
            value: '${hero.kills} / ${hero.deaths} / ${hero.assists}',
          ),
          (
            label: 'Kills/Min.',
            value: hero.killsPerMin == null
                ? '–'
                : formatDecimal(hero.killsPerMin!, digits: 2),
          ),
          (
            label: 'Tode/Min.',
            value: hero.deathsPerMin == null
                ? '–'
                : formatDecimal(hero.deathsPerMin!, digits: 2),
          ),
          (
            label: 'Assists/Min.',
            value: hero.assistsPerMin == null
                ? '–'
                : formatDecimal(hero.assistsPerMin!, digits: 2),
          ),
          (
            label: 'Genauigkeit',
            value: hero.accuracy == null ? '–' : formatPercent(hero.accuracy!),
          ),
        ]),
        SizedBox(height: tokens.spaceLg),
        const DesignText('Schaden & Ökonomie', style: DesignTextStyle.subtitle),
        SizedBox(height: tokens.spaceSm),
        if (hero.damagePerMin != null ||
            hero.damageTakenPerMin != null) ...<Widget>[
          DesignMetricBar(
            label: 'Schaden ausgeteilt/Min.',
            fraction: (hero.damagePerMin ?? 0) / maxDmg,
            valueText: hero.damagePerMin == null
                ? '–'
                : formatInt(hero.damagePerMin!.round()),
            color: tokens.success,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignMetricBar(
            label: 'Schaden eingesteckt/Min.',
            fraction: (hero.damageTakenPerMin ?? 0) / maxDmg,
            valueText: hero.damageTakenPerMin == null
                ? '–'
                : formatInt(hero.damageTakenPerMin!.round()),
            color: tokens.danger,
          ),
          SizedBox(height: tokens.spaceMd),
        ],
        _grid(tokens, <({String label, String value})>[
          (
            label: 'Netto/Min.',
            value: hero.networthPerMin == null
                ? '–'
                : formatInt(hero.networthPerMin!.round()),
          ),
          (
            label: 'Last Hits/Min.',
            value: hero.lastHitsPerMin == null
                ? '–'
                : formatDecimal(hero.lastHitsPerMin!, digits: 1),
          ),
          (
            label: 'Denies/Min.',
            value: hero.deniesPerMin == null
                ? '–'
                : formatDecimal(hero.deniesPerMin!, digits: 2),
          ),
          (
            label: 'Spielzeit',
            value: formatPlayedDuration(hero.timePlayedSeconds),
          ),
          (
            label: 'Ø-Endlevel',
            value: hero.endingLevel == null
                ? '–'
                : formatDecimal(hero.endingLevel!, digits: 1),
          ),
        ]),
        if (recentMatches.isNotEmpty) ...<Widget>[
          SizedBox(height: tokens.spaceLg),
          const DesignText(
            'Letzte Matches mit diesem Helden',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceSm),
          for (var i = 0; i < recentMatches.length; i++) ...<Widget>[
            if (i > 0) const DesignDivider(),
            _matchRow(context, tokens, recentMatches[i]),
          ],
        ],
      ],
    );
  }

  Widget _grid(
    DesignTokens tokens,
    List<({String label, String value})> items,
  ) {
    return Wrap(
      spacing: tokens.spaceLg,
      runSpacing: tokens.spaceSm,
      children: <Widget>[
        for (final item in items)
          SizedBox(
            width: 112,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DesignText(
                  item.value,
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                ),
                DesignText(
                  item.label,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _matchRow(
    BuildContext context,
    DesignTokens tokens,
    DeadlockMatch match,
  ) {
    final canOpen =
        onOpenMatchDetail != null &&
        match.matchId != null &&
        match.matchId!.isNotEmpty;
    return PressScale(
      onTap: canOpen
          ? () {
              Navigator.of(context).pop();
              onOpenMatchDetail!(match.matchId!);
            }
          : null,
      borderRadius: BorderRadius.circular(tokens.radiusMd),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  DesignText(
                    '${match.kills} / ${match.deaths} / ${match.assists} · '
                    '${formatInt(match.netWorthPerMin.round())} Netto/Min.',
                    style: DesignTextStyle.body,
                  ),
                  if (match.startTime != null)
                    DesignText(
                      '${formatDateTimeInZone(parseApiInstant(match.startTime!), timezone)}'
                      ' · ${formatMatchDuration(match.matchDurationSeconds)}',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                ],
              ),
            ),
            GameResultBadge(outcome: match.outcome),
            if (canOpen) ...<Widget>[
              SizedBox(width: tokens.spaceXs),
              Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: tokens.textLow,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Community-Helden-Tab: Aggregierte Helden über alle Beyond-Spieler inkl.
/// „Beyond-Main“ pro Held.
class DeadlockCommunityHeroesTab extends StatefulWidget {
  const DeadlockCommunityHeroesTab({
    required this.heroes,
    required this.onTapPlayer,
    super.key,
  });

  final List<DeadlockCommunityHero> heroes;
  final ValueChanged<String> onTapPlayer;

  @override
  State<DeadlockCommunityHeroesTab> createState() =>
      _DeadlockCommunityHeroesTabState();
}

enum _CommunityHeroSort {
  matches('Spiele'),
  winRate('Winrate'),
  kda('KDA'),
  time('Spielzeit');

  const _CommunityHeroSort(this.label);

  final String label;
}

class _DeadlockCommunityHeroesTabState
    extends State<DeadlockCommunityHeroesTab> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  _CommunityHeroSort _sort = _CommunityHeroSort.matches;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final q = _query.trim().toLowerCase();
    final list =
        widget.heroes
            .where(
              (hero) => q.isEmpty || hero.displayName.toLowerCase().contains(q),
            )
            .toList()
          ..sort((a, b) {
            return switch (_sort) {
              _CommunityHeroSort.matches => b.matchesPlayed.compareTo(
                a.matchesPlayed,
              ),
              _CommunityHeroSort.winRate => b.winRate.compareTo(a.winRate),
              _CommunityHeroSort.kda => b.kda.compareTo(a.kda),
              _CommunityHeroSort.time => b.timePlayedSeconds.compareTo(
                a.timePlayedSeconds,
              ),
            };
          });

    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesignTextField(
            hint: 'Held suchen',
            controller: _search,
            prefixIcon: Icons.search_rounded,
            onChanged: (value) => setState(() => _query = value),
          ),
          SizedBox(height: tokens.spaceSm),
          Align(
            alignment: Alignment.centerLeft,
            child: DesignTabBar(
              size: DesignTabBarSize.compact,
              scrollable: true,
              index: _CommunityHeroSort.values.indexOf(_sort),
              onChanged: (index) =>
                  setState(() => _sort = _CommunityHeroSort.values[index]),
              items: <DesignTabBarItem>[
                for (final sort in _CommunityHeroSort.values)
                  DesignTabBarItem(label: sort.label),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          if (list.isEmpty)
            DesignCard(
              margin: EdgeInsets.zero,
              child: DesignText(
                'Keine Helden gefunden.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            )
          else
            for (var i = 0; i < list.length; i++) ...<Widget>[
              if (i > 0) SizedBox(height: tokens.spaceMd),
              _communityHeroCard(tokens, list[i]),
            ],
        ],
      ),
    );
  }

  Widget _communityHeroCard(DesignTokens tokens, DeadlockCommunityHero hero) {
    final top = hero.topPlayer;
    return DesignCard(
      margin: EdgeInsets.zero,
      onTap: top != null ? () => widget.onTapPlayer(top.userId) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              DesignAvatar(
                imageUrl: hero.iconUrl,
                name: hero.displayName,
                size: 40,
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(
                      hero.displayName,
                      style: DesignTextStyle.subtitle,
                    ),
                    DesignText(
                      '${hero.matchesPlayed} Spiele · ${hero.playerCount} Spieler · '
                      'Ø-KDA ${formatDecimal(hero.kda, digits: 2)}',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
              DesignText(
                formatPercent(hero.winRate, digits: 1),
                style: DesignTextStyle.subtitle,
                color: hero.winRate >= 0.5 ? tokens.success : tokens.danger,
              ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          DesignMetricBar(
            label: 'Community-Winrate',
            fraction: hero.winRate,
            valueText: '${hero.wins} S / ${hero.losses} N',
            color: hero.winRate >= 0.5 ? tokens.success : tokens.danger,
          ),
          if (top != null) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            Row(
              children: <Widget>[
                DesignAvatar(
                  imageUrl: top.imageUrl,
                  name: top.displayName,
                  size: 20,
                ),
                SizedBox(width: tokens.spaceXs),
                Expanded(
                  child: DesignText(
                    'Beyond-Main: ${top.displayName} (${hero.topPlayerMatches} Spiele)',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: tokens.textLow,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
