import 'dart:developer' as developer;

import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/widgets/async_section.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_map_card.dart';
import '../../../design/widgets/composite/design_map_marker.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/composite/design_user_card.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../subscription/models/subscription_models.dart';
import '../../subscription/screens/subscription_detail_screen.dart';
import '../../subscription/widgets/subscription_card.dart';
import '../../weather/widgets/weather_card.dart';
import '../models/pt_models.dart';
import '../models/travel_models.dart';
import '../services/trip_data_controller.dart';
import '../travel_error_messages.dart';
import 'accommodation_picker_sheet.dart';
import 'pt_journey_card.dart';
import 'ticket_delete_flow.dart';
import 'travel_ticket_widgets.dart';

const double _travelContentMaxWidth = 960;

/// Overview tab: loads accommodations and participants independently, so a
/// failure in one only replaces that part with an inline error.
class TripOverviewSection extends StatelessWidget {
  final TravelTrip trip;
  final TripDataController controller;
  final String? currentUserId;
  final Future<void> Function()? onRefresh;
  final VoidCallback? onSelectMapTab;
  final VoidCallback? onSelectPtTab;

  const TripOverviewSection({
    super.key,
    required this.trip,
    required this.controller,
    this.currentUserId,
    this.onRefresh,
    this.onSelectMapTab,
    this.onSelectPtTab,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final scroll = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceSm,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _travelContentMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (trip.description != null && trip.description!.isNotEmpty) ...[
                DesignText(
                  trip.description!,
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                ),
                SizedBox(height: tokens.spaceSm),
              ],
              DesignText(
                trip.allDay
                    ? formatDayRange(trip.startDate, trip.endDate)
                    : formatInstantRangeInZone(
                        trip.startAt,
                        trip.endAt,
                        trip.timezone,
                      ),
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
              if (!trip.allDay) ...[
                SizedBox(height: tokens.spaceXs),
                Row(
                  children: [
                    Icon(Icons.public_rounded, size: 16, color: tokens.textLow),
                    SizedBox(width: tokens.spaceXs),
                    Expanded(
                      child: DesignText(
                        trip.timezone,
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                    ),
                  ],
                ),
              ],
              SizedBox(height: tokens.spaceLg),
              AsyncSection<List<TravelAccommodation>>(
                future: controller.accommodations,
                keepAlive: true,
                skeleton: const _AccommodationsSkeleton(),
                builder: (context, accommodations) {
                  final myAccommodation =
                      accommodations.isNotEmpty && currentUserId != null
                      ? accommodations.firstWhere(
                          (a) => a.users.any((u) => u.id == currentUserId),
                          orElse: () => accommodations.first,
                        )
                      : null;
                  final hasWeatherLocation =
                      myAccommodation != null &&
                      ((myAccommodation.citySlug != null &&
                              myAccommodation.citySlug!.isNotEmpty) ||
                          (myAccommodation.latitude != null &&
                              myAccommodation.longitude != null));
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (accommodations.isNotEmpty) ...[
                        TripAccommodationMap(
                          accommodations: accommodations,
                          currentUserId: currentUserId,
                          onTap: onSelectMapTab,
                        ),
                        if (hasWeatherLocation) ...[
                          SizedBox(height: tokens.spaceLg),
                          WeatherSummaryCard(
                            citySlug: myAccommodation.citySlug,
                            lat: myAccommodation.latitude,
                            lon: myAccommodation.longitude,
                            locationName: myAccommodation.name,
                          ),
                        ],
                        SizedBox(height: tokens.spaceLg),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: DesignText(
                              'Unterkünfte',
                              style: DesignTextStyle.subtitle,
                              color: tokens.textHigh,
                            ),
                          ),
                          DesignIconButton(
                            icon: Icons.add_rounded,
                            tooltip: 'Unterkunft hinzufügen',
                            semanticLabel: 'Unterkunft hinzufügen',
                            onPressed: () => _addAccommodation(context),
                          ),
                        ],
                      ),
                      if (accommodations.isEmpty) ...[
                        SizedBox(height: tokens.spaceSm),
                        DesignText(
                          'Noch keine Unterkünfte hinterlegt.',
                          style: DesignTextStyle.body,
                          color: tokens.textLow,
                          linkify: false,
                        ),
                      ] else ...[
                        if (currentUserId != null) ...[
                          SizedBox(height: tokens.spaceMd),
                          _MyAccommodationTile(
                            accommodations: accommodations,
                            currentUserId: currentUserId!,
                            tripId: trip.id,
                            onChanged: controller.refresh,
                          ),
                        ],
                        SizedBox(height: tokens.spaceMd),
                        for (final (index, a) in accommodations.indexed) ...[
                          if (index > 0) SizedBox(height: tokens.spaceMd),
                          TripAccommodationCard(
                            accommodation: a,
                            isMine:
                                currentUserId != null &&
                                a.users.any((u) => u.id == currentUserId),
                            tripId: trip.id,
                            canEdit: trip.canEdit,
                            onChanged: controller.refresh,
                          ),
                        ],
                      ],
                    ],
                  );
                },
              ),
              AsyncSection<List<PtSavedJourney>>(
                future: controller.ptJourneys,
                keepAlive: true,
                skeleton: const SizedBox.shrink(),
                builder: (context, journeys) {
                  if (journeys.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: EdgeInsets.only(top: tokens.spaceXl),
                    child: _TripPtOverviewHint(
                      journeys: journeys,
                      currentUserId: currentUserId,
                      onTap: onSelectPtTab,
                    ),
                  );
                },
              ),
              AsyncSection<List<TravelParticipant>>(
                future: controller.participants,
                keepAlive: true,
                skeleton: const _ParticipantsSkeleton(),
                builder: (context, participants) {
                  if (participants.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: tokens.spaceXl),
                      DesignText(
                        'Teilnehmer',
                        style: DesignTextStyle.subtitle,
                        color: tokens.textHigh,
                      ),
                      SizedBox(height: tokens.spaceSm),
                      for (final (index, p) in participants.indexed) ...[
                        if (index > 0) SizedBox(height: tokens.spaceSm),
                        DesignUserCard(
                          name: p.displayName,
                          imageUrl: p.image,
                          compact: true,
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (onRefresh == null) return scroll;
    return DesignRefreshIndicator(onRefresh: onRefresh!, child: scroll);
  }

  Future<void> _addAccommodation(BuildContext context) async {
    final changed = await context.push<bool>(
      '/reisen/${trip.id}/unterkunft/neu',
    );
    if (changed == true) controller.refresh();
  }
}

/// Zeigt die eigene Unterkunft und erlaubt jedem Teilnehmer, sich selbst
/// eine Unterkunft der Reise zuzuweisen (oder die Zuordnung aufzuheben).
class _MyAccommodationTile extends StatelessWidget {
  final List<TravelAccommodation> accommodations;
  final String currentUserId;
  final String tripId;
  final VoidCallback? onChanged;

  const _MyAccommodationTile({
    required this.accommodations,
    required this.currentUserId,
    required this.tripId,
    this.onChanged,
  });

  TravelAccommodation? get _mine {
    for (final a in accommodations) {
      if (a.users.any((u) => u.id == currentUserId)) return a;
    }
    return null;
  }

  Future<void> _pick(BuildContext context) async {
    final mine = _mine;
    final chosen = await showAccommodationPicker(
      context,
      options: accommodations,
      selectedId: mine?.id,
      allowNone: true,
      title: 'Meine Unterkunft',
    );
    if (chosen == null || !context.mounted) return;
    try {
      await AppScope.of(context).travel.assignParticipantAccommodation(
        tripId,
        currentUserId,
        accommodationId: chosen.isEmpty ? null : chosen,
      );
      onChanged?.call();
    } on ApiException catch (e) {
      if (!context.mounted) return;
      showDesignToast(context, travelErrorMessage(e));
    } catch (e, st) {
      developer.log('Failed to assign accommodation', error: e, stackTrace: st);
      if (!context.mounted) return;
      showDesignToast(context, 'Aktion fehlgeschlagen.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final mine = _mine;
    return DesignCard(
      margin: EdgeInsets.zero,
      onTap: () => _pick(context),
      padding: EdgeInsets.all(tokens.spaceMd),
      semanticLabel: mine != null
          ? 'Meine Unterkunft: ${mine.name} ändern'
          : 'Mir eine Unterkunft zuweisen',
      child: Row(
        children: [
          Icon(
            Icons.hotel_rounded,
            color: mine != null ? tokens.primary : tokens.textLow,
            size: 20,
          ),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: DesignText(
              mine != null
                  ? 'Meine Unterkunft: ${mine.name}'
                  : 'Mir eine Unterkunft zuweisen',
              style: DesignTextStyle.body,
              color: mine != null ? tokens.textHigh : tokens.textLow,
              linkify: false,
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: tokens.textLow, size: 20),
        ],
      ),
    );
  }
}

/// Statische Karten-Vorschau der Reise-Unterkünfte im Übersichts-Tab.
class TripAccommodationMap extends StatelessWidget {
  final List<TravelAccommodation> accommodations;
  final String? currentUserId;
  final VoidCallback? onTap;

  const TripAccommodationMap({
    super.key,
    required this.accommodations,
    this.currentUserId,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final coords = accommodations
        .where((a) => a.latitude != null && a.longitude != null)
        .toList();

    if (coords.isEmpty) {
      return const DesignMapCard(
        height: 200,
        emptyMessage: 'Keine Koordinaten verfügbar',
      );
    }

    final first = coords.first;
    final center = LatLng(first.latitude!, first.longitude!);

    final markers = coords.map((a) {
      final isMine =
          currentUserId != null && a.users.any((u) => u.id == currentUserId);
      return designMapMarker(
        point: LatLng(a.latitude!, a.longitude!),
        icon: Icons.location_on_rounded,
        color: isMine ? tokens.primary : tokens.danger,
      );
    }).toList();

    return DesignMapCard(
      center: center,
      initialZoom: 13,
      markers: markers,
      height: 200,
      interactive: false,
      onTap: onTap,
    );
  }
}

/// Einzelne Unterkunfts-Karte in der Reise-Übersicht.
class TripAccommodationCard extends StatelessWidget {
  final TravelAccommodation accommodation;
  final bool isMine;
  final String? tripId;
  final bool canEdit;
  final VoidCallback? onChanged;

  const TripAccommodationCard({
    super.key,
    required this.accommodation,
    required this.isMine,
    this.tripId,
    this.canEdit = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      onTap: tripId != null
          ? () async {
              final changed = await context.push<bool>(
                '/reisen/$tripId/unterkunft/${accommodation.id}',
                extra: canEdit,
              );
              if (changed == true) onChanged?.call();
            }
          : null,
      margin: EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                accommodation.ishotel == 1
                    ? Icons.hotel_rounded
                    : Icons.home_rounded,
                color: isMine ? tokens.primary : tokens.textHigh,
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  accommodation.name,
                  style: DesignTextStyle.body,
                  color: isMine ? tokens.primary : tokens.textHigh,
                  linkify: false,
                ),
              ),
              if (isMine) ...[
                SizedBox(width: tokens.spaceXs),
                const DesignBadge(label: 'Meine'),
              ],
            ],
          ),
          if (accommodation.address != null &&
              accommodation.address!.isNotEmpty) ...[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              accommodation.address!,
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          if (accommodation.users.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: accommodation.users.map((u) {
                return DesignAvatar(
                  imageUrl: u.image,
                  name: u.displayName,
                  size: 28,
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

/// Events-Tab einer Reise, gruppiert nach Aktuell / Kommend / Vergangen.
class TripEventsTab extends StatelessWidget {
  final List<TravelEvent> events;
  final String? currentUserId;
  final Future<void> Function()? onRefresh;
  final VoidCallback? onChanged;

  const TripEventsTab({
    super.key,
    required this.events,
    this.currentUserId,
    this.onRefresh,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (events.isEmpty) {
      final empty = SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(tokens.spaceXl),
        child: Center(
          child: DesignText(
            'Keine Events für diese Reise',
            style: DesignTextStyle.body,
            color: tokens.textLow,
            linkify: false,
          ),
        ),
      );
      return onRefresh == null
          ? empty
          : DesignRefreshIndicator(onRefresh: onRefresh!, child: empty);
    }

    final now = DateTime.now();
    final current = <TravelEvent>[];
    final future = <TravelEvent>[];
    final past = <TravelEvent>[];

    for (final e in events) {
      if (!e.startInstant.isAfter(now) && !e.endInstant.isBefore(now)) {
        current.add(e);
      } else if (e.startInstant.isAfter(now)) {
        future.add(e);
      } else {
        past.add(e);
      }
    }

    current.sort((a, b) => a.startInstant.compareTo(b.startInstant));
    future.sort((a, b) => a.startInstant.compareTo(b.startInstant));
    past.sort((a, b) => b.endInstant.compareTo(a.endInstant));

    final scroll = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceSm,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _travelContentMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (current.isNotEmpty)
                _EventGroup(
                  title: 'Aktuelle Events',
                  items: current,
                  currentUserId: currentUserId,
                  onChanged: onChanged,
                ),
              if (future.isNotEmpty)
                _EventGroup(
                  title: 'Kommende Events',
                  items: future,
                  currentUserId: currentUserId,
                  onChanged: onChanged,
                ),
              if (past.isNotEmpty)
                _EventGroup(
                  title: 'Vergangene Events',
                  items: past,
                  currentUserId: currentUserId,
                  onChanged: onChanged,
                ),
            ],
          ),
        ),
      ),
    );
    if (onRefresh == null) return scroll;
    return DesignRefreshIndicator(onRefresh: onRefresh!, child: scroll);
  }
}

class _EventGroup extends StatelessWidget {
  const _EventGroup({
    required this.title,
    required this.items,
    required this.currentUserId,
    required this.onChanged,
  });

  final String title;
  final List<TravelEvent> items;
  final String? currentUserId;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: tokens.spaceLg, bottom: tokens.spaceSm),
          child: DesignText(
            title,
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
        ),
        for (final (index, e) in items.indexed) ...[
          if (index > 0) SizedBox(height: tokens.spaceMd),
          TripEventCard(
            event: e,
            currentUserId: currentUserId,
            onChanged: onChanged,
          ),
        ],
      ],
    );
  }
}

/// Einzelne Event-Karte im Events-Tab einer Reise.
class TripEventCard extends StatelessWidget {
  final TravelEvent event;
  final String? currentUserId;
  final VoidCallback? onChanged;

