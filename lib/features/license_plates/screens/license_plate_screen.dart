import 'dart:developer' as developer;

import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/osm_config.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_map_attribution.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_progress_bar.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/license_plate_models.dart';
import '../services/license_plate_capture_flow.dart';
import '../utils/license_plate_geo.dart';
import '../utils/license_plate_search.dart';
import '../utils/license_plate_stats.dart';
import '../widgets/germany_region_map.dart';
import '../widgets/license_plate_badge.dart';
import '../widgets/license_plate_player_picker.dart';
import '../widgets/license_plate_stats_widgets.dart';

/// Hauptscreen für das Flutter-native Arcade-Spiel Kennzeichensammler.
///
/// Vier Tabs: Übersicht, Sammlung, Karte (Regionen & Pins) und Rangliste.
class LicensePlateScreen extends StatefulWidget {
  const LicensePlateScreen({
    this.initialTab,
    this.initialMapUserId,
    this.autoCapture = false,
    super.key,
  });

  /// Optionaler Start-Tab (`overview` | `collection` | `map` | `leaderboard`).
  final String? initialTab;

  /// Optionaler Nutzer-Filter beim direkten Öffnen der Karte.
  final String? initialMapUserId;

  /// Öffnet nach dem initialen Laden direkt den Kamera-Erfassungsflow.
  final bool autoCapture;

  @override
  State<LicensePlateScreen> createState() => _LicensePlateScreenState();
}

class _LicensePlateScreenState extends State<LicensePlateScreen> {
  final TextEditingController _search = TextEditingController();

  int _tabIndex = 0;

  List<LicensePlateCountry> _countries = const <LicensePlateCountry>[];
  String _selectedCountry = 'DE';
  List<LicensePlateCatalogItem> _catalog = const <LicensePlateCatalogItem>[];
  List<String> _subdivisions = const <String>[];
  GermanyGeoData? _geo;
  LicensePlateSettings? _settings;
  bool _appliedDefaultSettings = false;
  bool _autoCaptureTriggered = false;

  // Sammlungs-Filter & Drill-Down
  int _collectionViewMode =
      0; // 0 = Alle (Ich), 1 = Bundesländer, 2 = Community
  String _subdivisionFilter = '';
  String _districtFilterLabel = '';
  Set<String>? _districtPlateFilterIds;
  String _categoryFilter = '';
  String _rarityFilter = '';
  String _statusFilter = 'all';

  // Karten-Zustand
  int _mapMode = 0; // 0 = Regionen, 1 = Fundorte (Pins)
  String? _mapSelectedState;
  List<LicensePlateMapPin> _mapPins = const <LicensePlateMapPin>[];
  String _mapScope = 'me'; // me | community | user
  String? _mapUserId;
  String? _mapUserName;
  Set<String>? _mapRegionUserCaughtIds;
  bool _loadingMap = false;

  // Rangliste
  LicensePlateLeaderboard? _leaderboard;
  String _leaderboardScope = 'country';

  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;

  @override
  void initState() {
    super.initState();
    _applyInitialParams();
  }

  void _applyInitialParams() {
    switch (widget.initialTab) {
      case 'collection':
        _tabIndex = 1;
      case 'map':
        _tabIndex = 2;
      case 'leaderboard':
        _tabIndex = 3;
      default:
        _tabIndex = 0;
    }
    final uid = widget.initialMapUserId?.trim();
    if (uid != null && uid.isNotEmpty) {
      _tabIndex = 2;
      _mapMode = 1;
      _mapScope = 'user';
      _mapUserId = uid;
    }
  }

