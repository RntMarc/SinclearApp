import 'package:material_ui/material_ui.dart';

import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/design_card.dart';

/// Sanfter horizontaler Datums-Trenner für den Chat-Verlauf.
///
/// Die Linie nimmt rund 88 % der verfügbaren Breite ein (nicht edge-to-edge),
/// läuft an den Außenseiten transparent aus und ist in der Mitte durch das
/// Tageslabel unterbrochen.
class DesignChatDateDivider extends StatelessWidget {
  /// Anzeigetext des Tages (z. B. „Heute" oder „24. Dezember 2025").
  final String label;

  const DesignChatDateDivider({required this.label, super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final lineColor = tokens.divider;

    Widget line({required bool fromLeft}) {
      return Expanded(
        child: Container(
          height: 1,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: fromLeft ? Alignment.centerLeft : Alignment.centerRight,
              end: fromLeft ? Alignment.centerRight : Alignment.centerLeft,
              colors: [lineColor.withValues(alpha: 0), lineColor],
            ),
          ),
        ),
      );
    }

    return FractionallySizedBox(
      widthFactor: 0.88,
      child: Row(
        children: [
          line(fromLeft: true),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceMd),
            child: DesignText(
              label,
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ),
          line(fromLeft: false),
        ],
      ),
    );
  }
}

/// Schwebendes Datum am oberen Rand der Nachrichtenliste.
///
/// Zeigt das Tageslabel der obersten sichtbaren Nachricht als kompakte Pill.
/// Ein `null`-Label blendet die Pill weich aus; die Animation respektiert
/// reduzierte Bewegung.
class DesignChatFloatingDate extends StatelessWidget {
  /// Tageslabel der obersten sichtbaren Nachricht; `null` blendet aus.
  final String? label;

  const DesignChatFloatingDate({this.label, super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 160);
    final label = this.label;

    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) =>
          FadeTransition(opacity: animation, child: child),
      child: label == null
          ? const SizedBox.shrink(key: ValueKey('none'))
          : Semantics(
              key: ValueKey(label),
              liveRegion: true,
              label: 'Nachrichten vom $label',
              child: ExcludeSemantics(
                child: DesignCard(
                  margin: EdgeInsets.zero,
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.spaceMd,
                    vertical: tokens.spaceXs,
                  ),
                  child: DesignText(
                    label,
                    style: DesignTextStyle.label,
                    color: tokens.textHigh,
                  ),
                ),
              ),
            ),
    );
  }
}
