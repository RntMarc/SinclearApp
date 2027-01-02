import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/doomlings_models.dart';
import '../services/doomlings_card_cache_service.dart';
import 'doomlings_card_widget.dart';

/// Farb-Bucket für die gruppierte Anzeige im Eigenschaftsstapel.
class DoomlingsTraitColorGroup {
  const DoomlingsTraitColorGroup({
    required this.bucketKey,
    required this.label,
    required this.cardKeys,
  });

  /// Einer von `'blue'`, `'green'`, `'red'`, `'purple'`, `'multi'`, `'colorless'`.
  final String bucketKey;
  final String label;
  final List<String> cardKeys;
}

/// Feste Spaltenreihenfolge für farblich getrennte Eigenschaftsstapel.
const List<String> doomlingsTraitBucketOrder = <String>[
  'blue',
  'green',
  'red',
  'purple',
  'multi',
  'colorless',
];

/// Ordnet eine Liste von Eigenschafts-Kartenkeys in farblich getrennte Stapel.
///
/// Mehrfarbige Karten (`card.colors.length > 1`) landen in der eigenen Spalte
/// `'multi'`. Leere Farbgruppen werden ausgelassen.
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
  if (card == null || card.colors.isEmpty) return 'colorless';
  final nonColorless = card.colors.where((c) => c != 'colorless').toList();
  if (nonColorless.length > 1) return 'multi';
  final primary = nonColorless.isNotEmpty ? nonColorless.first : 'colorless';
  return doomlingsTraitBucketOrder.contains(primary) ? primary : 'colorless';
}

String doomlingsTraitBucketLabelDe(String bucketKey) => switch (bucketKey) {
  'blue' => 'Blau',
  'green' => 'Grün',
  'red' => 'Rot',
  'purple' => 'Violett',
  'multi' => 'Mehrfarbig',
  _ => 'Farblos',
};

/// Feste, kontraststarke Spielfarbe für jeden Doomlings-Farb-Bucket.
Color doomlingsBucketAccentColor(String bucketKey, DesignTokens tokens) =>
    switch (bucketKey) {
      'blue' => const Color(0xFF2B7FFF),
      'green' => const Color(0xFF2EB872),
      'red' => const Color(0xFFE5484D),
      'purple' => const Color(0xFF9B5DE5),
      'multi' => tokens.warning,
      _ => tokens.textLow,
    };

/// Zeigt Eigenschaftskarten nebeneinander als farblich getrennte, leicht
/// vertikal überlappende Kartenstapel (wie am echten Spieltisch).
class DoomlingsColorTraitPiles extends StatelessWidget {
  const DoomlingsColorTraitPiles({
    super.key,
    required this.traitKeys,
    required this.byKey,
    required this.cache,
    this.cardWidth = 104,
    this.overlapStep = 34,
    this.highlightedCardKey,
    this.emptyText,
    this.padding,
    this.onCardTap,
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

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final groups = groupDoomlingsTraitsByColor(traitKeys, byKey);

    if (groups.isEmpty) {
      if (emptyText == null) return const SizedBox.shrink();
      return DesignCard(
        child: DesignText(
          emptyText!,
          style: DesignTextStyle.body,
          color: tokens.textLow,
          linkify: false,
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding:
          padding ??
          EdgeInsets.symmetric(
            horizontal: tokens.spaceLg,
            vertical: tokens.spaceXs,
          ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (idx, group) in groups.indexed) ...[
            if (idx > 0) SizedBox(width: tokens.spaceMd),
            _ColorTraitStackColumn(
              group: group,
              byKey: byKey,
              cache: cache,
              cardWidth: cardWidth,
              overlapStep: overlapStep,
              highlightedCardKey: highlightedCardKey,
              onCardTap: onCardTap,
            ),
          ],
        ],
      ),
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
    required this.onCardTap,
  });

  final DoomlingsTraitColorGroup group;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardCacheService cache;
  final double cardWidth;
  final double overlapStep;
  final String? highlightedCardKey;
  final ValueChanged<DoomlingsCard>? onCardTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final accent = doomlingsBucketAccentColor(group.bucketKey, tokens);
    final cardHeight = cardWidth * 1.4;
    final stackHeight =
        cardHeight + (group.cardKeys.length - 1).clamp(0, 99) * overlapStep;

    return Container(
      width: cardWidth + tokens.spaceSm * 2,
      padding: EdgeInsets.all(tokens.spaceSm),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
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
              DesignBadge(label: '${group.cardKeys.length}', color: accent),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          SizedBox(
            width: cardWidth,
            height: stackHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final (i, key) in group.cardKeys.indexed)
                  Positioned(
                    top: i * overlapStep,
                    left: 0,
                    child: _buildStackCard(context, key),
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
