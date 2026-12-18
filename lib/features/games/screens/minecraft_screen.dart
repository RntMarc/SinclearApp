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
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_metric_bar.dart';
import '../../../design/widgets/composite/design_picker_field.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_pulse_dot.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../settings/models/minecraft_preferences.dart';
import '../models/game_models.dart';
import '../models/minecraft_overview.dart';
import '../models/minecraft_server_status.dart';
import '../models/minecraft_telemetry.dart';
import '../utils/game_error_messages.dart';
import '../utils/game_format.dart';
import '../utils/minecraft_advancements.dart';
import '../widgets/minecraft_achievements_view.dart';
import '../widgets/minecraft_overview_tab.dart';
import '../widgets/minecraft_sessions_view.dart';
import '../widgets/minecraft_stats_browser.dart';
import '../widgets/player_picker_sheet.dart';

/// Einheitliche Tabs im Minecraft-Bereich.
enum MinecraftTab {
  overview('uebersicht', 'Übersicht', Icons.insights_rounded),
  sessions('sessions', 'Sessions', Icons.history_rounded),
  achievements('erfolge', 'Erfolge', Icons.emoji_events_rounded),
  stats('statistiken', 'Statistiken', Icons.bar_chart_rounded),
  rankings('ranglisten', 'Ranglisten', Icons.leaderboard_rounded);

  const MinecraftTab(this.slug, this.label, this.icon);

  final String slug;
  final String label;
  final IconData icon;

  static MinecraftTab fromSlug(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final tab in MinecraftTab.values) {
      if (tab.slug == normalized) return tab;
    }
    return MinecraftTab.overview;
  }
}

/// Perspektive im Minecraft-Bereich: einzelner Spieler oder Server-Gesamt.
enum MinecraftViewScope {
  player('spieler', 'Spieler'),
  server('server', 'Server');

  const MinecraftViewScope(this.slug, this.label);

  final String slug;
  final String label;

  static MinecraftViewScope fromSlug(
    String? raw, {
    MinecraftViewScope fallback = MinecraftViewScope.player,
  }) {
    final normalized = raw?.trim().toLowerCase();
    for (final scope in MinecraftViewScope.values) {
      if (scope.slug == normalized) return scope;
    }
    return fallback;
  }
}

/// Baut eine kanonische GoRouter-URL für [MinecraftScreen], sodass Server,
/// Welt, Spieler und aktiver Tab vollständig im Routing verankert sind.
String minecraftRouteLocation({
  MinecraftTab tab = MinecraftTab.overview,
  MinecraftViewScope scope = MinecraftViewScope.player,
  String? userId,
  String? playerUuid,
  String? serverId,
  String? world,
}) {
  final params = <String, String>{
    if (tab != MinecraftTab.overview) 'tab': tab.slug,
    if (scope != MinecraftViewScope.player) 'ansicht': scope.slug,
    if (userId != null && userId.isNotEmpty) 'spieler': userId,
    if (playerUuid != null && playerUuid.isNotEmpty) 'uuid': playerUuid,
    if (serverId != null && serverId.isNotEmpty) 'server': serverId,
    if (world != null &&
        world.isNotEmpty &&
        serverId != null &&
        serverId.isNotEmpty)
      'welt': world,
  };
  return Uri(
    path: '/karriere/minecraft',
    queryParameters: params.isEmpty ? null : params,
  ).toString();
}

/// Verfügbare Sortier-Metriken für die Spieler-Rangliste (`GET /minecraft/sources`).
enum _RankingMetric {
  playTime('Spielzeit', 'minecraft:custom', 'minecraft:play_time'),
  mobKills('Mobs getötet', 'minecraft:custom', 'minecraft:mob_kills'),
  deaths('Tode', 'minecraft:custom', 'minecraft:deaths'),
  walk('Gelaufen', 'minecraft:custom', 'minecraft:walk_one_cm'),
  sprint('Gesprintet', 'minecraft:custom', 'minecraft:sprint_one_cm'),
  jumps('Sprünge', 'minecraft:custom', 'minecraft:jump'),
  advancements('Erfolge', '', '');

  const _RankingMetric(this.label, this.category, this.stat);

  final String label;
  final String category;
  final String stat;

  bool get isAdvancements => this == _RankingMetric.advancements;
}

/// Einheitlicher Minecraft-Screen mit persistenter Kontext-Leiste (Server,
/// Welt, Spieler-/Server-Sicht) und 5 konsistenten Tabs.
///
/// Ersetzt die bisher getrennten Ansichten (`GameStatsScreen`-Minecraft-Hub
/// und `MinecraftServerScreen`), damit Zurück-Navigation, Server-Auswahl und
/// Spielerwechsel innerhalb von Unterseiten immer vorhersehbar funktionieren.
class MinecraftScreen extends StatefulWidget {
  const MinecraftScreen({
    this.tab = MinecraftTab.overview,
    this.scope = MinecraftViewScope.player,
    this.userId,
    this.playerUuid,
    this.serverId,
    this.world,
    super.key,
  });

  factory MinecraftScreen.fromQuery(
    Map<String, String> query, {
    String? pathServerId,
    MinecraftViewScope defaultScope = MinecraftViewScope.player,
  }) {
    final serverId = _nonEmpty(pathServerId) ?? _nonEmpty(query['server']);
    final world = serverId == null ? null : _nonEmpty(query['welt']);
    return MinecraftScreen(
      tab: MinecraftTab.fromSlug(query['tab']),
      scope: MinecraftViewScope.fromSlug(
        query['ansicht'],
        fallback: defaultScope,
      ),
      userId: _nonEmpty(query['spieler']),
      playerUuid: _nonEmpty(query['uuid']),
      serverId: serverId,
      world: world,
    );
  }

  final MinecraftTab tab;
  final MinecraftViewScope scope;
  final String? userId;
  final String? playerUuid;
  final String? serverId;
  final String? world;

