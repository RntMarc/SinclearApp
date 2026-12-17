import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/design_field_frame.dart';
import '../primitives/press_scale.dart';
import 'design_bottom_sheet.dart';

/// Eine Auswahloption für [DesignPickerField].
class DesignPickerItem {
  const DesignPickerItem({required this.value, required this.label, this.icon});

  final String value;
  final String label;

  /// Optionales Emoji, das vor dem Label angezeigt wird.
  final String? icon;
}

/// Read-only-Auswahlfeld im Design-Token-Stil, das eine [showDesignSheet]-
/// Auswahlliste öffnet.
///
/// Ersetzt Material-`Dropdown`s in Formularen und nutzt [DesignFieldFrame]
/// sowie [PressScale] für einheitliche Fokus-, Hover- und Touch-Eigenschaften.
class DesignPickerField extends StatelessWidget {
  const DesignPickerField({
    required this.items,
    required this.value,
    required this.onChanged,
    this.label,
    this.hint,
    this.errorText,
    this.prefixIcon,
    this.enabled = true,
    this.semanticLabel,
    super.key,
  });

  /// Alle auswählbaren Optionen.
  final List<DesignPickerItem> items;

  /// Aktuell gewählter API-Wert (aus [DesignPickerItem.value]).
  final String? value;

  /// Wird beim Auswählen einer Option mit deren Wert aufgerufen.
  final ValueChanged<String> onChanged;

  /// Optionaler Feld-Titel oberhalb des Rahmens.
  final String? label;

  /// Platzhaltertext, solange keine Auswahl getroffen wurde.
  final String? hint;

  /// Optionaler Fehlertext unterhalb des Rahmens.
  final String? errorText;

  final IconData? prefixIcon;
  final bool enabled;
  final String? semanticLabel;

  String? get _selectedLabel {
    if (value == null) return null;
    for (final item in items) {
      if (item.value == value) return item.label;
    }
    return null;
  }

  Future<void> _openPicker(BuildContext context) async {
    final tokens = DesignTheme.of(context);
    final picked = await showDesignSheet<String>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesignText(
            label ?? hint ?? 'Auswählen',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          ...items.map((item) {
            final selected = item.value == value;
            return PressScale(
              onTap: () => Navigator.pop(context, item.value),
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              semanticLabel: item.label,
              semanticSelected: selected,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: tokens.spaceMd,
                    horizontal: tokens.spaceXs,
                  ),
                  child: Row(
                    children: <Widget>[
                      if (item.icon != null) ...<Widget>[
                        DesignText(
                          item.icon!,
                          style: DesignTextStyle.body,
                          linkify: false,
                        ),
                        SizedBox(width: tokens.spaceSm),
                      ],
                      Expanded(
                        child: DesignText(
                          item.label,
                          style: DesignTextStyle.body,
                          color: selected ? tokens.primary : tokens.textHigh,
                          linkify: false,
                        ),
                      ),
                      if (selected)
                        Icon(
                          Icons.check_rounded,
                          size: 20,
                          color: tokens.primary,
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
    if (picked != null && picked != value) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final selectedLabel = _selectedLabel;
    final textColor = !enabled
        ? tokens.disabledForeground
        : selectedLabel != null
        ? tokens.textHigh
        : tokens.textLow;

    return PressScale(
      onTap: enabled ? () => _openPicker(context) : null,
      borderRadius: BorderRadius.circular(tokens.radiusMd),
      semanticLabel:
          semanticLabel ??
          '${label ?? hint ?? 'Auswahl'}: ${selectedLabel ?? 'nicht gewählt'}',
      semanticButton: true,
      child: DesignFieldFrame(
        label: label,
        errorText: errorText,
        enabled: enabled,
        prefixIcon: prefixIcon,
        suffix: Icon(
          Icons.expand_more_rounded,
          color: enabled ? tokens.textLow : tokens.disabledForeground,
          size: 20,
        ),
        child: DesignText(
          selectedLabel ?? hint ?? '',
          style: DesignTextStyle.body,
          color: textColor,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          linkify: false,
        ),
      ),
    );
  }
}
