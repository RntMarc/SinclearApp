import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_picker_field.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import 'package:go_router/go_router.dart';
import '../../../features/user/models/user_public_models.dart';
import '../models/pt_models.dart';
import '../models/travel_models.dart';

/// Detailansicht einer gespeicherten ÖPNV-Verbindung inklusive Echtzeitdaten,
/// Mitfahrer-Verwaltung und optionaler Reise-Verknüpfung.
class PtJourneyDetailScreen extends StatefulWidget {
  final String journeyId;

  const PtJourneyDetailScreen({super.key, required this.journeyId});

  @override
  State<PtJourneyDetailScreen> createState() => _PtJourneyDetailScreenState();
}

class _PtJourneyDetailScreenState extends State<PtJourneyDetailScreen> {
  PtSavedJourney? _journey;
  bool _loading = true;
  String? _error;
  bool _refreshing = false;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final service = AppScope.of(context).publicTransport;
      final journey = await service.getJourney(widget.journeyId);
      if (!mounted) return;
      setState(() {
        _journey = journey;
        _loading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load PT journey', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      final service = AppScope.of(context).publicTransport;
      final journey = await service.refreshJourney(widget.journeyId);
      if (!mounted) return;
      setState(() {
        _journey = journey;
        _refreshing = false;
      });
      showDesignToast(context, 'Echtzeitdaten aktualisiert');
    } catch (e, st) {
      developer.log('Refresh journey failed', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() => _refreshing = false);
      showDesignToast(context, describeApiError(e));
    }
  }

  void _navigateBack([bool? result]) {
    if (context.canPop()) {
      context.pop(result);
    } else {
      context.go('/reisen');
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: 'Verbindung löschen',
      message: 'Diese Verbindung wirklich löschen?',
      cancelLabel: 'Abbrechen',
      confirmLabel: 'Löschen',
    );
    if (confirmed != true || !mounted) return;

    try {
      final service = AppScope.of(context).publicTransport;
      await service.deleteJourney(widget.journeyId);
      if (!mounted) return;
      showDesignToast(context, 'Verbindung gelöscht');
      _navigateBack(true);
    } catch (e, st) {
      developer.log('Delete journey failed', error: e, stackTrace: st);
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    }
  }

  Future<void> _attachToTrip() async {
    final travelService = AppScope.of(context).travel;

    List<TravelTrip> trips = [];
    try {
      final tripResponse = await travelService.list(limit: 100);
      trips = tripResponse.data;
    } catch (_) {}

    if (!mounted) return;

    String? selectedTripId = _journey?.tripId;

    await showDesignSheet<void>(
      context: context,
      child: StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final tokens = DesignTheme.of(sheetContext);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DesignText(
                'An Reise anheften',
                style: DesignTextStyle.subtitle,
                color: tokens.textHigh,
              ),
              SizedBox(height: tokens.spaceLg),
              DesignPickerField(
                hint: 'Keine Reise',
                value: selectedTripId ?? '',
                items: [
                  const DesignPickerItem(value: '', label: 'Keine Reise'),
                  ...trips.map(
                    (trip) =>
                        DesignPickerItem(value: trip.id, label: trip.name),
                  ),
                ],
                onChanged: (v) => setSheetState(() {
                  selectedTripId = v.isEmpty ? null : v;
                }),
              ),
              SizedBox(height: tokens.spaceLg),
              DesignButton(
                label: 'Speichern',
                fullWidth: true,
                onPressed: () async {
                  Navigator.pop(sheetContext);
                  await _updateTripId(selectedTripId);
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _updateTripId(String? tripId) async {
    try {
      final service = AppScope.of(context).publicTransport;
      await service.updateJourney(widget.journeyId, tripId: tripId);
      if (!mounted) return;
      _load();
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final isCreator =
        _journey != null &&
        _journey!.creatorId == AppScope.of(context).auth.userId;

    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            title: 'Verbindungsdetails',
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              semanticLabel: 'Zurück',
              tooltip: 'Zurück',
              onPressed: _navigateBack,
            ),
            actions: [
              DesignIconButton(
                icon: Icons.refresh_rounded,
                semanticLabel: 'Echtzeitdaten aktualisieren',
                tooltip: 'Echtzeitdaten aktualisieren',
                onPressed: _refreshing ? null : _refresh,
              ),
              if (isCreator) ...[
                DesignIconButton(
                  icon: Icons.link_rounded,
                  semanticLabel: 'An Reise anheften',
                  tooltip: 'An Reise anheften',
                  onPressed: _attachToTrip,
                ),
                DesignIconButton(
                  icon: Icons.delete_rounded,
                  semanticLabel: 'Verbindung löschen',
                  tooltip: 'Verbindung löschen',
                  onPressed: _delete,
                ),
              ],
            ],
          ),
          Expanded(child: _buildBody(tokens)),
        ],
      ),
    );
  }

