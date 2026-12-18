import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/app_scope.dart';
import 'package:flutter/foundation.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_comparison_table.dart';
import '../../../design/widgets/composite/design_picker_field.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../user/models/user_models.dart';
import '../models/game_catalog.dart';
import '../models/game_models.dart';
import '../utils/game_error_messages.dart';
import '../utils/game_format.dart';
import '../utils/minecraft_stats_sort.dart';
import '../widgets/minecraft_sort_chips.dart';
import '../widgets/player_picker_sheet.dart';

enum _SharedHeroMetric {
  winRate('Winrate'),
  kda('KDA'),
  netWorth('Netto/Min.'),
  damage('Schaden/Min.'),
  matches('Spiele');

  const _SharedHeroMetric(this.label);

  final String label;
}

/// Stellt zwei Spieler anhand ihrer Kennzahlen gegenüber.
class GameCompareScreen extends StatefulWidget {
  const GameCompareScreen({
    required this.game,
    required this.userIds,
    this.initialServerId,
    this.initialWorld,
    super.key,
  });

  final String game;
  final List<String> userIds;
  final String? initialServerId;
  final String? initialWorld;

  @override
  State<GameCompareScreen> createState() => _GameCompareScreenState();
}

class _GameCompareScreenState extends State<GameCompareScreen> {
  List<GamePlayer> _players = const <GamePlayer>[];
  bool _loading = true;
  String? _error;

  bool _hasLoaded = false;

  final TextEditingController _statSearch = TextEditingController();
  String _statQuery = '';
  MinecraftStatSort _statSort = MinecraftStatSort.grouped;
  _SharedHeroMetric _heroCompareMetric = _SharedHeroMetric.winRate;
  late String? _serverFilter = _clean(widget.initialServerId);
  late String? _worldFilter = _serverFilter == null
      ? null
      : _clean(widget.initialWorld);

  static String? _clean(String? raw) {
    final trimmed = raw?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  @override
  void dispose() {
    _statSearch.dispose();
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
  void didUpdateWidget(covariant GameCompareScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game != widget.game) {
      _statQuery = '';
      _statSort = MinecraftStatSort.grouped;
      _statSearch.clear();
    }
    if (oldWidget.initialServerId != widget.initialServerId ||
        oldWidget.initialWorld != widget.initialWorld) {
      _serverFilter = _clean(widget.initialServerId);
      _worldFilter = _serverFilter == null ? null : _clean(widget.initialWorld);
    }
    if (!listEquals(oldWidget.userIds, widget.userIds) ||
        oldWidget.game != widget.game) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final scope = AppScope.of(context);
      final ids = widget.userIds.take(2).toList();
      if (ids.length < 2) {
        setState(() {
          _loading = false;
          _error = 'Bitte wähle zwei Spieler zum Vergleichen aus.';
        });
        return;
      }

      final stats = await scope.games.batchStats(widget.game, ids);
      final byUser = <String, GameStatsResponse>{
        for (final entry in stats) entry.userId: entry,
      };
      final users = <String, UserBasePublic>{
        for (final user in await scope.user.listAll()) user.id: user,
      };

      final players = <GamePlayer>[];
      for (final id in ids) {
        final statsEntry = byUser[id];
        final user = users[id];
        if (statsEntry == null || !_hasComparableStats(statsEntry)) continue;
        players.add(
          GamePlayer(
            userId: id,
            displayName:
                statsEntry.minecraft?.playerName ??
                user?.displayName ??
                'Spieler',
            imageUrl: user?.image,
            stats: statsEntry,
          ),
        );
      }

      if (!mounted) return;
      if (players.length < 2) {
        setState(() {
          _loading = false;
          _error = 'Mindestens einer der Spieler hat keine Spieldaten.';
        });
        return;
      }
      setState(() {
        _players = players;
        _loading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load comparison',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = gameErrorMessage(e);
      });
    }
  }

  /// Minecraft gilt erst mit mindestens einer Quelle als vergleichbar.
  bool _hasComparableStats(GameStatsResponse stats) {
    final minecraft = stats.minecraft;
    if (minecraft != null) return minecraft.sources.isNotEmpty;
    return stats.stats != null;
  }

