import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../models/doomlings_models.dart';
import '../services/doomlings_card_cache_service.dart';
import 'doomlings_card_widget.dart';

/// Bucket für die gruppierte Anzeige im Trait Pile.
class DoomlingsTraitColorGroup {
  const DoomlingsTraitColorGroup({
    required this.bucketKey,
    required this.label,
    required this.cardKeys,
  });

  /// Einer von `'dominant'`, `'blue'`, `'green'`, `'red'`, `'purple'`,
  /// `'multi'`, `'colorless'`.
  final String bucketKey;
  final String label;
  final List<String> cardKeys;
}

/// Feste Spaltenreihenfolge im Trait Pile (Dominante zuerst, dann Farben).
const List<String> doomlingsTraitBucketOrder = <String>[
  'dominant',
  'blue',
  'green',
  'red',
  'purple',
  'multi',
  'colorless',
];

/// Ordnet eine Liste von Eigenschafts-Kartenkeys in getrennte Trait-Pile-Stapel.
///
/// Dominante Karten erhalten immer eine eigene Spalte `'dominant'`.
/// Mehrfarbige nicht-dominante Karten landen in `'multi'`. Leere Gruppen werden
/// ausgelassen.
List<DoomlingsTraitColorGroup> groupDoomlingsTraitsByColor(
  List<String> traitKeys,
  Map<String, DoomlingsCard> byKey,
) {
  final buckets = <String, List<String>>{
    for (final k in doomlingsTraitBucketOrder) k: <String>[],
  };

  for (final key in traitKeys) {
    final card = byKey[key];
    final bucket = _bucketForCard(card);
    buckets[bucket]!.add(key);
  }

  return [
    for (final bucketKey in doomlingsTraitBucketOrder)
      if (buckets[bucketKey]!.isNotEmpty)
        DoomlingsTraitColorGroup(
          bucketKey: bucketKey,
          label: doomlingsTraitBucketLabelDe(bucketKey),
          cardKeys: List<String>.unmodifiable(buckets[bucketKey]!),
        ),
  ];
}

String _bucketForCard(DoomlingsCard? card) {
  if (card == null) return 'colorless';
  if (card.isDominant) return 'dominant';
  if (card.colors.isEmpty) return 'colorless';
  final nonColorless = card.colors.where((c) => c != 'colorless').toList();
  if (nonColorless.length > 1) return 'multi';
  final primary = nonColorless.isNotEmpty ? nonColorless.first : 'colorless';
  return doomlingsTraitBucketOrder.contains(primary) ? primary : 'colorless';
}

String doomlingsTraitBucketLabelDe(String bucketKey) => switch (bucketKey) {
  'dominant' => 'Dominant',
  'blue' => 'Blau',
  'green' => 'Grün',
  'red' => 'Rot',
  'purple' => 'Violett',
  'multi' => 'Mehrfarbig',
  _ => 'Farblos',
};

/// Feste, kontraststarke Spielfarbe für jeden Doomlings-Bucket.
Color doomlingsBucketAccentColor(String bucketKey, DesignTokens tokens) =>
    switch (bucketKey) {
      'dominant' => tokens.warning,
      'blue' => const Color(0xFF2B7FFF),
      'green' => const Color(0xFF2EB872),
      'red' => const Color(0xFFE5484D),
      'purple' => const Color(0xFF9B5DE5),
      'multi' => tokens.accentA,
      _ => tokens.textLow,
    };

/// Zeigt den Trait Pile nebeneinander als getrennte Stapel (Dominants separat +
/// Farben).
///
/// Karten sind im eingeklappten Zustand so gestapelt, dass die oberste Karte
/// vollständig sichtbar ist und bei allen darunterliegenden Karten jeweils das
/// untere Ende (mit dem Punktekreis links unten) sichtbar bleibt. Jeder Stapel
/// mit mehreren Karten (oder alle gemeinsam) lässt sich auf volle Kartenhöhe
/// ausklappen.
class DoomlingsColorTraitPiles extends StatefulWidget {
  const DoomlingsColorTraitPiles({
    super.key,
    required this.traitKeys,
    required this.byKey,
    required this.cache,
    this.cardWidth = 108,
    this.overlapStep = 44,
    this.highlightedCardKey,
    this.emptyText,
    this.padding,
    this.onCardTap,
    this.initiallyExpanded = false,
  });

