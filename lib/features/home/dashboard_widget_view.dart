import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/app_scope.dart';
import '../../design/theme/design_theme.dart';
import '../../design/widgets/composite/design_bottom_sheet.dart';
import '../../design/widgets/foundation/design_text.dart';
import '../../design/widgets/primitives/design_button.dart';
import '../../design/widgets/primitives/design_card.dart';
import '../../design/widgets/primitives/design_icon_button.dart';
import '../../design/widgets/primitives/press_scale.dart';
import 'dashboard_controller.dart';
import 'dashboard_widget.dart';
import 'dashboard_widget_spec.dart';

/// Feste Höhe der Widget-Headerzeile (inkl. Edit-Aktionen).
const double _headerHeight = 44;

/// Feste Höhe einer Inhaltszeile – identisch für Daten, Leer- und Fehlerzustand.
const double _rowHeight = 60;

/// Container eines Dashboard-Widgets.
///
/// Rendert die Karte in fester Höhe (Header + konfigurierte Anzahl Zeilen):
/// Skeleton vor dem ersten Laden, danach Daten/Leerkarte/Fehlerkarte ohne
/// Größen-Sprünge. Zeigt zuerst den persistierten Cache und pflegt frische
/// Daten in-place ein (stale-while-revalidate, kein Flackern).
class DashboardWidgetView extends StatefulWidget {
  const DashboardWidgetView({
    required this.controller,
    required this.spec,
    required this.index,
    required this.total,
    super.key,
  });

  final DashboardController controller;
  final DashboardWidgetSpec spec;
  final int index;
  final int total;

  @override
  State<DashboardWidgetView> createState() => _DashboardWidgetViewState();
}

