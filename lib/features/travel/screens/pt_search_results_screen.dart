import 'dart:developer' as developer;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_picker_field.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/pt_models.dart';
import '../models/travel_models.dart';

/// Ergebnisliste einer ÖPNV-Verbindungssuche inklusive Speichern und
/// optionaler Zuordnung zu einer Reise.
class PtSearchResultsScreen extends StatefulWidget {
  const PtSearchResultsScreen({
    required this.fromStation,
    required this.toStation,
    required this.departure,
    this.arriveBy = false,
    this.maxTransfers = 5,
    this.results = 5,
    super.key,
  });

  final PtStation fromStation;
  final PtStation toStation;
  final DateTime departure;
  final bool arriveBy;
  final int maxTransfers;
  final int results;

  @override
  State<PtSearchResultsScreen> createState() => _PtSearchResultsScreenState();
}

class _PtSearchResultsScreenState extends State<PtSearchResultsScreen> {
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
    } else {
      context.go(result == true ? '/reisen' : '/reisen/pt/suche');
    }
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
        departure: toApiDate(widget.departure),
        arriveBy: widget.arriveBy,
        results: widget.results,
        maxTransfers: widget.maxTransfers,
      );
      if (!mounted) return;
      setState(() {
        _results = response.data;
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

    String? selectedTripId;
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
                  result.departureTime ?? widget.departure,
                ),
                arrivalTime: toApiDate(result.arrivalTime ?? widget.departure),
                duration: result.duration,
                transfers: result.transfers,
                legs: legMaps,
              );
              await service.saveJourney(request);
              if (!sheetContext.mounted) return;
              Navigator.pop(sheetContext);
              if (!mounted) return;
              _navigateBack(true);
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
              DesignButton(
                label: saving ? 'Speichern...' : 'Speichern',
                icon: Icons.bookmark_rounded,
                fullWidth: true,
                loading: saving,
                onPressed: saving ? null : handleSave,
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
    return DesignCard(
      margin: EdgeInsets.zero,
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
              '${formatDateTimeInZone(result.arrivalTime!, timezone)}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Dauer: ${formatPtDuration(result.duration)} \u2022 '
            '${result.transfers} Umstieg${result.transfers == 1 ? '' : 'e'}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceSm),
          for (final leg in result.legs) ...[
            Row(
              children: [
                Icon(ptModeIcon(leg.mode), size: 16, color: tokens.primary),
                SizedBox(width: tokens.spaceXs),
                Expanded(
                  child: DesignText(
                    leg.lineName != null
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
            SizedBox(height: tokens.spaceXs),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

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
        child: DesignText(
          'Keine Verbindungen gefunden',
          style: DesignTextStyle.body,
          color: tokens.textLow,
          linkify: false,
        ),
      );
    }

    final timezone = AppScope.of(context).timeZones.effective;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: ListView.separated(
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
    return DesignCard(
      margin: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.directions_transit_rounded,
                color: tokens.primary,
                size: 20,
              ),
              SizedBox(width: tokens.spaceSm),
              if (result.departureTime != null && result.arrivalTime != null)
                Expanded(
                  child: DesignText(
                    '${formatTimeInZone(result.departureTime!, timezone)} '
                    '\u2013 '
                    '${formatTimeInZone(result.arrivalTime!, timezone)}',
                    style: DesignTextStyle.body,
                    color: tokens.textHigh,
                    linkify: false,
                  ),
                ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            '${formatPtDuration(result.duration)} \u2022 '
            '${result.transfers} Umstieg${result.transfers == 1 ? '' : 'e'}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceXs),
          if (result.legs.isNotEmpty)
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: result.legs.map((leg) {
                return DesignChip(label: leg.lineName ?? ptModeLabel(leg.mode));
              }).toList(),
            ),
        ],
      ),
    );
  }
}
