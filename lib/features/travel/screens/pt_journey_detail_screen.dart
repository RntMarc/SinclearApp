import 'dart:developer' as developer;
import 'package:go_router/go_router.dart';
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
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../features/user/models/user_public_models.dart';
import '../models/pt_models.dart';
import '../models/travel_models.dart';
import '../travel_error_messages.dart';

/// Detailansicht einer gespeicherten ÖPNV-Verbindung inklusive Echtzeitdaten,
/// Mitfahrer-Verwaltung (inkl. „Ich fahre mit“ bei Reise-Verknüpfung) und
/// direktem Sprung zur verknüpften Reise.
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
  bool _updatingParticipation = false;
  bool _changed = false;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
    }
  }

  String _formatError(Object e) =>
      e is ApiException ? travelErrorMessage(e) : describeApiError(e);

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
        _error = _formatError(e);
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
      showDesignToast(context, _formatError(e));
    }
  }

  void _navigateBack([bool? result]) {
    final effectiveResult = result ?? (_changed ? true : null);
    if (context.canPop()) {
      context.pop(effectiveResult);
    } else {
      context.go('/reisen');
    }
  }

  void _openMenu() {
    final journey = _journey;
    if (journey == null) return;
    final tokens = DesignTheme.of(context);
    final tilePadding = EdgeInsets.symmetric(vertical: tokens.spaceSm);

    showDesignSheet<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            '${journey.fromStationName} \u2192 ${journey.toStationName}',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignListTile(
            padding: tilePadding,
            leading: Icon(Icons.link_rounded, color: tokens.primary, size: 20),
            title: journey.tripId != null
                ? 'Reise-Verknüpfung ändern'
                : 'An Reise anheften',
            onTap: () {
              Navigator.of(context).pop();
              _attachToTrip();
            },
          ),
          DesignListTile(
            padding: tilePadding,
            leading: Icon(
              Icons.delete_outline_rounded,
              color: tokens.danger,
              size: 20,
            ),
            title: 'Verbindung löschen',
            onTap: () {
              Navigator.of(context).pop();
              _delete();
            },
          ),
        ],
      ),
    );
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
      showDesignToast(context, _formatError(e));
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
                label: 'Reise',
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
              Row(
                children: [
                  Expanded(
                    child: DesignButton(
                      variant: DesignButtonVariant.outlined,
                      label: 'Abbrechen',
                      onPressed: () => Navigator.pop(sheetContext),
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: DesignButton(
                      label: 'Speichern',
                      onPressed: () async {
                        Navigator.pop(sheetContext);
                        await _updateTripId(selectedTripId);
                      },
                    ),
                  ),
                ],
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
      final updated = await service.updateJourney(
        widget.journeyId,
        tripId: tripId,
      );
      if (!mounted) return;
      _changed = true;
      setState(() => _journey = updated);
      showDesignToast(
        context,
        tripId == null ? 'Von Reise gelöst' : 'An Reise angeheftet',
      );
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, _formatError(e));
    }
  }

  Future<void> _joinJourney(PtSavedJourney journey) async {
    final userId = AppScope.of(context).auth.userId;
    if (userId == null || _updatingParticipation) return;
    setState(() => _updatingParticipation = true);
    try {
      await AppScope.of(
        context,
      ).publicTransport.addParticipant(journey.id, userId);
      if (!mounted) return;
      _changed = true;
      showDesignToast(context, 'Du fährst jetzt mit');
      await _load();
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, _formatError(e));
    } finally {
      if (mounted) setState(() => _updatingParticipation = false);
    }
  }

  Future<void> _leaveJourney(PtSavedJourney journey) async {
    final userId = AppScope.of(context).auth.userId;
    if (userId == null || _updatingParticipation) return;
    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: 'Nicht mehr mitfahren?',
      message: 'Du wirst aus der Mitfahrerliste dieser Verbindung entfernt.',
      cancelLabel: 'Abbrechen',
      confirmLabel: 'Austragen',
    );
    if (confirmed != true || !mounted) return;

    setState(() => _updatingParticipation = true);
    try {
      await AppScope.of(
        context,
      ).publicTransport.removeParticipant(journey.id, userId);
      if (!mounted) return;
      _changed = true;
      showDesignToast(context, 'Aus Mitfahrerliste entfernt');
      await _load();
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, _formatError(e));
    } finally {
      if (mounted) setState(() => _updatingParticipation = false);
    }
  }

  Future<void> _addParticipant(PtSavedJourney journey) async {
    final userService = AppScope.of(context).user;
    final ptService = AppScope.of(context).publicTransport;

    List<UserBasePublic> users;
    try {
      users = await userService.listAll();
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, _formatError(e));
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
      _changed = true;
      showDesignToast(context, '${selected.displayName} hinzugefügt');
      await _load();
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, _formatError(e));
    }
  }

  Future<void> _confirmRemoveParticipant(
    PtSavedJourney journey,
    UserBrief participant,
  ) async {
    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: 'Mitfahrer entfernen?',
      message: '${participant.displayName} von dieser Verbindung entfernen?',
      cancelLabel: 'Abbrechen',
      confirmLabel: 'Entfernen',
    );
    if (confirmed != true || !mounted) return;

    try {
      final service = AppScope.of(context).publicTransport;
      await service.removeParticipant(journey.id, participant.id);
      if (!mounted) return;
      _changed = true;
      showDesignToast(context, '${participant.displayName} entfernt');
      await _load();
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, _formatError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final currentUserId = AppScope.of(context).auth.userId;
    final isCreator = _journey != null && _journey!.creatorId == currentUserId;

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
              if (isCreator)
                DesignIconButton(
                  icon: Icons.more_vert_rounded,
                  semanticLabel: 'Weitere Optionen',
                  tooltip: 'Weitere Optionen',
                  onPressed: _openMenu,
                ),
            ],
          ),
          Expanded(child: _buildBody(tokens, currentUserId)),
        ],
      ),
    );
  }

  Widget _buildBody(DesignTokens tokens, String? currentUserId) {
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
    final timezone = AppScope.of(context).timeZones.effective;
    final isCreator = journey.creatorId == currentUserId;
    final isParticipant = journey.hasParticipant(currentUserId);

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
                _buildHeader(journey, timezone, tokens),
                SizedBox(height: tokens.spaceLg),
                _buildParticipantsSection(
                  journey,
                  isCreator: isCreator,
                  isParticipant: isParticipant,
                  tokens: tokens,
                ),
                SizedBox(height: tokens.spaceLg),
                DesignText(
                  'Verlauf',
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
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
    String timezone,
    DesignTokens tokens,
  ) {
    final depWall = instantToWallTime(journey.departureTime, timezone);
    final arrWall = instantToWallTime(journey.arrivalTime, timezone);
    final sameDay =
        depWall.year == arrWall.year &&
        depWall.month == arrWall.month &&
        depWall.day == arrWall.day;
    final dep = formatDateTimeInZone(journey.departureTime, timezone);
    final arr = sameDay
        ? formatTimeInZone(journey.arrivalTime, timezone)
        : formatDateTimeInZone(journey.arrivalTime, timezone);
    final transfersLabel = journey.transfers == 0
        ? 'Direktverbindung'
        : '${journey.transfers} Umstieg${journey.transfers == 1 ? '' : 'e'}';

    Widget? statusBadge;
    if (journey.hasCancellation) {
      statusBadge = DesignBadge(label: 'Ausgefallen', color: tokens.danger);
    } else if (journey.maxDelayMinutes > 0) {
      statusBadge = DesignBadge(
        label: 'Verspätet (+${journey.maxDelayMinutes} Min.)',
        color: tokens.warning,
      );
    } else if (journey.hasRealtimeInfo) {
      statusBadge = DesignBadge(label: 'Pünktlich', color: tokens.success);
    }

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant,
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                ),
                child: Icon(
                  ptModeIcon(journey.primaryMode),
                  color: tokens.primary,
                  size: 22,
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      '${journey.fromStationName} \u2192 ${journey.toStationName}',
                      style: DesignTextStyle.subtitle,
                      color: tokens.textHigh,
                    ),
                    if (statusBadge != null) ...[
                      SizedBox(height: tokens.spaceXs),
                      statusBadge,
                    ],
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          _infoRow(Icons.schedule_rounded, '$dep \u2013 $arr', tokens),
          SizedBox(height: tokens.spaceXs),
          _infoRow(Icons.public_rounded, timezone, tokens),
          SizedBox(height: tokens.spaceXs),
          _infoRow(
            Icons.timer_rounded,
            '${formatPtDuration(journey.duration)} \u2022 $transfersLabel',
            tokens,
          ),
          if (journey.tripId != null) ...[
            SizedBox(height: tokens.spaceMd),
            const DesignDivider(),
            SizedBox(height: tokens.spaceXs),
            DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(
                Icons.flight_rounded,
                color: tokens.primary,
                size: 20,
              ),
              title: journey.tripName?.isNotEmpty == true
                  ? journey.tripName!
                  : 'Verknüpfte Reise',
              subtitle: 'Zur Reise wechseln',
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tokens.textLow,
              ),
              onTap: () => context.go('/reisen/${journey.tripId}'),
            ),
          ],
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

  Widget _buildParticipantsSection(
    PtSavedJourney journey, {
    required bool isCreator,
    required bool isParticipant,
    required DesignTokens tokens,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DesignText(
                'Mitfahrer (${journey.participants.length})',
                style: DesignTextStyle.subtitle,
                color: tokens.textHigh,
              ),
            ),
            if (isParticipant)
              DesignButton(
                variant: DesignButtonVariant.ghost,
                label: 'Einladen',
                icon: Icons.person_add_rounded,
                onPressed: () => _addParticipant(journey),
              ),
          ],
        ),
        SizedBox(height: tokens.spaceSm),
        if (!isParticipant && journey.tripId != null) ...[
          DesignButton(
            label: 'Ich fahre mit',
            icon: Icons.person_add_rounded,
            fullWidth: true,
            loading: _updatingParticipation,
            onPressed: _updatingParticipation
                ? null
                : () => _joinJourney(journey),
          ),
          SizedBox(height: tokens.spaceMd),
        ],
        if (journey.participants.isEmpty)
          DesignText(
            'Noch keine Mitfahrer eingetragen.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
            linkify: false,
          )
        else
          DesignCard(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.symmetric(
              horizontal: tokens.spaceMd,
              vertical: tokens.spaceSm,
            ),
            child: Column(
              children: [
                for (int i = 0; i < journey.participants.length; i++) ...[
                  if (i > 0) const DesignDivider(),
                  _ParticipantRow(
                    participant: journey.participants[i],
                    isJourneyCreator:
                        journey.participants[i].id == journey.creatorId,
                    canRemove:
                        isCreator &&
                        journey.participants[i].id != journey.creatorId,
                    onRemove: () => _confirmRemoveParticipant(
                      journey,
                      journey.participants[i],
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (isParticipant && !isCreator) ...[
          SizedBox(height: tokens.spaceMd),
          DesignButton(
            variant: DesignButtonVariant.outlined,
            label: 'Nicht mehr mitfahren',
            icon: Icons.person_remove_rounded,
            fullWidth: true,
            loading: _updatingParticipation,
            onPressed: _updatingParticipation
                ? null
                : () => _leaveJourney(journey),
          ),
        ],
      ],
    );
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
    if (leg.isWalk) return _buildWalkLeg(tokens);

    final isDelayed =
        leg.departureDelayMinutes > 0 || leg.arrivalDelayMinutes > 0;
    final dotColor = leg.cancelled
        ? tokens.danger
        : isDelayed
        ? tokens.warning
        : tokens.primary;

    final maxDelay = leg.departureDelayMinutes > leg.arrivalDelayMinutes
        ? leg.departureDelayMinutes
        : leg.arrivalDelayMinutes;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: tokens.spaceXl,
            child: Column(
              children: [
                SizedBox(height: tokens.spaceXs),
                Container(
                  width: tokens.spaceMd,
                  height: tokens.spaceMd,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: tokens.spaceXs / 2,
                      color: tokens.divider,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : tokens.spaceMd),
              child: DesignCard(
                margin: EdgeInsets.zero,
                padding: EdgeInsets.all(tokens.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: tokens.spaceSm,
                      runSpacing: tokens.spaceXs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(
                          ptModeIcon(leg.mode),
                          size: 18,
                          color: tokens.primary,
                        ),
                        DesignBadge(
                          label: leg.lineName ?? ptModeLabel(leg.mode),
                          color: leg.cancelled ? tokens.danger : tokens.primary,
                        ),
                        if (leg.cancelled)
                          DesignBadge(
                            label: 'Ausgefallen',
                            color: tokens.danger,
                          )
                        else if (maxDelay > 0)
                          DesignBadge(
                            label: '+$maxDelay Min.',
                            color: tokens.warning,
                          )
                        else if (leg.realTimeState == 'UPDATED')
                          DesignBadge(
                            label: 'Pünktlich',
                            color: tokens.success,
                          ),
                      ],
                    ),
                    SizedBox(height: tokens.spaceMd),
                    _StopLine(
                      label: 'Abfahrt',
                      station: leg.fromStationName,
                      planned: leg.plannedDeparture,
                      actual: leg.actualDeparture,
                      delayMinutes: leg.departureDelayMinutes,
                      platform: leg.departurePlatform,
                      timezone: timezone,
                    ),
                    SizedBox(height: tokens.spaceSm),
                    _StopLine(
                      label: 'Ankunft',
                      station: leg.toStationName,
                      planned: leg.plannedArrival,
                      actual: leg.actualArrival,
                      delayMinutes: leg.arrivalDelayMinutes,
                      platform: leg.arrivalPlatform,
                      timezone: timezone,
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

  Widget _buildWalkLeg(DesignTokens tokens) {
    final secs = leg.durationSeconds;
    final duration = secs != null && secs >= 60
        ? ' \u2022 ${formatPtDuration(secs)}'
        : '';
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: tokens.spaceXl,
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    width: tokens.spaceXs / 2,
                    color: tokens.divider,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : tokens.spaceMd),
              child: Row(
                children: [
                  Icon(
                    Icons.directions_walk_rounded,
                    size: 16,
                    color: tokens.textLow,
                  ),
                  SizedBox(width: tokens.spaceXs),
                  Expanded(
                    child: DesignText(
                      'Fußweg / Umstieg$duration',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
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

class _StopLine extends StatelessWidget {
  const _StopLine({
    required this.label,
    required this.station,
    required this.planned,
    required this.actual,
    required this.delayMinutes,
    required this.platform,
    required this.timezone,
  });

  final String label;
  final String? station;
  final DateTime? planned;
  final DateTime? actual;
  final int delayMinutes;
  final String? platform;
  final String timezone;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final plannedStr = planned != null
        ? formatTimeInZone(planned!, timezone)
        : null;
    final actualStr = actual != null
        ? formatTimeInZone(actual!, timezone)
        : (planned != null && delayMinutes > 0
              ? formatTimeInZone(
                  planned!.add(Duration(minutes: delayMinutes)),
                  timezone,
                )
              : null);
    final platformStr = platform != null && platform!.isNotEmpty
        ? 'Gleis $platform'
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: tokens.spaceSm,
          runSpacing: tokens.spaceXs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (plannedStr != null)
              DesignText(
                plannedStr,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                linkify: false,
              ),
            if (actualStr != null && actualStr != plannedStr)
              DesignText(
                '\u2192 $actualStr (+$delayMinutes Min.)',
                style: DesignTextStyle.label,
                color: tokens.danger,
              ),
            if (platformStr != null)
              DesignBadge(label: platformStr, color: tokens.surfaceVariant),
          ],
        ),
        if (station != null && station!.isNotEmpty) ...[
          SizedBox(height: tokens.spaceXs / 2),
          DesignText(
            '$label: $station',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
        ],
      ],
    );
  }
}

class _ParticipantRow extends StatelessWidget {
  const _ParticipantRow({
    required this.participant,
    required this.isJourneyCreator,
    required this.canRemove,
    required this.onRemove,
  });

  final UserBrief participant;
  final bool isJourneyCreator;
  final bool canRemove;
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
            child: Wrap(
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceXs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DesignText(
                  participant.displayName,
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  linkify: false,
                ),
                if (isJourneyCreator)
                  DesignBadge(label: 'Ersteller', color: tokens.surfaceVariant),
              ],
            ),
          ),
          if (canRemove)
            DesignIconButton(
              icon: Icons.person_remove_rounded,
              semanticLabel: '${participant.displayName} entfernen',
              tooltip: 'Mitfahrer entfernen',
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}