class _DashboardWidgetViewState extends State<DashboardWidgetView>
    with TickerProviderStateMixin, AutomaticKeepAliveClientMixin
    implements DashboardRefreshable {
  List<DashboardRow>? _rows;
  Object? _error;
  bool _initialized = false;
  int _lastCount = 0;
  String? _lastSelectedLocationId;
  String? _lastSelectedServerId;
  WidgetEmptyState? _lastEmptyState;
  int _refreshEpoch = 0;
  late final AnimationController _pulseController;
  late final Animation<double> _pulse;

  DashboardWidgetConfig get _config =>
      widget.controller.configFor(widget.spec.type);

  bool get _editing => widget.controller.editing;

  /// Widgets bleiben beim Scrollen am Leben, damit kein State-Verlust,
  /// Skeleton-Flackern oder erneute Datenabrufe entstehen.
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _pulse = Tween<double>(begin: 0.55, end: 1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    widget.controller.register(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _lastCount = _config.count;
      _lastSelectedLocationId = _config.selectedLocationId;
      _lastSelectedServerId = _config.selectedServerId;
      _lastEmptyState = _config.emptyState;
      _load();
    }
  }

  @override
  void didUpdateWidget(covariant DashboardWidgetView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final config = _config;
    bool shouldRefresh = false;

    if (config.count != _lastCount) {
      _lastCount = config.count;
      shouldRefresh = true;
    }

    if (config.selectedLocationId != _lastSelectedLocationId) {
      _lastSelectedLocationId = config.selectedLocationId;
      shouldRefresh = true;
    }

    if (config.selectedServerId != _lastSelectedServerId) {
      _lastSelectedServerId = config.selectedServerId;
      shouldRefresh = true;
    }

    if (config.emptyState != _lastEmptyState) {
      _lastEmptyState = config.emptyState;
      shouldRefresh = true;
    }

    if (shouldRefresh) {
      refresh();
    }
  }

  @override
  void dispose() {
    widget.controller.unregister(this);
    _pulseController.dispose();
    super.dispose();
  }

  /// Cache anzeigen (falls vorhanden), dann frische Daten holen.
  Future<void> _load() async {
    if (widget.spec.cacheable) {
      final cached = await widget.controller.cache.read(widget.spec.type);
      if (!mounted) return;
      if (cached != null && cached.isNotEmpty) {
        setState(() {
          _rows = [for (final json in cached) widget.spec.rowFromJson(json)];
        });
      }
    }
    await refresh();
  }

  @override
  Future<void> refresh() async {
    // Ein laufender [DashboardController.refreshAll]-Durchlauf erlaubt den
    // Abruf ohne eigenes Slot; außerhalb davon gilt das globale Rate-Limit.
    // Ohne vorhandene Daten (noch nie geladen) wird nie unterbunden, sonst
    // bliebe das Skeleton hängen – selten und selbstheilend über den
    // aufgeschobenen Sammel-Refresh des Controllers.
    final mayFetch =
        widget.controller.inRefreshPass ||
        widget.controller.claimRefreshPass() ||
        _rows == null;
    if (!mayFetch) return;
    final epoch = ++_refreshEpoch;
    try {
      final rows = await widget.spec.fetch(_config.count, config: _config);
      if (!mounted || epoch != _refreshEpoch) return;
      setState(() {
        _rows = rows;
        _error = null;
      });
      if (widget.spec.cacheable) {
        await widget.controller.cache.write(widget.spec.type, rows);
      }
    } catch (e) {
      if (!mounted || epoch != _refreshEpoch) return;
      if (_rows == null) {
        setState(() => _error = e);
      }
      // Mit vorhandenen Daten: stale weiter anzeigen, Fehler ist nicht sichtbar.
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    // Admin-Widgets werden Nicht-Admins nicht einmal im Edit-Modus gezeigt.
    if (widget.spec.type.adminOnly && !AppScope.of(context).auth.isAdmin) {
      return const SizedBox.shrink();
    }
    final config = _config;
    final editing = _editing;
    final rows = _rows;
    final error = _error;
    final showSkeleton = rows == null && error == null;

    if (!editing &&
        (rows == null || rows.isEmpty) &&
        error == null &&
        config.emptyState == WidgetEmptyState.hide) {
      return const SizedBox.shrink();
    }

    final tokens = DesignTheme.of(context);
    if (showSkeleton && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!showSkeleton && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 1;
    }

    return DesignCard(
      margin: EdgeInsets.symmetric(
        horizontal: tokens.spaceLg,
        vertical: tokens.spaceXs,
      ),
      padding: EdgeInsets.all(tokens.spaceMd),
      onTap: editing && !widget.spec.type.pinned
          ? _openSettings
          : editing
          ? null
          : widget.spec.listRoute.isEmpty
          ? null
          : () => context.go(widget.spec.listRoute),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(context, tokens, config, editing),
          if (showSkeleton)
            _buildSkeleton(tokens, config.count)
          else if (error != null)
            _buildErrorBox(tokens)
          else if (rows!.isEmpty)
            _buildEmptyBox(tokens)
          else
            for (var i = 0; i < rows.length; i++)
              SizedBox(
                height: _rowHeight,
                child: Center(child: _rowTile(rows[i], editing)),
              ),
        ],
      ),
    );
  }

  Widget _rowTile(DashboardRow row, bool editing) {
    final onTap = editing || !widget.spec.rowsTappable
        ? null
        : () => widget.spec.onRowTap(context, row);
    return widget.spec.rowBuilder(context, row, onTap);
  }

  Widget _buildHeader(
    BuildContext context,
    DesignTokens tokens,
    DashboardWidgetConfig config,
    bool editing,
  ) {
    final pinned = widget.spec.type.pinned;
    return SizedBox(
      height: _headerHeight,
      child: Row(
        children: [
          if (editing && !pinned) ...[
            Icon(Icons.drag_indicator_rounded, size: 18, color: tokens.textLow),
            SizedBox(width: tokens.spaceSm),
          ],
          Icon(widget.spec.type.icon, size: 18, color: tokens.primary),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: DesignText(
              widget.spec.type.title,
              style: DesignTextStyle.body,
              color: tokens.textHigh,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (editing && !pinned) ...[
            if (widget.index > 0)
              DesignIconButton(
                icon: Icons.arrow_upward_rounded,
                onPressed: () => widget.controller.moveWidget(
                  widget.index,
                  widget.index - 1,
                ),
              ),
            if (widget.index < widget.total - 1)
              DesignIconButton(
                icon: Icons.arrow_downward_rounded,
                onPressed: () => widget.controller.moveWidget(
                  widget.index,
                  widget.index + 1,
                ),
              ),
            DesignIconButton(
              icon: Icons.close_rounded,
              onPressed: () => widget.controller.removeWidget(widget.index),
            ),
          ] else if (widget.spec.listRoute.isNotEmpty)
            Icon(Icons.chevron_right_rounded, size: 20, color: tokens.textLow),
        ],
      ),
    );
  }

  Widget _buildSkeleton(DesignTokens tokens, int count) {
    return FadeTransition(
      opacity: _pulse,
      child: Column(
        children: [for (var i = 0; i < count; i++) _skeletonRow(tokens)],
      ),
    );
  }

  Widget _skeletonRow(DesignTokens tokens) {
    final barColor = tokens.surfaceVariant.withValues(alpha: 0.8);
    Widget bar(double widthFactor) => FractionallySizedBox(
      widthFactor: widthFactor,
      child: Container(
        height: 12,
        decoration: BoxDecoration(
          color: barColor,
          borderRadius: BorderRadius.circular(tokens.radiusSm),
        ),
      ),
    );
    return SizedBox(
      height: _rowHeight,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
            ),
          ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(0.6),
                SizedBox(height: tokens.spaceXs),
                bar(0.35),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyBox(DesignTokens tokens) {
    return SizedBox(
      height: _rowHeight,
      child: Center(
        child: DesignText(
          widget.spec.type.emptyText,
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
      ),
    );
  }

  Widget _buildErrorBox(DesignTokens tokens) {
    return SizedBox(
      height: _rowHeight,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 18, color: tokens.danger),
            SizedBox(width: tokens.spaceSm),
            Flexible(
              child: DesignText(
                'Konnte nicht geladen werden.',
                style: DesignTextStyle.label,
                color: tokens.textLow,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            DesignButton(
              variant: DesignButtonVariant.text,
              label: 'Erneut versuchen',
              onPressed: refresh,
            ),
          ],
        ),
      ),
    );
  }

  /// Einstellungen des Widgets (Anzahl, Leer-Verhalten) im Edit-Modus.
  Future<void> _openSettings() async {
    await showDesignSheet(
      context: context,
      child: _WidgetSettingsSheet(
        controller: widget.controller,
        config: _config,
      ),
    );
  }
}

