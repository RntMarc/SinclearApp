import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../chat/widgets/conversation_body.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/travel_models.dart';
import '../services/travel_service.dart';
import '../services/trip_data_controller.dart';
import '../travel_error_messages.dart';
import '../widgets/embedded_forum_view.dart';
import '../widgets/manage_participants_sheet.dart';
import '../widgets/ticket_form_sheet.dart';
import '../widgets/trip_detail_widgets.dart';
import '../widgets/trip_memories_section.dart';

/// Detailansicht einer aktiven Reise (`/reisen/:id`).
///
/// Lädt die Reise-Metadaten und delegiert alle Tab-Sektionen an
/// [TripDataController], sodass einzelne Bereiche unabhängig voneinander
/// laden und aktualisiert werden können.
class TripDetailScreen extends StatefulWidget {
  final String id;

  const TripDetailScreen({super.key, required this.id});

  @override
  State<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends State<TripDetailScreen>
    with TickerProviderStateMixin {
  static final _log = Logger('trip_detail');
  TravelService get _service => AppScope.of(context).travel;

  bool _loading = true;
  String? _error;

  TravelTrip? _trip;
  TripDataController? _controller;
  bool _hasLoaded = false;

  TabController? _tabController;
  int _currentTabIndex = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
    }
  }

  /// Loads only the trip itself; every tab section loads its own data via
  /// [TripDataController] and fails independently.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final trip = await _service.getTrip(widget.id);
      if (!mounted) return;
      _syncTabController(_getTabTitles(trip).length);
      setState(() {
        _trip = trip;
        _controller?.dispose();
        _controller = _createController();
        _loading = false;
      });
      unawaited(_markRead(trip));
    } on ApiException catch (e) {
      _log.warning('Failed to load trip detail', e);
      if (!mounted) return;
      setState(() {
        _error = travelErrorMessage(e);
        _loading = false;
      });
    } catch (e, st) {
      _log.severe('Failed to load trip detail', e, st);
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  /// Pull-to-refresh and post-action reload: keeps the current UI when the
  /// trip request fails and refetches every section via the controller.
  Future<void> _refresh() async {
    _controller?.refresh();
    if (mounted) setState(() {});
    try {
      final trip = await _service.getTrip(widget.id);
      if (!mounted) return;
      _syncTabController(_getTabTitles(trip).length);
      setState(() => _trip = trip);
    } catch (e, st) {
      _log.warning('Trip refresh failed; keeping current data', e, st);
    }
  }

  TripDataController _createController() {
    final scope = AppScope.of(context);
    return TripDataController(
      service: _service,
      ptService: scope.publicTransport,
      tripId: widget.id,
      currentUserId: scope.auth.userId,
    );
  }

  /// Markiert ungelesene Reise-Benachrichtigungen beim Öffnen als gelesen.
  Future<void> _markRead(TravelTrip trip) async {
    try {
      final scope = AppScope.of(context);
      final ids = scope.notification.unreadIdsForTrip(trip.id);
      if (ids.isEmpty) return;
      await scope.notification.markRead(
        ids,
        token: await scope.auth.getAccessToken(),
      );
    } catch (e, st) {
      _log.warning('markRead failed', e, st);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _tabController?.dispose();
    super.dispose();
  }

  void _syncTabController(int length) {
    if (_tabController != null && _tabController!.length == length) return;
    final previousIndex = _currentTabIndex.clamp(0, length - 1);
    _tabController?.dispose();
    _tabController = TabController(
      length: length,
      initialIndex: previousIndex,
      vsync: this,
    );
    _currentTabIndex = previousIndex;
    _tabController!.addListener(() {
      if (!mounted) return;
      if (_currentTabIndex != _tabController!.index) {
        setState(() => _currentTabIndex = _tabController!.index);
      }
    });
  }

  Future<void> _addTicket() async {
    final result = await showTicketFormSheet(
      context: context,
      service: _service,
      tripId: widget.id,
    );
    if (result == true && mounted) _refresh();
  }

  Future<void> _searchPtConnection() async {
    final changed = await context.push<bool>(
      '/reisen/pt/suche?tripId=${widget.id}',
    );
    if (changed == true && mounted) _refresh();
  }

  Future<void> _report() async {
    final trip = _trip;
    if (trip == null) return;
    await showModerationRequestSheet(
      context,
      objectType: ModerationObjectType.travelTrip,
      objectId: trip.id,
      objectName: trip.name,
      isOwn: trip.canEdit,
    );
  }

  void _navigateBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/reisen');
    }
  }

  void _openMenu() {
    final trip = _trip;
    if (trip == null) return;
    final tokens = DesignTheme.of(context);
    final tilePadding = EdgeInsets.symmetric(vertical: tokens.spaceSm);
    showDesignSheet<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            trip.name,
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignListTile(
            padding: tilePadding,
            leading: Icon(Icons.edit_rounded, color: tokens.primary, size: 20),
            title: 'Bearbeiten',
            onTap: () async {
              Navigator.of(context).pop();
              final changed = await context.push<bool>(
                '/reisen/${trip.id}/bearbeiten',
              );
              if (changed == true && mounted) _refresh();
            },
          ),
          DesignListTile(
            padding: tilePadding,
            leading: Icon(Icons.group_rounded, color: tokens.primary, size: 20),
            title: 'Teilnehmer verwalten',
            onTap: () {
              Navigator.of(context).pop();
              _manageParticipants();
            },
          ),
          DesignListTile(
            padding: tilePadding,
            leading: Icon(Icons.event_rounded, color: tokens.primary, size: 20),
            title: 'Event hinzufügen',
            onTap: () async {
              Navigator.of(context).pop();
              final changed = await context.push<bool>(
                '/reisen/${trip.id}/events/neu',
              );
              if (changed == true && mounted) _refresh();
            },
          ),
          DesignListTile(
            padding: tilePadding,
            leading: Icon(Icons.hotel_rounded, color: tokens.primary, size: 20),
            title: 'Unterkunft hinzufügen',
            onTap: () async {
              Navigator.of(context).pop();
              final changed = await context.push<bool>(
                '/reisen/${trip.id}/unterkunft/neu',
              );
              if (changed == true && mounted) _refresh();
            },
          ),
          DesignListTile(
            padding: tilePadding,
            leading: Icon(
              Icons.directions_transit_rounded,
              color: tokens.primary,
              size: 20,
            ),
            title: 'ÖPNV-Verbindung hinzufügen',
            onTap: () async {
              Navigator.of(context).pop();
              final changed = await context.push<bool>(
                '/reisen/pt/suche?tripId=${trip.id}',
              );
              if (changed == true && mounted) _refresh();
            },
          ),
          DesignListTile(
            padding: tilePadding,
            leading: Icon(
              Icons.delete_outline_rounded,
              color: tokens.danger,
              size: 20,
            ),
            title: 'Löschen',
            onTap: () {
              Navigator.of(context).pop();
              _confirmDelete();
            },
          ),
        ],
      ),
    );
  }

  Future<void> _manageParticipants() async {
    final tripId = widget.id;
    await showManageParticipantsSheet(
      context: context,
      title: 'Teilnehmer',
      roleLabel: 'Reiseleiter',
      load: () async {
        final participants = await _service.getParticipants(tripId);
        return participants.data
            .map(
              (p) => TravelParticipantEntry(
                id: p.id,
                displayName: p.displayName,
                image: p.image,
                role: p.role,
              ),
            )
            .toList();
      },
      add: (userId) => _service.addTripParticipant(tripId, userId),
      remove: (userId) => _service.removeTripParticipant(tripId, userId),
      setRole: (userId, role) =>
          _service.setTripParticipantRole(tripId, userId, role),
      loadAccommodations: () async {
        final response = await _service.getAccommodations(tripId);
        return response.data;
      },
      assignAccommodation: (userId, accommodationId) =>
          _service.assignParticipantAccommodation(
            tripId,
            userId,
            accommodationId: accommodationId,
          ),
    );
    if (mounted) _refresh();
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: 'Reise löschen?',
      message:
          'Die Reise, zugehörige Erinnerungen (Stories) und alle weiteren '
          'Daten werden dauerhaft gelöscht.',
      cancelLabel: 'Abbrechen',
      confirmLabel: 'Löschen',
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service.deleteTrip(widget.id);
      if (mounted) context.go('/reisen');
    } on ApiException catch (e) {
      if (!mounted) return;
      showDesignToast(context, travelErrorMessage(e));
    } catch (e, st) {
      _log.warning('Failed to delete trip', e, st);
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              semanticLabel: 'Zurück',
              tooltip: 'Zurück',
              onPressed: _navigateBack,
            ),
            title: _trip?.name ?? 'Reise',
            actions: [
              if (_trip != null && _trip!.canEdit)
                DesignIconButton(
                  icon: Icons.more_vert_rounded,
                  semanticLabel: 'Weitere Optionen',
                  tooltip: 'Weitere Optionen',
                  onPressed: _openMenu,
                ),
              if (_trip != null)
                DesignIconButton(
                  icon: Icons.flag_rounded,
                  semanticLabel: 'Reise melden',
                  tooltip: 'Reise melden',
                  onPressed: _report,
                ),
            ],
          ),
          Expanded(child: _buildBodyWithFab()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final tokens = DesignTheme.of(context);
    if (_loading) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }

    if (_error != null) {
      return DesignRefreshIndicator(
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(tokens.spaceXl),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DesignText(
                  'Fehler beim Laden der Reisedetails',
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceSm),
                DesignText(
                  _error!,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                SizedBox(height: tokens.spaceMd),
                DesignButton(
                  variant: DesignButtonVariant.outlined,
                  label: 'Erneut versuchen',
                  onPressed: _load,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final trip = _trip;
    final controller = _controller;
    final tabController = _tabController;
    if (trip == null || controller == null || tabController == null) {
      return Center(
        child: DesignText(
          'Reise nicht gefunden',
          style: DesignTextStyle.body,
          color: tokens.textLow,
          linkify: false,
        ),
      );
    }

    final currentUserId = AppScope.of(context).auth.userId;

    final tabTitles = _getTabTitles(trip);
    final mapTabIndex = tabTitles.indexOf('Karte');
    final ptTabIndex = tabTitles.indexOf('ÖPNV');

    final tabItems = tabTitles
        .map((title) => DesignTabBarItem(label: title))
        .toList();
    final tabViews = <Widget>[];

    for (final title in tabTitles) {
      switch (title) {
        case 'Übersicht':
          tabViews.add(
            TripOverviewSection(
              trip: trip,
              controller: controller,
              currentUserId: currentUserId,
              onRefresh: _refresh,
              onSelectMapTab: mapTabIndex != -1
                  ? () => tabController.animateTo(mapTabIndex)
                  : null,
              onSelectPtTab: ptTabIndex != -1
                  ? () => tabController.animateTo(ptTabIndex)
                  : null,
            ),
          );
          break;
        case 'Forum':
          tabViews.add(EmbeddedForumView(forumId: trip.forumId!));
          break;
        case 'Chat':
          tabViews.add(ConversationBody(conversationId: trip.conversationId!));
          break;
        case 'Events':
          tabViews.add(
            TripEventsSection(
              controller: controller,
              currentUserId: currentUserId,
              onRefresh: _refresh,
              onChanged: controller.refresh,
            ),
          );
          break;
        case 'ÖPNV':
          tabViews.add(
            TripPtSection(
              controller: controller,
              currentUserId: currentUserId,
              hasFab: true,
              onRefresh: _refresh,
            ),
          );
          break;
        case 'Tickets':
          tabViews.add(
            TripTicketsSection(
              controller: controller,
              ticket: trip.ticket,
              ticketUrl: trip.ticketUrl,
              hasFab: trip.hastickets == '1',
              onRefresh: _refresh,
            ),
          );
          break;
        case 'Zahlungen':
          tabViews.add(
            TripPaymentsSection(controller: controller, onRefresh: _refresh),
          );
          break;
        case 'Erinnerungen':
          tabViews.add(
            TripMemoriesSection(tripId: trip.id, onChanged: _refresh),
          );
          break;
        case 'Karte':
          tabViews.add(
            TripMapSection(
              controller: controller,
              currentUserId: currentUserId,
              canEdit: trip.canEdit,
              onChanged: _refresh,
            ),
          );
          break;
      }
    }

    return Column(
      children: [
        DesignTabBar(
          index: _currentTabIndex.clamp(0, tabItems.length - 1),
          scrollable: tabItems.length > 3,
          onChanged: (i) => tabController.animateTo(i),
          items: tabItems,
        ),
        Expanded(
          child: TabBarView(controller: tabController, children: tabViews),
        ),
      ],
    );
  }

  /// Tab structure derives from trip metadata only, so no tab appears or
  /// disappears when the section data arrives.
  List<String> _getTabTitles(TravelTrip trip) {
    final titles = <String>['Übersicht'];
    if (trip.conversationId != null) titles.add('Chat');
    if (trip.forumId != null) titles.add('Forum');
    titles.add('Events');
    titles.add('ÖPNV');
    final hasTicketInfo =
        (trip.ticket != null && trip.ticket!.isNotEmpty) ||
        (trip.ticketUrl != null && trip.ticketUrl!.isNotEmpty) ||
        trip.hastickets == '1';
    // ponytail: ticket visibility relies on trip metadata only (the trip has
    // no ticket count); trips whose tickets exist only via the tickets
    // endpoint hide the tab until the API exposes a count.
    if (hasTicketInfo) titles.add('Tickets');
    if (trip.subscriptionCount > 0) titles.add('Zahlungen');
    if (trip.memoryCount > 0) titles.add('Erinnerungen');
    titles.add('Karte');
    return titles;
  }

  Widget _buildBodyWithFab() {
    if (_loading || _error != null || _trip == null || _controller == null) {
      return _buildBody();
    }
    final controller = _controller!;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final tokens = DesignTheme.of(context);
        final tabTitles = _getTabTitles(_trip!);
        final ticketsTabIndex = tabTitles.indexOf('Tickets');
        final ptTabIndex = tabTitles.indexOf('ÖPNV');
        final showTicketsFab =
            ticketsTabIndex != -1 &&
            _currentTabIndex == ticketsTabIndex &&
            _trip!.hastickets == '1';
        final showPtFab = ptTabIndex != -1 && _currentTabIndex == ptTabIndex;

        return Stack(
          children: [
            _buildBody(),
            if (showTicketsFab)
              Positioned(
                right: tokens.spaceLg,
                bottom: tokens.spaceLg,
                child: DesignFab(
                  icon: Icons.qr_code_scanner_rounded,
                  onPressed: _addTicket,
                  tooltip: 'Ticket hinzufügen',
                  semanticLabel: 'Ticket hinzufügen',
                ),
              )
            else if (showPtFab)
              Positioned(
                right: tokens.spaceLg,
                bottom: tokens.spaceLg,
                child: DesignFab(
                  icon: Icons.search_rounded,
                  onPressed: _searchPtConnection,
                  tooltip: 'Verbindung suchen',
                  semanticLabel: 'Verbindung suchen',
                ),
              ),
          ],
        );
      },
    );
  }
}
