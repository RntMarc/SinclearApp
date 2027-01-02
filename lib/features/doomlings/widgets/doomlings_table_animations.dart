import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/doomlings_models.dart';
import '../services/doomlings_card_cache_service.dart';
import 'doomlings_card_widget.dart';

/// Beschreibung eines Gegner-Zuges für eine kurze Zug-Animation.
class DoomlingsOpponentPlayEvent {
  const DoomlingsOpponentPlayEvent({
    required this.seatIndex,
    required this.cardKey,
  });

  final int seatIndex;
  final String cardKey;
}

/// Ausgewertete Zustandsänderungen zwischen zwei Snapshots einer Partie.
///
/// Dient als reine Datenbasis für Karten-, Spielerwechsel- und Ära-Animationen.
class DoomlingsTransitionDiff {
  const DoomlingsTransitionDiff({
    this.revealedAgeKey,
    this.revealedIsCatastrophe = false,
    this.turnChangedFromSeat,
    this.turnChangedToSeat,
    this.viewerDrawnCount = 0,
    this.viewerPlayedCardKeys = const <String>[],
    this.viewerDiscardedCardKeys = const <String>[],
    this.opponentPlayed = const <DoomlingsOpponentPlayEvent>[],
  });

  final String? revealedAgeKey;
  final bool revealedIsCatastrophe;
  final int? turnChangedFromSeat;
  final int? turnChangedToSeat;
  final int viewerDrawnCount;
  final List<String> viewerPlayedCardKeys;
  final List<String> viewerDiscardedCardKeys;
  final List<DoomlingsOpponentPlayEvent> opponentPlayed;

  bool get isEmpty =>
      revealedAgeKey == null &&
      turnChangedToSeat == null &&
      viewerDrawnCount == 0 &&
      viewerPlayedCardKeys.isEmpty &&
      viewerDiscardedCardKeys.isEmpty &&
      opponentPlayed.isEmpty;
}

/// Berechnet aus Vorher- und Nachher-Stand alle animierbaren Spielereignisse.
DoomlingsTransitionDiff analyzeDoomlingsTransition(
  DoomlingsMatchDetail? prev,
  DoomlingsMatchDetail next,
  Map<String, DoomlingsCard> byKey,
) {
  final prevState = prev?.state;
  final nextState = next.state;
  if (prev == null ||
      prevState == null ||
      nextState == null ||
      prev.status != 'active' ||
      next.stateVersion <= prev.stateVersion) {
    return const DoomlingsTransitionDiff();
  }

  String? revealedAgeKey;
  var revealedIsCatastrophe = false;
  if (nextState.currentAgeKey.isNotEmpty &&
      nextState.currentAgeKey != prevState.currentAgeKey) {
    revealedAgeKey = nextState.currentAgeKey;
    revealedIsCatastrophe =
        byKey[revealedAgeKey]?.isCatastrophe == true ||
        nextState.catastrophesRevealed.contains(revealedAgeKey);
  }

  int? turnFrom;
  int? turnTo;
  if (nextState.phase != 'finished' &&
      nextState.waitingOnSeat != null &&
      nextState.waitingOnSeat != prevState.waitingOnSeat) {
    turnFrom = prevState.waitingOnSeat;
    turnTo = nextState.waitingOnSeat;
  }

  var drawnCount = 0;
  var playedKeys = const <String>[];
  var discardedKeys = const <String>[];

  final prevViewer = prevState.viewerPlayer;
  final nextViewer = nextState.viewerPlayer;
  if (prevViewer?.hand != null && nextViewer?.hand != null) {
    final addedToHand = _multisetDiff(nextViewer!.hand!, prevViewer!.hand!);
    final removedFromHand = _multisetDiff(prevViewer.hand!, nextViewer.hand!);
    final addedToPile = _multisetDiff(
      nextViewer.traitPile,
      prevViewer.traitPile,
    );

    drawnCount = addedToHand.length;
    final pilePool = List<String>.from(addedToPile);
    final played = <String>[];
    final discarded = <String>[];
    for (final key in removedFromHand) {
      final idx = pilePool.indexOf(key);
      if (idx != -1) {
        pilePool.removeAt(idx);
        played.add(key);
      } else {
        discarded.add(key);
      }
    }
    playedKeys = played;
    discardedKeys = discarded;
  }

  // Gegner-Züge aus neuen Events (seq > bisheriges Maximum) erkennen.
  var prevMaxSeq = 0;
  for (final ev in prev.events) {
    final seq = (ev['seq'] as num?)?.toInt() ?? 0;
    if (seq > prevMaxSeq) prevMaxSeq = seq;
  }

  final userIdToSeat = <String, int>{
    for (final p in nextState.players) p.userId: p.seatIndex,
  };
  final viewerSeat = nextState.viewerSeat;
  final oppPlayed = <DoomlingsOpponentPlayEvent>[];

  for (final ev in next.events) {
    final seq = (ev['seq'] as num?)?.toInt() ?? 0;
    if (seq <= prevMaxSeq) continue;
    if (ev['eventType'] != 'trait_played') continue;
    final payload = ev['payload'] as Map<String, dynamic>? ?? const {};
    final cardKey = payload['cardKey'] as String?;
    if (cardKey == null || cardKey.isEmpty) continue;
    final actorUid = ev['actorUserId'] as String?;
    final seat = actorUid != null ? userIdToSeat[actorUid] : null;
    if (seat != null && seat != viewerSeat) {
      oppPlayed.add(
        DoomlingsOpponentPlayEvent(seatIndex: seat, cardKey: cardKey),
      );
    }
  }

  return DoomlingsTransitionDiff(
    revealedAgeKey: revealedAgeKey,
    revealedIsCatastrophe: revealedIsCatastrophe,
    turnChangedFromSeat: turnFrom,
    turnChangedToSeat: turnTo,
    viewerDrawnCount: drawnCount,
    viewerPlayedCardKeys: playedKeys,
    viewerDiscardedCardKeys: discardedKeys,
    opponentPlayed: oppPlayed,
  );
}

