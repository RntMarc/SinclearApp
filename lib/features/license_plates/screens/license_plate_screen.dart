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
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/license_plate_models.dart';
import '../services/license_plate_capture_flow.dart';
import '../widgets/license_plate_gps_settings_dialog.dart';

/// Hauptscreen für das Flutter-native Arcade-Spiel Kennzeichensammler.
///
/// Vier Tabs: Sammlung (eigene), Community, Karte und Rangliste.
class LicensePlateScreen extends StatefulWidget {
  const LicensePlateScreen({super.key});

  @override
  State<LicensePlateScreen> createState() => _LicensePlateScreenState();
}

class _LicensePlateScreenState extends State<LicensePlateScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final TextEditingController _search = TextEditingController();

  List<LicensePlateCountry> _countries = const <LicensePlateCountry>[];
  String _selectedCountry = 'DE';
  List<LicensePlateCatalogItem> _catalog = const <LicensePlateCatalogItem>[];
  List<String> _subdivisions = const <String>[];
  String _subdivisionFilter = '';
  String _categoryFilter = '';
  String _myStatusFilter = 'all';
  String _communityStatusFilter = 'all';

  List<LicensePlateMapPin> _mapPins = const <LicensePlateMapPin>[];
  String _mapScope = 'me';

  LicensePlateLeaderboard? _leaderboard;
  String _leaderboardScope = 'country';

  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging) {
        if (_tabs.index == 2) _loadMap();
        if (_tabs.index == 3) _loadLeaderboard();
      }
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _loadAll();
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
      if (!mounted) return;
      setState(() {
        _countries = countries;
        _selectedCountry = activeCode;
        _catalog = catalog.items;
        _subdivisions = catalog.subdivisions;
        _loading = false;
      });
      await Future.wait<void>(<Future<void>>[_loadMap(), _loadLeaderboard()]);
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
    try {
      final pins = await AppScope.of(
        context,
      ).licensePlates.getMapPins(country: _selectedCountry, scope: _mapScope);
      if (!mounted) return;
      setState(() => _mapPins = pins);
    } catch (_) {
      if (mounted) {
        showDesignToast(context, 'Karten-Pins konnten nicht geladen werden.');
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
        limit: 50,
      );
      if (!mounted) return;
      setState(() => _leaderboard = board);
    } catch (_) {
      if (mounted) {
        showDesignToast(context, 'Rangliste konnte nicht geladen werden.');
      }
    }
  }

  Future<void> _openSettings() async {
    final service = AppScope.of(context).licensePlates;
    try {
      final settings = await service.getSettings();
      if (!mounted) return;
      final updated = await showLicensePlateGpsSettingsSheet(
        context,
        initial: settings,
      );
      if (updated != null && mounted) {
        showDesignToast(context, 'GPS-Einstellungen gespeichert.');
        await _loadMap();
      }
    } catch (_) {
      if (mounted) {
        showDesignToast(context, 'Einstellungen konnten nicht geladen werden.');
      }
    }
  }

  Future<void> _quickCapture() async {
    final uncaught = _catalog.where((i) => !i.isCaughtByMe).toList();
    final saved = await captureLicensePlate(context, uncaughtCatalog: uncaught);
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

  List<LicensePlateCatalogItem> _filterItems({required bool community}) {
    final q = _search.text.trim().toLowerCase();
    return _catalog.where((item) {
      if (_subdivisionFilter.isNotEmpty &&
          item.subdivision != _subdivisionFilter) {
        return false;
      }
      if (_categoryFilter.isNotEmpty &&
          item.category.apiValue != _categoryFilter) {
        return false;
      }
      if (community) {
        if (_communityStatusFilter == 'found' && !item.isCaughtByCommunity) {
          return false;
        }
        if (_communityStatusFilter == 'open' && item.isCaughtByCommunity) {
          return false;
        }
      } else {
        if (_myStatusFilter == 'found' && !item.isCaughtByMe) return false;
        if (_myStatusFilter == 'open' && item.isCaughtByMe) return false;
      }
      if (q.isNotEmpty) {
        return item.code.toLowerCase().contains(q) ||
            item.regionName.toLowerCase().contains(q) ||
            item.subdivision.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    if (_loading) {
      return DesignSurface(
        child: Center(child: DesignSpinner(color: tokens.primary)),
      );
    }

    if (_error != null) {
      return DesignSurface(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(tokens.spaceXl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DesignText(_error!, style: DesignTextStyle.body),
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
      );
    }

    final country = _currentCountry;
    return DesignSurface(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _quickCapture,
          icon: const Icon(Icons.camera_alt_rounded),
          label: const Text('Erfassen'),
        ),
        body: Column(
          children: <Widget>[
            _HeaderSummary(
              countries: _countries,
              selectedCountry: _selectedCountry,
              currentCountry: country,
              onSelectCountry: (code) {
                setState(() {
                  _selectedCountry = code;
                  _subdivisionFilter = '';
                });
                _loadAll();
              },
              onOpenSettings: _openSettings,
            ),
            TabBar(
              controller: _tabs,
              tabs: const <Tab>[
                Tab(text: 'Sammlung'),
                Tab(text: 'Community'),
                Tab(text: 'Karte'),
                Tab(text: 'Rangliste'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: <Widget>[
                  _CatalogTab(
                    items: _filterItems(community: false),
                    community: false,
                    searchController: _search,
                    subdivisions: _subdivisions,
                    subdivisionFilter: _subdivisionFilter,
                    categoryFilter: _categoryFilter,
                    statusFilter: _myStatusFilter,
                    onSearchChanged: () => setState(() {}),
                    onSubdivisionChanged: (v) =>
                        setState(() => _subdivisionFilter = v),
                    onCategoryChanged: (v) =>
                        setState(() => _categoryFilter = v),
                    onStatusChanged: (v) => setState(() => _myStatusFilter = v),
                    onRefresh: _loadAll,
                    onTapItem: (item) => _openDetail(item.id),
                  ),
                  _CatalogTab(
                    items: _filterItems(community: true),
                    community: true,
                    searchController: _search,
                    subdivisions: _subdivisions,
                    subdivisionFilter: _subdivisionFilter,
                    categoryFilter: _categoryFilter,
                    statusFilter: _communityStatusFilter,
                    onSearchChanged: () => setState(() {}),
                    onSubdivisionChanged: (v) =>
                        setState(() => _subdivisionFilter = v),
                    onCategoryChanged: (v) =>
                        setState(() => _categoryFilter = v),
                    onStatusChanged: (v) =>
                        setState(() => _communityStatusFilter = v),
                    onRefresh: _loadAll,
                    onTapItem: (item) => _openDetail(item.id),
                  ),
                  _MapTab(
                    pins: _mapPins,
                    scope: _mapScope,
                    onScopeChanged: (s) {
                      setState(() => _mapScope = s);
                      _loadMap();
                    },
                    onOpenPlate: _openDetail,
                  ),
                  _LeaderboardTab(
                    board: _leaderboard,
                    scope: _leaderboardScope,
                    countryName: country?.name ?? _selectedCountry,
                    onScopeChanged: (s) {
                      setState(() => _leaderboardScope = s);
                      _loadLeaderboard();
                    },
                    onRefresh: _loadLeaderboard,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderSummary extends StatelessWidget {
  const _HeaderSummary({
    required this.countries,
    required this.selectedCountry,
    required this.currentCountry,
    required this.onSelectCountry,
    required this.onOpenSettings,
  });

  final List<LicensePlateCountry> countries;
  final String selectedCountry;
  final LicensePlateCountry? currentCountry;
  final ValueChanged<String> onSelectCountry;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final total = currentCountry?.totalPlates ?? 0;
    final mine = currentCountry?.myCaughtCount ?? 0;
    final community = currentCountry?.communityCaughtCount ?? 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceSm,
        tokens.spaceSm,
        tokens.spaceXs,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: tokens.spaceXs,
                  children: <Widget>[
                    for (final c in countries)
                      DesignChip(
                        label: '${c.code} · ${c.name}',
                        selected: c.code == selectedCountry,
                        onTap: () => onSelectCountry(c.code),
                      ),
                  ],
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  'Du: $mine / $total · Community: $community / $total',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.location_on_outlined, color: tokens.textHigh),
            tooltip: 'GPS & Sichtbarkeit',
            onPressed: onOpenSettings,
          ),
        ],
      ),
    );
  }
}

class _CatalogTab extends StatelessWidget {
  const _CatalogTab({
    required this.items,
    required this.community,
    required this.searchController,
    required this.subdivisions,
    required this.subdivisionFilter,
    required this.categoryFilter,
    required this.statusFilter,
    required this.onSearchChanged,
    required this.onSubdivisionChanged,
    required this.onCategoryChanged,
    required this.onStatusChanged,
    required this.onRefresh,
    required this.onTapItem,
  });

  final List<LicensePlateCatalogItem> items;
  final bool community;
  final TextEditingController searchController;
  final List<String> subdivisions;
  final String subdivisionFilter;
  final String categoryFilter;
  final String statusFilter;
  final VoidCallback onSearchChanged;
  final ValueChanged<String> onSubdivisionChanged;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<String> onStatusChanged;
  final Future<void> Function() onRefresh;
  final ValueChanged<LicensePlateCatalogItem> onTapItem;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return DesignRefreshIndicator(
      onRefresh: onRefresh,
      child: Column(
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              tokens.spaceSm,
              tokens.spaceLg,
              tokens.spaceXs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                DesignTextField(
                  controller: searchController,
                  hint: 'Kürzel, Stadt oder Bundesland suchen…',
                  prefixIcon: Icons.search_rounded,
                  onChanged: (_) => onSearchChanged(),
                ),
                SizedBox(height: tokens.spaceSm),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      DesignChip(
                        label: 'Alle',
                        selected: statusFilter == 'all',
                        onTap: () => onStatusChanged('all'),
                      ),
                      SizedBox(width: tokens.spaceXs),
                      DesignChip(
                        label: community ? 'Entdeckt' : 'Gefunden',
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
                          if (picked != null) onSubdivisionChanged(picked);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? ListView(
                    children: <Widget>[
                      SizedBox(height: tokens.spaceXxl),
                      DesignText(
                        'Keine Kennzeichen für diesen Filter.',
                        style: DesignTextStyle.body,
                        color: tokens.textLow,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: EdgeInsets.only(bottom: tokens.spaceXxl * 2),
                    itemCount: items.length,
                    itemBuilder: (ctx, idx) {
                      final item = items[idx];
                      final found = community
                          ? item.isCaughtByCommunity
                          : item.isCaughtByMe;
                      return DesignCard(
                        onTap: () => onTapItem(item),
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 56,
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(
                                color: found
                                    ? tokens.success.withValues(alpha: 0.16)
                                    : tokens.surfaceVariant,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: found ? tokens.success : tokens.border,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: DesignText(
                                item.code,
                                style: DesignTextStyle.subtitle,
                                color: found ? tokens.success : tokens.textHigh,
                              ),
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
                                  ),
                                  DesignText(
                                    '${item.subdivision} · ${item.category.label}',
                                    style: DesignTextStyle.label,
                                    color: tokens.textLow,
                                  ),
                                ],
                              ),
                            ),
                            if (community)
                              DesignBadge(
                                label: '${item.communityFinderCount}',
                                color: found ? tokens.success : tokens.textLow,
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

Future<String?> _pickSubdivision(
  BuildContext context,
  List<String> subdivisions,
  String current,
) {
  return showDesignSheet<String>(
    context: context,
    child: SizedBox(
      height: MediaQuery.of(context).size.height * 0.6,
      child: ListView(
        children: <Widget>[
          ListTile(
            title: const Text('Alle Bundesländer / Regionen'),
            selected: current.isEmpty,
            onTap: () => Navigator.of(context).pop(''),
          ),
          for (final sub in subdivisions)
            ListTile(
              title: Text(sub),
              selected: current == sub,
              onTap: () => Navigator.of(context).pop(sub),
            ),
        ],
      ),
    ),
  );
}

class _MapTab extends StatelessWidget {
  const _MapTab({
    required this.pins,
    required this.scope,
    required this.onScopeChanged,
    required this.onOpenPlate,
  });

  final List<LicensePlateMapPin> pins;
  final String scope;
  final ValueChanged<String> onScopeChanged;
  final ValueChanged<String> onOpenPlate;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final center = pins.isNotEmpty
        ? LatLng(pins.first.latitude, pins.first.longitude)
        : const LatLng(51.1657, 10.4515);

    return Column(
      children: <Widget>[
        Padding(
          padding: EdgeInsets.all(tokens.spaceSm),
          child: Row(
            children: <Widget>[
              DesignChip(
                label: 'Meine Funde',
                selected: scope == 'me',
                onTap: () => onScopeChanged('me'),
              ),
              SizedBox(width: tokens.spaceSm),
              DesignChip(
                label: 'Community',
                selected: scope == 'community',
                onTap: () => onScopeChanged('community'),
              ),
              const Spacer(),
              DesignText(
                '${pins.length} Pins',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ],
          ),
        ),
        Expanded(
          child: FlutterMap(
            options: MapOptions(
              initialCenter: center,
              initialZoom: pins.isNotEmpty ? 6.5 : 5.6,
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
                      width: 48,
                      height: 28,
                      child: GestureDetector(
                        onTap: () => _showPinSheet(context, pin, onOpenPlate),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: pin.isOwn ? tokens.primary : tokens.accentA,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: Text(
                            pin.code,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

void _showPinSheet(
  BuildContext context,
  LicensePlateMapPin pin,
  ValueChanged<String> onOpenPlate,
) {
  final tokens = DesignTheme.of(context);
  final caughtInstant = parseApiInstant(pin.caughtAt);
  showDesignSheet<void>(
    context: context,
    child: Padding(
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DesignText(
            '${pin.code} – ${pin.regionName}',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            '${pin.user.displayName}${pin.isOwn ? ' (Du)' : ''} · '
            '${formatDateTimeInZone(caughtInstant, pin.timezone)}',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Genauigkeit: ${pin.gpsPrecision.label}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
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
    ),
  );
}

class _LeaderboardTab extends StatelessWidget {
  const _LeaderboardTab({
    required this.board,
    required this.scope,
    required this.countryName,
    required this.onScopeChanged,
    required this.onRefresh,
  });

  final LicensePlateLeaderboard? board;
  final String scope;
  final String countryName;
  final ValueChanged<String> onScopeChanged;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final entries = board?.entries ?? const <LicensePlateLeaderboardEntry>[];

    return DesignRefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: EdgeInsets.only(bottom: tokens.spaceXxl * 2),
        children: <Widget>[
          Padding(
            padding: EdgeInsets.all(tokens.spaceSm),
            child: Row(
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
          ),
          if (entries.isEmpty)
            Padding(
              padding: EdgeInsets.all(tokens.spaceXl),
              child: DesignText(
                'Noch keine Einträge in der Rangliste.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
                textAlign: TextAlign.center,
              ),
            )
          else
            for (final entry in entries)
              DesignCard(
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 28,
                      child: DesignText(
                        '${entry.rank}.',
                        style: DesignTextStyle.subtitle,
                        color: entry.userId == board?.meUserId
                            ? tokens.primary
                            : tokens.textLow,
                      ),
                    ),
                    DesignAvatar(
                      imageUrl: entry.image,
                      name: entry.name,
                      size: 32,
                    ),
                    SizedBox(width: tokens.spaceSm),
                    Expanded(
                      child: DesignText(
                        entry.userId == board?.meUserId
                            ? '${entry.name} (Du)'
                            : entry.name,
                        style: DesignTextStyle.body,
                        color: entry.userId == board?.meUserId
                            ? tokens.primary
                            : tokens.textHigh,
                      ),
                    ),
                    DesignBadge(
                      label: '${entry.score}',
                      color: entry.userId == board?.meUserId
                          ? tokens.primary
                          : tokens.secondary,
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