  static String? _nonEmpty(String? raw) {
    final trimmed = raw?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  @override
  State<MinecraftScreen> createState() => _MinecraftScreenState();
}

class _MinecraftScreenState extends State<MinecraftScreen>
    with WidgetsBindingObserver {
  static const int _rankingLimit = 100;
  static const Duration _statusInterval = Duration(seconds: 60);

  // Globale Server-Liste (für Server-/Welt-Picker und Live-Status-Adressen)
  List<MinecraftServerOverview> _allServers = const <MinecraftServerOverview>[];
  MinecraftOverview? _scopedOverview;

  // Spieler-Daten
  GameStatsResponse? _playerStats;
  String _playerDisplayName = 'Spieler';
  String? _playerAvatarUrl;
  bool _playerNotLinked = false;
  String? _playerError;

  // Telemetrie (immer auf den aktiven Server/Welt/Scope bezogen)
  List<MinecraftSession> _sessions = const <MinecraftSession>[];
  MinecraftPlayerAdvancements? _playerAdvancements;
  MinecraftAdvancementRanking? _advancementRanking;
  MinecraftActivity? _activity;
  Map<String, String> _advancementTranslations = const <String, String>{};

  // UI- & Ladezustände
  bool _loading = true;
  bool _telemetryLoading = false;
  bool _activityLoading = false;
  bool _rankingLoading = false;
  String? _error;
  int _activityDays = 180;
  _RankingMetric _rankingMetric = _RankingMetric.playTime;

  bool _hasLoaded = false;
  int _loadGeneration = 0;
  Timer? _statusTimer;
  ValueNotifier<MinecraftLanguage>? _languageNotifier;
  final ScrollController _scrollController = ScrollController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final languageNotifier = AppScope.of(context).minecraftLanguage;
    if (!identical(_languageNotifier, languageNotifier)) {
      _languageNotifier?.removeListener(_onMinecraftLanguageChanged);
      _languageNotifier = languageNotifier
        ..addListener(_onMinecraftLanguageChanged);
    }
    if (!_hasLoaded) {
      _hasLoaded = true;
      WidgetsBinding.instance.addObserver(this);
      unawaited(_loadAll());
      _startStatusTimer();
    }
  }

  @override
  void didUpdateWidget(covariant MinecraftScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final playerChanged =
        oldWidget.userId != widget.userId ||
        oldWidget.playerUuid != widget.playerUuid;
    final scopeChanged = oldWidget.scope != widget.scope;
    final serverChanged =
        oldWidget.serverId != widget.serverId ||
        oldWidget.world != widget.world;
    final tabChanged = oldWidget.tab != widget.tab;

    if (playerChanged || scopeChanged || serverChanged) {
      unawaited(
        _loadAll(
          reloadPlayer: playerChanged || scopeChanged,
          reloadOverview: serverChanged || _scopedOverview == null,
        ),
      );
    }
    if (tabChanged && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshStatuses(force: true));
      _startStatusTimer();
      return;
    }
    _statusTimer?.cancel();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _languageNotifier?.removeListener(_onMinecraftLanguageChanged);
    _statusTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _startStatusTimer() {
    _statusTimer?.cancel();
    _statusTimer = Timer.periodic(_statusInterval, (_) {
      if (!mounted) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      unawaited(_refreshStatuses(force: true));
    });
  }

  void _onMinecraftLanguageChanged() {
    unawaited(_reloadTranslations());
  }

  Future<void> _reloadTranslations() async {
    final language = AppScope.of(context).minecraftLanguage.value;
    final translations = await loadMinecraftAdvancementTranslations(language);
    if (!mounted) return;
    if (AppScope.of(context).minecraftLanguage.value != language) return;
    setState(() => _advancementTranslations = translations);
  }

  String? get _effectiveUserId {
    if (widget.playerUuid != null && widget.userId == null) return null;
    return widget.userId ?? AppScope.of(context).auth.userId;
  }

  bool get _isSelf {
    if (widget.playerUuid != null && widget.userId == null) return false;
    final currentUserId = AppScope.of(context).auth.userId;
    return currentUserId != null && _effectiveUserId == currentUserId;
  }

  String? get _resolvedPlayerUuid {
    final fromStats = _playerStats?.accountId;
    if (fromStats != null && fromStats.isNotEmpty) return fromStats;
    return widget.playerUuid;
  }

