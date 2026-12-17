import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/design_badge.dart';
import '../primitives/press_scale.dart';

/// Ein Eintrag der [DesignTabBar].
class DesignTabBarItem {
  const DesignTabBarItem({
    this.icon,
    required this.label,
    this.badgeLabel,
  });

  /// Optionales Icon vor dem Label. Weglassen für kompakte Text-Segmente
  /// (z. B. Modus- oder Design-Umschalter).
  final IconData? icon;
  final String label;

  /// Optionaler Zähler rechts vom Label (z. B. ungelesene Chats).
  final String? badgeLabel;
}

/// Einheitliche segmentierte Pill-Leiste für Tabs **und** exklusive
/// Segment-Umschalter (z. B. Dashboard | Chat, System | Hell | Dunkel,
/// Design-Auswahl).
///
/// Genau ein Eintrag ist aktiv und die Einträge teilen sich die volle Breite.
/// Für Mehrfach-Auswahl oder Sortier-Filter sind [DesignChip]s die richtige
/// Wahl.
class DesignTabBar extends StatelessWidget {
  const DesignTabBar({
    required this.items,
    required this.index,
    required this.onChanged,
    this.padding,
    this.scrollable = false,
    super.key,
  });

  final List<DesignTabBarItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  /// Äußerer Abstand. Standard ist `spaceLg` horizontal und unten, `spaceMd`
  /// oben – passend zur Tab-Leiste des Home-Screens. `EdgeInsets.zero` für
  /// eingebettete Segment-Schalter in Karten/Formularen.
  final EdgeInsetsGeometry? padding;

  /// Ermöglicht horizontales Scrollen bei vielen Tabs (z. B. > 3 Einträge).
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final effectivePadding =
        padding ??
        EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceMd,
          tokens.spaceLg,
          tokens.spaceLg,
        );
    final pillDecoration = BoxDecoration(
      color: tokens.surfaceVariant.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      border: Border.all(color: tokens.border.withValues(alpha: 0.5)),
    );

    if (scrollable) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: effectivePadding,
        child: Container(
          padding: EdgeInsets.all(tokens.spaceXs),
          decoration: pillDecoration,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (var i = 0; i < items.length; i++)
                _segment(context, tokens, items[i], i),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: effectivePadding,
      child: Container(
        padding: EdgeInsets.all(tokens.spaceXs),
        decoration: pillDecoration,
        child: Row(
          children: <Widget>[
            for (var i = 0; i < items.length; i++)
              _segment(context, tokens, items[i], i),
          ],
        ),
      ),
    );
  }

  Widget _segment(
    BuildContext context,
    DesignTokens tokens,
    DesignTabBarItem item,
    int segmentIndex,
  ) {
    final active = segmentIndex == index;
    final fg = active ? tokens.onPrimary : tokens.textHigh;
    final radius = BorderRadius.circular(tokens.radiusPill);
    final segment = PressScale(
      onTap: () => onChanged(segmentIndex),
      borderRadius: radius,
      semanticLabel: item.badgeLabel != null
          ? '${item.label}, ${item.badgeLabel}'
          : item.label,
      semanticButton: true,
      semanticSelected: active,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: EdgeInsets.symmetric(
          horizontal: scrollable ? tokens.spaceMd : tokens.spaceXs,
          vertical: tokens.spaceSm,
        ),
        decoration: BoxDecoration(
          color: active ? tokens.primary : null,
          borderRadius: radius,
          boxShadow: active ? tokens.glowShadow : null,
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (item.icon != null) ...<Widget>[
              Icon(item.icon, size: 18, color: fg),
              SizedBox(width: tokens.spaceXs),
            ],
            Flexible(
              fit: scrollable ? FlexFit.loose : FlexFit.loose,
              child: DesignText(
                item.label,
                style: DesignTextStyle.label,
                color: fg,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (item.badgeLabel != null) ...<Widget>[
              SizedBox(width: tokens.spaceXs),
              DesignBadge(label: item.badgeLabel!, color: tokens.accentA),
            ],
          ],
        ),
      ),
    );
    if (scrollable) return segment;
    return Expanded(child: segment);
  }
}
