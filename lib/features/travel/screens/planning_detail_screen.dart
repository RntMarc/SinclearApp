import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_plan_phase_progress.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_progress_bar.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/travel_planning_models.dart';
import '../services/travel_planning_service.dart';
import '../travel_planning_error_messages.dart';
import '../widgets/planning_sheets.dart';
import '../widgets/planning_widgets.dart';

/// Planungsansicht einer Reise (`/reisen/planung/:id`).
///
/// Lädt die vollständigen Planungsdetails (`GET /trips/planning/{id}`) und
/// zeigt die drei festen Phasen, Mitglieder und Vorschläge. Leitungsaktionen
/// sind nur sichtbar, wenn der Server `canManage` meldet. Nach jeder Mutation
/// werden die Details neu geladen.
class PlanningDetailScreen extends StatefulWidget {
  final String id;

  const PlanningDetailScreen({super.key, required this.id});

  @override
  State<PlanningDetailScreen> createState() => _PlanningDetailScreenState();
}

class _PlanningDetailScreenState extends State<PlanningDetailScreen> {
  static final _log = Logger('planning_detail');

  TravelPlanningService get _service => AppScope.of(context).planning;
  String? get _currentUserId => AppScope.of(context).auth.userId;

  bool _loading = true;
  bool _busy = false;
  String? _error;
  PlanningTripDetail? _detail;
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
      final detail = await _service.getDetail(widget.id);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
      unawaited(_markRead());
    } on ApiException catch (e) {
      _log.warning('Failed to load planning detail', e);
      if (!mounted) return;
      setState(() {
        _error = planningErrorMessage(e);
        _loading = false;
      });
    } catch (e, st) {
      _log.severe('Failed to load planning detail', e, st);
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  /// Lädt still neu (ohne Vollbild-Spinner) nach einer Mutation.
  Future<void> _reload() async {
    try {
      final detail = await _service.getDetail(widget.id);
      if (mounted) setState(() => _detail = detail);
    } catch (e, st) {
      _log.warning('Planning reload failed', e, st);
    }
  }

  Future<void> _markRead() async {
    try {
      final scope = AppScope.of(context);
      final ids = scope.notification.unreadIdsForTrip(widget.id);
      if (ids.isEmpty) return;
      await scope.notification.markRead(
        ids,
        token: await scope.auth.getAccessToken(),
      );
    } catch (e, st) {
      _log.warning('markRead failed', e, st);
    }
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await action();
      await _reload();
      return true;
    } on ApiException catch (e) {
      if (!mounted) return false;
      showDesignToast(context, planningErrorMessage(e));
      return false;
    } catch (e, st) {
      _log.warning('Planning action failed', e, st);
      if (!mounted) return false;
      showDesignToast(context, describeApiError(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _navigateBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/reisen');
    }
  }

  // ──────────────────────────── Aktionen ────────────────────────────

  Future<void> _respond(String response) =>
      _run(() => _service.respond(widget.id, response));

  Future<void> _invite() async {
    final detail = _detail;
    if (detail == null) return;
    final existing = detail.members.map((m) => m.userId).toSet();
    final userId = await showPlanningInviteSheet(
      context: context,
      existingUserIds: existing,
    );
    if (userId == null || !mounted) return;
    await _run(() => _service.inviteMember(widget.id, userId));
  }

  void _manageMember(PlanMember member) {
    final tokens = DesignTheme.of(context);
    final tilePadding = EdgeInsets.symmetric(vertical: tokens.spaceSm);
    showDesignSheet<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            member.displayName ?? 'Mitglied',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          if (member.status != 'accepted')
            DesignListTile(
              padding: tilePadding,
              leading: Icon(
                Icons.check_rounded,
                color: tokens.primary,
                size: 20,
              ),
              title: 'Als aktiv markieren',
              onTap: () {
                Navigator.pop(context);
                _run(
                  () => _service.setMemberStatus(
                    widget.id,
                    member.userId,
                    'accepted',
                  ),
                );
              },
            ),
          if (!member.isInactive)
            DesignListTile(
              padding: tilePadding,
              leading: Icon(
                Icons.pause_circle_outline_rounded,
                color: tokens.warning,
                size: 20,
              ),
              title: 'Deaktivieren',
              onTap: () {
                Navigator.pop(context);
                _run(
                  () => _service.setMemberStatus(
                    widget.id,
                    member.userId,
                    'inactive',
                  ),
                );
              },
            ),
          DesignListTile(
            padding: tilePadding,
            leading: Icon(
              Icons.person_remove_rounded,
              color: tokens.danger,
              size: 20,
            ),
            title: 'Entfernen',
            onTap: () {
              Navigator.pop(context);
              _run(() => _service.removeMember(widget.id, member.userId));
            },
          ),
        ],
      ),
    );
  }

  Future<void> _withdraw() async {
    final uid = _currentUserId;
    if (uid == null) return;
    final confirmed = await _confirm(
      'Teilnahme zurückziehen?',
      'Du verlierst den Zugriff auf Planung und Chat. Deine Beiträge bleiben '
          'erhalten.',
      'Zurückziehen',
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      await _service.removeMember(widget.id, uid);
      if (mounted) context.go('/reisen');
    });
  }

  Future<void> _report() async {
    final detail = _detail;
    if (detail == null) return;
    await showModerationRequestSheet(
      context,
      objectType: ModerationObjectType.travelTrip,
      objectId: detail.id,
      objectName: detail.name,
      isOwn: detail.canManage,
    );
  }

  Future<void> _createDate() async {
    final draft = await showPlanningDateOptionSheet(
      context: context,
      initialTimezone: _detail?.timezone,
    );
    if (draft == null || !mounted) return;
    await _run(
      () => _service.createDateOption(
        widget.id,
        label: draft.label,
        allDay: draft.allDay,
        timezone: draft.timezone,
        startDate: draft.startDate,
        endDate: draft.endDate,
        startAt: draft.startAt,
        endAt: draft.endAt,
      ),
    );
  }

  Future<void> _editDate(PlanDateOption option) async {
    final draft = await showPlanningDateOptionSheet(
      context: context,
      initial: option,
    );
    if (draft == null || !mounted) return;
    await _run(
      () => _service.updateDateOption(
        widget.id,
        option.id,
        label: draft.label,
        allDay: draft.allDay,
        timezone: draft.timezone,
        startDate: draft.startDate,
        endDate: draft.endDate,
        startAt: draft.startAt,
        endAt: draft.endAt,
      ),
    );
  }

  Future<void> _deleteDate(PlanDateOption option) async {
    final confirmed = await _confirm(
      'Vorschlag löschen?',
      planningDateLabel(option),
      'Löschen',
    );
    if (confirmed != true || !mounted) return;
    await _run(() => _service.deleteDateOption(widget.id, option.id));
  }

  Future<void> _respondDate(String optionId, String availability) =>
      _run(() => _service.setDateResponse(widget.id, optionId, availability));

  Future<void> _finalizeDate(PlanDateOption option) =>
      _run(() => _service.finalizeDate(widget.id, option.id));

  Future<void> _editTransport(String direction) async {
    final uid = _currentUserId;
    PlanTransport? outbound;
    PlanTransport? ret;
    for (final t in _detail?.transport ?? const <PlanTransport>[]) {
      if (t.userId != uid) continue;
      if (t.direction == 'outbound') outbound = t;
      if (t.direction == 'return') ret = t;
    }
    final draft = await showPlanningTransportSheet(
      context: context,
      initialDirection: direction,
      outboundInitial: outbound,
      returnInitial: ret,
    );
    if (draft == null || !mounted) return;
    await _run(() => _saveTransport(draft));
  }

  /// Speichert die Transportangaben; `both` setzt Hin- und Rückfahrt zugleich.
  Future<void> _saveTransport(PlanningTransportDraft draft) async {
    final directions = draft.direction == 'both'
        ? const ['outbound', 'return']
        : [draft.direction];
    for (final direction in directions) {
      await _service.setTransport(
        widget.id,
        direction: direction,
        mode: draft.mode,
        offersRide: draft.offersRide,
        availableSeats: draft.availableSeats,
        notes: draft.notes,
      );
    }
  }

  Future<void> _createAccommodation() async {
    final draft = await showPlanningAccommodationSheet(context: context);
    if (draft == null || !mounted) return;
    await _run(
      () => _service.createAccommodationOption(
        widget.id,
        accommodationId: draft.accommodationId,
        name: draft.name,
        description: draft.description,
        address: draft.address,
        pricePerPersonPerNight: draft.pricePerPersonPerNight,
        currency: draft.currency,
      ),
    );
  }

  Future<void> _editAccommodation(PlanAccommodationOption option) async {
    final draft = await showPlanningAccommodationSheet(
      context: context,
      initial: option,
    );
    if (draft == null || !mounted) return;
    await _run(
      () => _service.updateAccommodationOption(
        widget.id,
        option.id,
        name: draft.name,
        description: draft.description,
        address: draft.address,
        pricePerPersonPerNight: draft.pricePerPersonPerNight,
        currency: draft.currency,
      ),
    );
  }

  Future<void> _deleteAccommodation(PlanAccommodationOption option) async {
    final confirmed = await _confirm(
      'Option löschen?',
      option.name ?? 'Unterkunft',
      'Löschen',
    );
    if (confirmed != true || !mounted) return;
    await _run(() => _service.deleteAccommodationOption(widget.id, option.id));
  }

  Future<void> _selectAccommodation(PlanAccommodationOption option) =>
      _run(() => _service.selectAccommodation(widget.id, option.id));

  Future<void> _createEvent() async {
    final draft = await showPlanningEventSheet(
      context: context,
      initialTimezone: _detail?.timezone,
    );
    if (draft == null || !mounted) return;
    await _run(
      () => _service.createEventSuggestion(
        widget.id,
        name: draft.name,
        description: draft.description,
        allDay: draft.allDay,
        timezone: draft.timezone,
        startDate: draft.startDate,
        endDate: draft.endDate,
        startAt: draft.startAt,
        endAt: draft.endAt,
        address: draft.address,
        latitude: draft.latitude,
        longitude: draft.longitude,
      ),
    );
  }

  Future<void> _editEvent(PlanEventSuggestion suggestion) async {
    final draft = await showPlanningEventSheet(
      context: context,
      initial: suggestion,
    );
    if (draft == null || !mounted) return;
    await _run(
      () => _service.updateEventSuggestion(
        widget.id,
        suggestion.id,
        name: draft.name,
        description: draft.description,
        allDay: draft.allDay,
        timezone: draft.timezone,
        startDate: draft.startDate,
        endDate: draft.endDate,
        startAt: draft.startAt,
        endAt: draft.endAt,
        address: draft.address,
        latitude: draft.latitude,
        longitude: draft.longitude,
      ),
    );
  }

  Future<void> _deleteEvent(PlanEventSuggestion suggestion) async {
    final confirmed = await _confirm(
      'Vorschlag löschen?',
      suggestion.name,
      'Löschen',
    );
    if (confirmed != true || !mounted) return;
    await _run(() => _service.deleteEventSuggestion(widget.id, suggestion.id));
  }

  Future<void> _confirmEvent(PlanEventSuggestion suggestion, bool confirmed) =>
      _run(
        () => _service.confirmEvent(
          widget.id,
          suggestion.id,
          confirmed: confirmed,
        ),
      );

  Future<void> _setEventInterest(
    PlanEventSuggestion suggestion,
    String interest,
  ) =>
      _run(() => _service.setEventInterest(widget.id, suggestion.id, interest));

  Future<void> _editTrip() async {
    final detail = _detail;
    if (detail == null) return;
    final draft = await showDesignSheet<_PlanningEditDraft>(
      context: context,
      child: _PlanningEditSheet(detail: detail, onActivate: _activateWithDraft),
    );
    if (draft == null || !mounted) return;
    await _saveDraft(draft);
  }

  /// Persistiert Name und Beschreibung.
  Future<void> _persist(_PlanningEditDraft draft) async {
    await _service.update(
      widget.id,
      name: draft.name,
      description: draft.description,
    );
  }

  /// Speichert die Änderungen aus dem Sheet und bestätigt mit Feedback.
  Future<void> _saveDraft(_PlanningEditDraft draft) async {
    final saved = await _run(() => _persist(draft));
    if (saved && mounted) {
      showDesignToast(context, 'Planung gespeichert');
    }
  }

  /// Speichert die Änderungen aus dem Sheet und aktiviert die Reise.
  Future<void> _activateWithDraft(_PlanningEditDraft draft) async {
    final confirmed = await _confirm(
      'Reise aktivieren?',
      'Die Planung wird abgeschlossen und die Reise wird für alle '
          'zugesagten Teilnehmenden aktiv. Das kann nicht rückgängig gemacht '
          'werden.',
      'Aktivieren',
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      await _persist(draft);
      await _service.activate(widget.id);
      if (mounted) context.go('/reisen/${widget.id}');
    });
  }

  /// Öffnet das Status-Sheet einer Phase und speichert die gewählte Änderung.
  Future<void> _editPhase(String topic) async {
    final detail = _detail;
    if (detail == null) return;
    final current = detail.topicStatusFor(topic);
    final status = await _showPhaseStatusSheet(topic, current);
    if (status == null || status == current || !mounted) return;
    await _run(() => _service.setTopicStatus(widget.id, topic, status));
  }

  /// Bottom-Sheet zur Auswahl eines Phasenstatus; liefert den Wert oder `null`.
  Future<String?> _showPhaseStatusSheet(String topic, String current) {
    final tokens = DesignTheme.of(context);
    return showDesignSheet<String>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            PlanningPhase.label(topic),
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Status dieser Phase festlegen.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceLg),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceSm,
            children: [
              for (final option in _phaseStatusOptions)
                DesignChip(
                  label: option.label,
                  selected: current == option.value,
                  onTap: () => Navigator.pop(context, option.value),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Zeigt die Erklärung einer Phase in einem Info-Sheet.
  void _showPhaseHelp(String topic) {
    final tokens = DesignTheme.of(context);
    showDesignSheet<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DesignText(
            PlanningPhase.label(topic),
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignText(
            PlanningPhase.explanation(topic),
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
        ],
      ),
    );
  }

  Future<bool?> _confirm(String title, String body, String action) {
    return showDesignDialog<bool>(
      context: context,
      title: title,
      message: body,
      cancelLabel: 'Abbrechen',
      confirmLabel: action,
    );
  }

  void _openMenu() {
    final detail = _detail;
    if (detail == null) return;
    final tokens = DesignTheme.of(context);
    showDesignSheet<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            detail.name,
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignListTile(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            leading: Icon(Icons.logout_rounded, color: tokens.danger, size: 20),
            title: 'Teilnahme zurückziehen',
            onTap: () {
              Navigator.pop(context);
              _withdraw();
            },
          ),
        ],
      ),
    );
  }

  // ──────────────────────────── Aufbau ────────────────────────────

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final conversationId = _detail?.conversationId;
    return DesignSurface(
      child: Stack(
        children: [
          Column(
            children: [
              DesignSubpageHeader(
                leading: DesignIconButton(
                  icon: Icons.arrow_back_rounded,
                  semanticLabel: 'Zurück',
                  tooltip: 'Zurück',
                  onPressed: _navigateBack,
                ),
                title: _detail?.name ?? 'Planung',
                actions: [
                  if (_detail != null && _detail!.canManage)
                    DesignIconButton(
                      icon: Icons.edit_rounded,
                      semanticLabel: 'Planung bearbeiten',
                      tooltip: 'Planung bearbeiten',
                      onPressed: _editTrip,
                    )
                  else if (_detail != null)
                    DesignIconButton(
                      icon: Icons.more_vert_rounded,
                      semanticLabel: 'Weitere Optionen',
                      tooltip: 'Weitere Optionen',
                      onPressed: _openMenu,
                    ),
                  if (_detail != null)
                    DesignIconButton(
                      icon: Icons.flag_rounded,
                      semanticLabel: 'Planung melden',
                      tooltip: 'Planung melden',
                      onPressed: _report,
                    ),
                ],
              ),
              if (_busy)
                const DesignProgressBar(
                  value: null,
                  height: 3,
                  semanticLabel: 'Änderung wird gespeichert',
                ),
              Expanded(child: _buildBody()),
            ],
          ),
          if (conversationId != null)
            Positioned(
              right: tokens.spaceLg,
              bottom: tokens.spaceLg,
              child: DesignFab(
                icon: Icons.forum_rounded,
                tooltip: 'Reisechat öffnen',
                semanticLabel: 'Reisechat öffnen',
                onPressed: () => context.push('/chat/$conversationId'),
              ),
            ),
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
                  _error!,
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  linkify: false,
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
    final detail = _detail;
    if (detail == null) {
      return Center(
        child: DesignText(
          'Planung nicht gefunden',
          style: DesignTextStyle.body,
          color: tokens.textLow,
          linkify: false,
        ),
      );
    }

    final hasIntro =
        (detail.description != null && detail.description!.isNotEmpty) ||
        detail.hasDate;

    return DesignRefreshIndicator(
      onRefresh: _reload,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          top: tokens.spaceSm,
          bottom: detail.conversationId != null
              ? tokens.spaceXxl * 3
              : tokens.spaceXl,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (detail.memberStatus == 'invited')
                  Padding(
                    padding: EdgeInsets.only(bottom: tokens.spaceMd),
                    child: PlanningInviteBanner(
                      busy: _busy,
                      onAccept: () => _respond('accepted'),
                      onDecline: () => _respond('declined'),
                    ),
                  ),
                if (hasIntro)
                  Padding(
                    padding: EdgeInsets.only(bottom: tokens.spaceMd),
                    child: _PlanningIntroCard(detail: detail),
                  ),
                Padding(
                  padding: EdgeInsets.only(bottom: tokens.spaceMd),
                  child: DesignPlanPhaseProgress(
                    phases: planningPhases(
                      detail,
                      onPhaseTap: detail.canManage && detail.state == 'planning'
                          ? _editPhase
                          : null,
                    ),
                  ),
                ),
                PlanningPhaseSection(
                  label: PlanningPhase.label(PlanningPhase.participants),
                  status: detail.topicStatusFor(PlanningPhase.participants),
                  onHelp: () => _showPhaseHelp(PlanningPhase.participants),
                  child: Column(
                    children: [
                      Padding(
                        padding: EdgeInsets.only(bottom: tokens.spaceMd),
                        child: PlanningMembersSection(
                          members: detail.members,
                          canManage: detail.canManage,
                          onInvite: _invite,
                          onManageMember: _manageMember,
                        ),
                      ),
                      PlanningDateOptionsSection(
                        options: detail.dateOptions,
                        members: detail.members,
                        canManage: detail.canManage,
                        currentUserId: _currentUserId,
                        onRespond: _respondDate,
                        onCreate: _createDate,
                        onEdit: _editDate,
                        onDelete: _deleteDate,
                        onFinalize: _finalizeDate,
                      ),
                    ],
                  ),
                ),
                PlanningPhaseSection(
                  label: PlanningPhase.label(PlanningPhase.travel),
                  status: detail.topicStatusFor(PlanningPhase.travel),
                  onHelp: () => _showPhaseHelp(PlanningPhase.travel),
                  child: Column(
                    children: [
                      Padding(
                        padding: EdgeInsets.only(bottom: tokens.spaceMd),
                        child: PlanningTransportSection(
                          transports: detail.transport,
                          onEdit: _editTransport,
                        ),
                      ),
                      PlanningAccommodationSection(
                        options: detail.accommodationOptions,
                        canManage: detail.canManage,
                        currentUserId: _currentUserId,
                        onCreate: _createAccommodation,
                        onEdit: _editAccommodation,
                        onDelete: _deleteAccommodation,
                        onSelect: _selectAccommodation,
                      ),
                    ],
                  ),
                ),
                PlanningPhaseSection(
                  label: PlanningPhase.label(PlanningPhase.program),
                  status: detail.topicStatusFor(PlanningPhase.program),
                  onHelp: () => _showPhaseHelp(PlanningPhase.program),
                  child: PlanningEventsSection(
                    suggestions: detail.eventSuggestions,
                    members: detail.members,
                    canManage: detail.canManage,
                    currentUserId: _currentUserId,
                    onCreate: _createEvent,
                    onEdit: _editEvent,
                    onDelete: _deleteEvent,
                    onConfirm: _confirmEvent,
                    onInterest: _setEventInterest,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanningIntroCard extends StatelessWidget {
  const _PlanningIntroCard({required this.detail});

  final PlanningTripDetail detail;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final hasDescription =
        detail.description != null && detail.description!.isNotEmpty;
    final dateText = detail.allDay
        ? formatDayRange(detail.startDate, detail.endDate)
        : formatInstantRangeInZone(
            detail.startAt,
            detail.endAt,
            detail.timezone,
          );

    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasDescription)
            DesignText(
              detail.description!,
              style: DesignTextStyle.body,
              color: tokens.textHigh,
            ),
          if (hasDescription && detail.hasDate)
            SizedBox(height: tokens.spaceMd),
          if (detail.hasDate) ...[
            Row(
              children: [
                Icon(Icons.schedule_rounded, size: 16, color: tokens.primary),
                SizedBox(width: tokens.spaceXs),
                Expanded(
                  child: DesignText(
                    dateText,
                    style: DesignTextStyle.label,
                    color: tokens.textHigh,
                  ),
                ),
              ],
            ),
            if (!detail.allDay) ...[
              SizedBox(height: tokens.spaceXs),
              Row(
                children: [
                  Icon(Icons.public_rounded, size: 16, color: tokens.textLow),
                  SizedBox(width: tokens.spaceXs),
                  Expanded(
                    child: DesignText(
                      detail.timezone,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Die vier einstellbaren Phasen-Zustände der Planung.
const _phaseStatusOptions = [
  (value: 'pending', label: 'Ausstehend'),
  (value: 'in_progress', label: 'Begonnen'),
  (value: 'completed', label: 'Abgeschlossen'),
  (value: 'skipped', label: 'Übersprungen'),
];

/// Gesammelte Änderungen aus dem „Planung bearbeiten"-Sheet.
class _PlanningEditDraft {
  const _PlanningEditDraft({required this.name, required this.description});

  final String name;
  final String? description;
}

/// Bearbeiten-Sheet für Titel und Beschreibung sowie die Aktivierung.
///
/// Der Phasenstatus wird nicht mehr hier, sondern direkt über die
/// antippbaren Phasen in der Fortschrittsanzeige geändert. „Reise
/// aktivieren" ist erst freigeschaltet, wenn alle Phasen abgeschlossen oder
/// übersprungen sind und ein Name angegeben ist.
class _PlanningEditSheet extends StatefulWidget {
  const _PlanningEditSheet({required this.detail, required this.onActivate});

  final PlanningTripDetail detail;

  /// Wird nach dem Schließen aufgerufen, um die Reise zu aktivieren.
  final Future<void> Function(_PlanningEditDraft draft) onActivate;

  @override
  State<_PlanningEditSheet> createState() => _PlanningEditSheetState();
}

class _PlanningEditSheetState extends State<_PlanningEditSheet> {
  late final TextEditingController _name;
  late final TextEditingController _description;

  /// Aktivierung ist nur in der Planungsphase verfügbar.
  bool get _showPlanning => widget.detail.state == 'planning';

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.detail.name);
    _description = TextEditingController(text: widget.detail.description ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  _PlanningEditDraft _draft() {
    return _PlanningEditDraft(
      name: _name.text.trim(),
      description: _description.text.trim().isEmpty
          ? null
          : _description.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final hasName = _name.text.trim().isNotEmpty;
    final canActivate = widget.detail.allPhasesResolved && hasName;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            'Planung bearbeiten',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Details der Reise',
            style: DesignTextStyle.body,
            color: tokens.textLow,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignTextField(
            label: 'Name',
            hint: 'Name der Reise',
            controller: _name,
            errorText: hasName ? null : 'Bitte gib einen Namen an.',
            onChanged: (_) => setState(() {}),
          ),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            label: 'Beschreibung (optional)',
            hint: 'Beschreibung',
            controller: _description,
            maxLines: 3,
          ),
          SizedBox(height: tokens.spaceXl),
          DesignButton(
            label: 'Speichern',
            fullWidth: true,
            onPressed: hasName ? () => Navigator.pop(context, _draft()) : null,
          ),
          if (_showPlanning) ...[
            SizedBox(height: tokens.spaceXl),
            const DesignDivider(),
            SizedBox(height: tokens.spaceLg),
            DesignButton(
              label: 'Reise aktivieren',
              fullWidth: true,
              onPressed: canActivate
                  ? () {
                      final draft = _draft();
                      Navigator.pop(context);
                      widget.onActivate(draft);
                    }
                  : null,
            ),
            if (!widget.detail.allPhasesResolved) ...[
              SizedBox(height: tokens.spaceSm),
              DesignText(
                'Erst alle Phasen abschließen oder überspringen.',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ],
          ],
        ],
      ),
    );
  }
}