  Widget _buildBody(DesignTokens tokens) {
    if (_loading) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DesignText(
                'Fehler beim Laden',
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                _error!,
                style: DesignTextStyle.label,
                color: tokens.textLow,
                textAlign: TextAlign.center,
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
      );
    }

    final journey = _journey!;
    final mode = journey.legs.isNotEmpty ? journey.legs.first.mode : 'RAIL';
    final timezone = AppScope.of(context).timeZones.effective;

    return DesignRefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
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
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(journey, mode, timezone, tokens),
                SizedBox(height: tokens.spaceLg),
                if (journey.participants.isNotEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: DesignText(
                          'Mitfahrer',
                          style: DesignTextStyle.subtitle,
                          color: tokens.textHigh,
                        ),
                      ),
                      DesignButton(
                        variant: DesignButtonVariant.ghost,
                        label: 'Mitfahrer einladen',
                        icon: Icons.person_add_rounded,
                        onPressed: () => _addParticipant(journey),
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spaceMd),
                  _buildParticipants(journey, tokens),
                  SizedBox(height: tokens.spaceLg),
                ],
                Row(
                  children: [
                    Expanded(
                      child: DesignText(
                        'Verlauf',
                        style: DesignTextStyle.subtitle,
                        color: tokens.textHigh,
                      ),
                    ),
                    if (journey.participants.isEmpty)
                      DesignButton(
                        variant: DesignButtonVariant.ghost,
                        label: 'Mitfahrer einladen',
                        icon: Icons.person_add_rounded,
                        onPressed: () => _addParticipant(journey),
                      ),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                _buildLegTimeline(journey.legs, timezone),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    PtSavedJourney journey,
    String mode,
    String timezone,
    DesignTokens tokens,
  ) {
    final dep = formatDateTimeInZone(journey.departureTime, timezone);
    final arr = formatTimeInZone(journey.arrivalTime, timezone);
    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(ptModeIcon(mode), color: tokens.primary, size: 28),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  '${journey.fromStationName} \u2192 ${journey.toStationName}',
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          _infoRow(Icons.schedule_rounded, '$dep \u2013 $arr', tokens),
          SizedBox(height: tokens.spaceXs),
          _infoRow(
            Icons.timer_rounded,
            formatPtDuration(journey.duration),
            tokens,
          ),
          SizedBox(height: tokens.spaceXs),
          _infoRow(
            Icons.transfer_within_a_station_rounded,
            '${journey.transfers} Umstieg${journey.transfers == 1 ? '' : 'e'}',
            tokens,
          ),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String text, DesignTokens tokens) {
    return Row(
      children: [
        Icon(icon, size: 16, color: tokens.textLow),
        SizedBox(width: tokens.spaceSm),
        Expanded(
          child: DesignText(
            text,
            style: DesignTextStyle.body,
            color: tokens.textLow,
            linkify: false,
          ),
        ),
      ],
    );
  }

  Widget _buildParticipants(PtSavedJourney journey, DesignTokens tokens) {
    final isCreator = journey.creatorId == AppScope.of(context).auth.userId;
    return DesignCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spaceLg,
          vertical: tokens.spaceSm,
        ),
        child: Column(
          children: [
            for (int i = 0; i < journey.participants.length; i++) ...[
              if (i > 0) const DesignDivider(),
              _ParticipantRow(
                participant: journey.participants[i],
                isCreator: isCreator,
                onRemove: () =>
                    _removeParticipant(journey.id, journey.participants[i].id),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _addParticipant(PtSavedJourney journey) async {
    final userService = AppScope.of(context).user;
    final ptService = AppScope.of(context).publicTransport;

    List<UserBasePublic> users;
    try {
      users = await userService.listAll();
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
      return;
    }

    final existingIds = journey.participants.map((p) => p.id).toSet();
    final candidates = users.where((u) => !existingIds.contains(u.id)).toList();

    if (!mounted) return;
    final selected = await showDesignSheet<UserBasePublic>(
      context: context,
      child: _PtParticipantPicker(candidates: candidates),
    );

    if (selected == null || !mounted) return;

    try {
      await ptService.addParticipant(journey.id, selected.id);
      if (!mounted) return;
      showDesignToast(context, '${selected.displayName} hinzugefügt');
      _load();
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    }
  }

  Future<void> _removeParticipant(String journeyId, String userId) async {
    try {
      final service = AppScope.of(context).publicTransport;
      await service.removeParticipant(journeyId, userId);
      if (!mounted) return;
      _load();
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    }
  }

  Widget _buildLegTimeline(List<PtLeg> legs, String timezone) {
    return Column(
      children: List.generate(legs.length, (index) {
        final leg = legs[index];
        final isLast = index == legs.length - 1;
        return _LegTile(leg: leg, isLast: isLast, timezone: timezone);
      }),
    );
  }
}

class _PtParticipantPicker extends StatefulWidget {
  const _PtParticipantPicker({required this.candidates});

  final List<UserBasePublic> candidates;

  @override
  State<_PtParticipantPicker> createState() => _PtParticipantPickerState();
}

class _PtParticipantPickerState extends State<_PtParticipantPicker> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.candidates
        : widget.candidates
              .where((u) => u.displayName.toLowerCase().contains(q))
              .toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            'Mitfahrer hinzufügen',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          if (widget.candidates.isEmpty)
            DesignText(
              'Alle Personen sind bereits Mitfahrer.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
              linkify: false,
            )
          else ...[
            DesignTextField(
              controller: _search,
              hint: 'Person suchen',
              prefixIcon: Icons.search_rounded,
              onChanged: (v) => setState(() => _query = v),
            ),
            SizedBox(height: tokens.spaceMd),
            if (filtered.isEmpty)
              DesignText(
                'Keine passende Person gefunden.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
                linkify: false,
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final u = filtered[i];
                    return DesignListTile(
                      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                      leading: DesignAvatar(
                        imageUrl: u.image,
                        name: u.displayName,
                        size: 32,
                      ),
                      title: u.displayName,
                      onTap: () => Navigator.pop(ctx, u),
                    );
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _LegTile extends StatelessWidget {
  const _LegTile({
    required this.leg,
    required this.isLast,
    required this.timezone,
  });

  final PtLeg leg;
  final bool isLast;
  final String timezone;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final color = leg.cancelled
        ? tokens.danger
        : leg.realTimeState == 'UPDATED'
        ? tokens.warning
        : tokens.primary;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 32,
            child: Column(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(child: Container(width: 2, color: tokens.divider)),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : tokens.spaceMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        ptModeIcon(leg.mode),
                        size: 16,
                        color: tokens.textHigh,
                      ),
                      SizedBox(width: tokens.spaceXs),
                      Expanded(
                        child: DesignText(
                          leg.lineName ?? ptModeLabel(leg.mode),
                          style: DesignTextStyle.body,
                          color: tokens.textHigh,
                          linkify: false,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spaceXs),
                  if (leg.fromStationName != null)
                    DesignText(
                      leg.fromStationName!,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  if (leg.plannedDeparture != null)
                    DesignText(
                      'Abfahrt: '
                      '${formatTimeInZone(leg.plannedDeparture!, timezone)}'
                      '${leg.departurePlatform != null ? ' (Gleis ${leg.departurePlatform})' : ''}',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  if (leg.departureDelay != null && leg.departureDelay! > 0)
                    DesignText(
                      '+${leg.departureDelay! ~/ 60} Min. Verspätung',
                      style: DesignTextStyle.label,
                      color: tokens.danger,
                    ),
                  SizedBox(height: tokens.spaceXs),
                  if (leg.toStationName != null)
                    DesignText(
                      leg.toStationName!,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  if (leg.plannedArrival != null)
                    DesignText(
                      'Ankunft: '
                      '${formatTimeInZone(leg.plannedArrival!, timezone)}'
                      '${leg.arrivalPlatform != null ? ' (Gleis ${leg.arrivalPlatform})' : ''}',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  if (leg.arrivalDelay != null && leg.arrivalDelay! > 0)
                    DesignText(
                      '+${leg.arrivalDelay! ~/ 60} Min. Verspätung',
                      style: DesignTextStyle.label,
                      color: tokens.danger,
                    ),
                  if (leg.cancelled)
                    DesignText(
                      'Ausgefallen',
                      style: DesignTextStyle.label,
                      color: tokens.danger,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ParticipantRow extends StatelessWidget {
  const _ParticipantRow({
    required this.participant,
    required this.isCreator,
    required this.onRemove,
  });

  final UserBrief participant;
  final bool isCreator;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
      child: Row(
        children: [
          DesignAvatar(
            name: participant.displayName,
            imageUrl: participant.image,
            size: 36,
          ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: DesignText(
              participant.displayName,
              style: DesignTextStyle.body,
              color: tokens.textHigh,
              linkify: false,
            ),
          ),
          if (isCreator)
            DesignIconButton(
              icon: Icons.person_remove_rounded,
              semanticLabel: 'Mitfahrer entfernen',
              tooltip: 'Mitfahrer entfernen',
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}
