import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../models/doomlings_models.dart';
import '../services/doomlings_card_cache_service.dart';
import 'doomlings_card_widget.dart';

/// Zustand eines einzelnen Karten-Slots in einem der drei 4er-Ärenstapel.
enum DoomlingsEraSlotKind { unrevealed, age, catastrophe, skipped }

/// Fortschritt eines der drei 4er-Ärenstapel (je 3 Ären + 1 Katastrophe).
class DoomlingsEraPileProgress {
  const DoomlingsEraPileProgress({
    required this.pileNumber,
    required this.consumedCount,
    required this.catastropheRevealed,
    required this.slots,
  });

  /// 1, 2 oder 3.
  final int pileNumber;
  final int consumedCount;
  final bool catastropheRevealed;
  final List<DoomlingsEraSlotKind> slots;

  int get remainingCount => (4 - consumedCount).clamp(0, 4);
}

/// Ausgewerteter Gesamtfortschritt durch das 12-Karten-Ärendeck (3 × 4 Karten).
class DoomlingsEraProgress {
  const DoomlingsEraProgress({
    required this.piles,
    required this.consumedTotal,
    required this.activePileIndex,
    required this.nextCatastropheGuaranteed,
    required this.activePileCatastrophePassed,
    required this.remainingInActivePile,
    required this.nextCatastropheNumber,
    required this.revealedDeckCardKeys,
  });

  final List<DoomlingsEraPileProgress> piles;
  final int consumedTotal;
  final int activePileIndex;
  final bool nextCatastropheGuaranteed;
  final bool activePileCatastrophePassed;
  final int remainingInActivePile;
  final int nextCatastropheNumber;
  final List<String> revealedDeckCardKeys;
}

