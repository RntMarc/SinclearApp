import 'dart:async';
import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../user/models/user_models.dart';
import '../models/game_models.dart';
import '../utils/game_error_messages.dart';
import '../utils/game_format.dart';
import '../widgets/player_picker_sheet.dart';
import '../widgets/siege_tabs.dart';
import '../widgets/stats_cc_attribution.dart';

/// Tabs im Rainbow Six Siege Bereich (analog zu `DeadlockTab`).
enum SiegeTab {
  overview('uebersicht', 'Übersicht', Icons.insights_rounded),
  operators('operatoren', 'Operatoren', Icons.shield_rounded),
  maps('maps', 'Maps', Icons.map_rounded),
  matches('matches', 'Matches', Icons.history_rounded),
  rankings('ranglisten', 'Ranglisten', Icons.leaderboard_rounded);

  const SiegeTab(this.slug, this.label, this.icon);

  final String slug;
  final String label;
  final IconData icon;

  static SiegeTab fromSlug(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final tab in SiegeTab.values) {
      if (tab.slug == normalized) return tab;
    }
    return SiegeTab.overview;
  }
}

/// Baut eine kanonische GoRouter-URL für [SiegeScreen].
String siegeRouteLocation({SiegeTab tab = SiegeTab.overview, String? userId}) {
  final params = <String, String>{
    if (tab != SiegeTab.overview) 'tab': tab.slug,
    if (userId != null && userId.isNotEmpty) 'spieler': userId,
  };
  return Uri(
    path: '/karriere/siege',
    queryParameters: params.isEmpty ? null : params,
  ).toString();
}

/// URL-gestützter Rainbow Six Siege X Screen mit 5 Tabs (Übersicht/Saisons,
/// Operatoren, Maps, Matches, Community-Ranglisten) und stats.cc-Attribution.
class SiegeScreen extends StatefulWidget {
  const SiegeScreen({this.tab = SiegeTab.overview, this.userId, super.key});

  factory SiegeScreen.fromQuery(Map<String, String> query) {
    final rawUser = query['spieler']?.trim();
    return SiegeScreen(
      tab: SiegeTab.fromSlug(query['tab']),
      userId: rawUser == null || rawUser.isEmpty ? null : rawUser,
    );
  }

  final SiegeTab tab;
  final String? userId;

  @override
  State<SiegeScreen> createState() => _SiegeScreenState();
}

class _SiegeScreenState extends State<SiegeScreen> {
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

