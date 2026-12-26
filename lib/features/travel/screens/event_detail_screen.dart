import 'dart:async';
import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/image_provider_helper.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/map_helper.dart';
import '../../../core/utils/url_helper.dart';
import '../../../core/widgets/open_in_map_button.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_map_card.dart';
import '../../../design/widgets/composite/design_map_marker.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../chat/widgets/conversation_body.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../../weather/widgets/weather_card.dart';
import '../models/travel_models.dart';
import '../services/travel_service.dart';
import '../travel_error_messages.dart';
import '../widgets/manage_participants_sheet.dart';
import '../widgets/ticket_delete_flow.dart';
import '../widgets/ticket_form_sheet.dart';
import '../widgets/travel_ticket_widgets.dart';

/// Detailansicht eines Reise- oder Standalone-Events.
///
/// Zeigt Banner, Beschreibung, Zeitraum inkl. Zeitzone, Link, Veranstalter,
/// Adresse, Tickets, Teilnehmer, Karte, Wetter sowie optional den Gruppenchat.
class TravelEventDetailScreen extends StatefulWidget {
  final String id;

  const TravelEventDetailScreen({super.key, required this.id});

  @override
  State<TravelEventDetailScreen> createState() =>
      _TravelEventDetailScreenState();
}

class _TravelEventDetailScreenState extends State<TravelEventDetailScreen>
    with TickerProviderStateMixin {
  TravelService get _service => AppScope.of(context).travel;

  TravelEvent? _event;
  List<TravelEventTicket> _tickets = [];
  bool _loading = true;
  bool _hasLoaded = false;
  bool _changed = false;
  String? _error;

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

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  void _syncTabController(bool hasChat) {
    if (!hasChat) {
      _tabController?.dispose();
      _tabController = null;
      _currentTabIndex = 0;
      return;
    }
    if (_tabController != null && _tabController!.length == 2) return;
    _tabController?.dispose();
    _tabController = TabController(length: 2, vsync: this);
    _currentTabIndex = 0;
    _tabController!.addListener(() {
      if (!mounted) return;
      if (_currentTabIndex != _tabController!.index) {
        setState(() => _currentTabIndex = _tabController!.index);
      }
    });
  }

  /// Markiert ungelesene Event-Benachrichtigungen als gelesen: bei einem
  /// Reise-Event über die Trip-Relation, sonst über die Event-Relation.
  Future<void> _markRead(TravelEvent event) async {
    try {
      final scope = AppScope.of(context);
      final ids = event.trip != null
          ? scope.notification.unreadIdsForTrip(event.trip!)
          : scope.notification.unreadIdsForStandaloneEvent(event.id);
      if (ids.isEmpty) return;
      await scope.notification.markRead(
        ids,
        token: await scope.auth.getAccessToken(),
      );
    } catch (e, st) {
      developer.log('markRead failed', error: e, stackTrace: st);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.getEventUnified(widget.id),
        _service.getEventTickets(widget.id),
      ]);
      if (!mounted) return;
      final event = results[0] as TravelEvent;
      _syncTabController(event.conversationId != null);
      setState(() {
        _event = event;
        _tickets = results[1] as List<TravelEventTicket>;
        _loading = false;
      });
      unawaited(_markRead(event));
    } on ApiException catch (e) {
      developer.log('Failed to load event', error: e);
      if (!mounted) return;
      setState(() {
        _error = travelErrorMessage(e);
        _loading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load event', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  void _navigateBack() {
    if (context.canPop()) {
      context.pop(_changed);
    } else {
      final trip = _event?.trip;
      context.go(trip != null ? '/reisen/$trip' : '/reisen');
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
            title: _event?.name ?? 'Event',
            actions: [
              if (_event != null && _event!.canEdit)
                DesignIconButton(
                  icon: Icons.more_vert_rounded,
                  semanticLabel: 'Weitere Optionen',
                  tooltip: 'Weitere Optionen',
                  onPressed: _openMenu,
                ),
              if (_event != null)
                DesignIconButton(
                  icon: Icons.flag_rounded,
                  semanticLabel: 'Event melden',
                  tooltip: 'Event melden',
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
                  'Fehler beim Laden des Events',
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

    final event = _event!;
    final hasCoords = event.latitude != null && event.longitude != null;
    final hasUrl = event.url != null && event.url!.isNotEmpty;
    final hasFab = event.hastickets == '1';

    return DesignRefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceSm,
          tokens.spaceLg,
          hasFab ? tokens.spaceXxl * 3 : tokens.spaceXl,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (resolveImageProvider(event.image) != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(tokens.radiusLg),
                    child: AspectRatio(
                      aspectRatio: 3.5 / 1,
                      child: Image(
                        image: resolveImageProvider(event.image)!,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  SizedBox(height: tokens.spaceLg),
                ],
                if (event.description != null &&
                    event.description!.isNotEmpty) ...[
                  DesignText(
                    event.description!,
                    style: DesignTextStyle.body,
                    color: tokens.textHigh,
                  ),
                  SizedBox(height: tokens.spaceLg),
                ],
                if (event.allDay)
                  _EventInfoRow(
                    icon: Icons.schedule_rounded,
                    text: formatDayRange(event.startDate, event.endDate),
                  )
                else ...[
                  if (event.startAt != null)
                    _EventInfoRow(
                      icon: Icons.schedule_rounded,
                      text: formatDateTimeInZone(
                        event.startAt!,
                        event.timezone,
                      ),
                    ),
                  if (event.endAt != null) ...[
                    SizedBox(height: tokens.spaceXs),
                    _EventInfoRow(
                      icon: Icons.schedule_rounded,
                      text:
                          'bis ${formatDateTimeInZone(event.endAt!, event.timezone)}',
                    ),
                  ],
                  SizedBox(height: tokens.spaceXs),
                  _EventInfoRow(
                    icon: Icons.public_rounded,
                    text: event.timezone,
                  ),
                ],
                if (event.organizer != null && event.organizer!.isNotEmpty) ...[
                  SizedBox(height: tokens.spaceXs),
                  _EventInfoRow(
                    icon: Icons.person_rounded,
                    text: event.organizer!,
                  ),
                ],
                if (event.address != null && event.address!.isNotEmpty) ...[
                  SizedBox(height: tokens.spaceXs),
                  _EventInfoRow(
                    icon: Icons.location_on_rounded,
                    text: event.address!,
                  ),
                ],
                if (hasUrl) ...[
                  SizedBox(height: tokens.spaceXs),
                  PressScale(
                    onTap: () => launchExternalUrl(event.url!),
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                    semanticLabel: 'Link öffnen: ${event.url}',
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.link_rounded,
                            size: 18,
                            color: tokens.primary,
                          ),
                          SizedBox(width: tokens.spaceSm),
                          Expanded(
                            child: DesignText(
                              event.url!,
                              style: DesignTextStyle.body,
                              color: tokens.primary,
                              linkify: false,
                            ),
                          ),
                          SizedBox(width: tokens.spaceXs),
                          Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                            color: tokens.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (event.hastickets == '1' || _tickets.isNotEmpty) ...[
                  SizedBox(height: tokens.spaceXl),
                  DesignText(
                    'Tickets',
                    style: DesignTextStyle.subtitle,
                    color: tokens.textHigh,
                  ),
                  SizedBox(height: tokens.spaceSm),
                  if (event.hastickets == '1' &&
                      ((event.ticket != null && event.ticket!.isNotEmpty) ||
                          (event.ticketUrl != null &&
                              event.ticketUrl!.isNotEmpty))) ...[
                    TravelTicketInfoCard(
                      ticket: event.ticket,
                      ticketUrl: event.ticketUrl,
                    ),
                    if (_tickets.isNotEmpty) SizedBox(height: tokens.spaceMd),
                  ],
                  for (final (index, t) in _tickets.indexed) ...[
                    if (index > 0) SizedBox(height: tokens.spaceMd),
                    TravelTicketCard(
                      ticket: t,
                      fallbackLabel: t.type == 'event'
                          ? 'Event-Ticket'
                          : t.type == 'user'
                          ? 'Mein Ticket'
                          : 'Ticket',
                      onDelete: _deleteTicket,
                    ),
                  ],
                ],
                if (event.participants.isNotEmpty) ...[
                  SizedBox(height: tokens.spaceXl),
                  DesignText(
                    'Teilnehmer (${event.participants.length})',
                    style: DesignTextStyle.subtitle,
                    color: tokens.textHigh,
                  ),
                  SizedBox(height: tokens.spaceSm),
                  Wrap(
                    spacing: tokens.spaceSm,
                    runSpacing: tokens.spaceSm,
                    children: event.participants.map((p) {
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DesignAvatar(
                            imageUrl: p.image,
                            name: p.displayName,
                            size: 32,
                          ),
                          SizedBox(width: tokens.spaceXs),
                          DesignText(
                            p.displayName,
                            style: DesignTextStyle.label,
                            color: tokens.textHigh,
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ],
                if (hasCoords) ...[
                  SizedBox(height: tokens.spaceLg),
                  Stack(
                    children: [
                      DesignMapCard(
                        center: LatLng(event.latitude!, event.longitude!),
                        initialZoom: 14,
                        markers: [
                          designMapMarker(
                            point: LatLng(event.latitude!, event.longitude!),
                            icon: Icons.location_on_rounded,
                            color: tokens.danger,
                          ),
                        ],
                        height: 180,
                        interactive: true,
                      ),
                      OpenInMapButton(
                        target: MapTarget(
                          latitude: event.latitude!,
                          longitude: event.longitude!,
                          osmId: event.osmId,
                          label: event.name,
                        ),
                      ),
                    ],
                  ),
                ],
                if (event.citySlug != null ||
                    (event.latitude != null && event.longitude != null)) ...[
                  SizedBox(height: tokens.spaceLg),
                  WeatherSummaryCard(
                    citySlug: event.citySlug,
                    lat: event.latitude,
                    lon: event.longitude,
                    locationName: event.name,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _addTicket() async {
    final result = await showTicketFormSheet(
      context: context,
      service: _service,
      eventId: widget.id,
    );
    if (result == true && mounted) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _deleteTicket(TravelEventTicket ticket) async {
    final deleted = await deleteUserTicketFlow(
      context: context,
      service: _service,
      ticket: ticket,
    );
    if (deleted && mounted) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _report() async {
    final event = _event;
    if (event == null) return;
    await showModerationRequestSheet(
      context,
      objectType: ModerationObjectType.travelEvent,
      objectId: event.id,
      objectName: event.name,
      isOwn: event.canEdit,
    );
  }

  bool get _isStandalone => _event?.trip == null;

  void _openMenu() {
    final event = _event;
    if (event == null) return;
    final tokens = DesignTheme.of(context);
    final tilePadding = EdgeInsets.symmetric(vertical: tokens.spaceSm);
    showDesignSheet<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            event.name,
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
              final route = _isStandalone
                  ? '/reisen/einzelevent/${event.id}/bearbeiten'
                  : '/reisen/${event.trip}/events/${event.id}/bearbeiten';
              final changed = await context.push<bool>(route);
              if (changed == true && mounted) {
                _changed = true;
                await _load();
              }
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
            leading: Icon(
              Icons.swap_horiz_rounded,
              color: tokens.primary,
              size: 20,
            ),
            title: _isStandalone ? 'An Reise anhängen' : 'Von Reise lösen',
            onTap: () {
              Navigator.of(context).pop();
              _convert();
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
    final eventId = widget.id;
    final event = _event;
    if (event == null) return;
    final standalone = event.trip == null;
    final tripId = event.trip;

    await showManageParticipantsSheet(
      context: context,
      title: 'Teilnehmer',
      roleLabel: standalone ? 'Veranstalter' : 'Reiseleiter',
      load: () async {
        final loaded = await _service.getEventUnified(eventId);
        return loaded.participants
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
      add: (userId) => standalone || tripId == null
          ? _service.addStandaloneEventParticipant(eventId, userId)
          : _service.addTripEventParticipant(tripId, eventId, userId),
      remove: (userId) => standalone || tripId == null
          ? _service.removeStandaloneEventParticipant(eventId, userId)
          : _service.removeTripEventParticipant(tripId, eventId, userId),
      setRole: standalone
          ? (userId, role) => _service.setStandaloneEventParticipantRole(
              eventId,
              userId,
              role,
            )
          : null,
      loadCandidates: standalone || tripId == null
          ? null
          : () async {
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
    );
    if (mounted) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _convert() async {
    final event = _event;
    if (event == null) return;

    if (_isStandalone) {
      TravelTripListResponse trips;
      try {
        trips = await _service.list(limit: 100);
      } on ApiException catch (e) {
        if (mounted) showDesignToast(context, travelErrorMessage(e));
        return;
      } catch (e, st) {
        developer.log(
          'Failed to load trips for conversion',
          error: e,
          stackTrace: st,
        );
        if (mounted) showDesignToast(context, describeApiError(e));
        return;
      }
      if (!mounted) return;
      final tripId = await _pickTrip(trips.data);
      if (tripId == null || !mounted) return;
      await _runConversion(
        () => _service.attachStandaloneEvent(event.id, tripId),
      );
    } else {
      await _runConversion(
        () => _service.detachTripEvent(event.trip!, event.id),
      );
    }
  }

  Future<void> _runConversion(Future<TravelEvent> Function() action) async {
    try {
      await action();
      _changed = true;
      if (mounted) await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      showDesignToast(context, travelErrorMessage(e));
    } catch (e, st) {
      developer.log('Conversion failed', error: e, stackTrace: st);
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    }
  }

  Future<String?> _pickTrip(List<TravelTrip> trips) async {
    final tokens = DesignTheme.of(context);
    return showDesignSheet<String>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            'Reise auswählen',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          if (trips.isEmpty)
            DesignText(
              'Du bist noch keiner Reise zugeordnet.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
              linkify: false,
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: trips.length,
                itemBuilder: (context, index) {
                  final trip = trips[index];
                  return DesignListTile(
                    padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                    leading: Icon(
                      Icons.flight_rounded,
                      color: tokens.textHigh,
                      size: 20,
                    ),
                    title: trip.name,
                    onTap: () => Navigator.pop(context, trip.id),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: 'Event löschen?',
      message: 'Das Event und zugehörige Tickets werden dauerhaft gelöscht.',
      cancelLabel: 'Abbrechen',
      confirmLabel: 'Löschen',
    );
    if (confirmed != true || !mounted) return;
    final event = _event;
    if (event == null) return;
    try {
      if (_isStandalone) {
        await _service.deleteStandaloneEvent(event.id);
      } else {
        await _service.deleteTripEvent(event.trip!, event.id);
      }
      if (!mounted) return;
      if (_isStandalone) {
        context.go('/reisen');
      } else if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('/reisen/${event.trip}');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      showDesignToast(context, travelErrorMessage(e));
    } catch (e, st) {
      developer.log('Failed to delete event', error: e, stackTrace: st);
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    }
  }

  Widget _buildBodyWithFab() {
    if (_loading || _error != null || _event == null) return _buildBody();
    final tokens = DesignTheme.of(context);
    final event = _event!;
    final tabController = _tabController;

    if (event.conversationId != null && tabController != null) {
      final showFab = _currentTabIndex == 0 && event.hastickets == '1';
      return Column(
        children: [
          DesignTabBar(
            index: _currentTabIndex,
            onChanged: (i) => tabController.animateTo(i),
            items: const <DesignTabBarItem>[
              DesignTabBarItem(
                icon: Icons.info_outline_rounded,
                label: 'Übersicht',
              ),
              DesignTabBarItem(
                icon: Icons.chat_bubble_outline_rounded,
                label: 'Chat',
              ),
            ],
          ),
          Expanded(
            child: Stack(
              children: [
                TabBarView(
                  controller: tabController,
                  children: [
                    _buildBody(),
                    ConversationBody(conversationId: event.conversationId!),
                  ],
                ),
                if (showFab)
                  Positioned(
                    right: tokens.spaceLg,
                    bottom: tokens.spaceLg,
                    child: DesignFab(
                      icon: Icons.qr_code_scanner_rounded,
                      onPressed: _addTicket,
                      tooltip: 'Ticket hinzufügen',
                      semanticLabel: 'Ticket hinzufügen',
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    }

    return Stack(
      children: [
        _buildBody(),
        if (event.hastickets == '1')
          Positioned(
            right: tokens.spaceLg,
            bottom: tokens.spaceLg,
            child: DesignFab(
              icon: Icons.qr_code_scanner_rounded,
              onPressed: _addTicket,
              tooltip: 'Ticket hinzufügen',
              semanticLabel: 'Ticket hinzufügen',
            ),
          ),
      ],
    );
  }
}

class _EventInfoRow extends StatelessWidget {
  const _EventInfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: tokens.textLow),
        SizedBox(width: tokens.spaceSm),
        Expanded(
          child: DesignText(
            text,
            style: DesignTextStyle.body,
            color: tokens.textHigh,
            linkify: false,
          ),
        ),
      ],
    );
  }
}
