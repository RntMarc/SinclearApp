import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_metric_bar.dart';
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
import '../../../design/widgets/primitives/design_progress_bar.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/license_plate_models.dart';
import '../utils/license_plate_geo.dart';
import '../utils/license_plate_search.dart';
import '../utils/license_plate_stats.dart';
import '../widgets/germany_region_map.dart';
import '../widgets/license_plate_badge.dart';
import '../widgets/license_plate_stats_widgets.dart';

/// Profil- & Sammlungsansicht eines Spielers aus der Rangliste.
///
/// Bietet direkten Link zur Karte (nur mit dessen Profil) und zum direkten
/// Spieler-Vergleich, sowie Tabs für Statistiken, komplette Sammlung und
/// Regions-Karte (ohne eingebettete Beweisfotos).
class LicensePlatePlayerScreen extends StatefulWidget {
  const LicensePlatePlayerScreen({
    required this.userId,
    this.initialCountry = 'DE',
    super.key,
  });

  final String userId;
  final String initialCountry;

  @override
  State<LicensePlatePlayerScreen> createState() =>
      _LicensePlatePlayerScreenState();
}

class _LicensePlatePlayerScreenState extends State<LicensePlatePlayerScreen> {
  final TextEditingController _search = TextEditingController();

  late String _country = widget.initialCountry;
  LicensePlateUserProfile? _profile;
  List<LicensePlateCatalogItem> _catalog = const <LicensePlateCatalogItem>[];
  GermanyGeoData? _geo;

