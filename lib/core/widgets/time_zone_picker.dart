import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../design/theme/design_theme.dart';
import '../../design/widgets/composite/design_bottom_sheet.dart';
import '../../design/widgets/composite/design_list_tile.dart';
import '../../design/widgets/foundation/design_text.dart';
import '../../design/widgets/primitives/design_field_frame.dart';
import '../../design/widgets/primitives/design_text_field.dart';
import '../../design/widgets/primitives/press_scale.dart';
import '../di/app_scope.dart';

/// Oeffnet die durchsuchbare Zeitzonen-Auswahl und liefert die gewaehlte Zone
/// oder null bei Abbruch.
Future<String?> showTimeZoneSheet({
  required BuildContext context,
  required String value,
  String title = 'Zeitzone',
}) async {
  final zones = AppScope.of(context).timeZones.availableZones;
  return showDesignSheet<String>(
    context: context,
    child: _TimeZoneSheet(zones: zones, value: value, title: title),
  );
}

/// Auswahlfeld fuer IANA-Zeitzonen mit Suche.
///
/// Zeigt den aktuellen Wert über [DesignFieldFrame] + [PressScale] und öffnet
/// ein [showDesignSheet] mit [DesignTextField] und [DesignListTile].
class TimeZonePicker extends StatelessWidget {
  const TimeZonePicker({
    required this.value,
    required this.onChanged,
    this.hint = 'Zeitzone',
    super.key,
  });

  /// Aktuell gewaehlte IANA-Zeitzone.
  final String value;

  /// Wird beim Auswaehlen einer Zone aufgerufen.
  final ValueChanged<String> onChanged;

  final String hint;

  Future<void> _openPicker(BuildContext context) async {
    final picked = await showTimeZoneSheet(
      context: context,
      value: value,
      title: hint,
    );
    if (picked != null && picked != value) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return PressScale(
      onTap: () => _openPicker(context),
      borderRadius: BorderRadius.circular(tokens.radiusMd),
      semanticLabel: '$hint: ${value.isEmpty ? 'nicht gewählt' : value}',
      semanticButton: true,
      child: DesignFieldFrame(
        prefixIcon: Icons.public_rounded,
        suffix: Icon(
          Icons.expand_more_rounded,
          color: tokens.textLow,
          size: 20,
        ),
        child: DesignText(
          value.isEmpty ? hint : value,
          style: DesignTextStyle.body,
          color: value.isEmpty ? tokens.textLow : tokens.textHigh,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          linkify: false,
        ),
      ),
    );
  }
}

class _TimeZoneSheet extends StatefulWidget {
  const _TimeZoneSheet({
    required this.zones,
    required this.value,
    required this.title,
  });

  final List<String> zones;
  final String value;
  final String title;

  @override
  State<_TimeZoneSheet> createState() => _TimeZoneSheetState();
}

class _TimeZoneSheetState extends State<_TimeZoneSheet> {
  String _query = '';

  List<String> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return widget.zones;
    return widget.zones
        .where((zone) => zone.toLowerCase().contains(query))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final zones = _filtered;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesignText(
            widget.title,
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignTextField(
            hint: 'Zeitzone suchen...',
            prefixIcon: Icons.search_rounded,
            onChanged: (value) => setState(() => _query = value),
          ),
          SizedBox(height: tokens.spaceMd),
          SizedBox(
            height: 360,
            child: ListView.builder(
              itemCount: zones.length,
              itemBuilder: (context, index) {
                final zone = zones[index];
                final selected = zone == widget.value;
                return DesignListTile(
                  title: zone,
                  selected: selected,
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.spaceSm,
                    vertical: tokens.spaceSm,
                  ),
                  trailing: selected
                      ? Icon(
                          Icons.check_rounded,
                          color: tokens.primary,
                          size: 20,
                        )
                      : null,
                  onTap: () => Navigator.pop(context, zone),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