/// Berechnet den exakten Fortschritt über die drei 4er-Ärenstapel.
///
/// Das Ärendeck besteht in der 1st Edition immer aus 3 hintereinander
/// gestapelten 4er-Blöcken (je 3 Ären + 1 Katastrophe, plus *The Birth of Life*
/// offen zu Spielbeginn). Daraus lässt sich exakt ableiten, ob die nächste
/// Katastrophe bereits vorbei, noch 1–4 Karten entfernt oder garantiert die
/// nächste Karte ist.
DoomlingsEraProgress computeDoomlingsEraProgress(
  DoomlingsGameState state,
  Map<String, DoomlingsCard> byKey,
) {
  const totalDeckSize = 12;
  final consumedTotal = (totalDeckSize - state.ageDeckRemaining).clamp(
    0,
    totalDeckSize,
  );

  // Alle bisher aus dem 12er-Deck aufgedeckten Karten (ohne The Birth of Life).
  final revealedDeck = <String>[];
  for (final eraList in state.eras) {
    for (final key in eraList) {
      if (key == 'age-the-birth-of-life' || key == 'age-birth-of-life') {
        continue;
      }
      revealedDeck.add(key);
    }
  }

  bool isCatastrophe(String key) =>
      byKey[key]?.isCatastrophe == true ||
      state.catastrophesRevealed.contains(key);

  // Bilde die tatsächliche Reihenfolge der 12 Deck-Positionen ab.
  // Falls Karten durch Optimistic Nihilism übersprungen wurden, fehlten sie
  // direkt vor der zuletzt gesprungenen Katastrophe – nie nach späteren Ären.
  final skippedCount = (consumedTotal - revealedDeck.length).clamp(
    0,
    totalDeckSize,
  );
  final timeline = <DoomlingsEraSlotKind>[];
  var remainingSkips = skippedCount;
  for (final key in revealedDeck) {
    final isCat = isCatastrophe(key);
    if (isCat && remainingSkips > 0) {
      // Übersprungene Ären liegen innerhalb desselben 4er-Stapels vor der Katastrophe.
      final posInPile = timeline.length % 4;
      final canFitBeforeCat = (3 - posInPile).clamp(0, remainingSkips);
      for (var s = 0; s < canFitBeforeCat; s++) {
        timeline.add(DoomlingsEraSlotKind.skipped);
        remainingSkips--;
      }
    }
    timeline.add(
      isCat ? DoomlingsEraSlotKind.catastrophe : DoomlingsEraSlotKind.age,
    );
  }
  while (timeline.length < consumedTotal) {
    timeline.add(DoomlingsEraSlotKind.skipped);
  }

  final piles = <DoomlingsEraPileProgress>[];
  for (var p = 0; p < 3; p++) {
    final start = p * 4;
    final consumedInPile = (consumedTotal - start).clamp(0, 4);
    final catRevealed = state.catastrophesRevealed.length > p;
    final slots = <DoomlingsEraSlotKind>[];

    // Karten in diesem 4er-Block: bis zu consumedInPile gespielt, Rest offen.
    var placedCat = false;
    for (var i = 0; i < 4; i++) {
      final globalIdx = start + i;
      if (i >= consumedInPile) {
        slots.add(DoomlingsEraSlotKind.unrevealed);
      } else if (globalIdx < timeline.length) {
        final kind = timeline[globalIdx];
        if (kind == DoomlingsEraSlotKind.catastrophe) placedCat = true;
        slots.add(kind);
      } else {
        slots.add(DoomlingsEraSlotKind.skipped);
      }
    }

    // Falls durch einen Sprung die Katastrophe von Stapel p bereits gezählt
    // wurde, aber in den sichtbaren Slots verschoben liegt, markiere den
    // letzten gespielten Slot als Katastrophe.
    if (catRevealed && !placedCat && consumedInPile > 0) {
      slots[consumedInPile - 1] = DoomlingsEraSlotKind.catastrophe;
    }

    piles.add(
      DoomlingsEraPileProgress(
        pileNumber: p + 1,
        consumedCount: consumedInPile,
        catastropheRevealed: catRevealed,
        slots: List<DoomlingsEraSlotKind>.unmodifiable(slots),
      ),
    );
  }

  final activePileIndex = consumedTotal >= totalDeckSize
      ? 2
      : (consumedTotal ~/ 4).clamp(0, 2);
  final activePile = piles[activePileIndex];
  final remaining = activePile.remainingCount;
  final catPassed = activePile.catastropheRevealed;
  final nextGuaranteed =
      state.phase != 'finished' && !catPassed && remaining == 1;
  final nextCatNum = (state.catastrophesRevealed.length + 1).clamp(1, 3);

  return DoomlingsEraProgress(
    piles: List<DoomlingsEraPileProgress>.unmodifiable(piles),
    consumedTotal: consumedTotal,
    activePileIndex: activePileIndex,
    nextCatastropheGuaranteed: nextGuaranteed,
    activePileCatastrophePassed: catPassed,
    remainingInActivePile: remaining,
    nextCatastropheNumber: nextCatNum,
    revealedDeckCardKeys: List<String>.unmodifiable(revealedDeck),
  );
}

/// Kompakte 3×4-Ärenstapel-Anzeige für die Ära-Kopfzeile.
///
/// Zeigt pro 4er-Stapel wie viele Karten bereits gespielt wurden, ob die
/// zugehörige Katastrophe schon gefallen ist und ob die nächste Karte
/// garantiert eine Katastrophe ist. Antippen öffnet die Ären-Historie.
class DoomlingsEraTracker extends StatelessWidget {
  const DoomlingsEraTracker({
    super.key,
    required this.state,
    required this.byKey,
    required this.cache,
  });

  final DoomlingsGameState state;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardCacheService cache;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final progress = computeDoomlingsEraProgress(state, byKey);