  int _tabIndex = 0; // 0 = Statistiken, 1 = Sammlung, 2 = Karte
  String _statusFilter = 'found'; // found | all | open
  String _categoryFilter = '';
  String? _mapSelectedState;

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
      _loadGeo();
      _load();
    }
  }

  Future<void> _loadGeo() async {
    try {
      final geo = await GermanyGeoData.load();
      if (!mounted) return;
      setState(() => _geo = geo);
    } catch (_) {}
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final service = AppScope.of(context).licensePlates;
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        service.getUserProfile(widget.userId, country: _country),
        service.listCatalog(country: _country),
      ]);
      if (!mounted) return;
      setState(() {
        _profile = results[0] as LicensePlateUserProfile;
        _catalog = (results[1] as LicensePlateCatalogResponse).items;
        _loading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load player profile',
        error: e,
        stackTrace: st,
        name: 'license_plates',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Spielerprofil konnte nicht geladen werden.';
      });
    }
  }

  void _openOnMap() {
    context.push(
      Uri(
        path: '/arcade/kennzeichensammler',
        queryParameters: <String, String>{
          'tab': 'map',
          'userId': widget.userId,
        },
      ).toString(),
    );
  }

  void _openCompare() {
    final meId = AppScope.of(context).auth.userId;
    if (meId == null || meId == widget.userId) return;
    context.push(
      Uri(
        path: '/arcade/kennzeichensammler/vergleich',
        queryParameters: <String, String>{
          'userIds': '$meId,${widget.userId}',
          'country': _country,
        },
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final title = _profile?.user.displayName.isNotEmpty == true
        ? _profile!.user.displayName
        : 'Spielerprofil';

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
            title: title,
          ),
          Expanded(
            child: _loading
                ? Center(child: DesignSpinner(color: tokens.primary))
                : _error != null || _profile == null
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.spaceXl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          DesignText(
                            _error ?? 'Spieler nicht gefunden.',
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
                : _buildContent(context, _profile!),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, LicensePlateUserProfile profile) {
    final tokens = DesignTheme.of(context);
    final caughtIds = <String>{for (final c in profile.catches) c.plateId};
    final stats = LicensePlateStats.compute(
      catalog: _catalog,
      catches: profile.catches,
      countriesDiscovered: profile.countries
          .where((c) => c.caughtCount > 0)
          .length,
      displayTimezone: AppScope.of(context).timeZones.effective,
    );

    final filteredCatalog = filterAndSortLicensePlates(
      _catalog.where((item) {
        final caught = caughtIds.contains(item.id);
        if (_statusFilter == 'found' && !caught) return false;
        if (_statusFilter == 'open' && caught) return false;
        if (_categoryFilter.isNotEmpty &&
            item.category.apiValue != _categoryFilter) {
          return false;
        }
        return true;
      }).toList(),
      _search.text,
    );

    return Column(
      children: <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: DesignCard(
            margin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    DesignAvatar(
                      imageUrl: profile.user.image,
                      name: profile.user.displayName,
                      size: 52,
                    ),
                    SizedBox(width: tokens.spaceMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          DesignText(
                            profile.isMe
                                ? '${profile.user.displayName} (Du)'
                                : profile.user.displayName,
                            style: DesignTextStyle.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: tokens.spaceXs),
                          Wrap(
                            spacing: tokens.spaceXs,
                            runSpacing: tokens.spaceXs,
                            children: <Widget>[
                              if (profile.rank != null)
                                DesignBadge(
                                  label: 'Platz ${profile.rank!.rank}',
                                  color: tokens.primary,
                                ),
                              DesignBadge(
                                label:
                                    '${stats.caughtCount} / ${stats.totalPlates}',
                                color: tokens.success,
                              ),
                              DesignBadge(
                                label: '${stats.percent} %',
                                color: tokens.surfaceVariant,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                DesignProgressBar(
                  value: stats.fraction,
                  color: stats.fraction >= 1.0
                      ? tokens.success
                      : tokens.primary,
                ),
                SizedBox(height: tokens.spaceMd),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DesignButton(
                        label: 'Auf Karte',
                        icon: Icons.map_rounded,
                        variant: DesignButtonVariant.outlined,
                        fullWidth: true,
                        onPressed: _openOnMap,
                      ),
                    ),
                    if (!profile.isMe) ...<Widget>[
                      SizedBox(width: tokens.spaceSm),
                      Expanded(
                        child: DesignButton(
                          label: 'Vergleichen',
                          icon: Icons.compare_arrows_rounded,
                          fullWidth: true,
                          onPressed: _openCompare,
                        ),
                      ),
                    ],
                  ],
                ),
                if (!profile.canViewMap && !profile.isMe) ...<Widget>[
                  SizedBox(height: tokens.spaceXs),
                  DesignText(
                    'Hinweis: GPS-Pins dieses Spielers sind durch die '
                    'Datenschutzeinstellungen eingeschränkt.',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              ],
            ),
          ),
        ),
        SizedBox(height: tokens.spaceMd),
        if (profile.countries.length > 1) ...<Widget>[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Row(
              children: <Widget>[
                for (final (idx, c) in profile.countries.indexed) ...<Widget>[
                  if (idx > 0) SizedBox(width: tokens.spaceXs),
                  DesignChip(
                    label: '${c.code} · ${c.caughtCount}/${c.totalPlates}',
                    selected: c.code == _country,
                    onTap: () {
                      if (_country == c.code) return;
                      setState(() {
                        _country = c.code;
                        _mapSelectedState = null;
                      });
                      _load();
                    },
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: tokens.spaceSm),
        ],
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: DesignTabBar(
            size: DesignTabBarSize.compact,
            index: _tabIndex,
            onChanged: (idx) => setState(() => _tabIndex = idx),
            items: const <DesignTabBarItem>[
              DesignTabBarItem(label: 'Statistiken'),
              DesignTabBarItem(label: 'Sammlung'),
              DesignTabBarItem(label: 'Karte'),
            ],
          ),
        ),
        SizedBox(height: tokens.spaceSm),
        Expanded(
          child: switch (_tabIndex) {
            0 => DesignRefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  0,
                  tokens.spaceXs,
                  0,
                  tokens.spaceXl,
                ),
                children: <Widget>[
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        LicensePlateHighlightsRow(stats: stats),
                        SizedBox(height: tokens.spaceMd),
                        LicensePlateProgressCard(stats: stats),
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
                        DesignCard(
                          margin: EdgeInsets.zero,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              const DesignText(
                                'Bundesländer',
                                style: DesignTextStyle.subtitle,
                              ),
                              SizedBox(height: tokens.spaceMd),
                              for (final (idx, sub)
                                  in stats.subdivisions.indexed) ...<Widget>[
                                if (idx > 0) SizedBox(height: tokens.spaceSm),
                                DesignMetricBar(
                                  label: sub.name,
                                  fraction: sub.fraction,
                                  valueText: '${sub.caught}/${sub.total}',
                                  color: sub.isComplete
                                      ? tokens.success
                                      : tokens.primary,
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(height: tokens.spaceLg),
                        LicensePlateActivityCard(stats: stats),
                        SizedBox(height: tokens.spaceLg),
                        LicensePlateRecentSection(
                          catches: stats.recentCatches,
                          onTapPlate: (plateId) => context.push(
                            '/arcade/kennzeichensammler/plate/$plateId',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            1 => Column(
              children: <Widget>[
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                  child: DesignTextField(
                    controller: _search,
                    hint: 'Kürzel oder Region suchen…',
                    prefixIcon: Icons.search_rounded,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.spaceLg,
                    vertical: tokens.spaceSm,
                  ),
                  child: Row(
                    children: <Widget>[
                      DesignChip(
                        label: 'Gesammelt (${caughtIds.length})',
                        selected: _statusFilter == 'found',
                        onTap: () => setState(() => _statusFilter = 'found'),
                      ),
                      SizedBox(width: tokens.spaceXs),
                      DesignChip(
                        label: 'Offen',
                        selected: _statusFilter == 'open',
                        onTap: () => setState(() => _statusFilter = 'open'),
                      ),
                      SizedBox(width: tokens.spaceXs),
                      DesignChip(
                        label: 'Alle',
                        selected: _statusFilter == 'all',
                        onTap: () => setState(() => _statusFilter = 'all'),
                      ),
                      SizedBox(width: tokens.spaceSm),
                      DesignChip(
                        label: 'Regulär',
                        selected: _categoryFilter == 'regular',
                        onTap: () => setState(
                          () => _categoryFilter = _categoryFilter == 'regular'
                              ? ''
                              : 'regular',
                        ),
                      ),
                      SizedBox(width: tokens.spaceXs),
                      DesignChip(
                        label: 'Altkennzeichen',
                        selected: _categoryFilter == 'altkennzeichen',
                        onTap: () => setState(
                          () => _categoryFilter =
                              _categoryFilter == 'altkennzeichen'
                              ? ''
                              : 'altkennzeichen',
                        ),
                      ),
                      SizedBox(width: tokens.spaceXs),
                      DesignChip(
                        label: 'Behörden',
                        selected: _categoryFilter == 'special',
                        onTap: () => setState(
                          () => _categoryFilter = _categoryFilter == 'special'
                              ? ''
                              : 'special',
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filteredCatalog.isEmpty
                      ? Center(
                          child: DesignText(
                            'Keine Kennzeichen für diesen Filter.',
                            style: DesignTextStyle.body,
                            color: tokens.textLow,
                          ),
                        )
                      : ListView.separated(
                          padding: EdgeInsets.fromLTRB(
                            tokens.spaceLg,
                            tokens.spaceXs,
                            tokens.spaceLg,
                            tokens.spaceXl,
                          ),
                          itemCount: filteredCatalog.length,
                          separatorBuilder: (_, _) =>
                              SizedBox(height: tokens.spaceSm),
                          itemBuilder: (ctx, idx) {
                            final item = filteredCatalog[idx];
                            final found = caughtIds.contains(item.id);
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
                                    caught: found,
                                  ),
                                  SizedBox(width: tokens.spaceMd),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        DesignText(
                                          item.displayTitle,
                                          style: DesignTextStyle.body,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          linkify: false,
                                        ),
                                        DesignText(
                                          item.displaySubtitle,
                                          style: DesignTextStyle.label,
                                          color: tokens.textLow,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    found
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    color: found
                                        ? tokens.success
                                        : tokens.textLow,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
            _ => Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.spaceLg,
                tokens.spaceXs,
                tokens.spaceLg,
                tokens.spaceLg,
              ),
              child: _geo == null
                  ? Center(child: DesignSpinner(color: tokens.primary))
                  : DesignCard(
                      margin: EdgeInsets.zero,
                      padding: EdgeInsets.all(tokens.spaceMd),
                      child: GermanyRegionMap(
                        geo: _geo!,
                        catalog: _catalog,
                        caughtPlateIds: caughtIds,
                        selectedState: _mapSelectedState,
                        onStateChanged: (s) =>
                            setState(() => _mapSelectedState = s),
                        height: null,
                      ),
                    ),
            ),
          },
        ),
      ],
    );
  }
}