  Future<void> _pickOpponent() async {
    if (_players.isEmpty) return;
    final first = _players.first;
    final player = await showGamePlayerPicker(
      context,
      game: widget.game,
      excludedUserIds: <String>{first.userId},
      title: 'Gegner wählen',
    );
    if (player == null || !mounted) return;
    final query = <String, String>{
      'userIds': '${first.userId},${player.userId}',
      'server': ?_serverFilter,
      'welt': ?_worldFilter,
    };
    context.replace(
      Uri(
        path: '/karriere/${widget.game}/vergleich',
        queryParameters: query,
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final game = gameForSlug(widget.game);

    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              onPressed: () => context.pop(),
            ),
            title: 'Vergleich',
          ),
          Expanded(
            child: _loading
                ? Center(
                    child: DesignSpinner(color: tokens.primary),
                  )
                : _error != null
                ? _errorState(context)
                : _content(context, game?.name ?? widget.game),
          ),
        ],
      ),
    );
  }

  Widget _errorState(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return ListView(
      children: <Widget>[
        SizedBox(height: tokens.spaceXl),
        Icon(Icons.error_outline_rounded, size: 48, color: tokens.danger),
        SizedBox(height: tokens.spaceSm),
        DesignText(_error!, textAlign: TextAlign.center),
        SizedBox(height: tokens.spaceLg),
        Center(
          child: DesignButton(
            label: 'Erneut versuchen',
            variant: DesignButtonVariant.outlined,
            onPressed: _load,
          ),
        ),
      ],
    );
  }

  MinecraftStats _scopedMinecraft(GamePlayer player) {
    final stats = player.minecraft ?? const MinecraftStats();
    return stats.forServer(_serverFilter, world: _worldFilter);
  }

  List<String> _availableServerIds(GamePlayer left, GamePlayer right) {
    final ids = <String>{
      ...?left.minecraft?.serverIds,
      ...?right.minecraft?.serverIds,
      ?_serverFilter,
    };
    return ids.toList()..sort();
  }

  List<String> _availableWorlds(GamePlayer left, GamePlayer right) {
    final server = _serverFilter;
    if (server == null) return const <String>[];
    final worlds = <String>{
      ...?left.minecraft?.worldsForServer(server),
      ...?right.minecraft?.worldsForServer(server),
      ?_worldFilter,
    };
    return worlds.toList()..sort();
  }

  Widget _content(BuildContext context, String title) {
    final tokens = DesignTheme.of(context);
    final left = _players[0];
    final right = _players[1];
    final isMinecraft = widget.game == 'minecraft';
    final servers = isMinecraft
        ? _availableServerIds(left, right)
        : const <String>[];
    final worlds = isMinecraft
        ? _availableWorlds(left, right)
        : const <String>[];
    final sharedHeroes = isMinecraft
        ? const <_SharedHero>[]
        : _sharedHeroes(left, right);
    final statItems = isMinecraft
        ? _statCompareItems(left, right)
        : const <Object>[];

    return DesignRefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: Row(
                children: <Widget>[
                  Expanded(child: _playerTile(context, left)),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: tokens.spaceSm),
                    child: DesignText(
                      'VS',
                      style: DesignTextStyle.label,
                      color: tokens.primary,
                    ),
                  ),
                  Expanded(child: _playerTile(context, right)),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(child: SizedBox(height: tokens.spaceMd)),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: DesignText(title, style: DesignTextStyle.title),
            ),
          ),
          if (isMinecraft && servers.isNotEmpty) ...<Widget>[
            SliverToBoxAdapter(child: SizedBox(height: tokens.spaceSm)),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    DesignPickerField(
                      hint: 'Server',
                      prefixIcon: Icons.dns_rounded,
                      value: _serverFilter ?? '',
                      items: <DesignPickerItem>[
                        const DesignPickerItem(value: '', label: 'Alle Server'),
                        for (final server in servers)
                          DesignPickerItem(value: server, label: server),
                      ],
                      onChanged: (value) => setState(() {
                        _serverFilter = value.isEmpty ? null : value;
                        _worldFilter = null;
                      }),
                    ),
                    if (worlds.length > 1) ...<Widget>[
                      SizedBox(height: tokens.spaceSm),
                      DesignPickerField(
                        hint: 'Welt',
                        prefixIcon: Icons.public_rounded,
                        value: _worldFilter ?? '',
                        items: <DesignPickerItem>[
                          const DesignPickerItem(
                            value: '',
                            label: 'Alle Welten',
                          ),
                          for (final world in worlds)
                            DesignPickerItem(value: world, label: world),
                        ],
                        onChanged: (value) => setState(() {
                          _worldFilter = value.isEmpty ? null : value;
                        }),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          SliverToBoxAdapter(child: SizedBox(height: tokens.spaceMd)),
          if (!isMinecraft) ...<Widget>[
            SliverToBoxAdapter(
              child: _deadlockVisualComparisonCard(context, left, right),
            ),
            SliverToBoxAdapter(child: SizedBox(height: tokens.spaceMd)),
          ],
          SliverToBoxAdapter(
            child: DesignCard(
              child: DesignComparisonTable(
                columns: <String>[left.displayName, right.displayName],
                rows: isMinecraft
                    ? _minecraftRows(left, right)
                    : _deadlockRows(left, right),
              ),
            ),
          ),
          if (isMinecraft)
            for (final child in _sharedSourceSection(context, left, right))
              SliverToBoxAdapter(child: child)
          else if (sharedHeroes.isNotEmpty)
            for (final child in _sharedHeroSection(context, left, right))
              SliverToBoxAdapter(child: child),
          if (isMinecraft)
            ..._minecraftStatCompareSlivers(context, left, right, statItems),
          SliverToBoxAdapter(child: SizedBox(height: tokens.spaceLg)),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: DesignButton(
                label: 'Anderen Spieler wählen',
                icon: Icons.group_rounded,
                variant: DesignButtonVariant.outlined,
                fullWidth: true,
                onPressed: _pickOpponent,
              ),
            ),
          ),
          SliverToBoxAdapter(child: SizedBox(height: tokens.spaceXl)),
        ],
      ),
    );
  }

  /// Vollständige, durchsuch- und sortierbare Liste aller Zähler beider Spieler.
  List<Widget> _minecraftStatCompareSlivers(
    BuildContext context,
    GamePlayer left,
    GamePlayer right,
    List<Object> items,
  ) {
    final tokens = DesignTheme.of(context);
    final columns = <String>[left.displayName, right.displayName];
    return <Widget>[
      SliverToBoxAdapter(child: SizedBox(height: tokens.spaceLg)),
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DesignText(
                'Alle Statistiken (${items.whereType<MinecraftStatComparison>().length})',
                style: DesignTextStyle.subtitle,
              ),
              SizedBox(height: tokens.spaceSm),
              DesignTextField(
                hint: 'Statistik suchen',
                controller: _statSearch,
                prefixIcon: Icons.search_rounded,
                onChanged: (value) => setState(() => _statQuery = value),
              ),
              SizedBox(height: tokens.spaceSm),
              MinecraftSortChips(
                selected: _statSort,
                onChanged: (sort) => setState(() => _statSort = sort),
              ),
              if (items.isNotEmpty) ...<Widget>[
                SizedBox(height: tokens.spaceMd),
                DesignComparisonHeader(columns: columns),
              ],
            ],
          ),
        ),
      ),
      if (items.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(tokens.spaceLg),
            child: DesignText(
              'Keine Statistik passt zur Suche.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
            ),
          ),
        )
      else
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          sliver: SliverList.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              if (item is String) {
                return Padding(
                  padding: EdgeInsets.only(
                    top: index == 0 ? 0 : tokens.spaceLg,
                    bottom: tokens.spaceXs,
                  ),
                  child: DesignText(
                    minecraftCategoryLabel(item),
                    style: DesignTextStyle.subtitle,
                  ),
                );
              }

              final row = item as MinecraftStatComparison;
              final previousIsRow =
                  index > 0 && items[index - 1] is MinecraftStatComparison;
              return Column(
                children: <Widget>[
                  if (previousIsRow) const DesignDivider(),
                  DesignComparisonRowTile(
                    columns: columns,
                    caption: _statSort.isGrouped
                        ? null
                        : minecraftCategoryLabel(row.category),
                    row: DesignComparisonRow(
                      label: minecraftStatLabel(row.stat),
                      values: <String>[
                        formatMinecraftStatValue(
                          row.category,
                          row.stat,
                          row.left,
                        ),
                        formatMinecraftStatValue(
                          row.category,
                          row.stat,
                          row.right,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      SliverToBoxAdapter(child: SizedBox(height: tokens.spaceLg)),
    ];
  }

  List<Object> _statCompareItems(GamePlayer left, GamePlayer right) {
    final rows = compareMinecraftStats(
      _scopedMinecraft(left),
      _scopedMinecraft(right),
    ).where((row) => matchesMinecraftStat(row.category, row.stat, _statQuery));
    final sorted = sortedMinecraftComparisons(rows.toList(), _statSort);

    if (!_statSort.isGrouped) return List<Object>.of(sorted);

    final items = <Object>[];
    String? category;
    for (final row in sorted) {
      if (row.category != category) {
        category = row.category;
        items.add(category);
      }
      items.add(row);
    }
    return items;
  }

  /// Visuelle Kopf-an-Kopf-Balken für zentrale Deadlock-Metriken.
  Widget _deadlockVisualComparisonCard(
    BuildContext context,
    GamePlayer left,
    GamePlayer right,
  ) {
    final tokens = DesignTheme.of(context);
    final l = left.summary;
    final r = right.summary;
    final bars = <({String label, double lv, double rv, String lt, String rt})>[
      (
        label: 'Winrate',
        lv: l.winRate,
        rv: r.winRate,
        lt: formatPercent(l.winRate, digits: 1),
        rt: formatPercent(r.winRate, digits: 1),
      ),
      (
        label: 'KDA',
        lv: l.kda,
        rv: r.kda,
        lt: formatDecimal(l.kda, digits: 2),
        rt: formatDecimal(r.kda, digits: 2),
      ),
      (
        label: 'Netto-Wert/Min.',
        lv: l.netWorthPerMin,
        rv: r.netWorthPerMin,
        lt: formatInt(l.netWorthPerMin.round()),
        rt: formatInt(r.netWorthPerMin.round()),
      ),
      (
        label: 'Schaden/Min.',
        lv: l.damagePerMin,
        rv: r.damagePerMin,
        lt: formatInt(l.damagePerMin.round()),
        rt: formatInt(r.damagePerMin.round()),
      ),
      (
        label: 'Last Hits/Min.',
        lv: l.lastHitsPerMin,
        rv: r.lastHitsPerMin,
        lt: formatDecimal(l.lastHitsPerMin, digits: 1),
        rt: formatDecimal(r.lastHitsPerMin, digits: 1),
      ),
    ];

    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const DesignText('Direktvergleich', style: DesignTextStyle.subtitle),
          SizedBox(height: tokens.spaceMd),
          for (var i = 0; i < bars.length; i++) ...<Widget>[
            if (i > 0) SizedBox(height: tokens.spaceMd),
            _headToHeadBar(
              tokens,
              label: bars[i].label,
              leftValue: bars[i].lv,
              rightValue: bars[i].rv,
              leftText: bars[i].lt,
              rightText: bars[i].rt,
            ),
          ],
        ],
      ),
    );
  }

  Widget _headToHeadBar(
    DesignTokens tokens, {
    required String label,
    required double leftValue,
    required double rightValue,
    required String leftText,
    required String rightText,
  }) {
    final sum = leftValue + rightValue;
    final leftShare = sum > 0 ? (leftValue / sum).clamp(0.08, 0.92) : 0.5;
    final leftWins = leftValue > rightValue;
    final rightWins = rightValue > leftValue;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            DesignText(
              leftText,
              style: DesignTextStyle.label,
              color: leftWins ? tokens.success : tokens.textHigh,
            ),
            Expanded(
              child: DesignText(
                label,
                style: DesignTextStyle.label,
                color: tokens.textLow,
                textAlign: TextAlign.center,
              ),
            ),
            DesignText(
              rightText,
              style: DesignTextStyle.label,
              color: rightWins ? tokens.success : tokens.textHigh,
            ),
          ],
        ),
        SizedBox(height: tokens.spaceXs),
        ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          child: SizedBox(
            height: 8,
            child: Row(
              children: <Widget>[
                Expanded(
                  flex: (leftShare * 1000).round(),
                  child: Container(
                    color: leftWins
                        ? tokens.primary
                        : tokens.primary.withValues(alpha: 0.4),
                  ),
                ),
                const SizedBox(width: 2),
                Expanded(
                  flex: ((1 - leftShare) * 1000).round(),
                  child: Container(
                    color: rightWins
                        ? tokens.accentA
                        : tokens.accentA.withValues(alpha: 0.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Gemeinsame Helden (Deadlock) als eigenständige Sliver-Inhalte mit
  /// Avataren und umschaltbarer Vergleichs-Metrik.
  List<Widget> _sharedHeroSection(
    BuildContext context,
    GamePlayer left,
    GamePlayer right,
  ) {
    final tokens = DesignTheme.of(context);
    final sharedHeroes = _sharedHeroes(left, right);
    if (sharedHeroes.isEmpty) return const <Widget>[];
    return <Widget>[
      SizedBox(height: tokens.spaceLg),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const DesignText(
              'Gemeinsame Helden',
              style: DesignTextStyle.subtitle,
            ),
            SizedBox(height: tokens.spaceSm),
            DesignTabBar(
              size: DesignTabBarSize.compact,
              scrollable: true,
              index: _SharedHeroMetric.values.indexOf(_heroCompareMetric),
              onChanged: (index) => setState(
                () => _heroCompareMetric = _SharedHeroMetric.values[index],
              ),
              items: <DesignTabBarItem>[
                for (final metric in _SharedHeroMetric.values)
                  DesignTabBarItem(label: metric.label),
              ],
            ),
          ],
        ),
      ),
      SizedBox(height: tokens.spaceSm),
      DesignCard(
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                const Expanded(flex: 3, child: SizedBox.shrink()),
                Expanded(
                  flex: 2,
                  child: DesignText(
                    left.displayName,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  flex: 2,
                  child: DesignText(
                    right.displayName,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            SizedBox(height: tokens.spaceSm),
            for (var i = 0; i < sharedHeroes.length; i++) ...<Widget>[
              if (i > 0) const DesignDivider(),
              _sharedHeroRow(tokens, sharedHeroes[i]),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _sharedHeroRow(DesignTokens tokens, _SharedHero entry) {
    final (leftText, rightText, lv, rv) = switch (_heroCompareMetric) {
      _SharedHeroMetric.winRate => (
        '${formatPercent(entry.left.winRate)} (${entry.left.matchesPlayed})',
        '${formatPercent(entry.right.winRate)} (${entry.right.matchesPlayed})',
        entry.left.winRate,
        entry.right.winRate,
      ),
      _SharedHeroMetric.kda => (
        formatDecimal(entry.left.kda, digits: 2),
        formatDecimal(entry.right.kda, digits: 2),
        entry.left.kda,
        entry.right.kda,
      ),
      _SharedHeroMetric.netWorth => (
        entry.left.networthPerMin == null
            ? '–'
            : formatInt(entry.left.networthPerMin!.round()),
        entry.right.networthPerMin == null
            ? '–'
            : formatInt(entry.right.networthPerMin!.round()),
        entry.left.networthPerMin ?? 0.0,
        entry.right.networthPerMin ?? 0.0,
      ),
      _SharedHeroMetric.damage => (
        entry.left.damagePerMin == null
            ? '–'
            : formatInt(entry.left.damagePerMin!.round()),
        entry.right.damagePerMin == null
            ? '–'
            : formatInt(entry.right.damagePerMin!.round()),
        entry.left.damagePerMin ?? 0.0,
        entry.right.damagePerMin ?? 0.0,
      ),
      _SharedHeroMetric.matches => (
        formatInt(entry.left.matchesPlayed),
        formatInt(entry.right.matchesPlayed),
        entry.left.matchesPlayed.toDouble(),
        entry.right.matchesPlayed.toDouble(),
      ),
    };

    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: 3,
            child: Row(
              children: <Widget>[
                DesignAvatar(
                  imageUrl: entry.left.heroIconUrl ?? entry.right.heroIconUrl,
                  name: entry.heroName,
                  size: 26,
                ),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: DesignText(
                    entry.heroName,
                    style: DesignTextStyle.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: DesignText(
              leftText,
              style: DesignTextStyle.body,
              color: lv > rv ? tokens.success : tokens.textHigh,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            flex: 2,
            child: DesignText(
              rightText,
              style: DesignTextStyle.body,
              color: rv > lv ? tokens.success : tokens.textHigh,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  List<DesignComparisonRow> _deadlockRows(GamePlayer left, GamePlayer right) {
    final leftSummary = left.summary;
    final rightSummary = right.summary;
    return <DesignComparisonRow>[
      _row(
        'Rang',
        left.rank?.label ?? 'Unkalibriert',
        right.rank?.label ?? 'Unkalibriert',
        _rankValue(left.rank),
        _rankValue(right.rank),
      ),
      _row(
        'Spiele',
        formatInt(leftSummary.matches),
        formatInt(rightSummary.matches),
        leftSummary.matches.toDouble(),
        rightSummary.matches.toDouble(),
      ),
      _row(
        'Spielzeit',
        formatPlayedDuration(leftSummary.totalTimePlayedSeconds),
        formatPlayedDuration(rightSummary.totalTimePlayedSeconds),
        leftSummary.totalTimePlayedSeconds.toDouble(),
        rightSummary.totalTimePlayedSeconds.toDouble(),
      ),
      _row(
        'Winrate',
        formatPercent(leftSummary.winRate, digits: 1),
        formatPercent(rightSummary.winRate, digits: 1),
        leftSummary.winRate,
        rightSummary.winRate,
      ),
      _row(
        'KDA',
        formatDecimal(leftSummary.kda, digits: 2),
        formatDecimal(rightSummary.kda, digits: 2),
        leftSummary.kda,
        rightSummary.kda,
      ),
      _row(
        'Kills/Min.',
        formatDecimal(leftSummary.killsPerMin, digits: 2),
        formatDecimal(rightSummary.killsPerMin, digits: 2),
        leftSummary.killsPerMin,
        rightSummary.killsPerMin,
      ),
      _row(
        'Tode/Min.',
        formatDecimal(leftSummary.deathsPerMin, digits: 2),
        formatDecimal(rightSummary.deathsPerMin, digits: 2),
        leftSummary.deathsPerMin,
        rightSummary.deathsPerMin,
        false,
      ),
      _row(
        'Assists/Min.',
        formatDecimal(leftSummary.assistsPerMin, digits: 2),
        formatDecimal(rightSummary.assistsPerMin, digits: 2),
        leftSummary.assistsPerMin,
        rightSummary.assistsPerMin,
      ),
      _row(
        'Netto-Wert/Min.',
        formatInt(leftSummary.netWorthPerMin.round()),
        formatInt(rightSummary.netWorthPerMin.round()),
        leftSummary.netWorthPerMin,
        rightSummary.netWorthPerMin,
      ),
      _row(
        'Schaden/Min.',
        formatInt(leftSummary.damagePerMin.round()),
        formatInt(rightSummary.damagePerMin.round()),
        leftSummary.damagePerMin,
        rightSummary.damagePerMin,
      ),
      _row(
        'Eingesteckt/Min.',
        formatInt(leftSummary.damageTakenPerMin.round()),
        formatInt(rightSummary.damageTakenPerMin.round()),
        leftSummary.damageTakenPerMin,
        rightSummary.damageTakenPerMin,
        false,
      ),
      _row(
        'Last Hits/Min.',
        formatDecimal(leftSummary.lastHitsPerMin, digits: 1),
        formatDecimal(rightSummary.lastHitsPerMin, digits: 1),
        leftSummary.lastHitsPerMin,
        rightSummary.lastHitsPerMin,
      ),
      _row(
        'Denies/Min.',
        formatDecimal(leftSummary.deniesPerMin, digits: 2),
        formatDecimal(rightSummary.deniesPerMin, digits: 2),
        leftSummary.deniesPerMin,
        rightSummary.deniesPerMin,
      ),
      _row(
        'Genauigkeit',
        formatPercent(leftSummary.accuracy),
        formatPercent(rightSummary.accuracy),
        leftSummary.accuracy,
        rightSummary.accuracy,
      ),
      _row(
        'Top-Held',
        leftSummary.topHero?.displayName ?? '–',
        rightSummary.topHero?.displayName ?? '–',
      ),
      _row(
        'Aktuelle Form (20)',
        '${leftSummary.recentWins} S / ${leftSummary.recentLosses} N',
        '${rightSummary.recentWins} S / ${rightSummary.recentLosses} N',
        _recentWinRate(leftSummary),
        _recentWinRate(rightSummary),
      ),
    ];
  }

  /// Minecraft-Kennzahlen, gefiltert nach gewähltem Server/Welt.
  List<DesignComparisonRow> _minecraftRows(GamePlayer left, GamePlayer right) {
    final l = _scopedMinecraft(left);
    final r = _scopedMinecraft(right);
    return <DesignComparisonRow>[
      _row(
        'Spielzeit',
        formatTicksAsDuration(l.playTimeTicks),
        formatTicksAsDuration(r.playTimeTicks),
        l.playTimeTicks.toDouble(),
        r.playTimeTicks.toDouble(),
      ),
      _row(
        'Tode',
        formatInt(l.deaths),
        formatInt(r.deaths),
        l.deaths.toDouble(),
        r.deaths.toDouble(),
        false,
      ),
      _row(
        'Mobs getötet',
        formatInt(l.mobKills),
        formatInt(r.mobKills),
        l.mobKills.toDouble(),
        r.mobKills.toDouble(),
      ),
      _row(
        'Spieler getötet',
        formatInt(l.playerKills),
        formatInt(r.playerKills),
        l.playerKills.toDouble(),
        r.playerKills.toDouble(),
      ),
      _row(
        'Blöcke abgebaut',
        formatInt(l.blocksMined),
        formatInt(r.blocksMined),
        l.blocksMined.toDouble(),
        r.blocksMined.toDouble(),
      ),
      _row(
        'Hergestellt',
        formatInt(l.itemsCrafted),
        formatInt(r.itemsCrafted),
        l.itemsCrafted.toDouble(),
        r.itemsCrafted.toDouble(),
      ),
      _row(
        'Distanz',
        formatCentimeters(l.distanceCm),
        formatCentimeters(r.distanceCm),
        l.distanceCm.toDouble(),
        r.distanceCm.toDouble(),
      ),
      _row(
        'Sprünge',
        formatInt(l.jumps),
        formatInt(r.jumps),
        l.jumps.toDouble(),
        r.jumps.toDouble(),
      ),
      _row('Server/Welten', '${l.sources.length}', '${r.sources.length}'),
    ];
  }

  /// Vergleich der Server/Welten, auf denen beide Spieler getrackt sind.
  List<Widget> _sharedSourceSection(
    BuildContext context,
    GamePlayer left,
    GamePlayer right,
  ) {
    final shared = _sharedSources(left, right);
    if (shared.isEmpty) return const <Widget>[];
    final tokens = DesignTheme.of(context);
    return <Widget>[
      SizedBox(height: tokens.spaceLg),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
        child: const DesignText(
          'Gemeinsame Server',
          style: DesignTextStyle.subtitle,
        ),
      ),
      SizedBox(height: tokens.spaceSm),
      DesignCard(
        child: DesignComparisonTable(
          columns: <String>[left.displayName, right.displayName],
          rows: <DesignComparisonRow>[
            for (final entry in shared)
              _row(
                '${entry.left.serverId} · ${entry.left.world}',
                _sourceSummary(entry.left),
                _sourceSummary(entry.right),
                _sourcePlayTime(entry.left).toDouble(),
                _sourcePlayTime(entry.right).toDouble(),
              ),
          ],
        ),
      ),
    ];
  }

  List<_SharedSource> _sharedSources(GamePlayer left, GamePlayer right) {
    final other = <String, MinecraftStatsSource>{
      for (final source
          in right.minecraft?.sources ?? const <MinecraftStatsSource>[])
        '${source.serverId}\u0000${source.world}': source,
    };
    final shared = <_SharedSource>[];
    for (final source
        in left.minecraft?.sources ?? const <MinecraftStatsSource>[]) {
      final match = other['${source.serverId}\u0000${source.world}'];
      if (match == null) continue;
      shared.add(_SharedSource(left: source, right: match));
    }
    shared.sort(
      (a, b) => _sourcePlayTime(b.left).compareTo(_sourcePlayTime(a.left)),
    );
    return shared;
  }

  int _sourcePlayTime(MinecraftStatsSource source) =>
      source.value('minecraft:custom', 'minecraft:play_time');

  String _sourceSummary(MinecraftStatsSource source) {
    final deaths = source.value('minecraft:custom', 'minecraft:deaths');
    return '${formatTicksAsDuration(_sourcePlayTime(source))} · '
        '${formatInt(deaths)} ${deaths == 1 ? 'Tod' : 'Tode'}';
  }

  Widget _playerTile(BuildContext context, GamePlayer player) {
    final tokens = DesignTheme.of(context);
    final syncedAt = player.stats?.lastRefreshedAt;
    return Column(
      children: <Widget>[
        DesignAvatar(
          imageUrl: player.imageUrl,
          name: player.displayName,
          size: 64,
        ),
        SizedBox(height: tokens.spaceSm),
        DesignText(
          player.displayName,
          style: DesignTextStyle.body,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        SizedBox(height: tokens.spaceXs),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (player.minecraft == null &&
                player.rank?.iconUrl != null &&
                player.rank!.iconUrl!.isNotEmpty) ...<Widget>[
              DesignAvatar(
                imageUrl: player.rank!.iconUrl,
                name: player.rank!.label,
                size: 18,
              ),
              SizedBox(width: tokens.spaceXs),
            ],
            Flexible(
              child: DesignText(
                player.minecraft != null
                    ? 'Minecraft'
                    : (player.rank?.label ?? 'Unkalibriert'),
                style: DesignTextStyle.label,
                color: tokens.primary,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (syncedAt != null) ...<Widget>[
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Stand: ${formatRelativeDate(syncedAt)}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }

  DesignComparisonRow _row(
    String label,
    String leftValue,
    String rightValue, [
    double? leftSort,
    double? rightSort,
    bool higherIsBetter = true,
  ]) {
    return DesignComparisonRow(
      label: label,
      values: <String>[leftValue, rightValue],
      sortValues: leftSort == null && rightSort == null
          ? null
          : <double?>[leftSort, rightSort],
      higherIsBetter: higherIsBetter,
    );
  }

  double? _recentWinRate(GameSummary summary) {
    final total = summary.recentWins + summary.recentLosses;
    return total == 0 ? null : summary.recentWins / total;
  }

  double? _rankValue(DeadlockRank? rank) {
    if (rank == null) return null;
    return rank.tier + rank.subrank / 10;
  }

  List<_SharedHero> _sharedHeroes(GamePlayer left, GamePlayer right) {
    final rightHeroes = <int, DeadlockHeroStat>{
      for (final hero in right.stats?.stats?.heroStats ?? <DeadlockHeroStat>[])
        hero.heroId: hero,
    };
    final shared = <_SharedHero>[];
    for (final hero in left.stats?.stats?.heroStats ?? <DeadlockHeroStat>[]) {
      final other = rightHeroes[hero.heroId];
      if (other == null) continue;
      shared.add(
        _SharedHero(heroName: hero.displayName, left: hero, right: other),
      );
    }
    shared.sort(
      (a, b) => (b.left.matchesPlayed + b.right.matchesPlayed).compareTo(
        a.left.matchesPlayed + a.right.matchesPlayed,
      ),
    );
    return shared.take(8).toList();
  }
}

class _SharedHero {
  const _SharedHero({
    required this.heroName,
    required this.left,
    required this.right,
  });

  final String heroName;
  final DeadlockHeroStat left;
  final DeadlockHeroStat right;
}

class _SharedSource {
  const _SharedSource({required this.left, required this.right});

  final MinecraftStatsSource left;
  final MinecraftStatsSource right;
}