  /// Lädt Serverliste, ggf. Spieler-Statistiken und scope-bezogene Telemetrie.
  Future<void> _loadAll({
    bool reloadPlayer = true,
    bool reloadOverview = true,
    bool forceRefreshStatus = false,
  }) async {
    final generation = ++_loadGeneration;
    final scope = AppScope.of(context);
    final games = scope.games;

    setState(() {
      _loading = _allServers.isEmpty && _playerStats == null;
      _error = null;
      if (reloadPlayer) {
        _playerError = null;
        _playerNotLinked = false;
      }
    });

    try {
      // 1. Server-Übersicht (für Picker + Server-Sicht + Ranglisten)
      if (reloadOverview || _allServers.isEmpty) {
        final needsGlobalList =
            _allServers.isEmpty &&
            (widget.serverId != null || widget.world != null);
        final results =
            await Future.wait<MinecraftOverview?>(<Future<MinecraftOverview?>>[
              if (needsGlobalList)
                games.minecraftOverview(limit: 1)
              else
                Future<MinecraftOverview?>.value(),
              games.minecraftOverview(
                serverId: widget.serverId,
                world: widget.world,
                sortCategory: _rankingMetric.isAdvancements
                    ? null
                    : _rankingMetric.category,
                sortStat: _rankingMetric.isAdvancements
                    ? null
                    : _rankingMetric.stat,
                limit: _rankingLimit,
              ),
            ]);
        final globalOverview = results[0];
        final scopedOverview = results[1]!;
        if (!mounted || generation != _loadGeneration) return;
        setState(() {
          if (globalOverview != null) {
            _allServers = globalOverview.servers;
          } else if (widget.serverId == null && widget.world == null) {
            _allServers = scopedOverview.servers;
          }
          _scopedOverview = scopedOverview;
        });
      }

      // 2. Spielerdaten laden (nur in Spieler-Sicht oder wenn noch nie geladen)
      if (widget.scope == MinecraftViewScope.player && reloadPlayer) {
        final targetUserId = _effectiveUserId;
        if (targetUserId != null) {
          try {
            final stats = await games.stats('minecraft', targetUserId);
            final account = await _loadGameAccount(scope, targetUserId);
            if (!mounted || generation != _loadGeneration) return;
            setState(() {
              _playerStats = stats;
              _playerDisplayName =
                  stats.minecraft?.playerName ??
                  account?.displayName ??
                  'Spieler';
              _playerAvatarUrl = account?.avatarUrl;
              _playerNotLinked = false;
              _playerError = null;
            });
          } catch (e, st) {
            developer.log(
              'Failed to load minecraft player stats',
              error: e,
              stackTrace: st,
              name: 'games',
            );
            if (!mounted || generation != _loadGeneration) return;
            setState(() {
              _playerStats = null;
              _playerNotLinked =
                  e is ApiException && e.errorCode == 'game_account_not_found';
              _playerError = gameErrorMessage(e, game: 'minecraft');
            });
          }
        } else if (widget.playerUuid != null) {
          // Unverknüpfter Minecraft-Spieler (nur UUID): Name aus Server-Rangliste
          // oder später aus Sessions/Advancements ziehen.
          final known = _findRankingEntry(widget.playerUuid!);
          if (!mounted || generation != _loadGeneration) return;
          setState(() {
            _playerStats = null;
            _playerDisplayName = known?.displayName ?? widget.playerUuid!;
            _playerAvatarUrl = known?.avatarUrl;
            _playerNotLinked = false;
            _playerError = null;
          });
        }
      }

      if (!mounted || generation != _loadGeneration) return;
      setState(() => _loading = false);

      // 3. Live-Status im Hintergrund aktualisieren (blockiert UI nicht)
      unawaited(
        _refreshStatuses(force: forceRefreshStatus || _allServers.isNotEmpty),
      );

      // 4. Scope-bezogene Telemetrie (Sessions, Erfolge, Aktivität)
      await _loadTelemetry(generation);
    } catch (e, st) {
      developer.log(
        'Failed to load minecraft screen',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loading = false;
        _error = gameErrorMessage(e, game: 'minecraft');
      });
    }
  }

  Future<void> _loadTelemetry(int generation) async {
    final scope = AppScope.of(context);
    final games = scope.games;
    final timezone = scope.timeZones.effective;
    final language = scope.minecraftLanguage.value;
    final playerUuid = widget.scope == MinecraftViewScope.player
        ? _resolvedPlayerUuid
        : null;

    if (mounted) {
      setState(() {
        _telemetryLoading = true;
        _activityLoading = true;
      });
    }

    try {
      final baseResults = await Future.wait<Object>(<Future<Object>>[
        loadMinecraftAdvancementTranslations(language),
        games
            .minecraftActivity(
              serverId: widget.serverId,
              world: widget.world,
              playerUuid: playerUuid,
              days: _activityDays,
              timezone: timezone,
            )
            .catchError((Object _) => const MinecraftActivity()),
        games
            .minecraftAdvancementRanking(
              serverId: widget.serverId,
              world: widget.world,
              limit: _rankingLimit,
            )
            .catchError((Object _) => const MinecraftAdvancementRanking()),
        if (widget.scope == MinecraftViewScope.player && playerUuid != null)
          games
              .minecraftPlayerSessions(
                playerUuid,
                serverId: widget.serverId,
                world: widget.world,
                limit: 20,
              )
              .catchError((Object _) => const MinecraftPlayerSessions())
        else
          games
              .minecraftRecentSessions(
                serverId: widget.serverId,
                world: widget.world,
                limit: 20,
              )
              .catchError((Object _) => const <MinecraftSession>[]),
        if (widget.scope == MinecraftViewScope.player && playerUuid != null)
          games
              .minecraftPlayerAdvancements(
                playerUuid,
                serverId: widget.serverId,
                world: widget.world,
              )
              .catchError((Object _) => const MinecraftPlayerAdvancements()),
      ]);

      final translations = baseResults[0] as Map<String, String>;
      final activity = baseResults[1] as MinecraftActivity;
      final advRanking = baseResults[2] as MinecraftAdvancementRanking;

      List<MinecraftSession> sessions = const <MinecraftSession>[];
      MinecraftPlayerAdvancements? playerAdvancements;

      if (widget.scope == MinecraftViewScope.player && playerUuid != null) {
        final ps = baseResults[3] as MinecraftPlayerSessions;
        playerAdvancements = baseResults[4] as MinecraftPlayerAdvancements;
        sessions = ps.sessions;

        if (_playerStats == null && ps.player?.name != null) {
          _playerDisplayName = ps.player!.name!;
        } else if (_playerStats == null &&
            playerAdvancements.player?.name != null) {
          _playerDisplayName = playerAdvancements.player!.name!;
        }
      } else {
        sessions = baseResults[3] as List<MinecraftSession>;
      }

      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _sessions = sessions;
        _playerAdvancements = playerAdvancements;
        _advancementRanking = advRanking;
        _activity = activity;
        _advancementTranslations = translations;
        _telemetryLoading = false;
        _activityLoading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load minecraft telemetry',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _telemetryLoading = false;
        _activityLoading = false;
      });
    }
  }

  Future<void> _reloadActivityOnly(int days) async {
    setState(() {
      _activityDays = days;
      _activityLoading = true;
    });
    final scope = AppScope.of(context);
    final playerUuid = widget.scope == MinecraftViewScope.player
        ? _resolvedPlayerUuid
        : null;
    try {
      final activity = await scope.games.minecraftActivity(
        serverId: widget.serverId,
        world: widget.world,
        playerUuid: playerUuid,
        days: days,
        timezone: scope.timeZones.effective,
      );
      if (!mounted || _activityDays != days) return;
      setState(() {
        _activity = activity;
        _activityLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _activityLoading = false);
    }
  }

  Future<void> _onRankingMetricChanged(_RankingMetric metric) async {
    if (_rankingMetric == metric) return;
    setState(() {
      _rankingMetric = metric;
      _rankingLoading = true;
    });
    final games = AppScope.of(context).games;
    try {
      if (metric.isAdvancements) {
        final ranking = await games.minecraftAdvancementRanking(
          serverId: widget.serverId,
          world: widget.world,
          limit: _rankingLimit,
        );
        if (!mounted || _rankingMetric != metric) return;
        setState(() {
          _advancementRanking = ranking;
          _rankingLoading = false;
        });
      } else {
        final overview = await games.minecraftOverview(
          serverId: widget.serverId,
          world: widget.world,
          sortCategory: metric.category,
          sortStat: metric.stat,
          limit: _rankingLimit,
        );
        if (!mounted || _rankingMetric != metric) return;
        setState(() {
          _scopedOverview = overview;
          _rankingLoading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _rankingLoading = false);
    }
  }

  Future<void> _refreshStatuses({bool force = false}) async {
    try {
      final games = AppScope.of(context).games;
      final addresses = <String>{
        for (final server in _allServers)
          if ((server.address ?? '').trim().isNotEmpty) server.address!.trim(),
      };
      if (addresses.isEmpty) return;
      await Future.wait(<Future<MinecraftServerStatus?>>[
        for (final address in addresses)
          games.minecraftServerStatus(address, force: force),
      ]);
    } catch (e, st) {
      developer.log(
        'Failed to refresh minecraft server statuses',
        error: e,
        stackTrace: st,
        name: 'games',
      );
    }
  }

  Future<GameAccount?> _loadGameAccount(AppScope scope, String userId) async {
    try {
      final accounts = await scope.games.listForUser(userId);
      for (final account in accounts) {
        if (account.game == 'minecraft') return account;
      }
    } catch (_) {
      // Profilbild ist optional.
    }
    return null;
  }

  MinecraftRankingEntry? _findRankingEntry(String uuid) {
    final needle = uuid.toLowerCase().replaceAll('-', '');
    for (final server
        in _scopedOverview?.servers ?? const <MinecraftServerOverview>[]) {
      for (final entry in server.ranking) {
        if (entry.uuid.toLowerCase().replaceAll('-', '') == needle) {
          return entry;
        }
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Navigation (URL-basiert, mit konsistentem Kontext-Erhalt & Zurück-Stack)
  // ---------------------------------------------------------------------------

  void _replaceContext({
    MinecraftTab? tab,
    MinecraftViewScope? scope,
    String? serverId,
    bool clearServer = false,
    String? world,
    bool clearWorld = false,
  }) {
    final nextServer = clearServer ? null : (serverId ?? widget.serverId);
    final nextWorld = clearServer || clearWorld
        ? null
        : (world ?? widget.world);
    final location = minecraftRouteLocation(
      tab: tab ?? widget.tab,
      scope: scope ?? widget.scope,
      userId: widget.userId,
      playerUuid: widget.playerUuid,
      serverId: nextServer,
      world: nextWorld,
    );
    context.replace(location);
  }

  /// Öffnet einen Spieler auf dem Navigations-Stack (`push`) und behält dabei
  /// Server, Welt und – sofern sinnvoll – exakt die aktuelle Unterseite bei.
  void _pushPlayer({
    String? userId,
    String? playerUuid,
    MinecraftTab? targetTab,
  }) {
    final resolvedTab =
        targetTab ??
        (widget.tab == MinecraftTab.rankings
            ? MinecraftTab.overview
            : widget.tab);
    final location = minecraftRouteLocation(
      tab: resolvedTab,
      scope: MinecraftViewScope.player,
      userId: userId,
      playerUuid: userId == null ? playerUuid : null,
      serverId: widget.serverId,
      world: widget.world,
    );
    context.push(location);
  }

  Future<void> _switchPlayer() async {
    final currentUserId = _effectiveUserId;
    final player = await showGamePlayerPicker(
      context,
      game: 'minecraft',
      excludedUserIds: <String>{?currentUserId},
    );
    if (player == null || !mounted) return;
    _pushPlayer(userId: player.userId);
  }

  Future<void> _comparePlayer() async {
    final currentUserId = _effectiveUserId;
    if (currentUserId == null) return;
    final player = await showGamePlayerPicker(
      context,
      game: 'minecraft',
      excludedUserIds: <String>{currentUserId},
      title: 'Mit wem vergleichen?',
    );
    if (player == null || !mounted) return;
    final query = <String, String>{
      'userIds': '$currentUserId,${player.userId}',
      if (widget.serverId != null) 'server': widget.serverId!,
      if (widget.world != null) 'welt': widget.world!,
    };
    context.push(
      Uri(
        path: '/karriere/minecraft/vergleich',
        queryParameters: query,
      ).toString(),
    );
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/karriere');
    }
  }

  // ---------------------------------------------------------------------------
  // Abgeleitete Scope-Daten
  // ---------------------------------------------------------------------------

  List<String> get _availableServerIds {
    final ids = <String>{
      for (final server in _allServers) server.serverId,
      for (final id in _playerStats?.minecraft?.serverIds ?? const <String>[])
        id,
      if (widget.serverId != null) widget.serverId!,
    };
    return ids.toList()..sort();
  }

  MinecraftServerOverview? _serverOverviewFor(String? serverId) {
    if (serverId == null) return null;
    for (final server
        in _scopedOverview?.servers ?? const <MinecraftServerOverview>[]) {
      if (server.serverId == serverId) return server;
    }
    for (final server in _allServers) {
      if (server.serverId == serverId) return server;
    }
    return null;
  }

  List<String> get _availableWorlds {
    final serverId = widget.serverId;
    if (serverId == null) return const <String>[];
    final worlds = <String>{
      for (final server in _allServers)
        if (server.serverId == serverId) ...server.worlds,
      for (final world
          in _playerStats?.minecraft?.worldsForServer(serverId) ??
              const <String>[])
        world,
      if (widget.world != null) widget.world!,
    };
    return worlds.toList()..sort();
  }

  /// Aggregiert alle Server aus [_scopedOverview] zu einem [MinecraftStats]
  /// für die Server-/Global-Gesamtsicht.
  MinecraftStats _serverAggregateStats() {
    final servers =
        _scopedOverview?.servers ?? const <MinecraftServerOverview>[];
    if (servers.isEmpty) return const MinecraftStats();
    final sources = <MinecraftStatsSource>[
      for (final server in servers)
        MinecraftStatsSource(
          serverId: server.serverId,
          world: widget.world ?? server.worlds.join(', '),
          address: server.address,
          collectedAt: server.lastCollectedAt,
          stats: server.totals,
        ),
    ];
    String? latestCollected;
    for (final server in servers) {
      final ts = server.lastCollectedAt;
      if (ts != null &&
          (latestCollected == null || ts.compareTo(latestCollected) > 0)) {
        latestCollected = ts;
      }
    }
    return MinecraftStats(sources: sources, syncedAt: latestCollected);
  }

  MinecraftServerStatus? _liveStatusForServer(String? serverId) {
    final games = AppScope.of(context).games;
    final server = _serverOverviewFor(serverId);
    return games.cachedMinecraftServerStatus(server?.address);
  }

  bool _isPlayerCurrentlyOnline({String? uuid, String? name}) {
    final games = AppScope.of(context).games;
    if (widget.serverId != null) {
      final status = _liveStatusForServer(widget.serverId);
      return status?.isPlayerOnline(uuid: uuid, name: name) ?? false;
    }
    for (final server in _allServers) {
      final status = games.cachedMinecraftServerStatus(server.address);
      if (status?.isPlayerOnline(uuid: uuid, name: name) == true) {
        return true;
      }
    }
    return false;
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final games = AppScope.of(context).games;

    return DesignSurface(
      child: ListenableBuilder(
        listenable: games.minecraftStatusListenable,
        builder: (context, _) {
          return Column(
            children: <Widget>[
              DesignSubpageHeader(
                leading: DesignIconButton(
                  icon: Icons.arrow_back_rounded,
                  onPressed: _goBack,
                ),
                title: _headerTitle(),
                actions: <Widget>[
                  DesignIconButton(
                    icon: Icons.refresh_rounded,
                    onPressed: () => _loadAll(forceRefreshStatus: true),
                  ),
                ],
              ),
              Expanded(
                child: _loading
                    ? Center(
                        child: DesignSpinner(color: tokens.primary),
                      )
                    : DesignRefreshIndicator(
                        onRefresh: () => _loadAll(forceRefreshStatus: true),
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
                              child: _tabStrip(tokens),
                            ),
                            if (_error != null)
                              SliverToBoxAdapter(
                                child: _errorCard(tokens, _error!),
                              )
                            else
                              _activeTabSliver(tokens),
                          ],
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _headerTitle() {
    if (widget.scope == MinecraftViewScope.server && widget.serverId != null) {
      return 'Minecraft · ${widget.serverId}';
    }
    return 'Minecraft';
  }

  Widget _contextBar(DesignTokens tokens) {
    final servers = _availableServerIds;
    final worlds = _availableWorlds;
    final selectedServer = _serverOverviewFor(widget.serverId);
    final status = _liveStatusForServer(widget.serverId);
    final playerOnline = widget.scope == MinecraftViewScope.player
        ? _isPlayerCurrentlyOnline(
            uuid: _resolvedPlayerUuid,
            name: _playerDisplayName,
          )
        : false;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Zeile 1: Perspektive (Spieler vs. Server) + Schnellaktionen
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spaceXs,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              DesignTabBar(
                size: DesignTabBarSize.compact,
                expand: false,
                index: MinecraftViewScope.values.indexOf(widget.scope),
                onChanged: (index) =>
                    _replaceContext(scope: MinecraftViewScope.values[index]),
                items: <DesignTabBarItem>[
                  for (final scopeOption in MinecraftViewScope.values)
                    DesignTabBarItem(label: scopeOption.label),
                ],
              ),
              if (widget.scope == MinecraftViewScope.player)
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: tokens.spaceXs,
                  runSpacing: tokens.spaceXs,
                  children: <Widget>[
                    if (!_isSelf && AppScope.of(context).auth.userId != null)
                      DesignChip(
                        label: 'Mein Profil',
                        selected: false,
                        onTap: () => _pushPlayer(
                          userId: AppScope.of(context).auth.userId,
                        ),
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
              else if (status != null)
                _liveStatusBadge(tokens, status),
            ],
          ),
          SizedBox(height: tokens.spaceSm),

          // Zeile 2: Aktiver Fokus (Spielerprofil oder Server-Zusammenfassung)
          if (widget.scope == MinecraftViewScope.player)
            Row(
              children: <Widget>[
                Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    DesignAvatar(
                      imageUrl: _playerAvatarUrl,
                      name: _playerDisplayName,
                      size: 40,
                    ),
                    if (playerOnline)
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: DesignPulseDot(
                          size: 10,
                          color: tokens.success,
                          semanticLabel: 'Online',
                        ),
                      ),
                  ],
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
                          if (playerOnline) ...<Widget>[
                            SizedBox(width: tokens.spaceXs),
                            DesignBadge(label: 'Online', color: tokens.success),
                          ],
                        ],
                      ),
                      DesignText(
                        _playerSubtitle(),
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
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: tokens.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                  ),
                  child: Icon(
                    Icons.dns_rounded,
                    size: 20,
                    color: tokens.primary,
                  ),
                ),
                SizedBox(width: tokens.spaceMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      DesignText(
                        widget.serverId ?? 'Alle Server',
                        style: DesignTextStyle.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      DesignText(
                        _serverSubtitle(selectedServer),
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

          // Zeile 3: Server- und ggf. Welt-Filter (wirkt auf ALLE 5 Tabs!)
          if (servers.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            LayoutBuilder(
              builder: (context, constraints) {
                final showWorlds = worlds.length > 1;
                final serverPicker = DesignPickerField(
                  hint: 'Server',
                  prefixIcon: Icons.dns_rounded,
                  value: widget.serverId ?? '',
                  items: <DesignPickerItem>[
                    const DesignPickerItem(value: '', label: 'Alle Server'),
                    for (final id in servers)
                      DesignPickerItem(value: id, label: id),
                  ],
                  onChanged: (value) {
                    if (value.isEmpty) {
                      _replaceContext(clearServer: true);
                    } else {
                      _replaceContext(serverId: value, clearWorld: true);
                    }
                  },
                );

                if (!showWorlds) return serverPicker;

                final worldPicker = DesignPickerField(
                  hint: 'Welt',
                  prefixIcon: Icons.public_rounded,
                  value: widget.world ?? '',
                  items: <DesignPickerItem>[
                    const DesignPickerItem(value: '', label: 'Alle Welten'),
                    for (final world in worlds)
                      DesignPickerItem(value: world, label: world),
                  ],
                  onChanged: (value) {
                    if (value.isEmpty) {
                      _replaceContext(clearWorld: true);
                    } else {
                      _replaceContext(world: value);
                    }
                  },
                );

                if (constraints.maxWidth >= 500) {
                  return Row(
                    children: <Widget>[
                      Expanded(child: serverPicker),
                      SizedBox(width: tokens.spaceSm),
                      Expanded(child: worldPicker),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    serverPicker,
                    SizedBox(height: tokens.spaceSm),
                    worldPicker,
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _liveStatusBadge(DesignTokens tokens, MinecraftServerStatus status) {
    if (!status.online) {
      return const DesignBadge(label: 'Offline');
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        DesignPulseDot(
          size: 8,
          color: tokens.success,
          semanticLabel: 'Server online',
        ),
        SizedBox(width: tokens.spaceXs),
        DesignBadge(
          label:
              '${formatInt(status.playersOnline)}/${formatInt(status.playersMax)} online',
          color: tokens.success,
        ),
      ],
    );
  }

  String _playerSubtitle() {
    final parts = <String>[];
    if (_sessions.isNotEmpty) {
      parts.add(
        'Zuletzt online: ${formatRelativeDate(_sessions.first.endedAt)}',
      );
    } else if (_playerStats?.minecraft?.syncedAt != null) {
      parts.add(
        'Stand: ${formatRelativeDate(_playerStats!.minecraft!.syncedAt!)}',
      );
    }
    if (widget.serverId != null) {
      parts.add(
        widget.world != null
            ? '${widget.serverId} · ${widget.world}'
            : widget.serverId!,
      );
    } else {
      final serverCount = _playerStats?.minecraft?.serverIds.length ?? 0;
      if (serverCount > 0) {
        parts.add('$serverCount ${serverCount == 1 ? 'Server' : 'Server'}');
      }
    }
    if (widget.playerUuid != null && widget.userId == null) {
      parts.add('Nicht mit Beyond verknüpft');
    }
    return parts.isEmpty ? 'Minecraft-Spieler' : parts.join(' · ');
  }

  String _serverSubtitle(MinecraftServerOverview? server) {
    if (server != null) {
      final worlds = server.worlds.length;
      final parts = <String>[
        '${formatInt(server.playerCount)} Spieler',
        widget.world ?? '$worlds ${worlds == 1 ? 'Welt' : 'Welten'}',
      ];
      if (server.lastCollectedAt != null) {
        parts.add('Stand: ${formatRelativeDate(server.lastCollectedAt!)}');
      }
      return parts.join(' · ');
    }
    final totalServers = _allServers.length;
    final totalPlayers = _allServers.fold<int>(0, (s, e) => s + e.playerCount);
    return '$totalServers ${totalServers == 1 ? 'Server' : 'Server'} · '
        '${formatInt(totalPlayers)} erfasste Spieler';
  }

  Widget _tabStrip(DesignTokens tokens) {
    final activeIndex = MinecraftTab.values
        .indexOf(widget.tab)
        .clamp(0, MinecraftTab.values.length - 1);
    return DesignTabBar(
      scrollable: true,
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceLg,
      ),
      index: activeIndex,
      onChanged: (i) => _replaceContext(tab: MinecraftTab.values[i]),
      items: MinecraftTab.values
          .map((tab) => DesignTabBarItem(icon: tab.icon, label: tab.label))
          .toList(),
    );
  }

  Widget _activeTabSliver(DesignTokens tokens) {
    final timezone = AppScope.of(context).timeZones.effective;

    if (widget.scope == MinecraftViewScope.player &&
        _playerError != null &&
        widget.tab != MinecraftTab.rankings) {
      return SliverToBoxAdapter(child: _playerErrorCard(tokens));
    }

    switch (widget.tab) {
      case MinecraftTab.overview:
        return SliverToBoxAdapter(child: _buildOverviewTab(tokens, timezone));
      case MinecraftTab.sessions:
        return SliverToBoxAdapter(
          child: MinecraftSessionsView(
            sessions: _sessions,
            timezone: timezone,
            activity: _activity,
            activityDays: _activityDays,
            activityLoading: _activityLoading,
            onActivityDaysChanged: _reloadActivityOnly,
            isLoading: _telemetryLoading && _sessions.isEmpty,
            showPlayerInfo: widget.scope == MinecraftViewScope.server,
            isPlayerOnline: (uuid, name) =>
                _isPlayerCurrentlyOnline(uuid: uuid, name: name),
            onTapPlayer: (player) => _pushPlayer(
              userId: player.linkedUserId,
              playerUuid: player.uuid,
              targetTab: MinecraftTab.sessions,
            ),
          ),
        );
      case MinecraftTab.achievements:
        return SliverToBoxAdapter(
          child: _buildAchievementsTab(tokens, timezone),
        );
      case MinecraftTab.stats:
        return _buildStatsTabSliver(tokens);
      case MinecraftTab.rankings:
        return SliverToBoxAdapter(child: _buildRankingsTab(tokens, timezone));
    }
  }

  Widget _buildOverviewTab(DesignTokens tokens, String timezone) {
    if (widget.scope == MinecraftViewScope.player) {
      final allPlayerStats = _playerStats?.minecraft;
      if (allPlayerStats == null) {
        return _emptyScopeCard(
          tokens,
          widget.playerUuid != null && widget.userId == null
              ? 'Für nicht verknüpfte Spieler sind Detailstatistiken nur in '
                    'Sessions, Erfolgen und Ranglisten verfügbar.'
              : 'Für diesen Spieler liegen noch keine Minecraft-Statistiken vor.',
        );
      }
      final scoped = allPlayerStats.forServer(
        widget.serverId,
        world: widget.world,
      );
      if (scoped.sources.isEmpty) {
        return _emptyScopeCard(
          tokens,
          'Auf diesem Server bzw. in dieser Welt liegen keine Daten vor.',
          showResetFilter: widget.serverId != null || widget.world != null,
        );
      }
      return Padding(
        padding: EdgeInsets.only(bottom: tokens.spaceXl),
        child: MinecraftOverviewTab(
          data: scoped,
          timezone: timezone,
          activity: _activity,
          activityDays: _activityDays,
          activityLoading: _activityLoading,
          onActivityDaysChanged: _reloadActivityOnly,
        ),
      );
    }

    final aggregate = _serverAggregateStats();
    if (aggregate.sources.isEmpty) {
      return _emptyScopeCard(
        tokens,
        'Für diesen Server bzw. diese Welt liegen noch keine Statistiken vor.',
        showResetFilter: widget.serverId != null || widget.world != null,
      );
    }
    final selectedServer = _serverOverviewFor(widget.serverId);
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spaceXl),
      child: MinecraftOverviewTab(
        data: aggregate,
        timezone: timezone,
        activity: _activity,
        activityDays: _activityDays,
        activityLoading: _activityLoading,
        showActivityPlayerCount: true,
        onActivityDaysChanged: _reloadActivityOnly,
        footerLabel: _serverSubtitle(selectedServer),
      ),
    );
  }

  Widget _buildAchievementsTab(DesignTokens tokens, String timezone) {
    if (widget.scope == MinecraftViewScope.player) {
      final appScope = AppScope.of(context);
      return ValueListenableBuilder<bool>(
        valueListenable: appScope.minecraftHiddenAdvancements,
        builder: (context, hideHidden, _) => MinecraftAchievementsView(
          data: _playerAdvancements,
          translations: _advancementTranslations,
          timezone: timezone,
          isLoading: _telemetryLoading && _playerAdvancements == null,
          hideHidden: hideHidden,
        ),
      );
    }

    final ranking = _advancementRanking;
    if (_telemetryLoading && ranking == null) {
      return Padding(
        padding: EdgeInsets.all(tokens.spaceXl),
        child: Center(child: DesignSpinner(color: tokens.primary)),
      );
    }
    if (ranking == null || ranking.ranking.isEmpty) {
      return _emptyScopeCard(
        tokens,
        'Noch keine erledigten Erfolge für diese Auswahl gemeldet.',
      );
    }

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
            const DesignText(
              'Erfolge-Rangliste',
              style: DesignTextStyle.subtitle,
            ),
            SizedBox(height: tokens.spaceXs),
            DesignText(
              'Tippe auf einen Spieler, um direkt dessen Erfolge zu öffnen'
              '${ranking.catalogSize > 0 ? ' (${ranking.catalogSize} insgesamt)' : ''}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceSm),
            for (var i = 0; i < ranking.ranking.length; i++) ...<Widget>[
              if (i > 0) const DesignDivider(),
              _advancementRankingTile(tokens, timezone, ranking.ranking[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _advancementRankingTile(
    DesignTokens tokens,
    String timezone,
    MinecraftAdvancementRankingEntry entry,
  ) {
    final online = _isPlayerCurrentlyOnline(uuid: entry.uuid, name: entry.name);
    final fraction = entry.total <= 0
        ? 0.0
        : entry.completedCount / entry.total;
    return PressScale(
      onTap: () => _pushPlayer(
        userId: entry.linkedUserId,
        playerUuid: entry.uuid,
        targetTab: MinecraftTab.achievements,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                SizedBox(
                  width: 28,
                  child: DesignText(
                    '${entry.rank}',
                    style: DesignTextStyle.label,
                    color: entry.rank <= 3 ? tokens.primary : tokens.textLow,
                  ),
                ),
                Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    DesignAvatar(
                      imageUrl: entry.avatarUrl,
                      name: entry.displayName,
                      size: 30,
                    ),
                    if (online)
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: DesignPulseDot(
                          size: 8,
                          color: tokens.success,
                          semanticLabel: 'Online',
                        ),
                      ),
                  ],
                ),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      DesignText(
                        entry.displayName,
                        style: DesignTextStyle.body,
                      ),
                      if (entry.lastOnlineAt != null)
                        DesignText(
                          'Zuletzt online: '
                          '${formatDateTimeInZone(parseApiInstant(entry.lastOnlineAt!), timezone)}',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                    ],
                  ),
                ),
                DesignText(
                  '${entry.completedCount}/${entry.total}',
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                ),
                SizedBox(width: tokens.spaceXs),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: tokens.textLow,
                ),
              ],
            ),
            SizedBox(height: tokens.spaceXs),
            DesignMetricBar(label: '', fraction: fraction),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsTabSliver(DesignTokens tokens) {
    final data = widget.scope == MinecraftViewScope.player
        ? _playerStats?.minecraft?.forServer(
            widget.serverId,
            world: widget.world,
          )
        : _serverAggregateStats();

    if (data == null || data.sources.isEmpty) {
      return SliverToBoxAdapter(
        child: _emptyScopeCard(
          tokens,
          'Für diese Auswahl liegen keine Detailstatistiken vor.',
          showResetFilter: widget.serverId != null || widget.world != null,
        ),
      );
    }

    return MinecraftStatsBrowser(data: data);
  }

  Widget _buildRankingsTab(DesignTokens tokens, String timezone) {
    final servers =
        _scopedOverview?.servers ?? const <MinecraftServerOverview>[];
    final activeRanking = _mergedRanking(servers);
    final onlineCard = _buildOnlineNowCard(tokens, activeRanking);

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
          if (onlineCard != null) ...<Widget>[
            onlineCard,
            SizedBox(height: tokens.spaceLg),
          ],
          DesignCard(
            margin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Expanded(
                      child: DesignText(
                        'Spieler-Rangliste',
                        style: DesignTextStyle.subtitle,
                      ),
                    ),
                    if (_rankingLoading)
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: DesignSpinner(
                          strokeWidth: 2,
                          color: tokens.primary,
                        ),
                      ),
                  ],
                ),
                SizedBox(height: tokens.spaceSm),
                DesignTabBar(
                  size: DesignTabBarSize.compact,
                  scrollable: true,
                  index: _RankingMetric.values.indexOf(_rankingMetric),
                  onChanged: (index) =>
                      _onRankingMetricChanged(_RankingMetric.values[index]),
                  items: <DesignTabBarItem>[
                    for (final metric in _RankingMetric.values)
                      DesignTabBarItem(label: metric.label),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                if (_rankingMetric.isAdvancements)
                  _buildAdvancementRankingList(tokens, timezone)
                else if (activeRanking.isEmpty)
                  DesignText(
                    'Keine Ranglistendaten für diese Auswahl.',
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                  )
                else
                  for (var i = 0; i < activeRanking.length; i++) ...<Widget>[
                    if (i > 0) const DesignDivider(),
                    _playerRankingTile(tokens, timezone, activeRanking[i]),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Kompakter „Gerade online“-Block ganz oben im Ranglisten-Tab, sobald
  /// mindestens ein Spieler auf dem ausgewählten Server (oder global) online ist.
  Widget? _buildOnlineNowCard(
    DesignTokens tokens,
    List<MinecraftRankingEntry> knownRanking,
  ) {
    final games = AppScope.of(context).games;
    final targetServers = widget.serverId != null
        ? <MinecraftServerOverview>[
            if (_serverOverviewFor(widget.serverId) != null)
              _serverOverviewFor(widget.serverId)!,
          ]
        : _allServers;

    var totalOnline = 0;
    var totalMax = 0;
    final onlineEntries =
        <
          ({
            String displayName,
            String? uuid,
            String? linkedUserId,
            String? avatarUrl,
            String serverId,
          })
        >[];
    final seenKeys = <String>{};

    final knownByUuid = <String, MinecraftRankingEntry>{};
    final knownByName = <String, MinecraftRankingEntry>{};
    for (final entry in knownRanking) {
      knownByUuid[entry.uuid.toLowerCase().replaceAll('-', '')] = entry;
      if (entry.name != null && entry.name!.trim().isNotEmpty) {
        knownByName[entry.name!.trim().toLowerCase()] = entry;
      }
    }

    for (final server in targetServers) {
      final status = games.cachedMinecraftServerStatus(server.address);
      if (status == null || !status.online || status.playersOnline <= 0) {
        continue;
      }
      totalOnline += status.playersOnline;
      totalMax += status.playersMax;

      // 1. Bekannte Spieler aus dem Server-Sample auflösen (behält
      //    Avatar, Display-Name und Beyond-Verknüpfung bei).
      for (final sample in status.players) {
        final normUuid = sample.uuid?.toLowerCase().replaceAll('-', '');
        final normName = sample.name.trim().toLowerCase();
        final matched =
            (normUuid != null ? knownByUuid[normUuid] : null) ??
            knownByName[normName];
        final dedupeKey =
            '${server.serverId}:${matched?.uuid ?? normUuid ?? normName}';
        if (!seenKeys.add(dedupeKey)) continue;
        onlineEntries.add((
          displayName: matched?.displayName ?? sample.name,
          uuid: matched?.uuid ?? sample.uuid,
          linkedUserId: matched?.linkedUserId,
          avatarUrl: matched?.avatarUrl,
          serverId: server.serverId,
        ));
      }

      // 2. Falls ein Server nur UUIDs/Namen im Set hat, die nicht in `players`
      //    aufgetaucht sind, über bekannte Ranking-Einträge abgleichen.
      for (final entry in knownRanking) {
        if (!status.isPlayerOnline(uuid: entry.uuid, name: entry.name)) {
          continue;
        }
        final dedupeKey = '${server.serverId}:${entry.uuid}';
        if (!seenKeys.add(dedupeKey)) continue;
        onlineEntries.add((
          displayName: entry.displayName,
          uuid: entry.uuid,
          linkedUserId: entry.linkedUserId,
          avatarUrl: entry.avatarUrl,
          serverId: server.serverId,
        ));
      }
    }

    if (totalOnline <= 0) return null;

    final countLabel = widget.serverId != null && totalMax > 0
        ? '${formatInt(totalOnline)}/${formatInt(totalMax)}'
        : formatInt(totalOnline);

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              DesignPulseDot(
                size: 8,
                color: tokens.success,
                semanticLabel: 'Gerade online',
              ),
              SizedBox(width: tokens.spaceSm),
              const Expanded(
                child: DesignText(
                  'Gerade online',
                  style: DesignTextStyle.subtitle,
                ),
              ),
              DesignBadge(label: countLabel, color: tokens.success),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          if (onlineEntries.isEmpty)
            DesignText(
              '${formatInt(totalOnline)} '
              '${totalOnline == 1 ? 'Spieler ist' : 'Spieler sind'} gerade '
              'online · Namensliste vom Server verborgen.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else
            for (var i = 0; i < onlineEntries.length; i++) ...<Widget>[
              if (i > 0) const DesignDivider(),
              Builder(
                builder: (_) {
                  final player = onlineEntries[i];
                  final canOpen =
                      player.linkedUserId != null || player.uuid != null;
                  return DesignListTile(
                    leading: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        DesignAvatar(
                          imageUrl: player.avatarUrl,
                          name: player.displayName,
                          size: 30,
                        ),
                        Positioned(
                          right: -1,
                          bottom: -1,
                          child: DesignPulseDot(
                            size: 8,
                            color: tokens.success,
                            semanticLabel: 'Online',
                          ),
                        ),
                      ],
                    ),
                    title: player.displayName,
                    subtitle: widget.serverId == null ? player.serverId : null,
                    trailing: canOpen
                        ? Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: tokens.textLow,
                          )
                        : null,
                    padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
                    onTap: !canOpen
                        ? null
                        : () => _pushPlayer(
                            userId: player.linkedUserId,
                            playerUuid: player.uuid,
                            targetTab: MinecraftTab.overview,
                          ),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }

  Widget _buildAdvancementRankingList(DesignTokens tokens, String timezone) {
    final ranking = _advancementRanking;
    if (ranking == null || ranking.ranking.isEmpty) {
      return DesignText(
        'Noch keine Erfolgsdaten für die Rangliste.',
        style: DesignTextStyle.body,
        color: tokens.textLow,
      );
    }
    return Column(
      children: <Widget>[
        for (var i = 0; i < ranking.ranking.length; i++) ...<Widget>[
          if (i > 0) const DesignDivider(),
          _advancementRankingTile(tokens, timezone, ranking.ranking[i]),
        ],
      ],
    );
  }

  /// Fasst bei `Alle Server` die Ranglisten aller Server je Spieler-UUID
  /// zusammen; bei gewähltem Server wird dessen Rangliste direkt genutzt.
  List<MinecraftRankingEntry> _mergedRanking(
    List<MinecraftServerOverview> servers,
  ) {
    if (servers.isEmpty) return const <MinecraftRankingEntry>[];
    if (servers.length == 1) return servers.first.ranking;

    final aggregated = <String, MinecraftRankingEntry>{};
    for (final server in servers) {
      for (final entry in server.ranking) {
        final existing = aggregated[entry.uuid];
        if (existing == null) {
          aggregated[entry.uuid] = entry;
        } else {
          final latestOnline = existing.lastOnlineAt == null
              ? entry.lastOnlineAt
              : entry.lastOnlineAt == null
              ? existing.lastOnlineAt
              : (entry.lastOnlineAt!.compareTo(existing.lastOnlineAt!) > 0
                    ? entry.lastOnlineAt
                    : existing.lastOnlineAt);
          aggregated[entry.uuid] = MinecraftRankingEntry(
            rank: 0,
            uuid: entry.uuid,
            name: entry.name ?? existing.name,
            linkedUserId: entry.linkedUserId ?? existing.linkedUserId,
            avatarUrl: entry.avatarUrl ?? existing.avatarUrl,
            value: existing.value + entry.value,
            lastOnlineAt: latestOnline,
          );
        }
      }
    }

    final sorted = aggregated.values.toList()
      ..sort((a, b) {
        final byVal = b.value.compareTo(a.value);
        return byVal != 0 ? byVal : a.displayName.compareTo(b.displayName);
      });

    return <MinecraftRankingEntry>[
      for (var i = 0; i < sorted.length; i++)
        MinecraftRankingEntry(
          rank: i + 1,
          uuid: sorted[i].uuid,
          name: sorted[i].name,
          linkedUserId: sorted[i].linkedUserId,
          avatarUrl: sorted[i].avatarUrl,
          value: sorted[i].value,
          lastOnlineAt: sorted[i].lastOnlineAt,
        ),
    ];
  }

  Widget _playerRankingTile(
    DesignTokens tokens,
    String timezone,
    MinecraftRankingEntry entry,
  ) {
    final online = _isPlayerCurrentlyOnline(uuid: entry.uuid, name: entry.name);
    final parts = <String>[
      if (entry.lastOnlineAt != null)
        'Zuletzt online: '
            '${formatDateTimeInZone(parseApiInstant(entry.lastOnlineAt!), timezone)}',
      if (entry.linkedUserId == null) 'Nicht mit Beyond verknüpft',
    ];

    return DesignListTile(
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 28,
            child: DesignText(
              '${entry.rank}',
              style: DesignTextStyle.label,
              color: entry.rank <= 3 ? tokens.primary : tokens.textLow,
            ),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              DesignAvatar(
                imageUrl: entry.avatarUrl,
                name: entry.displayName,
                size: 32,
              ),
              if (online)
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: DesignPulseDot(
                    size: 8,
                    color: tokens.success,
                    semanticLabel: 'Online',
                  ),
                ),
            ],
          ),
        ],
      ),
      title: entry.displayName,
      subtitle: parts.isEmpty ? null : parts.join(' · '),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          DesignText(
            formatMinecraftStatValue(
              _rankingMetric.category,
              _rankingMetric.stat,
              entry.value,
            ),
            style: DesignTextStyle.body,
            color: tokens.textHigh,
          ),
          SizedBox(width: tokens.spaceXs),
          Icon(Icons.chevron_right_rounded, size: 18, color: tokens.textLow),
        ],
      ),
      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
      onTap: () => _pushPlayer(
        userId: entry.linkedUserId,
        playerUuid: entry.uuid,
        targetTab: MinecraftTab.overview,
      ),
    );
  }

  Widget _playerErrorCard(DesignTokens tokens) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      child: DesignCard(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            DesignText(
              _playerError!,
              style: DesignTextStyle.body,
              color: _playerNotLinked ? tokens.textHigh : tokens.danger,
            ),
            SizedBox(height: tokens.spaceMd),
            Wrap(
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceSm,
              children: <Widget>[
                if (_playerNotLinked && _isSelf)
                  DesignButton(
                    label: 'Account verknüpfen',
                    onPressed: () => context.push('/einstellungen/spiele'),
                  ),
                DesignButton(
                  label: 'Server-Übersicht anzeigen',
                  variant: DesignButtonVariant.outlined,
                  onPressed: () =>
                      _replaceContext(scope: MinecraftViewScope.server),
                ),
                if (!_playerNotLinked)
                  DesignButton(
                    label: 'Erneut versuchen',
                    variant: DesignButtonVariant.outlined,
                    onPressed: () => _loadAll(forceRefreshStatus: true),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorCard(DesignTokens tokens, String message) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      child: DesignCard(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            DesignText(
              message,
              style: DesignTextStyle.body,
              color: tokens.danger,
            ),
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              label: 'Erneut versuchen',
              variant: DesignButtonVariant.outlined,
              onPressed: () => _loadAll(forceRefreshStatus: true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyScopeCard(
    DesignTokens tokens,
    String message, {
    bool showResetFilter = false,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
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
            if (showResetFilter) ...<Widget>[
              SizedBox(height: tokens.spaceMd),
              DesignButton(
                label: 'Alle Server anzeigen',
                variant: DesignButtonVariant.outlined,
                onPressed: () => _replaceContext(clearServer: true),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