    final String forecastText;
    final Color forecastColor;
    if (state.phase == 'finished') {
      forecastText =
          'Alle 3 Katastrophen aufgedeckt (${progress.consumedTotal}/12 Ärenkarten gespielt).';
      forecastColor = tokens.textLow;
    } else if (progress.nextCatastropheGuaranteed) {
      final isWorldsEnd = progress.nextCatastropheNumber >= 3;
      forecastText = isWorldsEnd
          ? 'Nächste Karte garantiert 3. Katastrophe (Weltende)!'
          : 'Nächste Karte garantiert Katastrophe ${progress.nextCatastropheNumber}/3!';
      forecastColor = tokens.danger;
    } else if (progress.activePileCatastrophePassed) {
      final rem = progress.remainingInActivePile;
      forecastText =
          'Stapel ${progress.activePileIndex + 1}: Katastrophe bereits vorbei · noch $rem normale ${rem == 1 ? 'Ära' : 'Ären'}';
      forecastColor = tokens.success;
    } else {
      final rem = progress.remainingInActivePile;
      forecastText =
          'Stapel ${progress.activePileIndex + 1}: ${progress.piles[progress.activePileIndex].consumedCount}/4 gespielt · Katastrophe ${progress.nextCatastropheNumber}/3 in den nächsten $rem Karten';
      forecastColor = tokens.textLow;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showDoomlingsEraHistorySheet(
        context,
        state: state,
        byKey: byKey,
        cache: cache,
      ),
      child: Container(
        padding: EdgeInsets.all(tokens.spaceSm),
        decoration: BoxDecoration(
          color: tokens.surfaceVariant.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          border: Border.all(
            color: progress.nextCatastropheGuaranteed
                ? tokens.danger.withValues(alpha: 0.7)
                : tokens.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: DesignText(
                    'Ärenstapel (${progress.consumedTotal}/12 gespielt)',
                    style: DesignTextStyle.label,
                    color: tokens.textHigh,
                    linkify: false,
                  ),
                ),
                DesignText(
                  'Verlauf ›',
                  style: DesignTextStyle.label,
                  color: tokens.primary,
                  linkify: false,
                ),
              ],
            ),
            SizedBox(height: tokens.spaceXs),
            Row(
              children: [
                for (final (idx, pile) in progress.piles.indexed) ...[
                  if (idx > 0) SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: _EraPileMiniBar(
                      pile: pile,
                      isActive:
                          state.phase != 'finished' &&
                          idx == progress.activePileIndex,
                    ),
                  ),
                ],
              ],
            ),
            SizedBox(height: tokens.spaceXs),
            Row(
              children: [
                if (progress.nextCatastropheGuaranteed) ...[
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 14,
                    color: tokens.danger,
                  ),
                  SizedBox(width: tokens.spaceXs / 2),
                ],
                Expanded(
                  child: DesignText(
                    forecastText,
                    style: DesignTextStyle.label,
                    color: forecastColor,
                    linkify: false,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EraPileMiniBar extends StatelessWidget {
  const _EraPileMiniBar({required this.pile, required this.isActive});

  final DoomlingsEraPileProgress pile;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: DesignText(
                'Stapel ${pile.pileNumber}',
                style: DesignTextStyle.label,
                color: isActive ? tokens.textHigh : tokens.textLow,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                linkify: false,
              ),
            ),
            DesignText(
              '${pile.consumedCount}/4',
              style: DesignTextStyle.label,
              color: isActive ? tokens.primary : tokens.textLow,
              linkify: false,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (final (i, slot) in pile.slots.indexed) ...[
              if (i > 0) const SizedBox(width: 3),
              Expanded(
                child: Container(
                  height: 12,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: switch (slot) {
                      DoomlingsEraSlotKind.age => tokens.primary,
                      DoomlingsEraSlotKind.catastrophe => tokens.danger,
                      DoomlingsEraSlotKind.skipped => tokens.textLow.withValues(
                        alpha: 0.35,
                      ),
                      DoomlingsEraSlotKind.unrevealed => tokens.surface,
                    },
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(
                      color: switch (slot) {
                        DoomlingsEraSlotKind.age => tokens.primary,
                        DoomlingsEraSlotKind.catastrophe => tokens.danger,
                        DoomlingsEraSlotKind.skipped => tokens.border,
                        DoomlingsEraSlotKind.unrevealed =>
                          isActive
                              ? tokens.primary.withValues(alpha: 0.45)
                              : tokens.border,
                      },
                      width: 1,
                    ),
                  ),
                  child: slot == DoomlingsEraSlotKind.catastrophe
                      ? Icon(
                          Icons.local_fire_department_rounded,
                          size: 9,
                          color: DesignTokens.contrastForeground(tokens.danger),
                        )
                      : null,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Öffnet das Sheet mit allen bisher aufgedeckten Ären- und Katastrophenkarten.
Future<void> showDoomlingsEraHistorySheet(
  BuildContext context, {
  required DoomlingsGameState state,
  required Map<String, DoomlingsCard> byKey,
  required DoomlingsCardCacheService cache,
}) {
  return showDesignSheet<void>(
    context: context,
    child: Builder(
      builder: (ctx) {
        final tokens = DesignTheme.of(ctx);
        final lang = cache.language;
        final progress = computeDoomlingsEraProgress(state, byKey);

        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.68,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: DesignText(
                      'Ären-Verlauf',
                      style: DesignTextStyle.subtitle,
                      linkify: false,
                    ),
                  ),
                  DesignBadge(
                    label: '${progress.consumedTotal}/12 Deckkarten',
                    color: tokens.primary,
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                'Jeder der 3 Ärenstapel enthält 3 normale Ären und 1 Katastrophe (insgesamt 12 Karten plus „The Birth of Life“ zu Beginn).',
                style: DesignTextStyle.label,
                color: tokens.textLow,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceMd),
              const DesignDivider(),
              SizedBox(height: tokens.spaceMd),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(bottom: tokens.spaceXl),
                  children: [
                    for (final (eraIdx, keys) in state.eras.indexed)
                      if (keys.isNotEmpty) ...[
                        if (eraIdx > 0) SizedBox(height: tokens.spaceMd),
                        Row(
                          children: [
                            DesignBadge(
                              label: 'Ära ${eraIdx + 1}',
                              color: eraIdx + 1 == state.currentEra
                                  ? tokens.primary
                                  : tokens.surfaceVariant,
                            ),
                            SizedBox(width: tokens.spaceSm),
                            DesignText(
                              '${keys.length} ${keys.length == 1 ? 'Karte' : 'Karten'} aufgedeckt',
                              style: DesignTextStyle.label,
                              color: tokens.textLow,
                              linkify: false,
                            ),
                          ],
                        ),
                        SizedBox(height: tokens.spaceSm),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.none,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final (i, key) in keys.indexed) ...[
                                if (i > 0) SizedBox(width: tokens.spaceSm),
                                SizedBox(
                                  width: 102,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (byKey[key] != null)
                                        DoomlingsCardTile(
                                          card: byKey[key]!,
                                          cache: cache,
                                          width: 102,
                                          highlighted:
                                              key == state.currentAgeKey,
                                          onTap: () =>
                                              showDoomlingsCardDetailSheet(
                                                ctx,
                                                card: byKey[key]!,
                                                cache: cache,
                                              ),
                                        )
                                      else
                                        DesignBadge(label: key),
                                      SizedBox(height: tokens.spaceXs / 2),
                                      DesignText(
                                        byKey[key]?.name(lang) ?? key,
                                        style: DesignTextStyle.label,
                                        color: byKey[key]?.isCatastrophe == true
                                            ? tokens.danger
                                            : tokens.textLow,
                                        maxLines: 2,
                                        textAlign: TextAlign.center,
                                        overflow: TextOverflow.ellipsis,
                                        linkify: false,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
