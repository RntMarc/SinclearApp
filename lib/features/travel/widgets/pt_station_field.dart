import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/pt_models.dart';

/// Autocomplete-Eingabefeld zur Auswahl einer ÖPNV-Station.
///
/// Meldet manuelle Textänderungen nach einer Auswahl über [onCleared], damit
/// keine veraltete Station abgeschickt wird, und zeigt bei 0 Treffern oder
/// Fehlern eine klare Rückmeldung im Dropdown.
class PtStationField extends StatefulWidget {
  const PtStationField({
    required this.label,
    required this.onSelected,
    this.onCleared,
    this.controller,
    this.errorText,
    super.key,
  });

  final String label;
  final ValueChanged<PtStation> onSelected;
  final VoidCallback? onCleared;
  final TextEditingController? controller;
  final String? errorText;

  @override
  State<PtStationField> createState() => _PtStationFieldState();
}

class _PtStationFieldState extends State<PtStationField> {
  late final TextEditingController _controller;
  Timer? _debounce;
  List<PtStation> _suggestions = [];
  bool _loading = false;
  bool _showSuggestions = false;
  bool _isSelecting = false;
  bool _noResults = false;
  String? _searchError;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TextEditingController();
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.removeListener(_onChanged);
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (_isSelecting) return;
    widget.onCleared?.call();
    _debounce?.cancel();
    final text = _controller.text.trim();
    if (text.length < 2) {
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
        _noResults = false;
        _searchError = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(text));
  }

  Future<void> _search(String query) async {
    setState(() {
      _loading = true;
      _searchError = null;
      _noResults = false;
    });
    try {
      final service = AppScope.of(context).publicTransport;
      final results = await service.searchStations(query);
      if (!mounted) return;
      setState(() {
        _suggestions = results;
        _noResults = results.isEmpty;
        _showSuggestions = true;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _suggestions = [];
        _noResults = false;
        _searchError = 'Stationssuche fehlgeschlagen.';
        _showSuggestions = true;
        _loading = false;
      });
    }
  }

  void _select(PtStation station) {
    _isSelecting = true;
    _debounce?.cancel();
    _controller.text = station.name;
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: station.name.length),
    );
    setState(() {
      _showSuggestions = false;
      _noResults = false;
      _searchError = null;
    });
    _isSelecting = false;
    widget.onSelected(station);
  }

  void _closeSuggestions() {
    setState(() {
      _showSuggestions = false;
      _noResults = false;
      _searchError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final showDropdown =
        _showSuggestions &&
        (_suggestions.isNotEmpty || _noResults || _searchError != null);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DesignTextField(
          controller: _controller,
          label: widget.label,
          hint: widget.label,
          errorText: widget.errorText,
          prefixIcon: Icons.train_rounded,
          suffix: _loading
              ? DesignSpinner(size: 18, strokeWidth: 2, color: tokens.textLow)
              : showDropdown
              ? DesignIconButton(
                  icon: Icons.close_rounded,
                  semanticLabel: 'Vorschläge schließen',
                  tooltip: 'Vorschläge schließen',
                  onPressed: _closeSuggestions,
                )
              : null,
        ),
        if (showDropdown) ...<Widget>[
          SizedBox(height: tokens.spaceXs),
          DesignCard(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.symmetric(
              horizontal: tokens.spaceMd,
              vertical: tokens.spaceSm,
            ),
            child: _searchError != null
                ? DesignText(
                    _searchError!,
                    style: DesignTextStyle.label,
                    color: tokens.danger,
                  )
                : _noResults
                ? DesignText(
                    'Keine Station gefunden.',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      clipBehavior: Clip.none,
                      itemCount: _suggestions.length,
                      itemBuilder: (context, index) {
                        final station = _suggestions[index];
                        return DesignListTile(
                          title: station.name,
                          padding: EdgeInsets.symmetric(
                            vertical: tokens.spaceSm,
                          ),
                          onTap: () => _select(station),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ],
    );
  }
}