  @override
  void didUpdateWidget(covariant LicensePlateScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialMapUserId != widget.initialMapUserId &&
        widget.initialMapUserId != null &&
        widget.initialMapUserId!.isNotEmpty) {
      setState(() {
        _tabIndex = 2;
        _mapMode = 1;
        _mapScope = 'user';
        _mapUserId = widget.initialMapUserId;
        _mapUserName = null;
      });
      _loadMap();
      _loadMapUserCatches(widget.initialMapUserId!);
    }
  }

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
      _loadGeo();
      _loadAll();
    }
  }

  Future<void> _loadGeo() async {
    try {
      final geo = await GermanyGeoData.load();
      if (!mounted) return;
      setState(() => _geo = geo);
    } catch (e, st) {
      developer.log(
        'Failed to load Germany GeoJSON',
        error: e,
        stackTrace: st,
        name: 'license_plates',
      );
    }
  }

  LicensePlateCountry? get _currentCountry {
    for (final c in _countries) {
      if (c.code == _selectedCountry) return c;
    }
    return _countries.isNotEmpty ? _countries.first : null;
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final service = AppScope.of(context).licensePlates;
    try {
      final countries = await service.listCountries();
      final activeCode = countries.any((c) => c.code == _selectedCountry)
          ? _selectedCountry
          : (countries.isNotEmpty ? countries.first.code : 'DE');
      final catalog = await service.listCatalog(country: activeCode);
      LicensePlateSettings? settings = _settings;
      try {
        settings = await service.getSettings();
      } catch (_) {
        // Fallback auf lokale Defaults ohne das Laden zu blockieren.
      }
      if (!mounted) return;
      final loadedSettings = settings;
      setState(() {
        _countries = countries;
        _selectedCountry = activeCode;
        _catalog = catalog.items;
        _subdivisions = catalog.subdivisions;
        _settings = loadedSettings;
        if (!_appliedDefaultSettings && loadedSettings != null) {
          _appliedDefaultSettings = true;
          final hasRouteTab =
              widget.initialTab != null && widget.initialTab!.isNotEmpty;
          final hasRouteMapUser =
              widget.initialMapUserId != null &&
              widget.initialMapUserId!.trim().isNotEmpty;
          if (!hasRouteTab && !hasRouteMapUser && !widget.autoCapture) {
            _tabIndex = loadedSettings.defaultTab.tabIndex;
          }
          _collectionViewMode = loadedSettings.defaultCollectionView.viewIndex;
        }
        _loading = false;
      });
      await Future.wait<void>(<Future<void>>[
        _loadMap(),
        _loadLeaderboard(),
        if (_mapScope == 'user' && _mapUserId != null)
          _loadMapUserCatches(_mapUserId!),
      ]);
      if (mounted && widget.autoCapture && !_autoCaptureTriggered) {
        _autoCaptureTriggered = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _quickCapture();
        });
      }
    } catch (e, st) {
      developer.log(
        'Failed to load license plate screen',
        error: e,
        stackTrace: st,
        name: 'license_plates',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Kennzeichensammler konnte nicht geladen werden.';
      });
    }
  }

  Future<void> _loadMap() async {
    setState(() => _loadingMap = true);
    try {
      final pins = await AppScope.of(context).licensePlates.getMapPins(
        country: _selectedCountry,
        scope: _mapScope,
        userId: _mapScope == 'user' ? _mapUserId : null,
      );
      if (!mounted) return;
      setState(() {
        _mapPins = pins;
        _loadingMap = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMap = false);
      showDesignToast(
        context,
        'Karten-Pins konnten nicht geladen werden.',
        tone: DesignToastTone.danger,
      );
    }
  }

  Future<void> _loadMapUserCatches(String userId) async {
    try {
      final profile = await AppScope.of(
        context,
      ).licensePlates.getUserProfile(userId, country: _selectedCountry);
      if (!mounted) return;
      setState(() {
        _mapUserName = profile.user.displayName;
        _mapRegionUserCaughtIds = <String>{
          for (final c in profile.catches) c.plateId,
        };
      });
    } catch (_) {
      if (mounted) {
        setState(() => _mapRegionUserCaughtIds = null);
      }
    }
  }

  Future<void> _loadLeaderboard() async {
    try {
      final targetCountry = _leaderboardScope == 'all'
          ? 'all'
          : _selectedCountry;
      final board = await AppScope.of(context).licensePlates.getLeaderboard(
        country: targetCountry,
        page: 1,
        limit: 100,
      );
      if (!mounted) return;
      setState(() => _leaderboard = board);
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Rangliste konnte nicht geladen werden.',
          tone: DesignToastTone.danger,
        );
      }
    }
  }

  Future<void> _openSettings() async {
    await context.push('/einstellungen/kennzeichensammler');
    if (!mounted) return;
    try {
      final updated = await AppScope.of(context).licensePlates.getSettings();
      if (!mounted) return;
      setState(() => _settings = updated);
    } catch (_) {
      // Cache behalten, falls Offline.
    }
    await _loadMap();
  }

  Future<void> _quickCapture() async {
    final saved = await captureLicensePlate(
      context,
      catalog: _catalog,
      countryCode: _selectedCountry,
    );
    if (saved && mounted) {
      await _loadAll();
    }
  }

  Future<void> _openDetail(String plateId) async {
    await context.push('/arcade/kennzeichensammler/plate/$plateId');
    if (mounted) {
      await _loadAll();
    }
  }

  Future<void> _openPlayer(String userId) async {
    await context.push('/arcade/kennzeichensammler/spieler/$userId');
    if (mounted) {
      await _loadAll();
    }
  }

  Future<void> _startCompareWithPicker() async {
    final meId = AppScope.of(context).auth.userId;
    final players =
        _leaderboard?.entries ?? const <LicensePlateLeaderboardEntry>[];
    if (meId == null || players.isEmpty) {
      showDesignToast(context, 'Keine weiteren Spieler in der Rangliste.');
      return;
    }
    final picked = await showLicensePlatePlayerPicker(
      context,
      players: players,
      title: 'Vergleichen mit…',
      excludedUserIds: <String>{meId},
    );
    if (picked == null || !mounted) return;
    await context.push(
      Uri(
        path: '/arcade/kennzeichensammler/vergleich',
        queryParameters: <String, String>{
          'userIds': '$meId,${picked.userId}',
          'country': _selectedCountry,
        },
      ).toString(),
    );
  }

  Future<void> _pickMapPlayer() async {
    final players =
        _leaderboard?.entries ?? const <LicensePlateLeaderboardEntry>[];
    if (players.isEmpty) {
      showDesignToast(context, 'Noch keine weiteren Spieler verfügbar.');
      return;
    }
    final picked = await showLicensePlatePlayerPicker(
      context,
      players: players,
      title: 'Spieler auf Karte anzeigen',
      selectedUserId: _mapScope == 'user' ? _mapUserId : null,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _mapScope = 'user';
      _mapUserId = picked.userId;
      _mapUserName = picked.name;
    });
    await Future.wait<void>(<Future<void>>[
      _loadMap(),
      _loadMapUserCatches(picked.userId),
    ]);
  }

  List<LicensePlateCatalogItem> _filterAndSortItems({required bool community}) {
    final preFiltered = _catalog.where((item) {
      if (_districtPlateFilterIds != null &&
          !_districtPlateFilterIds!.contains(item.id)) {
        return false;
      }
      if (_subdivisionFilter.isNotEmpty &&
          item.subdivision != _subdivisionFilter) {
        return false;
      }
      if (_categoryFilter.isNotEmpty &&
          item.category.apiValue != _categoryFilter) {
        return false;
      }
      if (_rarityFilter.isNotEmpty && item.rarity.apiValue != _rarityFilter) {
        return false;
      }
      if (community) {
        if (_statusFilter == 'found' && !item.isCaughtByCommunity) return false;
        if (_statusFilter == 'open' && item.isCaughtByCommunity) return false;
      } else {
        if (_statusFilter == 'found' && !item.isCaughtByMe) return false;
        if (_statusFilter == 'open' && item.isCaughtByMe) return false;
      }
      return true;
    }).toList();

    return filterAndSortLicensePlates(preFiltered, _search.text);
  }

  Set<String> get _myCaughtIds => <String>{
    for (final item in _catalog)
      if (item.isCaughtByMe) item.id,
  };

  Set<String> get _communityCaughtIds => <String>{
    for (final item in _catalog)
      if (item.isCaughtByCommunity) item.id,
  };

  Widget _buildHeader(BuildContext context, {bool showActions = true}) {
    return DesignSubpageHeader(
      title: 'Kennzeichensammler',
      leading: DesignIconButton(
        icon: Icons.arrow_back_rounded,
        tooltip: 'Zurück zur Arcade',
        semanticLabel: 'Zurück zur Arcade',
        onPressed: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/arcade');
          }
        },
      ),
      actions: showActions
          ? <Widget>[
              DesignIconButton(
                icon: Icons.compare_arrows_rounded,
                tooltip: 'Mit Spieler vergleichen',
                semanticLabel: 'Mit Spieler vergleichen',
                onPressed: _startCompareWithPicker,
              ),
              DesignIconButton(
                icon: Icons.settings_outlined,
                tooltip: 'Kennzeichensammler-Einstellungen',
                semanticLabel: 'Kennzeichensammler-Einstellungen',
                onPressed: _openSettings,
              ),
            ]
          : const <Widget>[],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    if (_loading) {
      return DesignSurface(
        child: Column(
          children: <Widget>[
            _buildHeader(context, showActions: false),
            Expanded(
              child: Center(child: DesignSpinner(color: tokens.primary)),
            ),
          ],
        ),
      );
    }

    if (_error != null) {
      return DesignSurface(
        child: Column(
          children: <Widget>[
            _buildHeader(context, showActions: false),
            Expanded(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(tokens.spaceXl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      DesignText(
                        _error!,
                        style: DesignTextStyle.body,
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: tokens.spaceMd),
                      DesignButton(
                        label: 'Erneut versuchen',
                        variant: DesignButtonVariant.outlined,
                        onPressed: _loadAll,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final country = _currentCountry;
    final myCatches = LicensePlateStats.catchesFromCatalog(_catalog);
    final stats = LicensePlateStats.compute(
      catalog: _catalog,
      catches: myCatches,
      countriesDiscovered: _countries.where((c) => c.myCaughtCount > 0).length,
      displayTimezone: AppScope.of(context).timeZones.effective,
    );

    return DesignSurface(
      child: Stack(
        children: <Widget>[
          Column(
            children: <Widget>[
              _buildHeader(context),
              if (_countries.length > 1)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.spaceLg,
                    0,
                    tokens.spaceLg,
                    tokens.spaceXs,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      child: Row(
                        children: <Widget>[
                          for (final (idx, c)
                              in _countries.indexed) ...<Widget>[
                            if (idx > 0) SizedBox(width: tokens.spaceXs),
                            DesignChip(
                              label: '${c.code} · ${c.name}',
                              selected: c.code == _selectedCountry,
                              onTap: () {
                                if (_selectedCountry == c.code) return;
                                setState(() {
                                  _selectedCountry = c.code;
                                  _subdivisionFilter = '';
                                  _districtPlateFilterIds = null;
                                  _districtFilterLabel = '';
                                  _mapSelectedState = null;
                                });
                                _loadAll();
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.spaceLg,
                  vertical: tokens.spaceXs,
                ),
                child: DesignTabBar(
                  size: DesignTabBarSize.compact,
                  index: _tabIndex,
                  onChanged: (idx) {
                    setState(() => _tabIndex = idx);
                    if (idx == 2) _loadMap();
                    if (idx == 3) _loadLeaderboard();
                  },
                  items: const <DesignTabBarItem>[
                    DesignTabBarItem(label: 'Übersicht'),
                    DesignTabBarItem(label: 'Sammlung'),
                    DesignTabBarItem(label: 'Karte'),
                    DesignTabBarItem(label: 'Rangliste'),
                  ],
                ),
              ),
              SizedBox(height: tokens.spaceXs),
              Expanded(
                child: switch (_tabIndex) {
                  0 => _OverviewTab(
                    countryCode: _selectedCountry,
                    countriesCount: _countries
                        .where((c) => c.myCaughtCount > 0)
                        .length,
                    stats: stats,
                    geo: _geo,
                    catalog: _catalog,
                    caughtIds: _myCaughtIds,
                    onCapture: _quickCapture,
                    onOpenPlate: _openDetail,
                    onOpenCollection: () => setState(() => _tabIndex = 1),
                    onOpenMap: () => setState(() {
                      _tabIndex = 2;
                      _mapMode = 0;
                    }),
                    onCompare: _startCompareWithPicker,
                    onRefresh: _loadAll,
                  ),
                  1 => _CollectionTab(
                    catalog: _catalog,
                    stats: stats,
                    geo: _geo,
                    displayMode:
                        _settings?.displayMode ??
                        LicensePlateDisplayMode.districtFirst,
                    viewMode: _collectionViewMode,
                    searchController: _search,
                    subdivisions: _subdivisions,
                    subdivisionFilter: _subdivisionFilter,
                    districtFilterLabel: _districtFilterLabel,
                    categoryFilter: _categoryFilter,
                    rarityFilter: _rarityFilter,
                    statusFilter: _statusFilter,
                    items: _filterAndSortItems(
                      community: _collectionViewMode == 2,
                    ),
                    onViewModeChanged: (m) => setState(() {
                      _collectionViewMode = m;
                      _districtPlateFilterIds = null;
                      _districtFilterLabel = '';
                    }),
                    onSearchChanged: () => setState(() {}),
                    onClearDistrict: () => setState(() {
                      _districtPlateFilterIds = null;
                      _districtFilterLabel = '';
                    }),
                    onSelectSubdivision: (sub) => setState(() {
                      _subdivisionFilter = sub;
                      _districtPlateFilterIds = null;
                      _districtFilterLabel = '';
                      if (sub.isNotEmpty && _collectionViewMode == 1) {
                        _collectionViewMode = 0;
                      }
                    }),
                    onCategoryChanged: (v) =>
                        setState(() => _categoryFilter = v),
                    onRarityChanged: (v) => setState(() => _rarityFilter = v),
                    onStatusChanged: (v) => setState(() => _statusFilter = v),
                    onRefresh: _loadAll,
                    onTapItem: (item) => _openDetail(item.id),
                    onOpenStateMap: (stateName) => setState(() {
                      _tabIndex = 2;
                      _mapMode = 0;
                      _mapSelectedState = stateName;
                    }),
                  ),
                  2 => _MapTab(
                    geo: _geo,
                    catalog: _catalog,
                    mode: _mapMode,
                    selectedState: _mapSelectedState,
                    myCaughtIds: _myCaughtIds,
                    communityCaughtIds: _communityCaughtIds,
                    userRegionCaughtIds: _mapRegionUserCaughtIds,
                    pins: _mapPins,
                    scope: _mapScope,
                    selectedUserName: _mapUserName,
                    loadingPins: _loadingMap,
                    onModeChanged: (m) => setState(() => _mapMode = m),
                    onStateChanged: (s) =>
                        setState(() => _mapSelectedState = s),
                    onScopeChanged: (s) {
                      setState(() {
                        _mapScope = s;
                        if (s != 'user') {
                          _mapUserId = null;
                          _mapUserName = null;
                          _mapRegionUserCaughtIds = null;
                        }
                      });
                      _loadMap();
                    },
                    onPickPlayer: _pickMapPlayer,
                    onOpenPlate: _openDetail,
                    onOpenPlayer: _openPlayer,
                    onOpenSubdivisionPlates: (stateName) => setState(() {
                      _tabIndex = 1;
                      _collectionViewMode = 0;
                      _subdivisionFilter = stateName;
                      _districtPlateFilterIds = null;
                      _districtFilterLabel = '';
                    }),
                    onOpenDistrictPlates: (stateName, districtName, ids) =>
                        setState(() {
                          _tabIndex = 1;
                          _collectionViewMode = 0;
                          _subdivisionFilter = stateName;
                          _districtFilterLabel = districtName;
                          _districtPlateFilterIds = ids.toSet();
                        }),
                  ),
                  _ => _LeaderboardTab(
                    board: _leaderboard,
                    scope: _leaderboardScope,
                    countryName: country?.name ?? _selectedCountry,
                    onScopeChanged: (s) {
                      setState(() => _leaderboardScope = s);
                      _loadLeaderboard();
                    },
                    onTapPlayer: _openPlayer,
                    onComparePlayer: (userId) {
                      final meId = AppScope.of(context).auth.userId;
                      if (meId == null || meId == userId) return;
                      context.push(
                        Uri(
                          path: '/arcade/kennzeichensammler/vergleich',
                          queryParameters: <String, String>{
                            'userIds': '$meId,$userId',
                            'country': _selectedCountry,
                          },
                        ).toString(),
                      );
                    },
                    onRefresh: _loadLeaderboard,
                  ),
                },
              ),
            ],
          ),
          if (_tabIndex != 2)
            Positioned(
              right: tokens.spaceLg,
              bottom: tokens.spaceLg,
              child: DesignFab(
                icon: Icons.camera_alt_rounded,
                tooltip: 'Kennzeichen erfassen',
                semanticLabel: 'Kennzeichen erfassen',
                onPressed: _quickCapture,
              ),
            ),
        ],
      ),
    );
  }
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({
    required this.countryCode,
    required this.countriesCount,
    required this.stats,
    required this.geo,
    required this.catalog,
    required this.caughtIds,
    required this.onCapture,
    required this.onOpenPlate,
    required this.onOpenCollection,
    required this.onOpenMap,
    required this.onCompare,
    required this.onRefresh,
  });

  final String countryCode;
  final int countriesCount;
  final LicensePlateStats stats;
  final GermanyGeoData? geo;
  final List<LicensePlateCatalogItem> catalog;
  final Set<String> caughtIds;
  final VoidCallback onCapture;
  final ValueChanged<String> onOpenPlate;
  final VoidCallback onOpenCollection;
  final VoidCallback onOpenMap;
  final VoidCallback onCompare;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return DesignRefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: EdgeInsets.fromLTRB(0, tokens.spaceXs, 0, tokens.spaceXxl * 3),
        children: <Widget>[
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                LicensePlateHeroCard(
                  countryCode: countryCode,
                  stats: stats,
                  countriesCount: countriesCount,
                  onTapProgress: onOpenCollection,
                ),
                SizedBox(height: tokens.spaceMd),
                LicensePlateHighlightsRow(stats: stats),
                SizedBox(height: tokens.spaceMd),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 2,
                      child: DesignButton(
                        label: 'Erfassen',
                        icon: Icons.camera_alt_rounded,
                        fullWidth: true,
                        onPressed: onCapture,
                      ),
                    ),
                    SizedBox(width: tokens.spaceSm),
                    Expanded(
                      child: DesignButton(
                        label: 'Vergleich',
                        icon: Icons.compare_arrows_rounded,
                        variant: DesignButtonVariant.outlined,
                        fullWidth: true,
                        onPressed: onCompare,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceLg),
          LicensePlateBadgesRow(badges: stats.badges),
          SizedBox(height: tokens.spaceLg),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (geo != null && countryCode == 'DE') ...<Widget>[
                  DesignCard(
                    margin: EdgeInsets.zero,
                    onTap: onOpenMap,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            const Expanded(
                              child: DesignText(
                                'Übersicht Deutschland',
                                style: DesignTextStyle.subtitle,
                              ),
                            ),
                            DesignBadge(
                              label: '${stats.caughtCount}',
                              color: tokens.primary,
                            ),
                            SizedBox(width: tokens.spaceXs),
                            Icon(
                              Icons.open_in_full_rounded,
                              size: 18,
                              color: tokens.textLow,
                            ),
                          ],
                        ),
                        SizedBox(height: tokens.spaceSm),
                        GermanyRegionMap(
                          geo: geo!,
                          catalog: catalog,
                          caughtPlateIds: caughtIds,
                          interactive: false,
                          height: 220,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: tokens.spaceLg),
                ],
                LicensePlateRecentSection(
                  catches: stats.recentCatches,
                  onTapPlate: onOpenPlate,
                ),
                SizedBox(height: tokens.spaceLg),
                LicensePlateProgressCard(stats: stats),
                SizedBox(height: tokens.spaceLg),
                LicensePlateActivityCard(stats: stats),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CollectionTab extends StatelessWidget {
  const _CollectionTab({
    required this.catalog,
    required this.stats,
    required this.geo,
    required this.displayMode,
    required this.viewMode,
    required this.searchController,
    required this.subdivisions,
    required this.subdivisionFilter,
    required this.districtFilterLabel,
    required this.categoryFilter,
    required this.rarityFilter,
    required this.statusFilter,
    required this.items,
    required this.onViewModeChanged,
    required this.onSearchChanged,
    required this.onClearDistrict,
    required this.onSelectSubdivision,
    required this.onCategoryChanged,
    required this.onRarityChanged,
    required this.onStatusChanged,
    required this.onRefresh,
    required this.onTapItem,
    required this.onOpenStateMap,
  });

  final List<LicensePlateCatalogItem> catalog;
  final LicensePlateStats stats;
  final GermanyGeoData? geo;
  final LicensePlateDisplayMode displayMode;
  final int viewMode;
  final TextEditingController searchController;
  final List<String> subdivisions;
  final String subdivisionFilter;
  final String districtFilterLabel;
  final String categoryFilter;
  final String rarityFilter;
  final String statusFilter;
  final List<LicensePlateCatalogItem> items;
  final ValueChanged<int> onViewModeChanged;
  final VoidCallback onSearchChanged;
  final VoidCallback onClearDistrict;
  final ValueChanged<String> onSelectSubdivision;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<String> onRarityChanged;
  final ValueChanged<String> onStatusChanged;
  final Future<void> Function() onRefresh;
  final ValueChanged<LicensePlateCatalogItem> onTapItem;
  final ValueChanged<String> onOpenStateMap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final query = searchController.text.trim();
    final isCommunity = viewMode == 2;
    // Bei aktiver Suche direkt die nach Kürzel priorisierte Liste zeigen.
    final showGroupedStates =
        viewMode == 1 && query.isEmpty && districtFilterLabel.isEmpty;

    return DesignRefreshIndicator(
      onRefresh: onRefresh,
      child: Column(
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              tokens.spaceXs,
              tokens.spaceLg,
              tokens.spaceXs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                DesignTabBar(
                  size: DesignTabBarSize.compact,
                  index: viewMode,
                  onChanged: onViewModeChanged,
                  items: const <DesignTabBarItem>[
                    DesignTabBarItem(label: 'Alle'),
                    DesignTabBarItem(label: 'Bundesländer'),
                    DesignTabBarItem(label: 'Community'),
                  ],
                ),
                SizedBox(height: tokens.spaceSm),
                DesignTextField(
                  controller: searchController,
                  hint: 'Kürzel (z. B. B, AC), Ort oder Land…',
                  prefixIcon: Icons.search_rounded,
                  suffix: query.isNotEmpty
                      ? DesignIconButton(
                          icon: Icons.close_rounded,
                          tooltip: 'Suche löschen',
                          semanticLabel: 'Suche löschen',
                          onPressed: () {
                            searchController.clear();
                            onSearchChanged();
                          },
                        )
                      : null,
                  onChanged: (_) => onSearchChanged(),
                ),
              ],
            ),
          ),
          if (!showGroupedStates) ...<Widget>[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: EdgeInsets.symmetric(
                horizontal: tokens.spaceLg,
                vertical: tokens.spaceXs,
              ),
              child: Row(
                children: <Widget>[
                  DesignChip(
                    label: 'Alle',
                    selected: statusFilter == 'all',
                    onTap: () => onStatusChanged('all'),
                  ),
                  SizedBox(width: tokens.spaceXs),
                  DesignChip(
                    label: isCommunity ? 'Entdeckt' : 'Gefunden',
                    selected: statusFilter == 'found',
                    onTap: () => onStatusChanged('found'),
                  ),
                  SizedBox(width: tokens.spaceXs),
                  DesignChip(
                    label: 'Offen',
                    selected: statusFilter == 'open',
                    onTap: () => onStatusChanged('open'),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  DesignChip(
                    label: 'Regulär',
                    selected: categoryFilter == 'regular',
                    onTap: () => onCategoryChanged(
                      categoryFilter == 'regular' ? '' : 'regular',
                    ),
                  ),
                  SizedBox(width: tokens.spaceXs),
                  DesignChip(
                    label: 'Altkennzeichen',
                    selected: categoryFilter == 'altkennzeichen',
                    onTap: () => onCategoryChanged(
                      categoryFilter == 'altkennzeichen'
                          ? ''
                          : 'altkennzeichen',
                    ),
                  ),
                  SizedBox(width: tokens.spaceXs),
                  DesignChip(
                    label: 'Behörden',
                    selected: categoryFilter == 'special',
                    onTap: () => onCategoryChanged(
                      categoryFilter == 'special' ? '' : 'special',
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  DesignChip(
                    label: rarityFilter.isEmpty
                        ? 'Seltenheit'
                        : LicensePlateRarity.fromApi(rarityFilter).label,
                    selected: rarityFilter.isNotEmpty,
                    onTap: () async {
                      final picked = await _pickRarity(
                        context,
                        catalog,
                        rarityFilter,
                      );
                      if (picked != null) onRarityChanged(picked);
                    },
                  ),
                  SizedBox(width: tokens.spaceSm),
                  DesignChip(
                    label: subdivisionFilter.isEmpty
                        ? 'Bundesland'
                        : subdivisionFilter,
                    selected: subdivisionFilter.isNotEmpty,
                    onTap: () async {
                      final picked = await _pickSubdivision(
                        context,
                        subdivisions,
                        subdivisionFilter,
                      );
                      if (picked != null) onSelectSubdivision(picked);
                    },
                  ),
                  if (districtFilterLabel.isNotEmpty) ...<Widget>[
                    SizedBox(width: tokens.spaceXs),
                    DesignChip(
                      label: '$districtFilterLabel ×',
                      selected: true,
                      onTap: onClearDistrict,
                    ),
                  ],
                ],
              ),
            ),
          ],
          Expanded(
            child: showGroupedStates
                ? ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      tokens.spaceLg,
                      tokens.spaceXs,
                      tokens.spaceLg,
                      tokens.spaceXxl * 3,
                    ),
                    itemCount: stats.subdivisions.length,
                    separatorBuilder: (_, _) =>
                        SizedBox(height: tokens.spaceMd),
                    itemBuilder: (ctx, idx) {
                      final sub = stats.subdivisions[idx];
                      final stateGeo = geo?.stateByName(sub.name);
                      return DesignCard(
                        margin: EdgeInsets.zero,
                        padding: EdgeInsets.all(tokens.spaceMd),
                        onTap: () => onSelectSubdivision(sub.name),
                        child: Row(
                          children: <Widget>[
                            SubdivisionSilhouette(
                              region: stateGeo,
                              caught: sub.caught,
                              total: sub.total,
                              size: 56,
                            ),
                            SizedBox(width: tokens.spaceMd),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  DesignText(
                                    sub.name,
                                    style: DesignTextStyle.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  SizedBox(height: tokens.spaceXs),
                                  DesignProgressBar(
                                    value: sub.fraction,
                                    color: sub.isComplete
                                        ? tokens.success
                                        : tokens.primary,
                                  ),
                                  SizedBox(height: tokens.spaceXs),
                                  DesignText(
                                    sub.isComplete
                                        ? 'Abgeschlossen'
                                        : '${sub.percent} % gesammelt',
                                    style: DesignTextStyle.label,
                                    color: sub.isComplete
                                        ? tokens.success
                                        : tokens.textLow,
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(width: tokens.spaceSm),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                DesignText(
                                  '${sub.caught}/${sub.total}',
                                  style: DesignTextStyle.label,
                                  color: tokens.textHigh,
                                ),
                                SizedBox(height: tokens.spaceXs),
                                if (stateGeo != null)
                                  DesignIconButton(
                                    icon: Icons.map_outlined,
                                    tooltip: 'Landkreise auf Karte',
                                    semanticLabel:
                                        'Landkreise von ${sub.name} auf Karte anzeigen',
                                    onPressed: () => onOpenStateMap(sub.name),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  )
                : items.isEmpty
                ? ListView(
                    padding: EdgeInsets.all(tokens.spaceXl),
                    children: <Widget>[
                      DesignText(
                        'Keine Kennzeichen für diesen Filter.',
                        style: DesignTextStyle.body,
                        color: tokens.textLow,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      tokens.spaceLg,
                      tokens.spaceXs,
                      tokens.spaceLg,
                      tokens.spaceXxl * 3,
                    ),
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        SizedBox(height: tokens.spaceSm),
                    itemBuilder: (ctx, idx) {
                      final item = items[idx];
                      final found = isCommunity
                          ? item.isCaughtByCommunity
                          : item.isCaughtByMe;
                      return DesignCard(
                        margin: EdgeInsets.zero,
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.spaceMd,
                          vertical: tokens.spaceSm,
                        ),
                        onTap: () => onTapItem(item),
                        child: Row(
                          children: <Widget>[
                            LicensePlateMiniBadge(
                              code: item.code,
                              countryCode: item.countryCode,
                              caught: found,
                            ),
                            SizedBox(width: tokens.spaceMd),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  DesignText(
                                    item.titleFor(displayMode),
                                    style: DesignTextStyle.body,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    linkify: false,
                                  ),
                                  DesignText(
                                    item.registeredVehicles != null
                                        ? '${item.subtitleFor(displayMode)} · ${formatVehicleCount(item.registeredVehicles)}'
                                        : item.subtitleFor(displayMode),
                                    style: DesignTextStyle.label,
                                    color: tokens.textLow,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(width: tokens.spaceSm),
                            if (isCommunity)
                              DesignBadge(
                                label: '${item.communityFinderCount}',
                                color: found
                                    ? tokens.success
                                    : tokens.surfaceVariant,
                              )
                            else
                              Icon(
                                found
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                color: found ? tokens.success : tokens.textLow,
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
}

Future<String?> _pickRarity(
  BuildContext context,
  List<LicensePlateCatalogItem> catalog,
  String current,
) {
  final counts = <LicensePlateRarity, int>{};
  for (final item in catalog) {
    counts[item.rarity] = (counts[item.rarity] ?? 0) + 1;
  }

  return showDesignSheet<String>(
    context: context,
    child: SizedBox(
      height: MediaQuery.of(context).size.height * 0.56,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const DesignText(
            'Seltenheit wählen',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: DesignTheme.of(context).spaceXs),
          DesignText(
            'Basierend auf dem Kfz-Bestand pro Zulassungsbezirk (KBA FZ 1.1, '
            'Stand 2024). Altkennzeichen teilen den Wert ihres Bezirks.',
            style: DesignTextStyle.label,
            color: DesignTheme.of(context).textLow,
          ),
          SizedBox(height: DesignTheme.of(context).spaceMd),
          Expanded(
            child: ListView(
              children: <Widget>[
                DesignListTile(
                  padding: EdgeInsets.symmetric(
                    vertical: DesignTheme.of(context).spaceSm,
                  ),
                  title: 'Alle Seltenheiten',
                  selected: current.isEmpty,
                  onTap: () => Navigator.of(context).pop(''),
                ),
                const DesignDivider(),
                for (final r in LicensePlateRarity.values) ...<Widget>[
                  DesignListTile(
                    padding: EdgeInsets.symmetric(
                      vertical: DesignTheme.of(context).spaceSm,
                    ),
                    title: r.label,
                    subtitle: '${r.rangeLabel} · ${counts[r] ?? 0} Kennzeichen',
                    selected: current == r.apiValue,
                    onTap: () => Navigator.of(context).pop(r.apiValue),
                  ),
                  const DesignDivider(),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

Future<String?> _pickSubdivision(
  BuildContext context,
  List<String> subdivisions,
  String current,
) {
  return showDesignSheet<String>(
    context: context,
    child: SizedBox(
      height: MediaQuery.of(context).size.height * 0.56,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const DesignText(
            'Bundesland wählen',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: DesignTheme.of(context).spaceMd),
          Expanded(
            child: ListView(
              children: <Widget>[
                DesignListTile(
                  padding: EdgeInsets.symmetric(
                    vertical: DesignTheme.of(context).spaceSm,
                  ),
                  title: 'Alle Bundesländer / Regionen',
                  selected: current.isEmpty,
                  onTap: () => Navigator.of(context).pop(''),
                ),
                const DesignDivider(),
                for (final sub in subdivisions) ...<Widget>[
                  DesignListTile(
                    padding: EdgeInsets.symmetric(
                      vertical: DesignTheme.of(context).spaceSm,
                    ),
                    title: sub,
                    selected: current == sub,
                    onTap: () => Navigator.of(context).pop(sub),
                  ),
                  const DesignDivider(),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _MapTab extends StatelessWidget {
  const _MapTab({
    required this.geo,
    required this.catalog,
    required this.mode,
    required this.selectedState,
    required this.myCaughtIds,
    required this.communityCaughtIds,
    required this.userRegionCaughtIds,
    required this.pins,
    required this.scope,
    required this.selectedUserName,
    required this.loadingPins,
    required this.onModeChanged,
    required this.onStateChanged,
    required this.onScopeChanged,
    required this.onPickPlayer,
    required this.onOpenPlate,
    required this.onOpenPlayer,
    required this.onOpenSubdivisionPlates,
    required this.onOpenDistrictPlates,
  });

  final GermanyGeoData? geo;
  final List<LicensePlateCatalogItem> catalog;
  final int mode;
  final String? selectedState;
  final Set<String> myCaughtIds;
  final Set<String> communityCaughtIds;
  final Set<String>? userRegionCaughtIds;
  final List<LicensePlateMapPin> pins;
  final String scope;
  final String? selectedUserName;
  final bool loadingPins;
  final ValueChanged<int> onModeChanged;
  final ValueChanged<String?> onStateChanged;
  final ValueChanged<String> onScopeChanged;
  final VoidCallback onPickPlayer;
  final ValueChanged<String> onOpenPlate;
  final ValueChanged<String> onOpenPlayer;
  final ValueChanged<String> onOpenSubdivisionPlates;
  final void Function(
    String stateName,
    String districtName,
    List<String> plateIds,
  )
  onOpenDistrictPlates;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final activeRegionSet = switch (scope) {
      'community' => communityCaughtIds,
      'user' => userRegionCaughtIds ?? const <String>{},
      _ => myCaughtIds,
    };

    return Column(
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            tokens.spaceXs,
            tokens.spaceLg,
            tokens.spaceXs,
          ),
          child: DesignTabBar(
            size: DesignTabBarSize.compact,
            index: mode,
            onChanged: onModeChanged,
            items: const <DesignTabBarItem>[
              DesignTabBarItem(label: 'Regionen', icon: Icons.map_rounded),
              DesignTabBarItem(
                label: 'Fundorte (GPS)',
                icon: Icons.place_rounded,
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: EdgeInsets.symmetric(
            horizontal: tokens.spaceLg,
            vertical: tokens.spaceXs,
          ),
          child: Row(
            children: <Widget>[
              DesignChip(
                label: 'Ich',
                selected: scope == 'me',
                onTap: () => onScopeChanged('me'),
              ),
              SizedBox(width: tokens.spaceXs),
              DesignChip(
                label: 'Community',
                selected: scope == 'community',
                onTap: () => onScopeChanged('community'),
              ),
              SizedBox(width: tokens.spaceXs),
              DesignChip(
                label: scope == 'user' && selectedUserName != null
                    ? selectedUserName!
                    : 'Spieler wählen…',
                selected: scope == 'user',
                onTap: onPickPlayer,
              ),
              if (mode == 1) ...<Widget>[
                SizedBox(width: tokens.spaceMd),
                DesignText(
                  loadingPins ? 'Lade…' : '${pins.length} Pins',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: mode == 0
              ? Padding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.spaceLg,
                    tokens.spaceXs,
                    tokens.spaceLg,
                    tokens.spaceLg,
                  ),
                  child: geo == null
                      ? Center(child: DesignSpinner(color: tokens.primary))
                      : DesignCard(
                          margin: EdgeInsets.zero,
                          padding: EdgeInsets.all(tokens.spaceMd),
                          child: GermanyRegionMap(
                            geo: geo!,
                            catalog: catalog,
                            caughtPlateIds: activeRegionSet,
                            selectedState: selectedState,
                            onStateChanged: onStateChanged,
                            onOpenSubdivisionPlates: onOpenSubdivisionPlates,
                            onOpenDistrictPlates: onOpenDistrictPlates,
                            height: null,
                          ),
                        ),
                )
              : Padding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.spaceLg,
                    tokens.spaceXs,
                    tokens.spaceLg,
                    tokens.spaceLg,
                  ),
                  child: _PinsMapView(
                    pins: pins,
                    onOpenPlate: onOpenPlate,
                    onOpenPlayer: onOpenPlayer,
                  ),
                ),
        ),
      ],
    );
  }
}

class _PinsMapView extends StatelessWidget {
  const _PinsMapView({
    required this.pins,
    required this.onOpenPlate,
    required this.onOpenPlayer,
  });

  final List<LicensePlateMapPin> pins;
  final ValueChanged<String> onOpenPlate;
  final ValueChanged<String> onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final center = pins.isNotEmpty
        ? LatLng(pins.first.latitude, pins.first.longitude)
        : const LatLng(51.1657, 10.4515);

    return DesignCard(
      useGlass: false,
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        child: FlutterMap(
          options: MapOptions(
            initialCenter: center,
            initialZoom: pins.isNotEmpty ? 6.5 : 5.6,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
          ),
          children: <Widget>[
            TileLayer(
              urlTemplate: OsmConfig.tileUrlTemplate,
              userAgentPackageName: OsmConfig.tileUserAgent,
              tileProvider: osmTileProvider(),
            ),
            MarkerLayer(
              markers: <Marker>[
                for (final pin in pins)
                  Marker(
                    point: LatLng(pin.latitude, pin.longitude),
                    width: 56,
                    height: 30,
                    child: PressScale(
                      onTap: () => _showPinSheet(
                        context,
                        pin,
                        onOpenPlate,
                        onOpenPlayer,
                      ),
                      borderRadius: BorderRadius.circular(6),
                      semanticLabel: '${pin.code} von ${pin.user.displayName}',
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: pin.isOwn ? tokens.primary : tokens.accentA,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: tokens.surface, width: 1.5),
                        ),
                        child: DesignText(
                          pin.code,
                          style: DesignTextStyle.label,
                          color: DesignTokens.contrastForeground(
                            pin.isOwn ? tokens.primary : tokens.accentA,
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const DesignMapAttribution(),
          ],
        ),
      ),
    );
  }
}

void _showPinSheet(
  BuildContext context,
  LicensePlateMapPin pin,
  ValueChanged<String> onOpenPlate,
  ValueChanged<String> onOpenPlayer,
) {
  final tokens = DesignTheme.of(context);
  final caughtInstant = parseApiInstant(pin.caughtAt);
  showDesignSheet<void>(
    context: context,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            LicensePlateMiniBadge(
              code: pin.code,
              countryCode: pin.countryCode,
              caught: true,
            ),
            SizedBox(width: tokens.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  DesignText(
                    pin.displayTitle,
                    style: DesignTextStyle.subtitle,
                    maxLines: 2,
                  ),
                  DesignText(
                    pin.displaySubtitle,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.spaceMd),
        DesignListTile(
          padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
          leading: DesignAvatar(
            imageUrl: pin.user.image,
            name: pin.user.displayName,
            size: 36,
          ),
          title: '${pin.user.displayName}${pin.isOwn ? ' (Du)' : ''}',
          subtitle:
              '${formatDateTimeInZone(caughtInstant, pin.timezone)} · '
              '${pin.gpsPrecision.label}',
          trailing: Icon(Icons.chevron_right_rounded, color: tokens.textLow),
          onTap: () {
            Navigator.of(context).pop();
            onOpenPlayer(pin.user.id);
          },
        ),
        SizedBox(height: tokens.spaceLg),
        DesignButton(
          label: 'Kennzeichen öffnen',
          fullWidth: true,
          onPressed: () {
            Navigator.of(context).pop();
            onOpenPlate(pin.plateId);
          },
        ),
      ],
    ),
  );
}

class _LeaderboardTab extends StatelessWidget {
  const _LeaderboardTab({
    required this.board,
    required this.scope,
    required this.countryName,
    required this.onScopeChanged,
    required this.onTapPlayer,
    required this.onComparePlayer,
    required this.onRefresh,
  });

  final LicensePlateLeaderboard? board;
  final String scope;
  final String countryName;
  final ValueChanged<String> onScopeChanged;
  final ValueChanged<String> onTapPlayer;
  final ValueChanged<String> onComparePlayer;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final entries = board?.entries ?? const <LicensePlateLeaderboardEntry>[];

    return DesignRefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceXs,
          tokens.spaceLg,
          tokens.spaceXxl * 3,
        ),
        children: <Widget>[
          Row(
            children: <Widget>[
              DesignChip(
                label: countryName,
                selected: scope == 'country',
                onTap: () => onScopeChanged('country'),
              ),
              SizedBox(width: tokens.spaceSm),
              DesignChip(
                label: 'Global',
                selected: scope == 'all',
                onTap: () => onScopeChanged('all'),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          if (entries.isEmpty)
            DesignCard(
              margin: EdgeInsets.zero,
              child: DesignText(
                'Noch keine Einträge in der Rangliste.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
                textAlign: TextAlign.center,
              ),
            )
          else
            for (final (idx, entry) in entries.indexed) ...<Widget>[
              if (idx > 0) SizedBox(height: tokens.spaceSm),
              DesignCard(
                margin: EdgeInsets.zero,
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.spaceMd,
                  vertical: tokens.spaceSm,
                ),
                onTap: () => onTapPlayer(entry.userId),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 32,
                      child: DesignText(
                        '${entry.rank}.',
                        style: DesignTextStyle.subtitle,
                        color: entry.rank == 1
                            ? tokens.warning
                            : entry.userId == board?.meUserId
                            ? tokens.primary
                            : tokens.textLow,
                      ),
                    ),
                    DesignAvatar(
                      imageUrl: entry.image,
                      name: entry.name,
                      size: 38,
                    ),
                    SizedBox(width: tokens.spaceSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          DesignText(
                            entry.userId == board?.meUserId
                                ? '${entry.name} (Du)'
                                : entry.name,
                            style: DesignTextStyle.body,
                            color: entry.userId == board?.meUserId
                                ? tokens.primary
                                : tokens.textHigh,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            linkify: false,
                          ),
                          DesignText(
                            'Sammlung ansehen',
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                          ),
                        ],
                      ),
                    ),
                    if (entry.userId != board?.meUserId &&
                        board?.meUserId != null) ...<Widget>[
                      DesignIconButton(
                        icon: Icons.compare_arrows_rounded,
                        tooltip: 'Mit ${entry.name} vergleichen',
                        semanticLabel: 'Mit ${entry.name} vergleichen',
                        onPressed: () => onComparePlayer(entry.userId),
                      ),
                      SizedBox(width: tokens.spaceXs),
                    ],
                    DesignBadge(
                      label: '${entry.score}',
                      color: entry.userId == board?.meUserId
                          ? tokens.primary
                          : tokens.surfaceVariant,
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}
