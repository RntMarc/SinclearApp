import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Tooltip;
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/design_badge.dart';
import '../primitives/press_scale.dart';

/// Größenvariante für [DesignTabBar].
enum DesignTabBarSize {
  /// Standardgröße für primäre Seiten- und Ansichts-Tabs.
  regular,

  /// Kompakte Variante für eingebettete Sortier-, Filter-, Zeitraum- oder
  /// Diagramm-Stil-Umschalter.
  compact,
}

/// Ein Eintrag der [DesignTabBar].
class DesignTabBarItem {
  const DesignTabBarItem({
    this.icon,
    required this.label,
    this.badgeLabel,
    this.iconOnly = false,
  }) : assert(
         !iconOnly || icon != null,
         'iconOnly erfordert ein gesetztes icon.',
       );

  /// Optionales Icon vor dem Label (bei [iconOnly] das alleinige Symbol).
  final IconData? icon;

  /// Beschriftung des Segments – bei [iconOnly] genutzt für Tooltip und
  /// Screenreader-Semantik.
  final String label;

  /// Optionaler Zähler rechts vom Label (z. B. ungelesene Chats).
  final String? badgeLabel;

  /// Zeigt nur [icon] an und blendet [label] visuell aus (ideal für kompakte
  /// Diagramm-Stil-Gruppen).
  final bool iconOnly;
}

/// Einheitliche segmentierte Pill-Leiste für Tabs **und** exklusive
/// Segment-Umschalter (z. B. Dashboard | Chat, System | Hell | Dunkel,
/// Sortierung, Filter, Diagramm-Stil).
///
/// Mit [size] = [DesignTabBarSize.compact] und [scrollable] = `true` entsteht
/// eine platzsparende, horizontal scrollende Leiste für Sortier- und exklusive
/// Filteroptionen. Mit `expand: false` und `iconOnly: true` lassen sich
/// kompakte Icon-Button-Gruppen (z. B. Balken | Kreis) bauen.
///
/// Für echte Mehrfach-Auswahl/Toggles sind [DesignChip]s weiterhin die
/// richtige Wahl.
class DesignTabBar extends StatelessWidget {
  const DesignTabBar({
    required this.items,
    required this.index,
    required this.onChanged,
    this.padding,
    this.scrollable = false,
    this.size = DesignTabBarSize.regular,
    this.expand = true,
    super.key,
  });

  final List<DesignTabBarItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  /// Äußerer Abstand. Standard ist bei [DesignTabBarSize.regular] `spaceLg`
  /// horizontal/unten und `spaceMd` oben; bei [DesignTabBarSize.compact]
  /// `EdgeInsets.zero`.
  final EdgeInsetsGeometry? padding;

  /// Ermöglicht horizontales Scrollen bei vielen Einträgen.
  final bool scrollable;

  /// Steuert Höhe, Padding und Icon-Größe der Leiste.
  final DesignTabBarSize size;

  /// Ob die Segmente im nicht-scrollbaren Modus die volle Breite aufteilen.
  /// Für kompakte inline-Gruppen (z. B. Diagramm-Stil-Icons) auf `false`
  /// setzen.
  final bool expand;

  bool get _isCompact => size == DesignTabBarSize.compact;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final effectivePadding =
        padding ??
        (_isCompact
            ? EdgeInsets.zero
            : EdgeInsets.fromLTRB(
                tokens.spaceLg,
                tokens.spaceMd,
                tokens.spaceLg,
                tokens.spaceLg,
              ));
    final containerPadding = EdgeInsets.all(_isCompact ? 3.0 : tokens.spaceXs);
    final pillDecoration = BoxDecoration(
      color: tokens.surfaceVariant.withValues(alpha: _isCompact ? 0.65 : 0.7),
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      border: Border.all(
        color: tokens.border.withValues(alpha: _isCompact ? 0.45 : 0.5),
      ),
    );

    if (scrollable) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: effectivePadding,
        child: Container(
          padding: containerPadding,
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
        padding: containerPadding,
        decoration: pillDecoration,
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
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
    final fg = active
        ? tokens.onPrimary
        : (item.iconOnly ? tokens.textLow : tokens.textHigh);
    final radius = BorderRadius.circular(tokens.radiusPill);
    final iconSize = item.iconOnly
        ? (_isCompact ? 16.0 : 18.0)
        : (_isCompact ? 15.0 : 18.0);
    final minHeight = _isCompact ? 30.0 : 40.0;
    final horizontalPadding = item.iconOnly
        ? (_isCompact ? 9.0 : tokens.spaceMd)
        : _isCompact
        ? tokens.spaceMd
        : (scrollable || !expand ? tokens.spaceMd : tokens.spaceXs);
    final verticalPadding = item.iconOnly
        ? (_isCompact ? 5.0 : tokens.spaceSm)
        : (_isCompact ? 5.0 : tokens.spaceSm);

    Widget segment = PressScale(
      onTap: () => onChanged(segmentIndex),
      borderRadius: radius,
      semanticLabel: item.badgeLabel != null
          ? '${item.label}, ${item.badgeLabel}'
          : item.label,
      semanticButton: true,
      semanticSelected: active,
      child: Container(
        constraints: BoxConstraints(
          minHeight: minHeight,
          minWidth: item.iconOnly ? minHeight : 0,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: verticalPadding,
        ),
        decoration: BoxDecoration(
          color: active ? tokens.primary : null,
          borderRadius: radius,
          boxShadow: active && !_isCompact ? tokens.glowShadow : null,
        ),
        alignment: Alignment.center,
        child: item.iconOnly
            ? Icon(item.icon, size: iconSize, color: fg)
            : Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (item.icon != null) ...<Widget>[
                    Icon(item.icon, size: iconSize, color: fg),
                    SizedBox(width: tokens.spaceXs),
                  ],
                  Flexible(
                    child: _isCompact
                        ? Text(
                            item.label,
                            style: tokens.labelStyle(fg).copyWith(fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          )
                        : DesignText(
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

    if (item.iconOnly) {
      segment = Tooltip(message: item.label, child: segment);
    }

    if (scrollable || !expand) return segment;
    return Expanded(child: segment);
  }
}
