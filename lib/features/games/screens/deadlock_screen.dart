import 'dart:async';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../user/models/user_models.dart';
import '../models/game_catalog.dart';
import '../models/game_models.dart';
import '../utils/deadlock_analytics.dart';
import '../utils/game_error_messages.dart';
import '../utils/game_format.dart';
import '../widgets/deadlock_heroes_tab.dart';
import '../widgets/deadlock_matches_tab.dart';
import '../widgets/deadlock_overview_tab.dart';
import '../widgets/deadlock_progress_tab.dart';
import '../widgets/deadlock_rankings_tab.dart';
import '../widgets/game_logo.dart';
import '../widgets/player_picker_sheet.dart';

/// Einheitliche Tabs im Deadlock-Bereich (analog zu `MinecraftTab`).
enum DeadlockTab {
  overview('uebersicht', 'Übersicht', Icons.insights_rounded),
  progress('fortschritt', 'Fortschritt', Icons.show_chart_rounded),
  heroes('helden', 'Helden', Icons.shield_rounded),
  matches('matches', 'Matches', Icons.history_rounded),
  rankings('ranglisten', 'Ranglisten', Icons.leaderboard_rounded);

  const DeadlockTab(this.slug, this.label, this.icon);

  final String slug;
  final String label;
  final IconData icon;

  static DeadlockTab fromSlug(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final tab in DeadlockTab.values) {
      if (tab.slug == normalized) return tab;
    }
    return DeadlockTab.overview;
  }
}

/// Perspektive im Deadlock-Bereich: einzelner Spieler oder Beyond-Community.
enum DeadlockViewScope {
  player('spieler', 'Spieler'),
  community('community', 'Community');

  const DeadlockViewScope(this.slug, this.label);

  final String slug;
  final String label;

  static DeadlockViewScope fromSlug(
    String? raw, {
    DeadlockViewScope fallback = DeadlockViewScope.player,
  }) {
    final normalized = raw?.trim().toLowerCase();
    for (final scope in DeadlockViewScope.values) {
      if (scope.slug == normalized) return scope;
    }
    return fallback;
  }
}

/// Baut eine kanonische GoRouter-URL für [DeadlockScreen], sodass Perspektive,
/// Spieler, Spielmodus-Filter und aktiver Tab vollständig im Routing verankert
/// sind.
String deadlockRouteLocation({
  DeadlockTab tab = DeadlockTab.overview,
  DeadlockViewScope scope = DeadlockViewScope.player,
  String? userId,
  DeadlockModeFilter mode = DeadlockModeFilter.all,
}) {
  final params = <String, String>{
    if (tab != DeadlockTab.overview) 'tab': tab.slug,
    if (scope != DeadlockViewScope.player) 'ansicht': scope.slug,
    if (userId != null && userId.isNotEmpty) 'spieler': userId,
    if (mode != DeadlockModeFilter.all) 'modus': mode.slug,
  };
  return Uri(
    path: '/karriere/deadlock',
    queryParameters: params.isEmpty ? null : params,
  ).toString();
}

/// Einheitlicher, URL-gestützter Deadlock-Screen mit persistenter Kontext-Leiste
/// (Spieler vs. Community, Modus-Filter, Quick-Actions) und 5 konsistenten Tabs.
class DeadlockScreen extends StatefulWidget {
  const DeadlockScreen({
    this.tab = DeadlockTab.overview,
    this.scope = DeadlockViewScope.player,
    this.userId,
    this.mode = DeadlockModeFilter.all,
    super.key,
  });

  factory DeadlockScreen.fromQuery(Map<String, String> query) {
    return DeadlockScreen(
      tab: DeadlockTab.fromSlug(query['tab']),
      scope: DeadlockViewScope.fromSlug(query['ansicht']),
      userId: _nonEmpty(query['spieler']),
      mode: DeadlockModeFilter.fromSlug(query['modus']),
    );
  }

  final DeadlockTab tab;
  final DeadlockViewScope scope;
  final String? userId;
  final DeadlockModeFilter mode;

  static String? _nonEmpty(String? raw) {
    final trimmed = raw?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  @override
  State<DeadlockScreen> createState() => _DeadlockScreenState();
}

class _DeadlockScreenState extends State<DeadlockScreen> {
  GameStatsResponse? _playerStats;
  String _playerDisplayName = 'Spieler';
  String? _playerAvatarUrl;
  bool _playerNotLinked = false;
  String? _playerError;

  List<GamePlayer> _communityPlayers = const <GamePlayer>[];
  bool _communityLoading = false;
  String? _communityError;

