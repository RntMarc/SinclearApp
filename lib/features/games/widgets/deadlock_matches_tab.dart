import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_picker_field.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../models/game_models.dart';
import '../utils/game_format.dart';
import 'game_result_badge.dart';

enum _OutcomeFilter {
  all('Alle'),
  wins('Siege'),
  losses('Niederlagen');

  const _OutcomeFilter(this.label);

  final String label;
}

/// Match-History mit Ergebnis-, Helden- und Beyond-Squad-Filtern sowie
/// Sprung in die Match-Details (`/karriere/deadlock/match/:matchId`).
class DeadlockMatchesTab extends StatefulWidget {
  const DeadlockMatchesTab({
    required this.matches,
    required this.timezone,
    this.squadmatesByMatch = const <String, List<GamePlayer>>{},
    this.onOpenMatchDetail,
    super.key,
  });

  final List<DeadlockMatch> matches;
  final String timezone;
  final Map<String, List<GamePlayer>> squadmatesByMatch;
  final ValueChanged<String>? onOpenMatchDetail;

  @override
  State<DeadlockMatchesTab> createState() => _DeadlockMatchesTabState();
}

class _DeadlockMatchesTabState extends State<DeadlockMatchesTab> {
  _OutcomeFilter _outcome = _OutcomeFilter.all;
  bool _onlyWithSquad = false;
  int? _heroFilter;

  List<({int heroId, String name})> get _heroOptions {
    final map = <int, String>{};
    for (final match in widget.matches) {
      map.putIfAbsent(match.heroId, () => match.displayName);
    }
    final list = map.entries.map((e) => (heroId: e.key, name: e.value)).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  List<DeadlockMatch> get _filtered {
    return widget.matches
        .where((match) {
          if (_outcome == _OutcomeFilter.wins &&
              match.outcome != MatchOutcome.win) {
            return false;
          }
          if (_outcome == _OutcomeFilter.losses &&
              match.outcome != MatchOutcome.loss) {
            return false;
          }
          if (_heroFilter != null && match.heroId != _heroFilter) {
            return false;
          }
          if (_onlyWithSquad) {
            final mates = widget.squadmatesByMatch[match.matchId];
            if (mates == null || mates.isEmpty) return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (widget.matches.isEmpty) {
      return Padding(
        padding: EdgeInsets.all(tokens.spaceXl),
        child: DesignText(
          'Noch keine Matches im Cache.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
          textAlign: TextAlign.center,
        ),
      );
    }

    final heroOptions = _heroOptions;
    final hasSquadMatches = widget.squadmatesByMatch.isNotEmpty;
    final matches = _filtered;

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
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              DesignTabBar(
                size: DesignTabBarSize.compact,
                scrollable: true,
                index: _OutcomeFilter.values.indexOf(_outcome),
                onChanged: (index) =>
                    setState(() => _outcome = _OutcomeFilter.values[index]),
                items: <DesignTabBarItem>[
                  for (final filter in _OutcomeFilter.values)
                    DesignTabBarItem(label: filter.label),
                ],
              ),
              if (hasSquadMatches)
                DesignChip(
                  label: 'Mit Beyond',
                  selected: _onlyWithSquad,
                  onTap: () => setState(() => _onlyWithSquad = !_onlyWithSquad),
                ),
            ],
          ),
          if (heroOptions.length > 1) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            DesignPickerField(
              hint: 'Held',
              prefixIcon: Icons.shield_rounded,
              value: _heroFilter == null ? '' : '$_heroFilter',
              items: <DesignPickerItem>[
                const DesignPickerItem(value: '', label: 'Alle Helden'),
                for (final hero in heroOptions)
                  DesignPickerItem(value: '${hero.heroId}', label: hero.name),
              ],
              onChanged: (value) {
                setState(
                  () =>
                      _heroFilter = value.isEmpty ? null : int.tryParse(value),
                );
              },
            ),
          ],
          SizedBox(height: tokens.spaceSm),
          DesignText(
            '${matches.length} ${matches.length == 1 ? 'Match' : 'Matches'}'
            '${widget.onOpenMatchDetail != null ? ' · Tippe für Scoreboard & Items' : ''}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          if (matches.isEmpty)
            DesignCard(
              margin: EdgeInsets.zero,
              child: DesignText(
                'Kein Match passt zu den aktiven Filtern.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            )
          else
            for (var i = 0; i < matches.length; i++) ...<Widget>[
              if (i > 0) SizedBox(height: tokens.spaceMd),
              _MatchCard(
                match: matches[i],
                timezone: widget.timezone,
                squadmates:
                    widget.squadmatesByMatch[matches[i].matchId] ??
                    const <GamePlayer>[],
                onTap:
                    widget.onOpenMatchDetail != null &&
                        matches[i].matchId != null &&
                        matches[i].matchId!.isNotEmpty
                    ? () => widget.onOpenMatchDetail!(matches[i].matchId!)
                    : null,
              ),
            ],
        ],
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({
    required this.match,
    required this.timezone,
    required this.squadmates,
    this.onTap,
  });

  final DeadlockMatch match;
  final String timezone;
  final List<GamePlayer> squadmates;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              DesignAvatar(
                imageUrl: match.heroIconUrl,
                name: match.displayName,
                size: 40,
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(
                      match.displayName,
                      style: DesignTextStyle.body,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      _subtitle(),
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              GameResultBadge(outcome: match.outcome),
              if (onTap != null) ...<Widget>[
                SizedBox(width: tokens.spaceXs),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: tokens.textLow,
                ),
              ],
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          Row(
            children: <Widget>[
              Expanded(
                child: _metric(
                  tokens,
                  'K / D / A',
                  '${match.kills} / ${match.deaths} / ${match.assists}',
                ),
              ),
              Expanded(
                child: _metric(
                  tokens,
                  'KDA',
                  formatDecimal(match.kda, digits: 2),
                ),
              ),
              Expanded(
                child: _metric(
                  tokens,
                  'Netto/Min.',
                  formatInt(match.netWorthPerMin.round()),
                ),
              ),
              Expanded(
                child: _metric(
                  tokens,
                  'LH / DN',
                  '${match.lastHits} / ${match.denies}',
                ),
              ),
              Expanded(
                child: _metric(
                  tokens,
                  'Dauer',
                  formatMatchDuration(match.matchDurationSeconds),
                ),
              ),
            ],
          ),
          if (squadmates.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: <Widget>[
                DesignBadge(
                  label:
                      'Mit ${squadmates.map((p) => p.displayName).join(', ')}',
                  color: tokens.primary,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _subtitle() {
    final parts = <String>[];
    if (match.startTime != null) {
      parts.add(
        formatDateTimeInZone(parseApiInstant(match.startTime!), timezone),
      );
    }
    final mode = match.gameModeLabel;
    if (mode != null) parts.add(mode);
    if (match.heroLevel > 0) parts.add('Lvl ${match.heroLevel}');
    return parts.join(' · ');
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