  bool get _isSelf => _effectiveUserId == AppScope.of(context).auth.userId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(Future<void>.microtask(_loadAll));
    }
  }

  @override
  void didUpdateWidget(covariant SiegeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      unawaited(
        Future<void>.microtask(
          () => _loadAll(reloadCommunity: _communityPlayers.isEmpty),
        ),
      );
    }
    if (oldWidget.tab != widget.tab && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadAll({bool reloadCommunity = true}) async {
    if (!mounted) return;
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _playerError = null;
      _playerNotLinked = false;
    });

    await Future.wait<void>(<Future<void>>[
      _fetchPlayer(generation),
      if (reloadCommunity) _fetchCommunity(generation),
    ]);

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
      final statsFuture = scope.games.stats('siege', targetUserId);
      final accountFuture = scope.games
          .listForUser(targetUserId)
          .then<GameAccount?>((accounts) {
            for (final account in accounts) {
              if (account.game == 'siege') return account;
            }
            return null;
          })
          .catchError((_) => null);

      final stats = await statsFuture;
      final account = await accountFuture;
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _playerStats = stats;
        _playerDisplayName =
            account?.displayName ?? stats.siege?.username ?? 'Spieler';
        _playerAvatarUrl = account?.avatarUrl ?? stats.siege?.avatarUrl;
        _playerError = null;
        _playerNotLinked = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load siege player stats',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted || generation != _loadGeneration) return;
      final notLinked =
          e is ApiException && e.errorCode == 'game_account_not_found';
      setState(() {
        _playerStats = null;
        _playerNotLinked = notLinked;
        _playerError = notLinked ? null : gameErrorMessage(e, game: 'siege');
      });
    }
  }

  Future<void> _fetchCommunity(int generation) async {
    final scope = AppScope.of(context);
    setState(() {
      _communityLoading = true;
      _communityError = null;
    });
    try {
      final users = await scope.user.listAll();
      final batch = await scope.games.batchStats(
        'siege',
        users.map((u) => u.id).toList(),
      );
      final byUser = <String, GameStatsResponse>{
        for (final entry in batch) entry.userId: entry,
      };
      final players = <GamePlayer>[
        for (final UserBasePublic user in users)
          if (byUser.containsKey(user.id))
            GamePlayer(
              userId: user.id,
              displayName: user.displayName,
              imageUrl: user.image,
              stats: byUser[user.id],
            ),
      ];
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _communityPlayers = players;
        _communityLoading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load siege community stats',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _communityLoading = false;
        _communityError = gameErrorMessage(e, game: 'siege');
      });
    }
  }

  void _replaceContext({SiegeTab? tab, String? userId}) {
    context.replace(
      siegeRouteLocation(
        tab: tab ?? widget.tab,
        userId: userId ?? widget.userId,
      ),
    );
  }

  Future<void> _switchPlayer() async {
    final picked = await showGamePlayerPicker(
      context,
      game: 'siege',
      excludedUserIds: <String>{?_effectiveUserId},
      title: 'Siege-Spieler wählen',
    );
    if (picked == null || !mounted) return;
    _replaceContext(userId: picked.userId, tab: SiegeTab.overview);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final siege = _playerStats?.siege;

    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              onPressed: () => context.pop(),
            ),
            title: 'Rainbow Six Siege',
            actions: <Widget>[
              Tooltip(
                message: 'Spieler wechseln',
                child: DesignIconButton(
                  icon: Icons.group_rounded,
                  onPressed: _switchPlayer,
                ),
              ),
            ],
          ),
          Expanded(
            child: _loading
                ? Center(child: DesignSpinner(color: tokens.primary))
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
                            child: _contextCard(tokens, siege),
                          ),
                        ),
                        SliverToBoxAdapter(child: _tabStrip(tokens)),
                        SliverToBoxAdapter(
                          child: _activeTabContent(tokens, siege),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _contextCard(DesignTokens tokens, SiegeStats? siege) {
    final tierColor =
        parseSiegeHexColor(siege?.rank?.tierColor) ?? tokens.primary;
    final lastRefreshed = siege?.syncedAt ?? _playerStats?.lastRefreshedAt;
    final profileUrl = widget.tab == SiegeTab.rankings
        ? null
        : siege?.profileUrl;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              DesignAvatar(
                imageUrl: _playerAvatarUrl,
                name: _playerDisplayName,
                size: 44,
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
                        if (siege?.rank != null) ...<Widget>[
                          SizedBox(width: tokens.spaceXs),
                          DesignBadge(
                            label: siege!.rank!.rankName,
                            color: tierColor,
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      siege != null
                          ? 'PC · ${formatInt(siege.overall.matches)} Spiele · '
                                '${formatDecimal(siege.overall.kd, digits: 2)} K/D'
                          : (_playerNotLinked
                                ? 'Noch kein Siege-Account verknüpft'
                                : 'Warte auf erste Synchronisierung'),
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
              if (!_isSelf && AppScope.of(context).auth.userId != null)
                DesignChip(
                  label: 'Mein Profil',
                  selected: false,
                  onTap: () => _replaceContext(
                    userId: AppScope.of(context).auth.userId,
                    tab: SiegeTab.overview,
                  ),
                ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              DesignText(
                lastRefreshed != null
                    ? 'Stand: ${formatRelativeDate(lastRefreshed)}'
                    : 'Synchronisierung alle 3 Std.',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
              StatsCcAttribution(profileUrl: profileUrl),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tabStrip(DesignTokens tokens) {
    final activeIndex = SiegeTab.values
        .indexOf(widget.tab)
        .clamp(0, SiegeTab.values.length - 1);
    return DesignTabBar(
      scrollable: true,
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceLg,
      ),
      index: activeIndex,
      onChanged: (i) => _replaceContext(tab: SiegeTab.values[i]),
      items: SiegeTab.values
          .map((tab) => DesignTabBarItem(icon: tab.icon, label: tab.label))
          .toList(),
    );
  }

  Widget _activeTabContent(DesignTokens tokens, SiegeStats? siege) {
    if (widget.tab == SiegeTab.rankings) {
      if (_communityLoading && _communityPlayers.isEmpty) {
        return Padding(
          padding: EdgeInsets.all(tokens.spaceXl),
          child: Center(child: DesignSpinner(color: tokens.primary)),
        );
      }
      if (_communityError != null && _communityPlayers.isEmpty) {
        return _messageCard(tokens, _communityError!, showRetry: true);
      }
      return SiegeRankingsTab(
        players: _communityPlayers,
        onTapPlayer: (userId) =>
            _replaceContext(userId: userId, tab: SiegeTab.overview),
      );
    }

    if (_playerNotLinked) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
        child: DesignCard(
          margin: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const DesignText(
                'Kein Siege-Account verknüpft',
                style: DesignTextStyle.subtitle,
              ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                _isSelf
                    ? 'Verknüpfe deinen PC-Ubisoft-Account in den '
                          'Spiele-Einstellungen, um Rang, Operatoren, Maps '
                          'und Match-Verlauf zu sehen.'
                    : 'Dieser Nutzer hat noch keinen Rainbow Six Siege '
                          'Account verknüpft.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
              if (_isSelf) ...<Widget>[
                SizedBox(height: tokens.spaceLg),
                DesignButton(
                  label: 'Account verknüpfen',
                  icon: Icons.add_link_rounded,
                  onPressed: () => context.push('/einstellungen/spiele'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (_playerError != null) {
      return _messageCard(tokens, _playerError!, showRetry: true);
    }

    if (siege == null) {
      return _messageCard(
        tokens,
        'Die Statistiken erscheinen nach der nächsten Synchronisierung.',
        showRetry: true,
      );
    }

    return switch (widget.tab) {
      SiegeTab.overview => SiegeOverviewTab(
        stats: siege,
        onOpenOperators: () => _replaceContext(tab: SiegeTab.operators),
        onOpenMaps: () => _replaceContext(tab: SiegeTab.maps),
        onOpenMatches: () => _replaceContext(tab: SiegeTab.matches),
      ),
      SiegeTab.operators => SiegeOperatorsTab(operators: siege.operators),
      SiegeTab.maps => SiegeMapsTab(maps: siege.maps),
      SiegeTab.matches => SiegeMatchesTab(
        matches: siege.matchHistory,
        onTapMatch: (matchId) => context.push('/karriere/siege/match/$matchId'),
      ),
      SiegeTab.rankings => SiegeRankingsTab(
        players: _communityPlayers,
        onTapPlayer: (userId) =>
            _replaceContext(userId: userId, tab: SiegeTab.overview),
      ),
    };
  }

  Widget _messageCard(
    DesignTokens tokens,
    String message, {
    bool showRetry = false,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      child: DesignCard(
        margin: EdgeInsets.zero,
        child: Column(
          children: <Widget>[
            DesignText(
              message,
              style: DesignTextStyle.body,
              color: tokens.textLow,
              textAlign: TextAlign.center,
            ),
            if (showRetry) ...<Widget>[
              SizedBox(height: tokens.spaceMd),
              DesignButton(
                label: 'Erneut versuchen',
                variant: DesignButtonVariant.outlined,
                onPressed: _loadAll,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
