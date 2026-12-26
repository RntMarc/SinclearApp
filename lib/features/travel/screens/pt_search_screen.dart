import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_date_time_field.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_slider.dart';
import '../../../design/widgets/primitives/design_switch.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/pt_models.dart';
import '../widgets/pt_station_field.dart';

/// Suchformular für ÖPNV-Verbindungen zwischen zwei Stationen.
class PtSearchScreen extends StatefulWidget {
  const PtSearchScreen({super.key});

  @override
  State<PtSearchScreen> createState() => _PtSearchScreenState();
}

class _PtSearchScreenState extends State<PtSearchScreen> {
  final _fromController = TextEditingController();
  final _toController = TextEditingController();
  PtStation? _fromStation;
  PtStation? _toStation;
  DateTime _departure = DateTime.now();
  bool _arriveBy = false;
  bool _showAdvanced = false;
  int _maxTransfers = 5;
  int _results = 5;

  @override
  void dispose() {
    _fromController.dispose();
    _toController.dispose();
    super.dispose();
  }

  void _navigateBack([bool? result]) {
    if (context.canPop()) {
      context.pop(result);
    } else {
      context.go('/reisen');
    }
  }

  void _swap() {
    final tempController = _fromController.text;
    _fromController.text = _toController.text;
    _toController.text = tempController;
    final tempStation = _fromStation;
    setState(() {
      _fromStation = _toStation;
      _toStation = tempStation;
    });
  }

  Future<void> _search() async {
    if (_fromStation == null || _toStation == null) {
      showDesignToast(context, 'Bitte Von- und Nach-Station wählen');
      return;
    }
    final result = await context.push<bool>(
      '/reisen/pt/suche/ergebnisse',
      extra: PtSearchQuery(
        fromStation: _fromStation!,
        toStation: _toStation!,
        departure: _departure,
        arriveBy: _arriveBy,
        maxTransfers: _maxTransfers,
        results: _results,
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PtStationField(
                        label: 'Von',
                        controller: _fromController,
                        onSelected: (s) => _fromStation = s,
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
                        onSelected: (s) => _toStation = s,
                      ),
                      SizedBox(height: tokens.spaceLg),
                      DesignDateTimeField(
                        label: _arriveBy ? 'Ankunft bis' : 'Abfahrt',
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
                        DesignListTile(
                          title: 'Ankunftszeit suchen',
                          padding: EdgeInsets.symmetric(
                            vertical: tokens.spaceXs,
                          ),
                          trailing: DesignSwitch(
                            value: _arriveBy,
                            semanticLabel: 'Ankunftszeit suchen',
                            onChanged: (v) => setState(() => _arriveBy = v),
                          ),
                          onTap: () => setState(() => _arriveBy = !_arriveBy),
                        ),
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
                        label: 'Suchen',
                        icon: Icons.search_rounded,
                        fullWidth: true,
                        onPressed: _search,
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
