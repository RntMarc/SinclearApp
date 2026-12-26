import 'dart:async';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/pt_models.dart';
import '../models/travel_models.dart';
import '../models/travel_planning_models.dart';
import '../widgets/pt_journey_card.dart';
import '../widgets/travel_create_sheet.dart';

/// Hauptübersicht für Planungen, Reisen, Einzelevents und ÖPNV-Fahrten.
class TravelScreen extends StatefulWidget {
  const TravelScreen({super.key});

  @override
  State<TravelScreen> createState() => _TravelScreenState();
}

class _TravelScreenState extends State<TravelScreen> {
  bool _loading = true;
  String? _error;
  String? _partialError;
  List<TimelineEntry> _current = [];
  List<TimelineEntry> _future = [];
  List<TimelineEntry> _past = [];
  List<PtSavedJourney> _upcomingPtJourneys = [];
  List<PtSavedJourney> _pastPtJourneys = [];
  bool _showPastPt = false;
  List<PlanningTrip> _planning = [];
  bool _hasLoaded = false;

  /// Ein einzelner Bereich darf die Seite nie unbegrenzt im Ladezustand halten.
  static const _sectionTimeout = Duration(seconds: 20);

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
      unawaited(_refreshUnread());
    }
  }

  Future<void> _refreshUnread() async {
    try {
      final scope = AppScope.of(context);
      await scope.notification.refreshUnread(
        token: await scope.auth.getAccessToken(),
      );
    } catch (e) {
      developer.log('refreshUnread failed', error: e);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _partialError = null;
    });

    try {
      final scope = AppScope.of(context);
      final travel = scope.travel;
      final planningService = scope.planning;
      final ptService = scope.publicTransport;

      // Die vier Bereiche werden unabhängig geladen, damit ein einzelner
      // fehlschlagender Endpunkt nicht die komplette Reisen-Seite blockiert.
      final results = await Future.wait<Object?>([
        _guard(() => travel.list(limit: 100)),
        _guard(() => travel.getStandaloneEvents(limit: 100)),
        _guard(() => planningService.list(limit: 100)),
        _guard(() => ptService.listJourneys(limit: 100)),
      ]);

      final trips = results[0] as TravelTripListResponse?;
      final standalone = results[1] as TravelStandaloneEventListResponse?;
      final planning = results[2] as PlanningTripListResponse?;
      final ptResponse = results[3] as PtSavedJourneyListResponse?;

      if (!mounted) return;

      if (trips == null &&
          standalone == null &&
          planning == null &&
          ptResponse == null) {
        setState(() {
          _error = _partialError ?? 'Die Reisen konnten nicht geladen werden.';
          _loading = false;
        });
        return;
      }

      final entries = <TimelineEntry>[
        if (trips != null)
          for (final t in trips.data)
            TimelineEntry(
              id: t.id,
              name: t.name,
              description: t.description,
              allDay: t.allDay,
              timezone: t.timezone,
              startAt: t.startAt,
              endAt: t.endAt,
              startDate: t.startDate,
              endDate: t.endDate,
              isTrip: true,
            ),
        if (standalone != null)
          for (final e in standalone.data)
            TimelineEntry(
              id: e.id,
              name: e.name,
              description: e.description,
              allDay: e.allDay,
              timezone: e.timezone,
              startAt: e.startAt,
              endAt: e.endAt,
              startDate: e.startDate,
              endDate: e.endDate,
              isTrip: false,
            ),
      ];

      final now = DateTime.now();
      final current = <TimelineEntry>[];
      final future = <TimelineEntry>[];
      final past = <TimelineEntry>[];

      for (final entry in entries) {
        if (!entry.startInstant.isAfter(now) &&
            !entry.endInstant.isBefore(now)) {
          current.add(entry);
        } else if (entry.startInstant.isAfter(now)) {
          future.add(entry);
        } else {
          past.add(entry);
        }
      }

      current.sort((a, b) => a.startInstant.compareTo(b.startInstant));
      future.sort((a, b) => a.startInstant.compareTo(b.startInstant));
      past.sort((a, b) => b.endInstant.compareTo(a.endInstant));

      final upcomingPt = <PtSavedJourney>[];
      final pastPt = <PtSavedJourney>[];
      for (final j in ptResponse?.data ?? const <PtSavedJourney>[]) {
        if (j.arrivalTime.isBefore(now)) {
          pastPt.add(j);
        } else {
          upcomingPt.add(j);
        }
      }
      upcomingPt.sort((a, b) => a.departureTime.compareTo(b.departureTime));
      pastPt.sort((a, b) => b.departureTime.compareTo(a.departureTime));

      setState(() {
        _current = current;
        _future = future;
        _past = past;
        _upcomingPtJourneys = upcomingPt;
        _pastPtJourneys = pastPt;
        _planning = planning?.data ?? <PlanningTrip>[];
        _loading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load travel', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  /// Lädt einen Bereich und fängt Fehler ab, statt die ganze Seite scheitern
  /// zu lassen. Merkt sich die erste Fehlermeldung für einen Hinweis.
  Future<T?> _guard<T>(Future<T> Function() fn) async {
    try {
      return await fn().timeout(_sectionTimeout);
    } catch (e, st) {
      developer.log('Failed to load travel section', error: e, stackTrace: st);
      _partialError ??= describeApiError(e);
      return null;
    }
  }

  Future<void> _navigateToCreate(String route) async {
    final changed = await context.push<bool>(route);
    if (changed == true && mounted) _load();
  }

  Future<void> _openCreateMenu() async {
    final action = await showTravelCreateSheet(context: context);
    if (action == null || !mounted) return;
    switch (action) {
      case TravelCreateAction.tripWithPlanning:
        await _navigateToCreate('/reisen/planung/neu');
      case TravelCreateAction.tripWithoutPlanning:
        await _navigateToCreate('/reisen/neu');
      case TravelCreateAction.standaloneEvent:
        await _navigateToCreate('/reisen/einzelevent/neu');
      case TravelCreateAction.ptSearch:
        await _navigateToCreate('/reisen/pt/suche');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Stack(
      children: [
        DesignSurface(child: _buildBody()),
        Positioned(
          right: tokens.spaceLg,
          bottom: tokens.spaceLg,
          child: DesignFab(
            icon: Icons.add_rounded,
            onPressed: _openCreateMenu,
            tooltip: 'Neu erstellen',
            semanticLabel: 'Neu erstellen',
          ),
        ),
      ],
    );
  }

  Widget _buildBody() {
    final tokens = DesignTheme.of(context);

    if (_loading) {
      return DesignRefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.5,
              child: Center(child: DesignSpinner(color: tokens.primary)),
            ),
          ],
        ),
      );
    }

    if (_error != null) {
      return DesignRefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.5,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DesignText(
                      'Fehler beim Laden der Reisen',
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                      textAlign: TextAlign.center,
                      linkify: false,
                    ),
                    SizedBox(height: tokens.spaceSm),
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
            ),
          ],
        ),
      );
    }

    final hasEntries =
        _planning.isNotEmpty ||
        _current.isNotEmpty ||
        _future.isNotEmpty ||
        _past.isNotEmpty ||
        _upcomingPtJourneys.isNotEmpty ||
        _pastPtJourneys.isNotEmpty;

    if (!hasEntries) {
      return DesignRefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.5,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.event_rounded, size: 64, color: tokens.textLow),
                    SizedBox(height: tokens.spaceLg),
                    DesignText(
                      'Keine Planungen, Reisen, Events oder ÖPNV-Fahrten '
                      'gefunden',
                      style: DesignTextStyle.body,
                      color: tokens.textLow,
                      textAlign: TextAlign.center,
                      linkify: false,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return ListenableBuilder(
      listenable: AppScope.of(context).notification,
      builder: (context, _) => DesignRefreshIndicator(
        onRefresh: _load,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(
            top: tokens.spaceSm,
            bottom: tokens.spaceXxl * 3,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_partialError != null) _buildPartialErrorBanner(),
                  if (_planning.isNotEmpty) ..._buildPlanningSection(),
                  if (_current.isNotEmpty)
                    ..._buildSection('Aktuell', _current),
                  if (_future.isNotEmpty) ..._buildSection('Kommend', _future),
                  if (_upcomingPtJourneys.isNotEmpty) ..._buildPtSection(),
                  if (_past.isNotEmpty) ..._buildSection('Vergangen', _past),
                  if (_pastPtJourneys.isNotEmpty) ..._buildPastPtSection(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPartialErrorBanner() {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceMd,
        tokens.spaceLg,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: tokens.textLow),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: DesignText(
              'Einige Bereiche konnten nicht geladen werden: $_partialError',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSection(String title, List<TimelineEntry> entries) {
    final tokens = DesignTheme.of(context);
    final notification = AppScope.of(context).notification;
    final unreadTripIds = notification.unreadTripIds;
    final unreadEventIds = notification.unreadStandaloneEventIds;
    return [
      Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceXl,
          tokens.spaceLg,
          tokens.spaceXs,
        ),
        child: DesignText(
          title,
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
      ),
      ...entries.map((entry) {
        final unreadIds = entry.isTrip ? unreadTripIds : unreadEventIds;
        return DesignCard(
          margin: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            0,
            tokens.spaceLg,
            tokens.spaceMd,
          ),
          padding: EdgeInsets.all(tokens.spaceMd),
          pulseColor: unreadIds.contains(entry.id) ? tokens.accentA : null,
          onTap: entry.isTrip
              ? () => context.go('/reisen/${entry.id}')
              : () => _navigateToCreate('/reisen/einzelevent/${entry.id}'),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  entry.isTrip ? Icons.flight_rounded : Icons.event_rounded,
                  color: tokens.primary,
                  size: 20,
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      entry.name,
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                      linkify: false,
                    ),
                    if (!entry.isTrip) ...[
                      SizedBox(height: tokens.spaceXs),
                      DesignBadge(label: 'Event', color: tokens.primary),
                    ],
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      entry.allDay
                          ? formatDayRange(entry.startDate, entry.endDate)
                          : formatInstantRangeInZone(
                              entry.startAt,
                              entry.endAt,
                              entry.timezone,
                            ),
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.only(left: tokens.spaceMd),
                child: Icon(Icons.chevron_right_rounded, color: tokens.textLow),
              ),
            ],
          ),
        );
      }),
    ];
  }

  List<Widget> _buildPlanningSection() {
    final tokens = DesignTheme.of(context);
    final unread = AppScope.of(context).notification.unreadTripIds;
    return [
      Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceXl,
          tokens.spaceLg,
          tokens.spaceXs,
        ),
        child: DesignText(
          'Planungen',
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
      ),
      ..._planning.map((trip) {
        final resolved = PlanningPhase.order.where((topic) {
          final status = trip.topicStatusFor(topic);
          return status == 'completed' || status == 'skipped';
        }).length;
        final statusText = trip.allPhasesResolved
            ? 'Bereit zur Aktivierung'
            : '$resolved von 3 Phasen erledigt';
        final dateLabel = _planningDateText(trip);
        return DesignCard(
          margin: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            0,
            tokens.spaceLg,
            tokens.spaceMd,
          ),
          padding: EdgeInsets.all(tokens.spaceMd),
          pulseColor: unread.contains(trip.id) ? tokens.accentA : null,
          onTap: () => context.go('/reisen/planung/${trip.id}'),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  Icons.groups_rounded,
                  color: tokens.primary,
                  size: 20,
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      trip.name,
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                      linkify: false,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    Wrap(
                      spacing: tokens.spaceSm,
                      runSpacing: tokens.spaceXs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        DesignBadge(label: 'Planung', color: tokens.accentA),
                        if (trip.memberStatus == 'invited')
                          DesignBadge(
                            label: 'Eingeladen',
                            color: tokens.warning,
                          ),
                        DesignText(
                          statusText,
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                      ],
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      dateLabel,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.only(left: tokens.spaceMd),
                child: Icon(Icons.chevron_right_rounded, color: tokens.textLow),
              ),
            ],
          ),
        );
      }),
    ];
  }

  String _planningDateText(PlanningTrip trip) => trip.allDay
      ? formatDayRange(trip.startDate, trip.endDate)
      : formatInstantRangeInZone(trip.startAt, trip.endAt, trip.timezone);

  List<Widget> _buildPtSection() {
    final tokens = DesignTheme.of(context);
    return [
      Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceXl,
          tokens.spaceLg,
          tokens.spaceSm,
        ),
        child: DesignText(
          'ÖPNV-Fahrten',
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
      ),
      for (final journey in _upcomingPtJourneys)
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            0,
            tokens.spaceLg,
            tokens.spaceMd,
          ),
          child: PtJourneyCard(
            journey: journey,
            onTap: () => _navigateToCreate('/reisen/pt/${journey.id}'),
          ),
        ),
    ];
  }

  List<Widget> _buildPastPtSection() {
    final tokens = DesignTheme.of(context);
    return [
      Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceXl,
          tokens.spaceLg,
          tokens.spaceSm,
        ),
        child: PressScale(
          onTap: () => setState(() => _showPastPt = !_showPastPt),
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          semanticLabel: _showPastPt
              ? 'Vergangene ÖPNV-Fahrten ausblenden'
              : 'Vergangene ÖPNV-Fahrten anzeigen',
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
            child: Row(
              children: [
                Expanded(
                  child: DesignText(
                    'Vergangene ÖPNV-Fahrten (${_pastPtJourneys.length})',
                    style: DesignTextStyle.subtitle,
                    color: tokens.textLow,
                  ),
                ),
                Icon(
                  _showPastPt
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
        ),
      ),
      if (_showPastPt)
        for (final journey in _pastPtJourneys)
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceMd,
            ),
            child: PtJourneyCard(
              journey: journey,
              onTap: () => _navigateToCreate('/reisen/pt/${journey.id}'),
            ),
          ),
    ];
  }
}