  final List<String> traitKeys;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardCacheService cache;
  final double cardWidth;
  final double overlapStep;
  final String? highlightedCardKey;
  final String? emptyText;
  final EdgeInsetsGeometry? padding;
  final ValueChanged<DoomlingsCard>? onCardTap;
  final bool initiallyExpanded;

  @override
  State<DoomlingsColorTraitPiles> createState() =>
      _DoomlingsColorTraitPilesState();
}

class _DoomlingsColorTraitPilesState extends State<DoomlingsColorTraitPiles> {
  final Set<String> _expandedBuckets = <String>{};
  bool _allExpanded = false;

  @override
  void initState() {
    super.initState();
    _allExpanded = widget.initiallyExpanded;
  }

  void _toggleBucket(String bucketKey, List<DoomlingsTraitColorGroup> groups) {
    setState(() {
      if (_expandedBuckets.contains(bucketKey)) {
        _expandedBuckets.remove(bucketKey);
      } else {
        _expandedBuckets.add(bucketKey);
      }
      final expandable = groups
          .where((g) => g.cardKeys.length > 1)
          .map((g) => g.bucketKey)
          .toSet();
      _allExpanded =
          expandable.isNotEmpty && _expandedBuckets.containsAll(expandable);
    });
  }

  void _toggleAll(List<DoomlingsTraitColorGroup> groups) {
    final expandable = groups
        .where((g) => g.cardKeys.length > 1)
        .map((g) => g.bucketKey)
        .toSet();
    setState(() {
      if (_allExpanded) {
        _expandedBuckets.clear();
        _allExpanded = false;
      } else {
        _expandedBuckets
          ..clear()
          ..addAll(expandable);
        _allExpanded = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final groups = groupDoomlingsTraitsByColor(widget.traitKeys, widget.byKey);

    if (groups.isEmpty) {
      if (widget.emptyText == null) return const SizedBox.shrink();
      return DesignCard(
        child: DesignText(
          widget.emptyText!,
          style: DesignTextStyle.body,
          color: tokens.textLow,
          linkify: false,
        ),
      );
    }

    final hasExpandable = groups.any((g) => g.cardKeys.length > 1);
    final effectivePadding =
        widget.padding ??
        EdgeInsets.symmetric(
          horizontal: tokens.spaceLg,
          vertical: tokens.spaceXs,
        );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasExpandable)
          Padding(
            padding: effectivePadding is EdgeInsets
                ? EdgeInsets.fromLTRB(
                    effectivePadding.left,
                    0,
                    effectivePadding.right,
                    tokens.spaceXs,
                  )
                : EdgeInsets.only(bottom: tokens.spaceXs),
            child: Row(
              children: [
                DesignChip(
                  label: _allExpanded ? 'Alle einklappen' : 'Alle ausklappen',
                  icon: _allExpanded ? '▴' : '▾',
                  selected: _allExpanded,
                  onTap: () => _toggleAll(groups),
                ),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: DesignText(
                    'Stapel-Kopf antippen zum Aus-/Einklappen',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    linkify: false,
                  ),
                ),
              ],
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: effectivePadding,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (idx, group) in groups.indexed) ...[
                if (idx > 0) SizedBox(width: tokens.spaceMd),
                _ColorTraitStackColumn(
                  group: group,
                  byKey: widget.byKey,
                  cache: widget.cache,
                  cardWidth: widget.cardWidth,
                  overlapStep: widget.overlapStep,
                  highlightedCardKey: widget.highlightedCardKey,
                  expanded:
                      _allExpanded ||
                      _expandedBuckets.contains(group.bucketKey),
                  onToggleExpand: group.cardKeys.length > 1
                      ? () => _toggleBucket(group.bucketKey, groups)
                      : null,
                  onCardTap: widget.onCardTap,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ColorTraitStackColumn extends StatelessWidget {
  const _ColorTraitStackColumn({
    required this.group,
    required this.byKey,
    required this.cache,
    required this.cardWidth,
    required this.overlapStep,
    required this.highlightedCardKey,
    required this.expanded,
    required this.onToggleExpand,
    required this.onCardTap,
  });

  final DoomlingsTraitColorGroup group;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardCacheService cache;
  final double cardWidth;
  final double overlapStep;
  final String? highlightedCardKey;
  final bool expanded;
  final VoidCallback? onToggleExpand;
  final ValueChanged<DoomlingsCard>? onCardTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final accent = doomlingsBucketAccentColor(group.bucketKey, tokens);
    final cardHeight = cardWidth * 1.4;
    final count = group.cardKeys.length;
    final step = expanded ? cardHeight + tokens.spaceSm : overlapStep;
    final stackHeight = count <= 1
        ? cardHeight
        : cardHeight + (count - 1) * step;

    // Neueste Karte liegt oben (index 0, top: 0) und wird zuletzt gezeichnet
    // (höchster Z-Index), sodass bei allen darunterliegenden Karten das untere
    // Ende inkl. Punktekreis (unten links) sichtbar bleibt.
    final displayKeys = group.cardKeys.reversed.toList(growable: false);

    return Container(
      width: cardWidth + tokens.spaceSm * 2,
      padding: EdgeInsets.all(tokens.spaceSm),
      decoration: BoxDecoration(
        color: group.bucketKey == 'dominant'
            ? tokens.warning.withValues(alpha: 0.12)
            : tokens.surfaceVariant.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: accent.withValues(
            alpha: group.bucketKey == 'dominant' ? 0.85 : 0.55,
          ),
          width: group.bucketKey == 'dominant' ? 2.0 : 1.5,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggleExpand,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  _BucketColorDot(bucketKey: group.bucketKey, color: accent),
                  SizedBox(width: tokens.spaceXs),
                  Expanded(
                    child: DesignText(
                      group.label,
                      style: DesignTextStyle.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      linkify: false,
                    ),
                  ),
                  if (onToggleExpand != null) ...[
                    Icon(
                      expanded
                          ? Icons.unfold_less_rounded
                          : Icons.unfold_more_rounded,
                      size: 16,
                      color: tokens.textLow,
                    ),
                    const SizedBox(width: 2),
                  ],
                  DesignBadge(label: '$count', color: accent),
                ],
              ),
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          AnimatedContainer(
            duration: disableAnim ? Duration.zero : tokens.durationFast,
            curve: Curves.easeOutCubic,
            width: cardWidth,
            height: stackHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Von hinten nach vorn zeichnen (n-1 down to 0):
                // Karte 0 liegt vorn bei top=0; Karte i liegt bei top=i*step
                // dahinter, wodurch ihr unteres Ende unten herausschaut.
                for (var i = displayKeys.length - 1; i >= 0; i--)
                  AnimatedPositioned(
                    key: ValueKey<String>(
                      '${group.bucketKey}_${i}_${displayKeys[i]}',
                    ),
                    duration: disableAnim ? Duration.zero : tokens.durationFast,
                    curve: Curves.easeOutCubic,
                    top: i * step,
                    left: 0,
                    child: _buildStackCard(context, displayKeys[i]),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStackCard(BuildContext context, String key) {
    final card = byKey[key];
    if (card == null) {
      return DesignBadge(label: key);
    }
    final isHighlighted = highlightedCardKey == key;
    return DoomlingsCardTile(
      card: card,
      cache: cache,
      width: cardWidth,
      highlighted: isHighlighted,
      onTap: () {
        if (onCardTap != null) {
          onCardTap!(card);
        } else {
          showDoomlingsCardDetailSheet(context, card: card, cache: cache);
        }
      },
      onLongPress: () =>
          showDoomlingsCardDetailSheet(context, card: card, cache: cache),
    );
  }
}

class _BucketColorDot extends StatelessWidget {
  const _BucketColorDot({required this.bucketKey, required this.color});

  final String bucketKey;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (bucketKey == 'dominant') {
      return Icon(Icons.star_rounded, size: 14, color: color);
    }
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bucketKey == 'multi' ? null : color,
        gradient: bucketKey == 'multi'
            ? const SweepGradient(
                colors: [
                  Color(0xFF2B7FFF),
                  Color(0xFF2EB872),
                  Color(0xFFE5484D),
                  Color(0xFF9B5DE5),
                  Color(0xFF2B7FFF),
                ],
              )
            : null,
      ),
    );
  }
}