  bool _loading = true;
  bool _hasLoaded = false;
  int _loadGeneration = 0;
  final ScrollController _scrollController = ScrollController();

  String? get _effectiveUserId =>
      widget.userId ?? AppScope.of(context).auth.userId;

  bool get _isSelf {
    final me = AppScope.of(context).auth.userId;
    return _effectiveUserId == me;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_loadAll());
    }
  }

  @override
  void didUpdateWidget(covariant DeadlockScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final playerChanged = oldWidget.userId != widget.userId;
    final scopeChanged = oldWidget.scope != widget.scope;
    final tabChanged = oldWidget.tab != widget.tab;

    if (playerChanged) {
      unawaited(_loadAll(reloadCommunity: _communityPlayers.isEmpty));
    } else if (scopeChanged && _communityPlayers.isEmpty) {
      unawaited(_loadCommunity());
    }
    if (tabChanged && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadAll({bool reloadCommunity = true}) async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _playerError = null;
      _playerNotLinked = false;
    });

    final playerFuture = _fetchPlayer(generation);
    final communityFuture = reloadCommunity
        ? _fetchCommunity(generation)
        : Future<void>.value();

    await Future.wait<void>(<Future<void>>[playerFuture, communityFuture]);
    if (!mounted || generation != _loadGeneration) return;
    setState(() => _loading = false);
  }

  Future<void> _fetchPlayer(int generation) async {
    final scope = AppScope.of(context);
    final targetUserId = _effectiveUserId;
    if (targetUserId == null) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _playerStats = null;
        _playerError = 'Bitte melde dich an, um Statistiken zu sehen.';
      });
      return;
    }

    try {
      final statsFuture = scope.games.stats('deadlock', targetUserId);
      final accountFuture = scope.games
          .listForUser(targetUserId)
          .then<GameAccount?>((accounts) {
            for (final account in accounts) {
              if (account.game == 'deadlock') return account;
            }
            return null;
          })
          .catchError((_) => null);

      final stats = await statsFuture;
      final account = await accountFuture;
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _playerStats = stats;
        _playerDisplayName = account?.displayName ?? 'Spieler';
        _playerAvatarUrl = account?.avatarUrl;
        _playerError = null;
        _playerNotLinked = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load deadlock player stats',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _playerStats = null;
        _playerNotLinked =
            e is ApiException && e.errorCode == 'game_account_not_found';
        _playerError = gameErrorMessage(e, game: 'deadlock');
      });
    }
  }

  Future<void> _loadCommunity() async {
    final generation = _loadGeneration;
    await _fetchCommunity(generation);
  }

  Future<void> _fetchCommunity(int generation) async {
    if (mounted) {
      setState(() {
        _communityLoading = true;
        _communityError = null;
      });
    }
    try {
      final scope = AppScope.of(context);
      final users = await scope.user.listAll();
      final userById = <String, UserBasePublic>{
        for (final user in users) user.id: user,
      };
      final batch = await scope.games.batchStats(
        'deadlock',
        users.map((u) => u.id).toList(),
      );
      final players = <GamePlayer>[
        for (final entry in batch)
          if (userById.containsKey(entry.userId))
            GamePlayer(
              userId: entry.userId,
              displayName: userById[entry.userId]!.displayName,
              imageUrl: userById[entry.userId]!.image,
              stats: entry,
            ),
      ];
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _communityPlayers = players;
        _communityLoading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load deadlock community players',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _communityLoading = false;
        _communityError = gameErrorMessage(e, game: 'deadlock');
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------------

  void _replaceContext({
    DeadlockTab? tab,
    DeadlockViewScope? scope,
    DeadlockModeFilter? mode,
  }) {
    context.replace(
      deadlockRouteLocation(
        tab: tab ?? widget.tab,
        scope: scope ?? widget.scope,
        userId: widget.userId,
        mode: mode ?? widget.mode,
      ),
    );
  }

  void _pushPlayer(String userId, {DeadlockTab? targetTab}) {
    context.push(
      deadlockRouteLocation(
        tab: targetTab ?? widget.tab,
        scope: DeadlockViewScope.player,
        userId: userId,
        mode: widget.mode,
      ),
    );
  }

  void _openMatchDetail(String matchId) {
    final focus = _effectiveUserId;
    final query = <String, String>{
      if (focus != null && focus.isNotEmpty) 'spieler': focus,
    };
    context.push(
      Uri(
        path: '/karriere/deadlock/match/$matchId',
        queryParameters: query.isEmpty ? null : query,
      ).toString(),
    );
  }

  Future<void> _switchPlayer() async {
    final targetUserId = _effectiveUserId;
    if (targetUserId == null) return;
    final player = await showGamePlayerPicker(
      context,
      game: 'deadlock',
      excludedUserIds: <String>{targetUserId},
    );
    if (player == null || !mounted) return;
    _pushPlayer(player.userId);
  }

  Future<void> _comparePlayer() async {
    final targetUserId = _effectiveUserId;
    if (targetUserId == null) return;
    final player = await showGamePlayerPicker(
      context,
      game: 'deadlock',
      excludedUserIds: <String>{targetUserId},
      title: 'Mit wem vergleichen?',
    );
    if (player == null || !mounted) return;
    context.push(
      '/karriere/deadlock/vergleich?userIds=$targetUserId,${player.userId}',
    );
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/karriere');
    }
  }

  bool get _hasMultipleGameModes {
    final matches = widget.scope == DeadlockViewScope.player
        ? (_playerStats?.stats?.matchHistory ?? const <DeadlockMatch>[])
        : _communityPlayers
              .expand(
                (p) => p.stats?.stats?.matchHistory ?? const <DeadlockMatch>[],
              )
              .toList(growable: false);
    final modes = <int>{
      for (final match in matches)
        if (match.gameMode == 1 || match.gameMode == 4) match.gameMode,
    };
    return modes.length > 1 || widget.mode != DeadlockModeFilter.all;
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              onPressed: _goBack,
            ),
            title: widget.scope == DeadlockViewScope.community
                ? 'Deadlock · Community'
                : 'Deadlock',
            actions: <Widget>[
              DesignIconButton(
                icon: Icons.refresh_rounded,
                onPressed: _loadAll,
              ),
            ],
          ),
          Expanded(
            child: _loading
                ? Center(
                    child: DesignSpinner(color: tokens.primary),
                  )
                : DesignRefreshIndicator(
                    onRefresh: _loadAll,
                    child: CustomScrollView(
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: <Widget>[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              tokens.spaceLg,
                              tokens.spaceSm,
                              tokens.spaceLg,
                              tokens.spaceMd,
                            ),
                            child: _contextBar(tokens),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.only(bottom: tokens.spaceMd),
                            child: _tabStrip(tokens),
                          ),
                        ),
                        SliverToBoxAdapter(child: _activeTabContent(tokens)),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _contextBar(DesignTokens tokens) {
    final stats = _playerStats?.stats;
    final summary = stats == null ? null : GameSummary.fromStats(stats);
    final community = buildDeadlockCommunitySummary(
      _communityPlayers,
      mode: widget.mode,
    );
    final deadlockGame = gameForSlug('deadlock');

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Zeile 1: Perspektive (Spieler vs. Community) + Schnellaktionen
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spaceXs,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              Wrap(
                spacing: tokens.spaceXs,
                runSpacing: tokens.spaceXs,
                children: <Widget>[
                  for (final scopeOption in DeadlockViewScope.values)
                    DesignChip(
                      label: scopeOption.label,
                      selected: widget.scope == scopeOption,
                      onTap: () => _replaceContext(scope: scopeOption),
                    ),
                ],
              ),
              if (widget.scope == DeadlockViewScope.player)
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: tokens.spaceXs,
                  runSpacing: tokens.spaceXs,
                  children: <Widget>[
                    if (!_isSelf && AppScope.of(context).auth.userId != null)
                      DesignChip(
                        label: 'Mein Profil',
                        selected: false,
                        onTap: () =>
                            _pushPlayer(AppScope.of(context).auth.userId!),
                      ),
                    Tooltip(
                      message: 'Spieler wechseln',
                      child: DesignIconButton(
                        icon: Icons.group_rounded,
                        onPressed: _switchPlayer,
                      ),
                    ),
                    if (_effectiveUserId != null)
                      Tooltip(
                        message: 'Vergleichen',
                        child: DesignIconButton(
                          icon: Icons.compare_arrows_rounded,
                          onPressed: _comparePlayer,
                        ),
                      ),
                  ],
                )
              else
                DesignBadge(
                  label: '${community.playerCount} Spieler',
                  color: tokens.primary,
                ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),

          // Zeile 2: Aktiver Fokus (Spieler oder Beyond-Community)
          if (widget.scope == DeadlockViewScope.player)
            Row(
              children: <Widget>[
                DesignAvatar(
                  imageUrl: _playerAvatarUrl,
                  name: _playerDisplayName,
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
                              _playerDisplayName,
                              style: DesignTextStyle.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (stats?.rank != null) ...<Widget>[
                            SizedBox(width: tokens.spaceXs),
                            DesignBadge(
                              label: stats!.rank!.label,
                              color: tokens.primary,
                            ),
                          ],
                        ],
                      ),
                      DesignText(
                        _playerSubtitle(summary),
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            )
          else
            Row(
              children: <Widget>[
                if (deadlockGame != null)
                  GameLogo(game: deadlockGame, size: 42)
                else
                  Icon(
                    Icons.sports_esports_rounded,
                    size: 32,
                    color: tokens.primary,
                  ),
                SizedBox(width: tokens.spaceMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const DesignText(
                        'Beyond Community',
                        style: DesignTextStyle.subtitle,
                      ),
                      DesignText(
                        '${community.playerCount} verknüpfte Spieler · '
                        'Ø-Rang ${community.averageRankLabel}'
                        '${_playerStats?.lastRefreshedAt != null ? ' · Stand: ${formatRelativeDate(_playerStats!.lastRefreshedAt!)}' : ''}',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),

          // Zeile 3: Spielmodus-Filter (falls mehrere Modi vorkommen)
          if (_hasMultipleGameModes) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: <Widget>[
                for (final modeOption in DeadlockModeFilter.values)
                  DesignChip(
                    label: modeOption.label,
                    selected: widget.mode == modeOption,
                    onTap: () => _replaceContext(mode: modeOption),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _playerSubtitle(GameSummary? summary) {
    final parts = <String>[];
    if (summary != null && summary.matches > 0) {
      parts.add('${formatInt(summary.matches)} Spiele');
      parts.add('${formatPercent(summary.winRate, digits: 1)} Winrate');
    }
    final synced =
        _playerStats?.stats?.syncedAt ?? _playerStats?.lastRefreshedAt;
    if (synced != null) {
      parts.add('Stand: ${formatRelativeDate(synced)}');
    } else if (_playerStats?.accountId != null &&
        _playerStats!.accountId.isNotEmpty) {
      parts.add('SteamID3 ${_playerStats!.accountId}');
    }
    return parts.isEmpty ? 'Deadlock-Spieler' : parts.join(' · ');
  }

  Widget _tabStrip(DesignTokens tokens) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
        itemCount: DeadlockTab.values.length,
        separatorBuilder: (_, _) => SizedBox(width: tokens.spaceSm),
        itemBuilder: (context, index) {
          final tab = DeadlockTab.values[index];
          final active = tab == widget.tab;
          final fg = active ? tokens.onPrimary : tokens.textHigh;
          return Semantics(
            button: true,
            selected: active,
            child: PressScale(
              onTap: () => _replaceContext(tab: tab),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.spaceMd,
                  vertical: tokens.spaceSm,
                ),
                decoration: BoxDecoration(
                  color: active
                      ? tokens.primary
                      : tokens.surfaceVariant.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  border: active
                      ? null
                      : Border.all(color: tokens.border.withValues(alpha: 0.5)),
                  boxShadow: active ? tokens.glowShadow : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(tab.icon, size: 17, color: fg),
                    SizedBox(width: tokens.spaceXs),
                    DesignText(
                      tab.label,
                      style: DesignTextStyle.label,
                      color: fg,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _activeTabContent(DesignTokens tokens) {
    final timezone = AppScope.of(context).timeZones.effective;

    if (widget.tab == DeadlockTab.rankings) {
      if (_communityLoading && _communityPlayers.isEmpty) {
        return Padding(
          padding: EdgeInsets.all(tokens.spaceXl),
          child: Center(
            child: DesignSpinner(color: tokens.primary),
          ),
        );
      }
      if (_communityError != null && _communityPlayers.isEmpty) {
        return _messageCard(tokens, _communityError!, showRetry: true);
      }
      return DeadlockRankingsTab(
        players: _communityPlayers,
        timezone: timezone,
        onTapPlayer: (userId) =>
            _pushPlayer(userId, targetTab: DeadlockTab.overview),
      );
    }

    if (widget.scope == DeadlockViewScope.community) {
      if (_communityLoading && _communityPlayers.isEmpty) {
        return Padding(
          padding: EdgeInsets.all(tokens.spaceXl),
          child: Center(
            child: DesignSpinner(color: tokens.primary),
          ),
        );
      }
      if (_communityError != null && _communityPlayers.isEmpty) {
        return _messageCard(tokens, _communityError!, showRetry: true);
      }
      final community = buildDeadlockCommunitySummary(
        _communityPlayers,
        mode: widget.mode,
      );
      return switch (widget.tab) {
        DeadlockTab.overview => DeadlockCommunityOverviewTab(
          community: community,
          timezone: timezone,
          onOpenHeroes: () => _replaceContext(tab: DeadlockTab.heroes),
          onOpenRankings: () => _replaceContext(tab: DeadlockTab.rankings),
        ),
        DeadlockTab.progress => Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            0,
            tokens.spaceLg,
            tokens.spaceXl,
          ),
          child: DeadlockActivityCard(
            title: 'Community-Aktivität',
            matches: community.deduplicatedMatches,
            timezone: timezone,
          ),
        ),
        DeadlockTab.heroes => DeadlockCommunityHeroesTab(
          heroes: community.heroes,
          onTapPlayer: (userId) =>
              _pushPlayer(userId, targetTab: DeadlockTab.heroes),
        ),
        DeadlockTab.matches => DeadlockMatchesTab(
          matches: community.deduplicatedMatches,
          timezone: timezone,
          onOpenMatchDetail: _openMatchDetail,
        ),
        DeadlockTab.rankings => DeadlockRankingsTab(
          players: _communityPlayers,
          timezone: timezone,
          onTapPlayer: (userId) =>
              _pushPlayer(userId, targetTab: DeadlockTab.overview),
        ),
      };
    }

    // Spieler-Scope
    if (_playerError != null) {
      return _messageCard(
        tokens,
        _playerError!,
        showRetry: true,
        showLinkButton: _playerNotLinked && _isSelf,
      );
    }

    final stats = _playerStats?.stats;
    if (stats == null) {
      final next = _playerStats?.nextRefreshAt;
      return _messageCard(
        tokens,
        next != null
            ? 'Die Deadlock-Statistiken werden im nächsten Cron-Lauf abgerufen '
                  '(voraussichtlich ${formatDateTimeInZone(parseApiInstant(next), timezone)}).'
            : 'Für diesen Spieler liegen noch keine Deadlock-Statistiken im Cache vor.',
      );
    }

    final summary = GameSummary.fromStats(stats);
    final filteredMatches = filterDeadlockMatches(
      stats.matchHistory,
      widget.mode,
    );
    final squadmates = _effectiveUserId == null
        ? const <String, List<GamePlayer>>{}
        : computeSquadmatesByMatch(
            _communityPlayers,
            selfUserId: _effectiveUserId!,
          );

    return switch (widget.tab) {
      DeadlockTab.overview => DeadlockOverviewTab(
        stats: stats,
        summary: summary,
        filteredMatches: filteredMatches,
        timezone: timezone,
        onOpenHeroes: () => _replaceContext(tab: DeadlockTab.heroes),
        onOpenProgress: () => _replaceContext(tab: DeadlockTab.progress),
        onOpenMatches: () => _replaceContext(tab: DeadlockTab.matches),
        onOpenMatchDetail: _openMatchDetail,
      ),
      DeadlockTab.progress => DeadlockProgressTab(
        stats: stats,
        matches: filteredMatches,
        timezone: timezone,
      ),
      DeadlockTab.heroes => DeadlockHeroesTab(
        heroes: stats.heroStats,
        matches: filteredMatches,
        timezone: timezone,
        onOpenMatchDetail: _openMatchDetail,
      ),
      DeadlockTab.matches => DeadlockMatchesTab(
        matches: filteredMatches,
        timezone: timezone,
        squadmatesByMatch: squadmates,
        onOpenMatchDetail: _openMatchDetail,
      ),
      DeadlockTab.rankings => DeadlockRankingsTab(
        players: _communityPlayers,
        timezone: timezone,
        onTapPlayer: (userId) =>
            _pushPlayer(userId, targetTab: DeadlockTab.overview),
      ),
    };
  }

  Widget _messageCard(
    DesignTokens tokens,
    String message, {
    bool showRetry = false,
    bool showLinkButton = false,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: DesignCard(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            DesignText(
              message,
              style: DesignTextStyle.body,
              color: tokens.textLow,
            ),
            if (showRetry || showLinkButton) ...<Widget>[
              SizedBox(height: tokens.spaceMd),
              Wrap(
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceSm,
                children: <Widget>[
                  if (showRetry)
                    DesignButton(
                      label: 'Erneut versuchen',
                      variant: DesignButtonVariant.outlined,
                      onPressed: _loadAll,
                    ),
                  if (showLinkButton)
                    DesignButton(
                      label: 'Account verknüpfen',
                      onPressed: () => context.push('/einstellungen/spiele'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