  const TripEventCard({
    super.key,
    required this.event,
    this.currentUserId,
    this.onChanged,
  });

  bool get _isParticipating =>
      currentUserId != null &&
      event.participants.any((p) => p.id == currentUserId);

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final participating = _isParticipating;
    final route = event.trip != null
        ? '/reisen/${event.trip}/events/${event.id}'
        : '/reisen/einzelevent/${event.id}';

    return DesignCard(
      onTap: () async {
        final changed = await context.push<bool>(route);
        if (changed == true) onChanged?.call();
      },
      margin: EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.event_rounded,
                color: participating ? tokens.primary : tokens.textLow,
                size: 20,
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  event.name,
                  style: DesignTextStyle.body,
                  color: participating ? tokens.textHigh : tokens.textLow,
                  linkify: false,
                ),
              ),
              if (!participating) ...[
                SizedBox(width: tokens.spaceXs),
                const DesignBadge(label: 'Nicht dabei'),
              ],
              if (event.hastickets == '1')
                Padding(
                  padding: EdgeInsets.only(left: tokens.spaceXs),
                  child: Icon(
                    Icons.confirmation_number_rounded,
                    size: 16,
                    color: tokens.warning,
                  ),
                ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            event.allDay
                ? formatDayRange(event.startDate, event.endDate)
                : formatInstantRangeInZone(
                    event.startAt,
                    event.endAt,
                    event.timezone,
                  ),
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          if (event.address != null && event.address!.isNotEmpty) ...[
            SizedBox(height: tokens.spaceXs),
            Row(
              children: [
                Icon(
                  Icons.location_on_rounded,
                  size: 16,
                  color: tokens.textLow,
                ),
                SizedBox(width: tokens.spaceXs),
                Expanded(
                  child: DesignText(
                    event.address!,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ),
              ],
            ),
          ],
          if (event.participants.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: event.participants.map((p) {
                return DesignAvatar(
                  imageUrl: p.image,
                  name: p.displayName,
                  size: 24,
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tickets-Tab einer Reise mit Gruppen-, Event- und persönlichen Tickets.
class TripTicketsTab extends StatelessWidget {
  final List<TravelEventTicket> tickets;
  final List<TravelEvent> events;
  final String? ticket;
  final String? ticketUrl;
  final bool hasFab;
  final Future<void> Function()? onRefresh;
  final Future<void> Function(TravelEventTicket ticket)? onDelete;

  const TripTicketsTab({
    super.key,
    required this.tickets,
    required this.events,
    this.ticket,
    this.ticketUrl,
    this.hasFab = false,
    this.onRefresh,
    this.onDelete,
  });

  String _eventName(String eventId) {
    final idx = events.indexWhere((e) => e.id == eventId);
    return idx >= 0 ? events[idx].name : eventId;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    final hasTicketInfo =
        (ticket != null && ticket!.isNotEmpty) ||
        (ticketUrl != null && ticketUrl!.isNotEmpty);

    if (tickets.isEmpty && !hasTicketInfo) {
      final empty = SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(tokens.spaceXl),
        child: Center(
          child: DesignText(
            'Keine Tickets verfügbar',
            style: DesignTextStyle.body,
            color: tokens.textLow,
            linkify: false,
          ),
        ),
      );
      return onRefresh == null
          ? empty
          : DesignRefreshIndicator(onRefresh: onRefresh!, child: empty);
    }

    final tripTickets = tickets.where((t) => t.type == 'trip').toList();
    final eventTickets = tickets.where((t) => t.type == 'event').toList();
    final userTickets = tickets.where((t) => t.type == 'user').toList();

    final scroll = SingleChildScrollView(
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
          constraints: const BoxConstraints(maxWidth: _travelContentMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (tripTickets.isNotEmpty) ...[
                DesignText(
                  'Reise-Tickets',
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                ),
                SizedBox(height: tokens.spaceSm),
                for (final (index, t) in tripTickets.indexed) ...[
                  if (index > 0) SizedBox(height: tokens.spaceMd),
                  TravelTicketCard(
                    ticket: t,
                    fallbackLabel: 'Reise-Ticket',
                    onDelete: onDelete,
                  ),
                ],
                SizedBox(height: tokens.spaceLg),
              ],
              if (eventTickets.isNotEmpty) ...[
                DesignText(
                  'Event-Tickets',
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                ),
                SizedBox(height: tokens.spaceSm),
                for (final (index, t) in eventTickets.indexed) ...[
                  if (index > 0) SizedBox(height: tokens.spaceMd),
                  TravelTicketCard(
                    ticket: t,
                    fallbackLabel: 'Event: ${_eventName(t.event ?? '')}',
                    onDelete: onDelete,
                  ),
                ],
                SizedBox(height: tokens.spaceLg),
              ],
              if (hasTicketInfo) ...[
                TravelTicketInfoCard(ticket: ticket, ticketUrl: ticketUrl),
                SizedBox(height: tokens.spaceLg),
              ],
              if (userTickets.isNotEmpty) ...[
                DesignText(
                  'Meine Tickets',
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                ),
                SizedBox(height: tokens.spaceSm),
                for (final (index, t) in userTickets.indexed) ...[
                  if (index > 0) SizedBox(height: tokens.spaceMd),
                  TravelTicketCard(
                    ticket: t,
                    fallbackLabel: 'Mein Ticket',
                    onDelete: onDelete,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
    if (onRefresh == null) return scroll;
    return DesignRefreshIndicator(onRefresh: onRefresh!, child: scroll);
  }
}

/// Interaktive Kartenansicht aller Unterkünfte und Events einer Reise.
class TripMapTab extends StatelessWidget {
  final List<TravelAccommodation> accommodations;
  final List<TravelEvent> events;
  final String? currentUserId;
  final String tripId;
  final bool canEdit;
  final VoidCallback? onChanged;

  const TripMapTab({
    super.key,
    required this.accommodations,
    required this.events,
    this.currentUserId,
    required this.tripId,
    this.canEdit = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final markers = <Marker>[];

    for (final a in accommodations) {
      if (a.latitude == null || a.longitude == null) continue;
      final isMine =
          currentUserId != null && a.users.any((u) => u.id == currentUserId);
      markers.add(
        designMapMarker(
          point: LatLng(a.latitude!, a.longitude!),
          icon: Icons.hotel_rounded,
          color: isMine ? tokens.primary : tokens.success,
          onTap: () async {
            final changed = await context.push<bool>(
              '/reisen/$tripId/unterkunft/${a.id}',
              extra: canEdit,
            );
            if (changed == true) onChanged?.call();
          },
        ),
      );
    }

    for (final e in events) {
      if (e.latitude == null || e.longitude == null) continue;
      markers.add(
        designMapMarker(
          point: LatLng(e.latitude!, e.longitude!),
          icon: Icons.event_rounded,
          color: tokens.warning,
          onTap: () async {
            final changed = await context.push<bool>(
              '/reisen/$tripId/events/${e.id}',
            );
            if (changed == true) onChanged?.call();
          },
        ),
      );
    }

    if (markers.isEmpty) {
      return Center(
        child: DesignText(
          'Keine Orte mit Koordinaten verfügbar',
          style: DesignTextStyle.body,
          color: tokens.textLow,
          linkify: false,
        ),
      );
    }

    final first = markers.first.point;

    return DesignMapCard(
      center: first,
      initialZoom: 12,
      markers: markers,
      margin: EdgeInsets.all(tokens.spaceLg),
      interactive: true,
    );
  }
}

/// Events tab: loads the trip events on its own, so a failure only replaces
/// this tab with an inline error instead of breaking the whole screen.
class TripEventsSection extends StatelessWidget {
  final TripDataController controller;
  final String? currentUserId;
  final Future<void> Function()? onRefresh;
  final VoidCallback? onChanged;

  const TripEventsSection({
    super.key,
    required this.controller,
    this.currentUserId,
    this.onRefresh,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AsyncSection<List<TravelEvent>>(
      future: controller.events,
      keepAlive: true,
      skeleton: const _EventsSkeleton(),
      builder: (context, events) => TripEventsTab(
        events: events,
        currentUserId: currentUserId,
        onRefresh: onRefresh,
        onChanged: onChanged,
      ),
    );
  }
}

/// Tickets tab: loads trip and own event tickets on its own.
class TripTicketsSection extends StatelessWidget {
  final TripDataController controller;
  final String? ticket;
  final String? ticketUrl;
  final bool hasFab;
  final Future<void> Function()? onRefresh;

  const TripTicketsSection({
    super.key,
    required this.controller,
    this.ticket,
    this.ticketUrl,
    this.hasFab = false,
    this.onRefresh,
  });

  Future<void> _deleteTicket(
    BuildContext context,
    TravelEventTicket ticket,
  ) async {
    final deleted = await deleteUserTicketFlow(
      context: context,
      service: AppScope.of(context).travel,
      ticket: ticket,
    );
    if (deleted) controller.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return AsyncSection<
      ({List<TravelEventTicket> tickets, List<TravelEvent> events})
    >(
      future: controller.ticketSection,
      keepAlive: true,
      skeleton: const _TicketsSkeleton(),
      builder: (context, section) => TripTicketsTab(
        tickets: section.tickets,
        events: section.events,
        ticket: ticket,
        ticketUrl: ticketUrl,
        hasFab: hasFab,
        onRefresh: onRefresh,
        onDelete: (ticket) => _deleteTicket(context, ticket),
      ),
    );
  }
}

/// Payments tab: loads the trip subscriptions on its own. A malformed
/// subscription only surfaces here, never in the rest of the screen.
class TripPaymentsSection extends StatelessWidget {
  final TripDataController controller;
  final Future<void> Function()? onRefresh;

  const TripPaymentsSection({
    super.key,
    required this.controller,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return AsyncSection<List<Subscription>>(
      future: controller.subscriptions,
      keepAlive: true,
      skeleton: const _PaymentsSkeleton(),
      builder: (context, subscriptions) {
        final tokens = DesignTheme.of(context);
        if (subscriptions.isEmpty) {
          final empty = SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(tokens.spaceXl),
            child: Center(
              child: DesignText(
                'Keine Zahlungen verfügbar',
                style: DesignTextStyle.body,
                color: tokens.textLow,
                linkify: false,
              ),
            ),
          );
          return onRefresh == null
              ? empty
              : DesignRefreshIndicator(onRefresh: onRefresh!, child: empty);
        }

        final scroll = SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            tokens.spaceSm,
            tokens.spaceLg,
            tokens.spaceXl,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: _travelContentMaxWidth,
              ),
              child: Column(
                children: [
                  for (final (index, sub) in subscriptions.indexed) ...[
                    if (index > 0) SizedBox(height: tokens.spaceMd),
                    SubscriptionCard(
                      subscription: sub,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                SubscriptionDetailScreen(subscription: sub),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
        if (onRefresh == null) return scroll;
        return DesignRefreshIndicator(onRefresh: onRefresh!, child: scroll);
      },
    );
  }
}

/// Map tab: loads accommodations and events (shared, single fetch each) on
/// its own.
class TripMapSection extends StatelessWidget {
  final TripDataController controller;
  final String? currentUserId;
  final bool canEdit;
  final VoidCallback? onChanged;

  const TripMapSection({
    super.key,
    required this.controller,
    this.currentUserId,
    this.canEdit = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AsyncSection<
      ({List<TravelAccommodation> accommodations, List<TravelEvent> events})
    >(
      future: controller.mapSection,
      keepAlive: true,
      skeleton: const _MapSkeleton(),
      builder: (context, section) => TripMapTab(
        accommodations: section.accommodations,
        events: section.events,
        currentUserId: currentUserId,
        tripId: controller.tripId,
        canEdit: canEdit,
        onChanged: onChanged,
      ),
    );
  }
}

/// Rounded placeholder bar used by the section skeletons.
class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({this.height = 14, this.widthFactor = 1});

  final double height;
  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return FractionallySizedBox(
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: tokens.surfaceVariant.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(tokens.radiusSm),
        ),
      ),
    );
  }
}

/// Mirrors the accommodation section (map, headline, one card) so the layout
/// does not jump when the data arrives.
class _AccommodationsSkeleton extends StatelessWidget {
  const _AccommodationsSkeleton();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 200,
          decoration: BoxDecoration(
            color: tokens.surfaceVariant.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(tokens.radiusLg),
          ),
        ),
        SizedBox(height: tokens.spaceLg),
        const _SkeletonBar(widthFactor: 0.4),
        SizedBox(height: tokens.spaceSm),
        const _SkeletonBar(),
        SizedBox(height: tokens.spaceSm),
        const _SkeletonBar(widthFactor: 0.8),
      ],
    );
  }
}

/// Mirrors the payments list (three grid cards) so the layout does not jump
/// when the data arrives.
class _PaymentsSkeleton extends StatelessWidget {
  const _PaymentsSkeleton();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceSm,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: Column(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) SizedBox(height: tokens.spaceMd),
            DesignCard(
              margin: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _SkeletonBar(widthFactor: 0.5),
                  SizedBox(height: tokens.spaceSm),
                  const _SkeletonBar(widthFactor: 0.8),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Mirrors the participant list (avatar + name rows) so the layout does not
/// jump when the data arrives.
class _ParticipantsSkeleton extends StatelessWidget {
  const _ParticipantsSkeleton();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    Widget row() => Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: tokens.surfaceVariant.withValues(alpha: 0.8),
            shape: BoxShape.circle,
          ),
        ),
        SizedBox(width: tokens.spaceSm),
        const Flexible(child: _SkeletonBar(widthFactor: 0.5)),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: tokens.spaceXl),
        const _SkeletonBar(widthFactor: 0.35),
        SizedBox(height: tokens.spaceSm),
        row(),
        SizedBox(height: tokens.spaceSm),
        row(),
      ],
    );
  }
}

/// Mirrors the event list (two event cards) so the layout does not jump when
/// the data arrives.
class _EventsSkeleton extends StatelessWidget {
  const _EventsSkeleton();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    Widget card() => DesignCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const _SkeletonCircle(size: 20),
              SizedBox(width: tokens.spaceSm),
              const Expanded(child: _SkeletonBar(widthFactor: 0.6)),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          const _SkeletonBar(widthFactor: 0.5),
          SizedBox(height: tokens.spaceXs),
          const _SkeletonBar(widthFactor: 0.35),
          SizedBox(height: tokens.spaceSm),
          Row(
            children: [
              const _SkeletonCircle(size: 24),
              SizedBox(width: tokens.spaceXs),
              const _SkeletonCircle(size: 24),
            ],
          ),
        ],
      ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceSm,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: Column(
        children: [
          card(),
          SizedBox(height: tokens.spaceMd),
          card(),
        ],
      ),
    );
  }
}

/// Mirrors the ticket cards (title row plus QR/image block) so the layout
/// does not jump when the data arrives.
class _TicketsSkeleton extends StatelessWidget {
  const _TicketsSkeleton();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    Widget card() => DesignCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const _SkeletonCircle(size: 20),
              SizedBox(width: tokens.spaceSm),
              const Expanded(child: _SkeletonBar(widthFactor: 0.5)),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          const _SkeletonBar(height: 120),
        ],
      ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceSm,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: Column(
        children: [
          card(),
          SizedBox(height: tokens.spaceMd),
          card(),
        ],
      ),
    );
  }
}