class _WidgetSettingsSheet extends StatefulWidget {
  const _WidgetSettingsSheet({required this.controller, required this.config});

  final DashboardController controller;
  final DashboardWidgetConfig config;

  @override
  State<_WidgetSettingsSheet> createState() => _WidgetSettingsSheetState();
}

class _WidgetSettingsSheetState extends State<_WidgetSettingsSheet> {
  late int _count = widget.config.count;
  late WidgetEmptyState _emptyState = widget.config.emptyState;
  String? _selectedLocationId;
  String? _selectedServerId;
  List<_SelectionOptionData> _weatherLocations = [];
  List<_SelectionOptionData> _minecraftServers = [];
  bool _loadingLocations = false;
  bool _locationsLoaded = false;
  bool _loadingServers = false;
  bool _serversLoaded = false;

  bool get _isWeather => widget.config.type == DashboardWidgetType.weather;
  bool get _isMinecraft =>
      widget.config.type == DashboardWidgetType.minecraftPlayers;

  @override
  void initState() {
    super.initState();
    _selectedLocationId = widget.config.selectedLocationId;
    _selectedServerId = widget.config.selectedServerId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Daten erst hier laden: AppScope.of(context) ruft
    // dependOnInheritedWidgetOfExactType auf, was in initState eine
    // Assertion wirft und im catch verschluckt würde.
    if (_isWeather && !_locationsLoaded) {
      _locationsLoaded = true;
      _loadWeatherLocations();
    }
    if (_isMinecraft && !_serversLoaded) {
      _serversLoaded = true;
      _loadMinecraftServers();
    }
  }

