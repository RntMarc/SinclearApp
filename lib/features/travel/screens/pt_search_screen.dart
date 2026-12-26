import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/url_helper.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_date_time_field.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_slider.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/pt_models.dart';
import '../widgets/pt_station_field.dart';

/// Suchformular für ÖPNV-Verbindungen zwischen zwei Stationen.
class PtSearchScreen extends StatefulWidget {
  const PtSearchScreen({this.initialTripId, super.key});

  /// Optionale Reise-ID, die im Speichern-Sheet vorausgewählt wird.
  final String? initialTripId;

  @override
  State<PtSearchScreen> createState() => _PtSearchScreenState();
}

class _PtSearchScreenState extends State<PtSearchScreen> {
  final _fromController = TextEditingController();
  final _toController = TextEditingController();
  PtStation? _fromStation;
  PtStation? _toStation;
  String? _fromError;
  String? _toError;
  DateTime _departure = DateTime.now();
  bool _initializedDeparture = false;
  bool _arriveBy = false;
  bool _showAdvanced = false;
  int _maxTransfers = 5;
  int _results = 5;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedDeparture) {
      _initializedDeparture = true;
      final tzName = AppScope.maybeOf(context)?.timeZones.effective;
      if (tzName != null) {
        _departure = instantToWallTime(DateTime.now().toUtc(), tzName);
      }
    }
  }

  @override
  void dispose() {
    _fromController.dispose();
    _toController.dispose();
    super.dispose();
  }

  void _navigateBack([bool? result]) {
    if (context.canPop()) {
      context.pop(result);
    } else if (widget.initialTripId != null) {
      context.go('/reisen/${widget.initialTripId}');
    } else {
      context.go('/reisen');
    }
  }

  void _swap() {
    final oldFrom = _fromStation;
    final oldTo = _toStation;
    final tempText = _fromController.text;
    _fromController.text = _toController.text;
    _toController.text = tempText;
    setState(() {
      _fromStation = oldTo;
      _toStation = oldFrom;
      _fromError = null;
      _toError = null;
    });
  }

  Future<void> _search() async {
    final fromError = _fromStation == null
        ? 'Bitte eine Start-Station aus den Vorschlägen wählen.'
        : null;
    final toError = _toStation == null
        ? 'Bitte eine Ziel-Station aus den Vorschlägen wählen.'
        : null;

    if (fromError != null || toError != null) {
      setState(() {
        _fromError = fromError;
        _toError = toError;
      });
      return;
    }

    final tzName = AppScope.maybeOf(context)?.timeZones.effective;
    final departureInstant = tzName != null
        ? wallTimeToInstant(_departure, tzName)
        : _departure;

    final result = await context.push<bool>(
      '/reisen/pt/suche/ergebnisse',
      extra: PtSearchQuery(
        fromStation: _fromStation!,
        toStation: _toStation!,
        departure: departureInstant,
        arriveBy: _arriveBy,
        maxTransfers: _maxTransfers,
        results: _results,
        initialTripId: widget.initialTripId,
      ),
    );
    if (result == true && mounted) {
      _navigateBack(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            title: 'ÖPNV-Suche',
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              semanticLabel: 'Zurück',
              tooltip: 'Zurück',
              onPressed: _navigateBack,
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                tokens.spaceLg,
                tokens.spaceSm,
                tokens.spaceLg,
                tokens.spaceXl,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PtStationField(
                        label: 'Von',
                        controller: _fromController,
                        errorText: _fromError,
                        onSelected: (s) => setState(() {
                          _fromStation = s;
                          _fromError = null;
                        }),
                        onCleared: () {
                          if (_fromStation != null) {
                            setState(() => _fromStation = null);
                          }
                        },
                      ),
                      SizedBox(height: tokens.spaceSm),
                      Center(
                        child: DesignIconButton(
                          icon: Icons.swap_vert_rounded,
                          semanticLabel: 'Start und Ziel tauschen',
                          tooltip: 'Start und Ziel tauschen',
                          onPressed: _swap,
                        ),
                      ),
                      SizedBox(height: tokens.spaceSm),
                      PtStationField(
                        label: 'Nach',
                        controller: _toController,
                        errorText: _toError,
                        onSelected: (s) => setState(() {
                          _toStation = s;
                          _toError = null;
                        }),
                        onCleared: () {
                          if (_toStation != null) {
                            setState(() => _toStation = null);
                          }
                        },
                      ),
                      SizedBox(height: tokens.spaceLg),
                      DesignTabBar(
                        size: DesignTabBarSize.compact,
                        padding: EdgeInsets.zero,
                        index: _arriveBy ? 1 : 0,
                        onChanged: (i) => setState(() => _arriveBy = i == 1),
                        items: const [
                          DesignTabBarItem(label: 'Abfahrt'),
                          DesignTabBarItem(label: 'Ankunft'),
                        ],
                      ),
                      SizedBox(height: tokens.spaceMd),
                      DesignDateTimeField(
                        label: _arriveBy ? 'Ankunft bis' : 'Abfahrt ab',
                        value: _departure,
                        onChanged: (v) => setState(() => _departure = v),
                      ),
                      SizedBox(height: tokens.spaceLg),
                      PressScale(
                        onTap: () =>
                            setState(() => _showAdvanced = !_showAdvanced),
                        borderRadius: BorderRadius.circular(tokens.radiusMd),
                        semanticLabel: 'Erweiterte Optionen',
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: tokens.spaceSm,
                          ),
                          child: Row(
                            children: [
                              DesignText(
                                'Erweiterte Optionen',
                                style: DesignTextStyle.body,
                                color: tokens.primary,
                                linkify: false,
                              ),
                              SizedBox(width: tokens.spaceXs),
                              Icon(
                                _showAdvanced
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                color: tokens.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_showAdvanced) ...[
                        SizedBox(height: tokens.spaceMd),
                        DesignSlider(
                          label: 'Max. Umstiege',
                          value: _maxTransfers.toDouble(),
                          min: 0,
                          max: 10,
                          divisions: 10,
                          valueText: '$_maxTransfers',
                          onChanged: (v) =>
                              setState(() => _maxTransfers = v.round()),
                        ),
                        SizedBox(height: tokens.spaceMd),
                        DesignSlider(
                          label: 'Ergebnisse',
                          value: _results.toDouble(),
                          min: 1,
                          max: 10,
                          divisions: 9,
                          valueText: '$_results',
                          onChanged: (v) =>
                              setState(() => _results = v.round()),
                        ),
                      ],
                      SizedBox(height: tokens.spaceXl),
                      DesignButton(
                        label: 'Verbindungen suchen',
                        icon: Icons.search_rounded,
                        fullWidth: true,
                        onPressed: _search,
                      ),
                      SizedBox(height: tokens.spaceLg),
                      Center(
                        child: PressScale(
                          onTap: () => launchExternalUrl(
                            'https://transitous.org/sources/',
                          ),
                          borderRadius: BorderRadius.circular(tokens.radiusSm),
                          semanticLabel: 'Fahrplandaten von Transitious öffnen',
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.spaceSm,
                              vertical: tokens.spaceXs,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                DesignText(
                                  'Fahrplandaten: Transitious',
                                  style: DesignTextStyle.label,
                                  color: tokens.textLow,
                                ),
                                SizedBox(width: tokens.spaceXs),
                                Icon(
                                  Icons.open_in_new_rounded,
                                  size: 14,
                                  color: tokens.textLow,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