/// Mirrors the map card (rounded box with screen-edge margin) so the layout
/// does not jump when the data arrives.
class _MapSkeleton extends StatelessWidget {
  const _MapSkeleton();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Container(
        height: 200,
        decoration: BoxDecoration(
          color: tokens.surfaceVariant.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(tokens.radiusLg),
        ),
      ),
    );
  }
}

/// Round placeholder circle used by the section skeletons.
class _SkeletonCircle extends StatelessWidget {
  const _SkeletonCircle({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tokens.surfaceVariant.withValues(alpha: 0.8),
        shape: BoxShape.circle,
      ),
    );
  }
}

/// Kompakter Hinweis auf angeheftete ÖPNV-Verbindungen in der Reise-Übersicht.
class _TripPtOverviewHint extends StatelessWidget {
  const _TripPtOverviewHint({
    required this.journeys,
    required this.currentUserId,
    this.onTap,
  });

  final List<PtSavedJourney> journeys;
  final String? currentUserId;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final tzName = AppScope.maybeOf(context)?.timeZones.effective;
    final next = _pickNextJourney();
    final depLabel = tzName != null
        ? formatDateTimeInZone(next.departureTime, tzName)
        : formatDateTime(next.departureTime);

    return DesignCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceMd),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tokens.surfaceVariant,
              borderRadius: BorderRadius.circular(tokens.radiusPill),
            ),
            child: Icon(
              ptModeIcon(next.primaryMode),
              color: tokens.primary,
              size: 20,
            ),
          ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: tokens.spaceSm,
                  runSpacing: tokens.spaceXs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DesignText(
                      'ÖPNV-Verbindungen',
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                      linkify: false,
                    ),
                    DesignBadge(
                      label: '${journeys.length}',
                      color: tokens.primary,
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  '${next.fromStationName} \u2192 ${next.toStationName}'
                  ' \u2022 $depLabel',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.only(left: tokens.spaceSm),
            child: Icon(Icons.chevron_right_rounded, color: tokens.textLow),
          ),
        ],
      ),
    );
  }

  PtSavedJourney _pickNextJourney() {
    final now = DateTime.now();
    final upcomingMine = journeys
        .where(
          (j) =>
              j.hasParticipant(currentUserId) && !j.arrivalTime.isBefore(now),
        )
        .toList();
    if (upcomingMine.isNotEmpty) return upcomingMine.first;

    final upcomingAny = journeys
        .where((j) => !j.arrivalTime.isBefore(now))
        .toList();
    if (upcomingAny.isNotEmpty) return upcomingAny.first;

    return journeys.first;
  }
}