List<String> _multisetDiff(List<String> minuend, List<String> subtrahend) {
  final counts = <String, int>{};
  for (final item in subtrahend) {
    counts[item] = (counts[item] ?? 0) + 1;
  }
  final result = <String>[];
  for (final item in minuend) {
    final remaining = counts[item] ?? 0;
    if (remaining > 0) {
      counts[item] = remaining - 1;
    } else {
      result.add(item);
    }
  }
  return result;
}

/// Stilvolle Doomlings-Kartenrückseite für Deck-Stapel und Zieh-Animationen.
class DoomlingsCardBack extends StatelessWidget {
  const DoomlingsCardBack({super.key, this.width = 64, this.badgeText});

  final double width;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final height = width * 1.4;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tokens.primary, tokens.accentA.withValues(alpha: 0.9)],
        ),
        borderRadius: BorderRadius.circular(tokens.radiusSm),
        border: Border.all(
          color: tokens.surface.withValues(alpha: 0.7),
          width: 1.5,
        ),
        boxShadow: tokens.surfaceShadow,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            margin: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.radiusSm - 3),
              border: Border.all(
                color: DesignTokens.contrastForeground(
                  tokens.primary,
                ).withValues(alpha: 0.35),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.style_rounded,
                size: (width * 0.34).clamp(16, 28),
                color: DesignTokens.contrastForeground(tokens.primary),
              ),
              if (badgeText != null) ...[
                const SizedBox(height: 2),
                DesignText(
                  badgeText!,
                  style: DesignTextStyle.label,
                  color: DesignTokens.contrastForeground(tokens.primary),
                  linkify: false,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Kompaktes Spieltisch-Feld mit sichtbarem Nachziehstapel (Deck) und
/// Ablagestapel (inkl. oberster abgeworfener Karte) als Anker für Animationen.
class DoomlingsTablePilesCard extends StatelessWidget {
  const DoomlingsTablePilesCard({
    super.key,
    required this.state,
    required this.byKey,
    required this.cache,
    required this.deckKey,
    required this.discardKey,
  });

  final DoomlingsGameState state;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardCacheService cache;
  final GlobalKey deckKey;
  final GlobalKey discardKey;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final topDiscard = state.discardTopCardKey != null
        ? byKey[state.discardTopCardKey!]
        : null;
    final lang = cache.language;

    return DesignCard(
      child: Row(
        children: [
          // Nachziehstapel
          Expanded(
            child: Row(
              children: [
                KeyedSubtree(
                  key: deckKey,
                  child: SizedBox(
                    width: 62,
                    height: 86,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        if (state.traitDeckCount > 2)
                          const Positioned(
                            left: 4,
                            top: 4,
                            child: Opacity(
                              opacity: 0.45,
                              child: DoomlingsCardBack(width: 56),
                            ),
                          ),
                        if (state.traitDeckCount > 0)
                          DoomlingsCardBack(
                            width: 56,
                            badgeText: '${state.traitDeckCount}',
                          )
                        else
                          const _EmptyPileSlot(width: 56, label: 'Leer'),
                      ],
                    ),
                  ),
                ),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const DesignText(
                        'Nachziehstapel',
                        style: DesignTextStyle.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        linkify: false,
                      ),
                      SizedBox(height: tokens.spaceXs / 2),
                      DesignText(
                        '${state.traitDeckCount} Karten',
                        style: DesignTextStyle.body,
                        color: tokens.textLow,
                        linkify: false,
                      ),
                      if (state.ageDeckRemaining > 0)
                        DesignText(
                          'Ären: ${state.ageDeckRemaining}',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                          linkify: false,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceMd),
          // Ablagestapel (anklickbar zum Durchsuchen aller abgelegten Karten)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showDoomlingsDiscardPileSheet(
                context,
                state: state,
                byKey: byKey,
                cache: cache,
              ),
              child: Row(
                children: [
                  KeyedSubtree(
                    key: discardKey,
                    child: topDiscard != null
                        ? DoomlingsCardTile(
                            card: topDiscard,
                            cache: cache,
                            width: 56,
                          )
                        : const _EmptyPileSlot(width: 56, label: 'Ablage'),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: DesignText(
                                'Ablagestapel',
                                style: DesignTextStyle.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                linkify: false,
                              ),
                            ),
                            if (state.discardPileCount > 0)
                              Icon(
                                Icons.search_rounded,
                                size: 14,
                                color: tokens.primary,
                              ),
                          ],
                        ),
                        SizedBox(height: tokens.spaceXs / 2),
                        DesignText(
                          '${state.discardPileCount} Karten',
                          style: DesignTextStyle.body,
                          color: tokens.textLow,
                          linkify: false,
                        ),
                        if (topDiscard != null)
                          DesignText(
                            topDiscard.name(lang),
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            linkify: false,
                          ),
                        if (state.discardPileCount > 0)
                          DesignText(
                            'Alle ansehen ›',
                            style: DesignTextStyle.label,
                            color: tokens.primary,
                            linkify: false,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Öffnet ein durchsuchbares Sheet mit allen Karten im Ablagestapel (neueste
/// Karte zuerst).
Future<void> showDoomlingsDiscardPileSheet(
  BuildContext context, {
  required DoomlingsGameState state,
  required Map<String, DoomlingsCard> byKey,
  required DoomlingsCardCacheService cache,
}) {
  final rawKeys = state.discardPile.isNotEmpty
      ? state.discardPile
      : <String>[
          if (state.discardTopCardKey != null &&
              state.discardTopCardKey!.isNotEmpty)
            state.discardTopCardKey!,
        ];
  return showDesignSheet<void>(
    context: context,
    child: Builder(
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.76,
        child: _DoomlingsDiscardPileBrowser(
          cardKeys: rawKeys,
          totalCount: state.discardPileCount,
          byKey: byKey,
          cache: cache,
        ),
      ),
    ),
  );
}

class _DoomlingsDiscardPileBrowser extends StatefulWidget {
  const _DoomlingsDiscardPileBrowser({
    required this.cardKeys,
    required this.totalCount,
    required this.byKey,
    required this.cache,
  });

  final List<String> cardKeys;
  final int totalCount;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardCacheService cache;

  @override
  State<_DoomlingsDiscardPileBrowser> createState() =>
      _DoomlingsDiscardPileBrowserState();
}

class _DoomlingsDiscardPileBrowserState
    extends State<_DoomlingsDiscardPileBrowser> {
  final TextEditingController _search = TextEditingController();
  String _colorFilter = 'all';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final q = _search.text.trim().toLowerCase();
    // Neueste abgelegte Karte oben (Position 1 = oberste Karte)
    final reversed = widget.cardKeys.reversed.toList(growable: false);
    final filtered = <({int orderFromTop, String key, DoomlingsCard? card})>[];
    for (var i = 0; i < reversed.length; i++) {
      final key = reversed[i];
      final card = widget.byKey[key];
      if (_colorFilter != 'all') {
        if (card == null || !card.colors.contains(_colorFilter)) continue;
      }
      if (q.isNotEmpty) {
        final match = card != null
            ? (card.nameEn.toLowerCase().contains(q) ||
                  card.nameDe.toLowerCase().contains(q) ||
                  card.textEn.toLowerCase().contains(q) ||
                  card.textDe.toLowerCase().contains(q) ||
                  card.cardKey.contains(q))
            : key.toLowerCase().contains(q);
        if (!match) continue;
      }
      filtered.add((orderFromTop: i + 1, key: key, card: card));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: DesignText(
                'Ablagestapel',
                style: DesignTextStyle.subtitle,
                linkify: false,
              ),
            ),
            DesignBadge(
              label: '${widget.totalCount} Karten',
              color: tokens.primary,
            ),
          ],
        ),
        SizedBox(height: tokens.spaceSm),
        if (widget.cardKeys.isEmpty)
          Expanded(
            child: Center(
              child: DesignText(
                'Der Ablagestapel ist aktuell leer.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
                linkify: false,
              ),
            ),
          )
        else ...[
          DesignTextField(
            controller: _search,
            label: 'Ablagestapel durchsuchen',
            hint: 'Kartenname oder Effekt…',
            prefixIcon: Icons.search_rounded,
            onChanged: (_) => setState(() {}),
          ),
          SizedBox(height: tokens.spaceSm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final col in const [
                  ('all', 'Alle'),
                  ('blue', 'Blau'),
                  ('green', 'Grün'),
                  ('red', 'Rot'),
                  ('purple', 'Violett'),
                  ('colorless', 'Farblos'),
                ]) ...[
                  DesignChip(
                    label: col.$2,
                    selected: _colorFilter == col.$1,
                    onTap: () => setState(() => _colorFilter = col.$1),
                  ),
                  SizedBox(width: tokens.spaceXs),
                ],
              ],
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          const DesignDivider(),
          SizedBox(height: tokens.spaceSm),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: DesignText(
                      'Keine passenden Karten im Ablagestapel.',
                      style: DesignTextStyle.body,
                      color: tokens.textLow,
                      linkify: false,
                    ),
                  )
                : LayoutBuilder(
                    builder: (ctx, constraints) {
                      final cols = (constraints.maxWidth / 120).floor().clamp(
                        2,
                        5,
                      );
                      final tileWidth =
                          (constraints.maxWidth - (cols - 1) * tokens.spaceMd) /
                          cols;
                      return GridView.builder(
                        padding: EdgeInsets.only(bottom: tokens.spaceXl),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: tokens.spaceMd,
                          crossAxisSpacing: tokens.spaceMd,
                          childAspectRatio: 1 / 1.54,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (ctx, idx) {
                          final item = filtered[idx];
                          final card = item.card;
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (card != null)
                                DoomlingsCardTile(
                                  card: card,
                                  cache: widget.cache,
                                  width: tileWidth,
                                  onTap: () => showDoomlingsCardDetailSheet(
                                    ctx,
                                    card: card,
                                    cache: widget.cache,
                                  ),
                                )
                              else
                                DesignBadge(label: item.key),
                              SizedBox(height: tokens.spaceXs / 2),
                              DesignText(
                                item.orderFromTop == 1
                                    ? 'Oberste Karte'
                                    : '#${item.orderFromTop}',
                                style: DesignTextStyle.label,
                                color: item.orderFromTop == 1
                                    ? tokens.primary
                                    : tokens.textLow,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                linkify: false,
                              ),
                            ],
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ],
    );
  }
}

class _EmptyPileSlot extends StatelessWidget {
  const _EmptyPileSlot({required this.width, required this.label});

  final double width;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Container(
      width: width,
      height: width * 1.4,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tokens.surfaceVariant.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(tokens.radiusSm),
        border: Border.all(color: tokens.border),
      ),
      child: DesignText(
        label,
        style: DesignTextStyle.label,
        color: tokens.textLow,
        linkify: false,
      ),
    );
  }
}

/// Startet eine oder mehrere fliegende Karten-Animationen zwischen zwei
/// Tisch-Ankern ([fromKey] → [toKey]) über das Flutter-Overlay.
///
/// Respektiert `MediaQuery.disableAnimationsOf(context)` (bei reduzierter
/// Bewegung sofortiger No-Op).
void showDoomlingsFlyingCards(
  BuildContext context, {
  required GlobalKey fromKey,
  required GlobalKey toKey,
  required List<DoomlingsCard?> cards,
  required DoomlingsCardCacheService cache,
  Offset? fallbackFromFraction,
  Offset? fallbackToFraction,
  Duration duration = const Duration(milliseconds: 440),
  Duration stagger = const Duration(milliseconds: 80),
}) {
  if (cards.isEmpty || MediaQuery.disableAnimationsOf(context)) return;
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;

  final size = MediaQuery.sizeOf(context);
  final startCenter =
      _centerOfKey(fromKey) ??
      Offset(
        size.width * (fallbackFromFraction?.dx ?? 0.3),
        size.height * (fallbackFromFraction?.dy ?? 0.35),
      );
  final endCenter =
      _centerOfKey(toKey) ??
      Offset(
        size.width * (fallbackToFraction?.dx ?? 0.5),
        size.height * (fallbackToFraction?.dy ?? 0.72),
      );

  final capped = cards.take(4).toList();
  for (final (idx, card) in capped.indexed) {
    final delay = stagger * idx;
    unawaited(
      Future<void>.delayed(delay, () {
        if (!overlay.mounted) return;
        late OverlayEntry entry;
        entry = OverlayEntry(
          builder: (_) => _FlyingCardOverlayItem(
            start: startCenter + Offset(idx * 6.0, -idx * 3.0),
            end: endCenter + Offset((idx - capped.length / 2) * 14.0, 0),
            duration: duration,
            card: card,
            cache: cache,
            onDone: () {
              if (entry.mounted) entry.remove();
            },
          ),
        );
        overlay.insert(entry);
      }),
    );
  }
}

Offset? _centerOfKey(GlobalKey key) {
  final ctx = key.currentContext;
  if (ctx == null) return null;
  final render = ctx.findRenderObject();
  if (render is! RenderBox || !render.hasSize || !render.attached) return null;
  final topLeft = render.localToGlobal(Offset.zero);
  return topLeft + render.size.center(Offset.zero);
}

class _FlyingCardOverlayItem extends StatefulWidget {
  const _FlyingCardOverlayItem({
    required this.start,
    required this.end,
    required this.duration,
    required this.card,
    required this.cache,
    required this.onDone,
  });

  final Offset start;
  final Offset end;
  final Duration duration;
  final DoomlingsCard? card;
  final DoomlingsCardCacheService cache;
  final VoidCallback onDone;

  @override
  State<_FlyingCardOverlayItem> createState() => _FlyingCardOverlayItemState();
}

class _FlyingCardOverlayItemState extends State<_FlyingCardOverlayItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _curve;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
    _curve = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOutCubic);
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onDone();
      }
    });
    unawaited(_ctrl.forward());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const cardW = 76.0;
    const cardH = cardW * 1.4;
    final mid = Offset(
      (widget.start.dx + widget.end.dx) / 2,
      math.min(widget.start.dy, widget.end.dy) - 44,
    );

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _curve,
        builder: (ctx, child) {
          final t = _curve.value;
          final inv = 1 - t;
          // Quadratische Bézier-Kurve für natürlichen Kartenbogen.
          final pos = Offset(
            inv * inv * widget.start.dx +
                2 * inv * t * mid.dx +
                t * t * widget.end.dx,
            inv * inv * widget.start.dy +
                2 * inv * t * mid.dy +
                t * t * widget.end.dy,
          );
          final scale = 0.85 + math.sin(t * math.pi) * 0.25;
          final angle = math.sin(t * math.pi) * 0.09;
          final opacity = t > 0.85 ? ((1 - t) / 0.15).clamp(0.0, 1.0) : 1.0;

          return Stack(
            children: [
              Positioned(
                left: pos.dx - cardW / 2,
                top: pos.dy - cardH / 2,
                child: Opacity(
                  opacity: opacity,
                  child: Transform.rotate(
                    angle: angle,
                    child: Transform.scale(scale: scale, child: child),
                  ),
                ),
              ),
            ],
          );
        },
        child: widget.card != null
            ? DoomlingsCardTile(
                card: widget.card!,
                cache: widget.cache,
                width: cardW,
              )
            : const DoomlingsCardBack(width: cardW),
      ),
    );
  }
}

