import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/services/location_service.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../models/explore_models.dart';
import '../widgets/explore_map.dart';
import '../widgets/explore_search_overlay.dart';
import '../widgets/explore_widgets.dart';

typedef _SearchParams = ({
  String mode,
  String query,
  String? category,
  double radius,
});

/// Holds independent state for one category tab (gastronomy or leisure).
class _CategoryTabState {
  final String category;
  final String label;
  final String catalogRoute;
  final ScrollController searchScrollController = ScrollController();

  bool initialized = false;
  List<ExplorePlace> suggestions = [];
  List<ExplorePlace> newPlaces = [];
  List<ExplorePlace> bookmarks = [];
  List<ExplorePlace> mapPlaces = [];

  bool loading = true;
  bool loadingNew = true;
  bool loadingBookmarks = true;
  bool bookmarksError = false;
  String? error;
  String? newPlacesError;

  List<ExplorePlace>? searchResults;
  PaginationMeta? searchMeta;
  bool loadingMoreSearch = false;
  _SearchParams? lastSearch;

  _CategoryTabState({
    required this.category,
    required this.label,
    required this.catalogRoute,
  });

  void dispose() {
    searchScrollController.dispose();
  }
}

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  static const _tabs = <DesignTabBarItem>[
    DesignTabBarItem(icon: Icons.restaurant_rounded, label: 'Gastronomie'),
    DesignTabBarItem(icon: Icons.park_rounded, label: 'Freizeit'),
  ];

  late final List<_CategoryTabState> _tabStates;
  int _activeIndex = 0;
  final ValueNotifier<bool> _showMap = ValueNotifier(false);
  bool _hasLoadedInitial = false;

  _CategoryTabState get _activeState => _tabStates[_activeIndex];

  @override
  void initState() {
    super.initState();
    _tabStates = [
      _CategoryTabState(
        category: 'gastronomy',
        label: 'Gastronomie',
        catalogRoute: '/entdecken/gastronomie',
      ),
      _CategoryTabState(
        category: 'leisure',
        label: 'Freizeit',
        catalogRoute: '/entdecken/freizeit',
      ),
    ];
    for (final tab in _tabStates) {
      tab.searchScrollController.addListener(() => _onSearchScroll(tab));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoadedInitial) {
      _hasLoadedInitial = true;
      _ensureTabLoaded(_tabStates[0]);
    }
  }

  @override
  void dispose() {
    _showMap.dispose();
    for (final tab in _tabStates) {
      tab.dispose();
    }
    super.dispose();
  }

  void _ensureTabLoaded(_CategoryTabState tab) {
    if (tab.initialized) return;
    tab.initialized = true;
    _loadTabAll(tab);
  }

  Future<void> _loadTabAll(_CategoryTabState tab) async {
    await Future.wait([
      _loadSuggestions(tab),
      _loadNewPlaces(tab),
      _loadBookmarks(tab),
      _loadMapPlaces(tab),
    ]);
  }

  void _onTabChanged(int index) {
    if (index == _activeIndex) return;
    setState(() => _activeIndex = index);
    _ensureTabLoaded(_tabStates[index]);
  }

  void _onSearchScroll(_CategoryTabState tab) {
    final controller = tab.searchScrollController;
    if (!controller.hasClients) return;
    if (controller.position.pixels >=
            controller.position.maxScrollExtent - 200 &&
        !tab.loadingMoreSearch &&
        tab.searchMeta?.hasMore == true) {
      _loadMoreSearch(tab);
    }
  }

  Future<void> _loadSuggestions(_CategoryTabState tab) async {
    setState(() => tab.loading = true);
    try {
      final explore = AppScope.of(context).explore;
      final response = await explore.random(category: tab.category, limit: 3);
      if (!mounted) return;
      setState(() {
        tab.suggestions = response.data;
        tab.loading = false;
        tab.error = null;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load suggestions for ${tab.category}',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() {
        tab.loading = false;
        tab.error = 'Vorschläge konnten nicht geladen werden.';
      });
    }
  }

  Future<void> _loadNewPlaces(_CategoryTabState tab) async {
    setState(() => tab.loadingNew = true);
    try {
      final explore = AppScope.of(context).explore;
      final response = await explore.list(
        category: tab.category,
        sort: 'created_desc',
        limit: 10,
      );
      if (!mounted) return;
      setState(() {
        tab.newPlaces = response.data;
        tab.loadingNew = false;
        tab.newPlacesError = null;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load new places for ${tab.category}',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() {
        tab.loadingNew = false;
        tab.newPlacesError = 'Neue Orte konnten nicht geladen werden.';
      });
    }
  }

  Future<void> _loadMapPlaces(_CategoryTabState tab) async {
    try {
      final explore = AppScope.of(context).explore;
      final response = await explore.list(category: tab.category, limit: 100);
      if (!mounted) return;
      setState(() => tab.mapPlaces = response.data);
    } catch (e, st) {
      developer.log(
        'Failed to load map places for ${tab.category}',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<void> _loadBookmarks(_CategoryTabState tab) async {
    if (!AppScope.of(context).auth.isLoggedIn) {
      setState(() {
        tab.loadingBookmarks = false;
        tab.bookmarksError = false;
      });
      return;
    }
    setState(() {
      tab.loadingBookmarks = true;
      tab.bookmarksError = false;
    });
    try {
      final explore = AppScope.of(context).explore;
      final response = await explore.getBookmarks(
        category: tab.category,
        limit: 20,
      );
      if (!mounted) return;
      setState(() {
        tab.bookmarks = response.data;
        tab.loadingBookmarks = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load bookmarks for ${tab.category}',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() {
        tab.loadingBookmarks = false;
        tab.bookmarksError = true;
      });
    }
  }

  Future<void> _searchByLocation() async {
    final tab = _activeState;
    try {
      final position = await LocationService.determinePosition();
      if (!mounted) return;
      final explore = AppScope.of(context).explore;
      final response = await explore.search(
        category: tab.category,
        lat: position.latitude,
        lon: position.longitude,
        radius: 5000,
      );
      if (!mounted) return;
      setState(() {
        tab.searchResults = response.data;
        tab.searchMeta = response.meta;
        tab.lastSearch = (
          mode: 'geolocation',
          query: '',
          category: tab.category,
          radius: 5000,
        );
      });
    } on LocationServicesOffException {
      if (!mounted) return;
      showDesignToast(
        context,
        'Standortdienste sind deaktiviert.',
        tone: DesignToastTone.warning,
      );
    } on LocationPermissionDeniedForeverException {
      if (!mounted) return;
      _showLocationSettingsPrompt();
    } on LocationPermissionDeniedException {
      if (!mounted) return;
      showDesignToast(
        context,
        'Standortzugriff wurde verweigert.',
        tone: DesignToastTone.warning,
      );
    } catch (e, st) {
      developer.log('Failed to search by location', error: e, stackTrace: st);
      if (!mounted) return;
      showDesignToast(
        context,
        'Standort konnte nicht ermittelt werden.',
        tone: DesignToastTone.danger,
      );
    }
  }

  Future<void> _openSearch() async {
    final tab = _activeState;
    final result = await showExploreSearchSheet(
      context,
      initialCategory: tab.category,
      lockCategory: true,
    );

    if (result != null && mounted) {
      setState(() {
        tab.searchResults = result.data;
        tab.searchMeta = result.meta;
      });
    }
  }

  void _clearSearch(_CategoryTabState tab) {
    setState(() {
      tab.searchResults = null;
      tab.searchMeta = null;
      tab.loadingMoreSearch = false;
      tab.lastSearch = null;
    });
  }

  void _showLocationSettingsPrompt() {
    showDesignToast(
      context,
      'Standortzugriff wurde dauerhaft verweigert. '
      'Bitte in den App-Einstellungen aktivieren.',
      tone: DesignToastTone.warning,
      actionLabel: 'Einstellungen',
      onAction: Geolocator.openAppSettings,
    );
  }

  Future<void> _loadMoreSearch(_CategoryTabState tab) async {
    if (tab.loadingMoreSearch ||
        tab.searchMeta == null ||
        !tab.searchMeta!.hasMore ||
        tab.lastSearch == null) {
      return;
    }

    setState(() => tab.loadingMoreSearch = true);
    try {
      final explore = AppScope.of(context).explore;
      final params = tab.lastSearch!;
      final response = params.mode == 'name'
          ? await explore.search(
              q: params.query,
              category: params.category,
              page: tab.searchMeta!.page + 1,
              limit: 20,
            )
          : await explore.search(
              location: params.query,
              radius: params.radius.round(),
              category: params.category,
              page: tab.searchMeta!.page + 1,
              limit: 20,
            );
      if (!mounted) return;
      setState(() {
        tab.searchResults?.addAll(response.data);
        tab.searchMeta = response.meta;
        tab.loadingMoreSearch = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load more search results',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() => tab.loadingMoreSearch = false);
    }
  }

  Widget _buildTabContent(
    _CategoryTabState tab,
    bool showMap,
    int crossAxisCount,
    bool guest,
  ) {
    if (tab.searchResults != null && tab.searchResults!.isNotEmpty) {
      return ExploreSearchResults(
        results: tab.searchResults!,
        crossAxisCount: crossAxisCount,
        loadingMore: tab.loadingMoreSearch,
        scrollController: tab.searchScrollController,
        onClear: () => _clearSearch(tab),
      );
    }
    if (tab.searchResults != null) {
      return ExploreSearchEmpty(onBack: () => _clearSearch(tab));
    }
    if (showMap) {
      return ExploreMap(places: tab.mapPlaces, zoom: 6);
    }
    return ExploreSuggestionsList(
      loading: tab.loading,
      suggestions: tab.suggestions,
      crossAxisCount: crossAxisCount,
      error: tab.error,
      loadingNew: tab.loadingNew,
      newPlaces: tab.newPlaces,
      newPlacesError: tab.newPlacesError,
      onRetryNew: () => _loadNewPlaces(tab),
      showBookmarks: !guest,
      loadingBookmarks: tab.loadingBookmarks,
      bookmarksError: tab.bookmarksError,
      bookmarks: tab.bookmarks,
      onRetry: () => _loadSuggestions(tab),
      onRetryBookmarks: () => _loadBookmarks(tab),
      onRefresh: () => _loadTabAll(tab),
      catalogLabel: 'Alle ${tab.label}-Orte anzeigen',
      onOpenCatalog: () => context.push(tab.catalogRoute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 600;
    final crossAxisCount = isWide ? (width >= 900 ? 3 : 2) : 1;
    final guest = !AppScope.of(context).auth.isLoggedIn;

    return DesignSurface(
      child: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  tokens.spaceLg,
                  tokens.spaceLg,
                  tokens.spaceLg,
                  0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: DesignCard(
                        onTap: _openSearch,
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.spaceLg,
                          vertical: tokens.spaceMd,
                        ),
                        margin: EdgeInsets.zero,
                        child: Row(
                          children: [
                            Icon(Icons.search_rounded, color: tokens.textLow),
                            SizedBox(width: tokens.spaceMd),
                            Flexible(
                              child: DesignText(
                                '${_activeState.label} durchsuchen…',
                                style: DesignTextStyle.body,
                                color: tokens.textLow,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(width: tokens.spaceSm),
                    DesignIconButton(
                      icon: Icons.my_location_rounded,
                      tinted: true,
                      semanticLabel: 'Standortsuche',
                      onPressed: _searchByLocation,
                    ),
                    if (!guest) ...[
                      SizedBox(width: tokens.spaceSm),
                      DesignIconButton(
                        icon: Icons.bookmark_rounded,
                        tinted: true,
                        semanticLabel: 'Sammlung öffnen',
                        onPressed: () => context.push('/entdecken/sammlung'),
                      ),
                    ],
                    SizedBox(width: tokens.spaceSm),
                    ValueListenableBuilder<bool>(
                      valueListenable: _showMap,
                      builder: (context, showMap, child) => DesignIconButton(
                        icon: showMap ? Icons.list_rounded : Icons.map_rounded,
                        tinted: true,
                        semanticLabel: showMap
                            ? 'Listenansicht'
                            : 'Kartenansicht',
                        onPressed: () => _showMap.value = !_showMap.value,
                      ),
                    ),
                  ],
                ),
              ),
              DesignTabBar(
                items: _tabs,
                index: _activeIndex,
                onChanged: _onTabChanged,
              ),
              Expanded(
                child: ValueListenableBuilder<bool>(
                  valueListenable: _showMap,
                  builder: (context, showMap, child) => IndexedStack(
                    index: _activeIndex,
                    children: [
                      for (final tab in _tabStates)
                        _buildTabContent(tab, showMap, crossAxisCount, guest),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (!guest)
            Positioned(
              right: tokens.spaceLg,
              bottom: tokens.spaceLg,
              child: DesignFab(
                icon: Icons.add_rounded,
                onPressed: () => context.push('/entdecken/neu'),
                tooltip: 'Neuer Ort',
              ),
            ),
        ],
      ),
    );
  }
}