/// ÖPNV-Tab innerhalb einer Reise: listet alle angehefteten Verbindungen der
/// Reise (gruppiert in eigene und weitere Fahrten der Gruppe) und erlaubt die
/// Suche neuer Verbindungen mit vorausgewählter Reise.
class TripPtSection extends StatelessWidget {
  const TripPtSection({
    super.key,
    required this.tripId,
    required this.controller,
    this.currentUserId,
    this.onRefresh,
  });

  final String tripId;
  final TripDataController controller;
  final String? currentUserId;
  final Future<void> Function()? onRefresh;

  Future<void> _searchConnection(BuildContext context) async {
    final changed = await context.push<bool>('/reisen/pt/suche?tripId=$tripId');
    if (changed == true) controller.refresh();
  }

  Future<void> _openJourney(BuildContext context, String id) async {
    await context.push<bool>('/reisen/pt/$id');
    controller.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final content = AsyncSection<List<PtSavedJourney>>(
          future: controller.ptJourneys,
          keepAlive: true,
          skeleton: const _PtJourneysSkeleton(),
          onRetry: () async => controller.refresh(),
          builder: (context, journeys) {
            if (journeys.isEmpty) {
              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.all(tokens.spaceXl),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: _travelContentMaxWidth,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(height: tokens.spaceXl),
                        Icon(
                          Icons.directions_transit_rounded,
                          size: 48,
                          color: tokens.textLow,
                        ),
                        SizedBox(height: tokens.spaceMd),
                        DesignText(
                          'Noch keine ÖPNV-Verbindungen an diese Reise '
                          'angeheftet.',
                          style: DesignTextStyle.body,
                          color: tokens.textLow,
                          textAlign: TextAlign.center,
                          linkify: false,
                        ),
                        SizedBox(height: tokens.spaceLg),
                        DesignButton(
                          label: 'Verbindung suchen',
                          icon: Icons.search_rounded,
                          onPressed: () => _searchConnection(context),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            final mine = journeys
                .where((j) => j.hasParticipant(currentUserId))
                .toList();
            final others = journeys
                .where((j) => !j.hasParticipant(currentUserId))
                .toList();
            final splitGroups = mine.isNotEmpty && others.isNotEmpty;

            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                tokens.spaceLg,
                tokens.spaceSm,
                tokens.spaceLg,
                tokens.spaceXl,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: _travelContentMaxWidth,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DesignButton(
                        variant: DesignButtonVariant.outlined,
                        icon: Icons.add_rounded,
                        label: 'Verbindung suchen',
                        fullWidth: true,
                        onPressed: () => _searchConnection(context),
                      ),
                      SizedBox(height: tokens.spaceLg),
                      if (splitGroups) ...[
                        DesignText(
                          'Deine Fahrten',
                          style: DesignTextStyle.subtitle,
                          color: tokens.textHigh,
                        ),
                        SizedBox(height: tokens.spaceMd),
                        ..._buildJourneyCards(context, mine, tokens),
                        SizedBox(height: tokens.spaceXl),
                        DesignText(
                          'Weitere Fahrten der Gruppe',
                          style: DesignTextStyle.subtitle,
                          color: tokens.textHigh,
                        ),
                        SizedBox(height: tokens.spaceMd),
                        ..._buildJourneyCards(context, others, tokens),
                      ] else
                        ..._buildJourneyCards(context, journeys, tokens),
                    ],
                  ),
                ),
              ),
            );
          },
        );

        if (onRefresh == null) return content;
        return DesignRefreshIndicator(onRefresh: onRefresh!, child: content);
      },
    );
  }

  List<Widget> _buildJourneyCards(
    BuildContext context,
    List<PtSavedJourney> items,
    DesignTokens tokens,
  ) {
    return [
      for (final (index, journey) in items.indexed) ...[
        if (index > 0) SizedBox(height: tokens.spaceMd),
        PtJourneyCard(
          journey: journey,
          showTripBadge: false,
          showParticipationBadge: true,
          currentUserId: currentUserId,
          onTap: () => _openJourney(context, journey.id),
        ),
      ],
    ];
  }
}

class _PtJourneysSkeleton extends StatelessWidget {
  const _PtJourneysSkeleton();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    Widget card() => DesignCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceMd),
      child: Row(
        children: [
          const _SkeletonCircle(size: 40),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const _SkeletonBar(widthFactor: 0.75),
                SizedBox(height: tokens.spaceSm),
                const _SkeletonBar(widthFactor: 0.5, height: 12),
              ],
            ),
          ),
        ],
      ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceSm,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _travelContentMaxWidth),
          child: Column(
            children: [
              card(),
              SizedBox(height: tokens.spaceMd),
              card(),
            ],
          ),
        ),
      ),
    );
  }
}