/// Zeigt ein kurzes, antippbares Spielerwechsel-Overlay mit rotierenden
/// Profilbildern und klarer Anzeige, wer jetzt am Zug ist.
OverlayEntry? showDoomlingsTurnOverlay(
  BuildContext context, {
  required List<DoomlingsPlayerState> players,
  required int? previousSeat,
  required int activeSeat,
  required bool isViewer,
  String? subtitle,
}) {
  if (players.isEmpty || MediaQuery.disableAnimationsOf(context)) return null;
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return null;

  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TurnChangeOverlay(
      players: players,
      previousSeat: previousSeat,
      activeSeat: activeSeat,
      isViewer: isViewer,
      subtitle: subtitle,
      onDismiss: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
  return entry;
}

class _TurnChangeOverlay extends StatefulWidget {
  const _TurnChangeOverlay({
    required this.players,
    required this.previousSeat,
    required this.activeSeat,
    required this.isViewer,
    this.subtitle,
    required this.onDismiss,
  });

  final List<DoomlingsPlayerState> players;
  final int? previousSeat;
  final int activeSeat;
  final bool isViewer;
  final String? subtitle;
  final VoidCallback onDismiss;

  @override
  State<_TurnChangeOverlay> createState() => _TurnChangeOverlayState();
}

class _TurnChangeOverlayState extends State<_TurnChangeOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Timer? _autoDismiss;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
    unawaited(_ctrl.forward());
    _autoDismiss = Timer(const Duration(milliseconds: 1350), _dismiss);
  }

  void _dismiss() {
    if (_dismissing || !mounted) return;
    _dismissing = true;
    _autoDismiss?.cancel();
    _ctrl.reverseDuration = const Duration(milliseconds: 220);
    unawaited(_ctrl.reverse().whenComplete(widget.onDismiss));
  }

  @override
  void dispose() {
    _autoDismiss?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final players = widget.players;
    final activeIdx = players.indexWhere(
      (p) => p.seatIndex == widget.activeSeat,
    );
    final targetIdx = activeIdx >= 0 ? activeIdx : 0;
    final prevIdxRaw = widget.previousSeat != null
        ? players.indexWhere((p) => p.seatIndex == widget.previousSeat)
        : -1;
    final startIdx = prevIdxRaw >= 0
        ? prevIdxRaw
        : (targetIdx - 1 + players.length) % players.length;
    final activePlayer = players[targetIdx];

    final stepAngle = (2 * math.pi) / math.max(1, players.length);
    final startOrbit = -startIdx * stepAngle;
    var endOrbit = -targetIdx * stepAngle;
    // Immer kurz vorwärts im Uhrzeigersinn rotieren.
    while (endOrbit > startOrbit) {
      endOrbit -= 2 * math.pi;
    }

    final orbitAnim = Tween<double>(
      begin: startOrbit,
      end: endOrbit,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack));
    final fadeAnim = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    );

    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _dismiss,
        child: Center(
          child: FadeTransition(
            opacity: fadeAnim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.9, end: 1.0).animate(fadeAnim),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 300),
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.spaceLg,
                  vertical: tokens.spaceMd,
                ),
                decoration: BoxDecoration(
                  color: tokens.surface.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(tokens.radiusLg),
                  border: Border.all(
                    color: widget.isViewer ? tokens.accentA : tokens.primary,
                    width: 2,
                  ),
                  boxShadow: tokens.glowShadow,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 196,
                      height: 82,
                      child: AnimatedBuilder(
                        animation: orbitAnim,
                        builder: (ctx, _) {
                          final items = <({int idx, double depth, Widget w})>[];
                          for (var i = 0; i < players.length; i++) {
                            final angle = orbitAnim.value + i * stepAngle;
                            // angle == 0 ist vorn in der Mitte.
                            final x = math.sin(angle) * 66;
                            final depth = math.cos(
                              angle,
                            ); // -1 hinten .. +1 vorn
                            final scale = 0.62 + (depth + 1) * 0.22;
                            final opacity = (0.35 + (depth + 1) * 0.325).clamp(
                              0.25,
                              1.0,
                            );
                            final isFront = i == targetIdx;
                            items.add((
                              idx: i,
                              depth: depth,
                              w: Positioned(
                                left: 98 + x - 26,
                                top: 41 - 26 - depth * 6,
                                child: Opacity(
                                  opacity: opacity,
                                  child: Transform.scale(
                                    scale: scale,
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: isFront
                                            ? Border.all(
                                                color: widget.isViewer
                                                    ? tokens.accentA
                                                    : tokens.primary,
                                                width: 2.5,
                                              )
                                            : null,
                                      ),
                                      child: DesignAvatar(
                                        imageUrl: players[i].avatarUrl,
                                        name: players[i].displayName,
                                        size: 46,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ));
                          }
                          items.sort((a, b) => a.depth.compareTo(b.depth));
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [for (final item in items) item.w],
                          );
                        },
                      ),
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      widget.isViewer
                          ? 'Du bist dran!'
                          : '${activePlayer.displayName} ist dran!',
                      style: DesignTextStyle.subtitle,
                      color: widget.isViewer ? tokens.accentA : tokens.textHigh,
                      textAlign: TextAlign.center,
                      linkify: false,
                    ),
                    if (widget.subtitle != null) ...[
                      SizedBox(height: tokens.spaceXs / 2),
                      DesignText(
                        widget.subtitle!,
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                        textAlign: TextAlign.center,
                        linkify: false,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Zeigt ein kurzes Enthüllungs-Overlay bei neuer Ära oder Katastrophe.
OverlayEntry? showDoomlingsAgeRevealOverlay(
  BuildContext context, {
  required DoomlingsCard card,
  required DoomlingsCardCacheService cache,
  required int era,
  required bool isCatastrophe,
  required int catastropheCount,
}) {
  if (MediaQuery.disableAnimationsOf(context)) return null;
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return null;

  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _AgeRevealOverlay(
      card: card,
      cache: cache,
      era: era,
      isCatastrophe: isCatastrophe,
      catastropheCount: catastropheCount,
      onDismiss: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
  return entry;
}

class _AgeRevealOverlay extends StatefulWidget {
  const _AgeRevealOverlay({
    required this.card,
    required this.cache,
    required this.era,
    required this.isCatastrophe,
    required this.catastropheCount,
    required this.onDismiss,
  });

  final DoomlingsCard card;
  final DoomlingsCardCacheService cache;
  final int era;
  final bool isCatastrophe;
  final int catastropheCount;
  final VoidCallback onDismiss;

  @override
  State<_AgeRevealOverlay> createState() => _AgeRevealOverlayState();
}

class _AgeRevealOverlayState extends State<_AgeRevealOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Timer? _autoDismiss;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    unawaited(_ctrl.forward());
    _autoDismiss = Timer(const Duration(milliseconds: 1900), _dismiss);
  }

  void _dismiss() {
    if (_dismissing || !mounted) return;
    _dismissing = true;
    _autoDismiss?.cancel();
    _ctrl.reverseDuration = const Duration(milliseconds: 220);
    unawaited(_ctrl.reverse().whenComplete(widget.onDismiss));
  }

  @override
  void dispose() {
    _autoDismiss?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final lang = widget.cache.language;
    final isWorldsEnd = widget.isCatastrophe && widget.catastropheCount >= 3;
    final accent = isWorldsEnd
        ? tokens.warning
        : (widget.isCatastrophe ? tokens.danger : tokens.primary);
    final flip = Tween<double>(
      begin: math.pi / 2,
      end: 0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack));
    final fade = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
    );
    final worldsEndText = widget.card.finalCatastrophe(lang);

    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _dismiss,
        child: Container(
          color: tokens.mediaScrim.withValues(alpha: 0.55),
          alignment: Alignment.center,
          padding: EdgeInsets.all(tokens.spaceLg),
          child: FadeTransition(
            opacity: fade,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 340),
              padding: EdgeInsets.all(tokens.spaceLg),
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(tokens.radiusLg),
                border: Border.all(color: accent, width: isWorldsEnd ? 2.5 : 2),
                boxShadow: tokens.glowShadow,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DesignBadge(
                    label: isWorldsEnd
                        ? 'WELTENDE · 3. Katastrophe!'
                        : (widget.isCatastrophe
                              ? 'Katastrophe ${widget.catastropheCount}/3!'
                              : 'Neue Ära · Ära ${widget.era}/3'),
                    color: accent,
                  ),
                  SizedBox(height: tokens.spaceMd),
                  AnimatedBuilder(
                    animation: flip,
                    builder: (ctx, child) {
                      final m = Matrix4.identity()
                        ..setEntry(3, 2, 0.0015)
                        ..rotateY(flip.value);
                      return Transform(
                        alignment: Alignment.center,
                        transform: m,
                        child: child,
                      );
                    },
                    child: DoomlingsCardTile(
                      card: widget.card,
                      cache: widget.cache,
                      width: 152,
                    ),
                  ),
                  SizedBox(height: tokens.spaceMd),
                  DesignText(
                    widget.card.name(lang),
                    style: DesignTextStyle.subtitle,
                    textAlign: TextAlign.center,
                    linkify: false,
                  ),
                  if (!isWorldsEnd && widget.card.text(lang).isNotEmpty) ...[
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      widget.card.text(lang),
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      linkify: false,
                    ),
                  ],
                  if (worldsEndText != null && worldsEndText.isNotEmpty) ...[
                    SizedBox(height: tokens.spaceSm),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(tokens.spaceSm),
                      decoration: BoxDecoration(
                        color: tokens.warning.withValues(
                          alpha: isWorldsEnd ? 0.18 : 0.08,
                        ),
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                        border: Border.all(
                          color: tokens.warning.withValues(
                            alpha: isWorldsEnd ? 0.85 : 0.4,
                          ),
                        ),
                      ),
                      child: Column(
                        children: [
                          DesignText(
                            isWorldsEnd
                                ? "WORLD'S END EFFEKT (AKTIV)"
                                : "World's End (falls 3. Katastrophe)",
                            style: DesignTextStyle.label,
                            color: tokens.warning,
                            textAlign: TextAlign.center,
                            linkify: false,
                          ),
                          SizedBox(height: tokens.spaceXs / 2),
                          DesignText(
                            worldsEndText,
                            style: isWorldsEnd
                                ? DesignTextStyle.body
                                : DesignTextStyle.label,
                            color: isWorldsEnd
                                ? tokens.textHigh
                                : tokens.textLow,
                            textAlign: TextAlign.center,
                            linkify: false,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Zeigt ein kompaktes, nicht-blockierendes Banner, wenn ein Mitspieler eine
/// Eigenschaft ausspielt.
OverlayEntry? showDoomlingsOpponentMoveOverlay(
  BuildContext context, {
  required DoomlingsPlayerState player,
  required DoomlingsCard card,
  required DoomlingsCardCacheService cache,
}) {
  if (MediaQuery.disableAnimationsOf(context)) return null;
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return null;

  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _OpponentMoveBannerOverlay(
      player: player,
      card: card,
      cache: cache,
      onDismiss: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
  return entry;
}

class _OpponentMoveBannerOverlay extends StatefulWidget {
  const _OpponentMoveBannerOverlay({
    required this.player,
    required this.card,
    required this.cache,
    required this.onDismiss,
  });

  final DoomlingsPlayerState player;
  final DoomlingsCard card;
  final DoomlingsCardCacheService cache;
  final VoidCallback onDismiss;

  @override
  State<_OpponentMoveBannerOverlay> createState() =>
      _OpponentMoveBannerOverlayState();
}

class _OpponentMoveBannerOverlayState extends State<_OpponentMoveBannerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Timer? _autoDismiss;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    unawaited(_ctrl.forward());
    _autoDismiss = Timer(const Duration(milliseconds: 1450), _dismiss);
  }

  void _dismiss() {
    if (_dismissing || !mounted) return;
    _dismissing = true;
    _autoDismiss?.cancel();
    unawaited(_ctrl.reverse().whenComplete(widget.onDismiss));
  }

  @override
  void dispose() {
    _autoDismiss?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final lang = widget.cache.language;
    final topPad = MediaQuery.paddingOf(context).top + 64;
    final slide = Tween<Offset>(
      begin: const Offset(0, -0.35),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));

    return Positioned(
      top: topPad,
      left: tokens.spaceLg,
      right: tokens.spaceLg,
      child: Center(
        child: FadeTransition(
          opacity: _ctrl,
          child: SlideTransition(
            position: slide,
            child: GestureDetector(
              onTap: _dismiss,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 360),
                padding: EdgeInsets.all(tokens.spaceSm),
                decoration: BoxDecoration(
                  color: tokens.surface.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: Border.all(color: tokens.primary, width: 1.5),
                  boxShadow: tokens.glowShadow,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DoomlingsCardTile(
                      card: widget.card,
                      cache: widget.cache,
                      width: 54,
                    ),
                    SizedBox(width: tokens.spaceSm),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              DesignAvatar(
                                imageUrl: widget.player.avatarUrl,
                                name: widget.player.displayName,
                                size: 22,
                              ),
                              SizedBox(width: tokens.spaceXs),
                              Flexible(
                                child: DesignText(
                                  '${widget.player.displayName} spielt',
                                  style: DesignTextStyle.label,
                                  color: tokens.textLow,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  linkify: false,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: tokens.spaceXs / 2),
                          DesignText(
                            widget.card.name(lang),
                            style: DesignTextStyle.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            linkify: false,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
