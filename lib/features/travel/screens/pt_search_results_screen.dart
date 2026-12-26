import 'dart:developer' as developer;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_picker_field.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/pt_models.dart';
import '../models/travel_models.dart';
import '../travel_error_messages.dart';

/// Ergebnisliste einer ÖPNV-Verbindungssuche inklusive Zeit-Navigation
/// („Früher“ / „Später“), Speichern und optionaler Zuordnung zu einer Reise.
class PtSearchResultsScreen extends StatefulWidget {
  const PtSearchResultsScreen({
    required this.fromStation,
    required this.toStation,
    required this.departure,
    this.arriveBy = false,
    this.maxTransfers = 5,
    this.results = 5,
    this.initialTripId,
    super.key,
  });

  final PtStation fromStation;
  final PtStation toStation;
  final DateTime departure;
  final bool arriveBy;
  final int maxTransfers;
  final int results;
  final String? initialTripId;

  @override
  State<PtSearchResultsScreen> createState() => _PtSearchResultsScreenState();
}

class _PtSearchResultsScreenState extends State<PtSearchResultsScreen> {
  late DateTime _queryDeparture = widget.departure;
  List<PtJourneySearchResult>? _results;
  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _search();
    }
  }

  void _navigateBack([bool? result]) {
    if (context.canPop()) {
      context.pop(result);
    } else if (result == true && widget.initialTripId != null) {
      context.go('/reisen/${widget.initialTripId}');
    } else {
      context.go(result == true ? '/reisen' : '/reisen/pt/suche');
    }
  }

  void _shiftQueryTime(Duration delta) {
    setState(() => _queryDeparture = _queryDeparture.add(delta));
    _search();
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final service = AppScope.of(context).publicTransport;
      final response = await service.findJourneys(
        from: widget.fromStation.id,
        to: widget.toStation.id,
        departure: toApiDate(_queryDeparture),
        arriveBy: widget.arriveBy,
        results: widget.results,
        maxTransfers: widget.maxTransfers,
      );
      if (!mounted) return;
      setState(() {
        _results = response.data;
        _loading = false;
      });
    } on ApiException catch (e) {
      developer.log('PT search failed', error: e);
      if (!mounted) return;
      setState(() {
        _error = travelErrorMessage(e);
        _loading = false;
      });
    } catch (e, st) {
      developer.log('PT search failed', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  Future<void> _showSaveSheet(PtJourneySearchResult result) async {
    final scope = AppScope.of(context);
    final travelService = scope.travel;
    final timezone = scope.timeZones.effective;

    List<TravelTrip> trips = [];
    try {
      final tripResponse = await travelService.list(limit: 100);
      trips = tripResponse.data;
    } catch (_) {}

    if (!mounted) return;

    String? selectedTripId =
        widget.initialTripId != null &&
            trips.any((t) => t.id == widget.initialTripId)
        ? widget.initialTripId
        : null;
    var saving = false;

    await showDesignSheet<void>(
      context: context,
      child: StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final tokens = DesignTheme.of(sheetContext);

          Future<void> handleSave() async {
            if (saving) return;
            if (result.legs.isEmpty) {
              showDesignToast(sheetContext, 'Keine Fahrtabschnitte vorhanden');
              return;
            }
            setSheetState(() => saving = true);
            try {
              final service = AppScope.of(sheetContext).publicTransport;
              final legMaps = result.legs.map((leg) {
                final json = leg.toJson();
                json['fromStationId'] ??= widget.fromStation.id;
                json['fromStationName'] ??= widget.fromStation.name;
                json['toStationId'] ??= widget.toStation.id;
                json['toStationName'] ??= widget.toStation.name;
                return json;
              }).toList();
              final request = PtSaveJourneyRequest(
                tripId: selectedTripId,
                fromStationId: widget.fromStation.id,
                fromStationName: widget.fromStation.name,
                toStationId: widget.toStation.id,
                toStationName: widget.toStation.name,
                departureTime: toApiDate(
                  result.departureTime ?? _queryDeparture,
                ),
                arrivalTime: toApiDate(result.arrivalTime ?? _queryDeparture),
                duration: result.duration,
                transfers: result.transfers,
                legs: legMaps,
              );
              await service.saveJourney(request);
              if (!sheetContext.mounted) return;
              Navigator.pop(sheetContext);
              if (!mounted) return;
              _navigateBack(true);
            } on ApiException catch (e) {
              developer.log('Save journey failed', error: e);
              if (!sheetContext.mounted) return;
              showDesignToast(sheetContext, travelErrorMessage(e));
              setSheetState(() => saving = false);
            } catch (e, st) {
              developer.log('Save journey failed', error: e, stackTrace: st);
              if (!sheetContext.mounted) return;
              showDesignToast(sheetContext, describeApiError(e));
              setSheetState(() => saving = false);
            }
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DesignText(
                'Verbindung speichern',
                style: DesignTextStyle.subtitle,
                color: tokens.textHigh,
              ),
              SizedBox(height: tokens.spaceLg),
              _buildResultSummary(result, timezone, tokens),
              SizedBox(height: tokens.spaceLg),
              if (trips.isNotEmpty) ...[
                DesignPickerField(
                  label: 'Reise zuordnen (optional)',
                  hint: 'Keine Reise zuordnen',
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
              ],
              Row(
                children: [
                  Expanded(
                    child: DesignButton(
                      variant: DesignButtonVariant.outlined,
                      label: 'Abbrechen',
                      onPressed: saving
                          ? null
                          : () => Navigator.pop(sheetContext),
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: DesignButton(
                      label: 'Speichern',
                      icon: Icons.bookmark_rounded,
                      loading: saving,
                      onPressed: saving ? null : handleSave,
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

  Widget _buildResultSummary(
    PtJourneySearchResult result,
    String timezone,
    DesignTokens tokens,
  ) {
    return Container(
      padding: EdgeInsets.all(tokens.spaceMd),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DesignText(
            '${widget.fromStation.name} \u2192 ${widget.toStation.name}',
            style: DesignTextStyle.body,
            color: tokens.textHigh,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceXs),
          if (result.departureTime != null && result.arrivalTime != null)
            DesignText(
              '${formatDateTimeInZone(result.departureTime!, timezone)} '
              '\u2013 '
              '${formatTimeInZone(result.arrivalTime!, timezone)}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Dauer: ${formatPtDuration(result.duration)} \u2022 '
            '${result.transfers == 0 ? 'Direkt' : '${result.transfers} Umstieg${result.transfers == 1 ? '' : 'e'}'}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          if (result.legs.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            for (final (i, leg) in result.legs.indexed) ...[
              if (i > 0) SizedBox(height: tokens.spaceXs),
              Row(
                children: [
                  Icon(
                    ptModeIcon(leg.mode),
                    size: 16,
                    color: leg.isWalk ? tokens.textLow : tokens.primary,
                  ),
                  SizedBox(width: tokens.spaceXs),
                  Expanded(
                    child: DesignText(
                      leg.isWalk
                          ? _walkLabel(leg)
                          : leg.lineName != null
                          ? '${leg.lineName}: ${leg.fromStationName ?? ""} '
                                '\u2192 ${leg.toStationName ?? ""}'
                          : '${leg.fromStationName ?? ""} '
                                '\u2192 ${leg.toStationName ?? ""}',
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

  String _walkLabel(PtLeg leg) {
    final secs = leg.durationSeconds;
    if (secs != null && secs >= 60) {
      return 'Fußweg (${formatPtDuration(secs)})';
    }
    return 'Fußweg';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final timezone = AppScope.of(context).timeZones.effective;

    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            title: 'Suchergebnisse',
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              semanticLabel: 'Zurück',
              tooltip: 'Zurück',
              onPressed: _navigateBack,
            ),
          ),
          _buildSearchHeader(tokens, timezone),
          Expanded(child: _buildBody(tokens, timezone)),
        ],
      ),
    );
  }

  Widget _buildSearchHeader(DesignTokens tokens, String timezone) {
    final modePrefix = widget.arriveBy ? 'Ankunft bis' : 'Abfahrt ab';
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceXs,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DesignText(
                '${widget.fromStation.name} \u2192 ${widget.toStation.name}',
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                '$modePrefix ${formatDateTimeInZone(_queryDeparture, timezone)}',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
              SizedBox(height: tokens.spaceSm),
              Row(
                children: [
                  Expanded(
                    child: DesignButton(
                      variant: DesignButtonVariant.outlined,
                      icon: Icons.chevron_left_rounded,
                      label: 'Früher',
                      onPressed: _loading
                          ? null
                          : () => _shiftQueryTime(const Duration(hours: -1)),
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: DesignButton(
                      variant: DesignButtonVariant.outlined,
                      icon: Icons.chevron_right_rounded,
                      label: 'Später',
                      onPressed: _loading
                          ? null
                          : () => _shiftQueryTime(const Duration(hours: 1)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(DesignTokens tokens, String timezone) {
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
                'Fehler bei der Suche',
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
                onPressed: _search,
              ),
            ],
          ),
        ),
      );
    }

    if (_results == null || _results!.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: DesignText(
            'Keine Verbindungen gefunden',
            style: DesignTextStyle.body,
            color: tokens.textLow,
            textAlign: TextAlign.center,
            linkify: false,
          ),
        ),
      );
    }

    return DesignRefreshIndicator(
      onRefresh: _search,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              tokens.spaceSm,
              tokens.spaceLg,
              tokens.spaceXl,
            ),
            itemCount: _results!.length,
            separatorBuilder: (_, _) => SizedBox(height: tokens.spaceMd),
            itemBuilder: (context, index) {
              final result = _results![index];
              return _ResultCard(
                result: result,
                timezone: timezone,
                onTap: () => _showSaveSheet(result),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.result,
    required this.timezone,
    required this.onTap,
  });

  final PtJourneySearchResult result;
  final String timezone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final transitLegs = result.transitLegs;
    final transfersLabel = result.transfers == 0
        ? 'Direkt'
        : '${result.transfers} Umstieg${result.transfers == 1 ? '' : 'e'}';

    String? timeLabel;
    if (result.departureTime != null && result.arrivalTime != null) {
      final depWall = instantToWallTime(result.departureTime!, timezone);
      final arrWall = instantToWallTime(result.arrivalTime!, timezone);
      final dayDiff = daysBetween(depWall, arrWall);
      final suffix = dayDiff > 0 ? ' (+${dayDiff}d)' : '';
      timeLabel =
          '${formatTimeInZone(result.departureTime!, timezone)} '
          '\u2013 ${formatTimeInZone(result.arrivalTime!, timezone)}$suffix';
    }

    return DesignCard(
      margin: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                transitLegs.isNotEmpty
                    ? ptModeIcon(transitLegs.first.mode)
                    : Icons.directions_transit_rounded,
                color: tokens.primary,
                size: 20,
              ),
              SizedBox(width: tokens.spaceSm),
              if (timeLabel != null)
                Expanded(
                  child: DesignText(
                    timeLabel,
                    style: DesignTextStyle.subtitle,
                    color: tokens.textHigh,
                  ),
                ),
              Icon(Icons.chevron_right_rounded, color: tokens.textLow),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            '${formatPtDuration(result.duration)} \u2022 $transfersLabel',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          if (transitLegs.isNotEmpty ||
              result.hasCancellation ||
              result.maxDelayMinutes > 0) ...[
            SizedBox(height: tokens.spaceSm),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: [
                if (result.hasCancellation)
                  DesignBadge(label: 'Ausgefallen', color: tokens.danger)
                else if (result.maxDelayMinutes > 0)
                  DesignBadge(
                    label: '+${result.maxDelayMinutes} Min.',
                    color: tokens.warning,
                  ),
                for (final leg in transitLegs)
                  DesignBadge(
                    label: leg.lineName ?? ptModeLabel(leg.mode),
                    color: tokens.surfaceVariant,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
