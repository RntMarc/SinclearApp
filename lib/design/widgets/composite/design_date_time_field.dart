import 'package:material_ui/material_ui.dart'
    show Icons, TimeOfDay, showDatePicker, showTimePicker;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/design_field_frame.dart';
import '../primitives/press_scale.dart';

/// Read-only Datum- bzw. Datum+Uhrzeit-Auswahlfeld im Design-Token-Stil.
///
/// Nutzt [DesignFieldFrame] + [PressScale] für einheitliche Fokus-, Hover- und
/// Touch-Eigenschaften. Mit [showTime] = `false` wird nur ein Datum gewählt.
class DesignDateTimeField extends StatelessWidget {
  const DesignDateTimeField({
    required this.value,
    required this.onChanged,
    this.label,
    this.hint,
    this.errorText,
    this.showTime = true,
    this.enabled = true,
    this.prefixIcon = Icons.event_rounded,
    this.semanticLabel,
    super.key,
  });

  /// Aktuell gewählter Zeitpunkt (Wandzeit), `null` wenn nichts gewählt.
  final DateTime? value;

  /// Wird beim Auswählen mit dem neuen Zeitpunkt aufgerufen.
  final ValueChanged<DateTime> onChanged;

  /// Optionaler Feld-Titel oberhalb des Rahmens.
  final String? label;

  /// Platzhaltertext, solange kein Wert gewählt ist.
  final String? hint;

  /// Optionaler Fehlertext unterhalb des Rahmens.
  final String? errorText;

  /// Ob zusätzlich zur Uhrzeit ein Datum gewählt wird.
  final bool showTime;

  final bool enabled;
  final IconData prefixIcon;
  final String? semanticLabel;

  Future<void> _openPicker(BuildContext context) async {
    final now = DateTime.now();
    final initial = value ?? now;
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 20),
    );
    if (pickedDate == null) return;
    if (!context.mounted) return;

    var result = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      initial.hour,
      initial.minute,
    );

    if (showTime) {
      final pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(initial),
      );
      if (pickedTime == null) return;
      result = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    }

    onChanged(result);
  }

  static String _format(DateTime value, bool showTime) {
    final date =
        '${value.day.toString().padLeft(2, '0')}.'
        '${value.month.toString().padLeft(2, '0')}.'
        '${value.year}';
    if (!showTime) return date;
    final time =
        '${value.hour.toString().padLeft(2, '0')}:'
        '${value.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final formatted = value != null ? _format(value!, showTime) : null;
    final textColor = !enabled
        ? tokens.disabledForeground
        : formatted != null
        ? tokens.textHigh
        : tokens.textLow;

    return PressScale(
      onTap: enabled ? () => _openPicker(context) : null,
      borderRadius: BorderRadius.circular(tokens.radiusMd),
      semanticLabel:
          semanticLabel ??
          '${label ?? hint ?? 'Datum'}: ${formatted ?? 'nicht gewählt'}',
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
          formatted ?? hint ?? '',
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
