import 'dart:async';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/pt_models.dart';

class PtStationField extends StatefulWidget {
  const PtStationField({
    required this.label,
    required this.onSelected,
    this.controller,
    super.key,
  });

  final String label;
  final ValueChanged<PtStation> onSelected;
  final TextEditingController? controller;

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
    _debounce?.cancel();
    final text = _controller.text.trim();
    if (text.length < 2) {
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(text));
  }

  Future<void> _search(String query) async {
    setState(() => _loading = true);
    try {
      final service = AppScope.of(context).publicTransport;
      final results = await service.searchStations(query);
      if (!mounted) return;
      setState(() {
        _suggestions = results;
        _showSuggestions = results.isNotEmpty;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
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
    setState(() => _showSuggestions = false);
    _isSelecting = false;
    widget.onSelected(station);
  }

  void _closeSuggestions() {
    setState(() => _showSuggestions = false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DesignTextField(
          controller: _controller,
          label: widget.label,
          hint: widget.label,
          prefixIcon: Icons.train_rounded,
          suffix: _loading
              ? DesignSpinner(
                  size: 18,
                  strokeWidth: 2,
                  color: tokens.textLow,
                )
              : _showSuggestions
              ? DesignIconButton(
                  icon: Icons.close_rounded,
                  semanticLabel: 'Vorschläge schließen',
                  onPressed: _closeSuggestions,
                )
              : null,
        ),
        if (_showSuggestions && _suggestions.isNotEmpty) ...<Widget>[
          SizedBox(height: tokens.spaceXs),
          DesignCard(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.symmetric(
              horizontal: tokens.spaceMd,
              vertical: tokens.spaceXs,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: _suggestions.length,
                itemBuilder: (context, index) {
                  final station = _suggestions[index];
                  return DesignListTile(
                    title: station.name,
                    padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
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