  Future<void> _loadWeatherLocations() async {
    setState(() => _loadingLocations = true);
    try {
      final scope = AppScope.of(context);
      final locations = await scope.weatherLocations.list();
      if (!mounted) return;
      setState(() {
        _weatherLocations = [
          for (final loc in locations)
            _SelectionOptionData(id: loc.id, name: loc.name),
        ];
        _loadingLocations = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingLocations = false);
    }
  }

  Future<void> _loadMinecraftServers() async {
    setState(() => _loadingServers = true);
    try {
      // limit=1 trimmt nur die Rangliste; die Serverliste bleibt vollständig.
      final overview = await AppScope.of(
        context,
      ).games.minecraftOverview(limit: 1);
      if (!mounted) return;
      setState(() {
        _minecraftServers = [
          for (final server in overview.servers)
            if ((server.address ?? '').trim().isNotEmpty)
              _SelectionOptionData(id: server.serverId, name: server.serverId),
        ];
        _loadingServers = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingServers = false);
    }
  }

  void _apply() {
    widget.controller.updateConfig(
      widget.config.type,
      count: _count,
      emptyState: _emptyState,
      selectedLocationId: _selectedLocationId,
      selectedServerId: _selectedServerId,
      clearLocationId: _selectedLocationId == null,
      clearServerId: _selectedServerId == null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final type = widget.config.type;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesignText(
          type.title,
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
        if (_isWeather) ...[
          SizedBox(height: tokens.spaceLg),
          DesignText(
            'Angezeigter Ort',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceSm),
          if (_loadingLocations)
            SizedBox(
              height: 44,
              child: Center(
                child: DesignText(
                  'Lade Orte...',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ),
            )
          else if (_weatherLocations.isEmpty)
            GestureDetector(
              onTap: () {
                Navigator.pop(context);
                context.go('/wetter');
              },
              child: Container(
                padding: EdgeInsets.all(tokens.spaceMd),
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: Border.all(
                    color: tokens.border.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.add_location_alt_rounded,
                      size: 18,
                      color: tokens.primary,
                    ),
                    SizedBox(width: tokens.spaceSm),
                    Expanded(
                      child: DesignText(
                        'Erst Orte auf der Wetter-Seite hinzufügen',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
            )
          else
            ..._weatherLocations.map(
              (loc) => Padding(
                padding: EdgeInsets.only(bottom: tokens.spaceSm),
                child: _SelectionOption(
                  id: loc.id,
                  name: loc.name,
                  icon: Icons.location_on_rounded,
                  selected: _selectedLocationId == loc.id,
                  onTap: () {
                    setState(() => _selectedLocationId = loc.id);
                    _apply();
                  },
                ),
              ),
            ),
        ],
        if (_isMinecraft) ...[
          SizedBox(height: tokens.spaceLg),
          DesignText(
            'Angezeigter Server',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceSm),
          if (_loadingServers)
            SizedBox(
              height: 44,
              child: Center(
                child: DesignText(
                  'Lade Server...',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ),
            )
          else if (_minecraftServers.isEmpty)
            GestureDetector(
              onTap: () {
                Navigator.pop(context);
                context.go('/karriere/minecraft');
              },
              child: Container(
                padding: EdgeInsets.all(tokens.spaceMd),
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: Border.all(
                    color: tokens.border.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.dns_rounded, size: 18, color: tokens.primary),
                    SizedBox(width: tokens.spaceSm),
                    Expanded(
                      child: DesignText(
                        'Kein Server mit Adresse hinterlegt – auf der '
                        'Spiele-Seite prüfen',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
            )
          else
            ..._minecraftServers.map(
              (server) => Padding(
                padding: EdgeInsets.only(bottom: tokens.spaceSm),
                child: _SelectionOption(
                  id: server.id,
                  name: server.name,
                  icon: Icons.dns_rounded,
                  selected: _selectedServerId == server.id,
                  onTap: () {
                    setState(() => _selectedServerId = server.id);
                    _apply();
                  },
                ),
              ),
            ),
        ],
        if (type.countConfigurable) ...[
          SizedBox(height: tokens.spaceLg),
          Row(
            children: [
              Expanded(
                child: DesignText(
                  'Anzahl Einträge',
                  style: DesignTextStyle.body,
                  color: tokens.textLow,
                ),
              ),
              _StepperButton(
                icon: Icons.remove_rounded,
                onPressed: _count > type.countMin!
                    ? () {
                        setState(() => _count--);
                        _apply();
                      }
                    : null,
              ),
              SizedBox(
                width: tokens.spaceXl,
                child: DesignText(
                  '$_count',
                  style: DesignTextStyle.body,
                  textAlign: TextAlign.center,
                ),
              ),
              _StepperButton(
                icon: Icons.add_rounded,
                onPressed: _count < type.countMax!
                    ? () {
                        setState(() => _count++);
                        _apply();
                      }
                    : null,
              ),
            ],
          ),
        ],
        SizedBox(height: tokens.spaceLg),
        DesignText(
          'Bei fehlenden Daten',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceSm),
        Row(
          children: [
            Expanded(
              child: _EmptyStateOption(
                label: 'Karte anzeigen',
                active: _emptyState == WidgetEmptyState.card,
                onTap: () {
                  setState(() => _emptyState = WidgetEmptyState.card);
                  _apply();
                },
              ),
            ),
            SizedBox(width: tokens.spaceMd),
            Expanded(
              child: _EmptyStateOption(
                label: 'Ausblenden',
                active: _emptyState == WidgetEmptyState.hide,
                onTap: () {
                  setState(() => _emptyState = WidgetEmptyState.hide);
                  _apply();
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SelectionOptionData {
  const _SelectionOptionData({required this.id, required this.name});
  final String id;
  final String name;
}

class _SelectionOption extends StatelessWidget {
  const _SelectionOption({
    required this.id,
    required this.name,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String id;
  final String name;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spaceMd,
          vertical: tokens.spaceSm,
        ),
        decoration: BoxDecoration(
          color: selected
              ? tokens.primary.withValues(alpha: 0.15)
              : tokens.surfaceVariant.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          border: Border.all(
            color: selected
                ? tokens.primary
                : tokens.border.withValues(alpha: 0.5),
          ),
          boxShadow: selected ? tokens.glowShadow : null,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? tokens.primary : tokens.textLow,
            ),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: DesignText(
                name,
                style: DesignTextStyle.label,
                color: selected ? tokens.primary : tokens.textHigh,
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, size: 16, color: tokens.primary),
          ],
        ),
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final enabled = onPressed != null;
    return PressScale(
      onTap: onPressed,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: enabled
              ? tokens.surfaceVariant
              : tokens.surfaceVariant.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(tokens.radiusMd),
        ),
        child: Icon(
          icon,
          size: 20,
          color: enabled
              ? tokens.textHigh
              : tokens.textLow.withValues(alpha: 0.4),
        ),
      ),
    );
  }
}

class _EmptyStateOption extends StatelessWidget {
  const _EmptyStateOption({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
        decoration: BoxDecoration(
          color: active
              ? tokens.primary.withValues(alpha: 0.15)
              : tokens.surfaceVariant.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          border: Border.all(
            color: active
                ? tokens.primary
                : tokens.border.withValues(alpha: 0.5),
          ),
          boxShadow: active ? tokens.glowShadow : null,
        ),
        child: Center(
          child: DesignText(
            label,
            style: DesignTextStyle.label,
            color: active ? tokens.primary : tokens.textHigh,
          ),
        ),
      ),
    );
  }
}
