import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../models/doomlings_models.dart';
import '../services/doomlings_card_cache_service.dart';
import 'doomlings_card_widget.dart';

/// Prominente Darstellung aller aktiven World's-End-Effekte (3. Katastrophe +
/// World's-End-Eigenschaften aller Spieler inkl. getroffener Farbwahlen).
class DoomlingsWorldsEndCard extends StatelessWidget {
  const DoomlingsWorldsEndCard({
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
    final lang = cache.language;
    final effectiveKey =
        state.effectiveFinalCatastropheKey ??
        (state.catastrophesRevealed.length >= 3
            ? state.catastrophesRevealed.last
            : null);
    final catCard = effectiveKey != null ? byKey[effectiveKey] : null;
    final worldsEndTraits =
        <({DoomlingsPlayerState player, DoomlingsCard card, String? detail})>[];

    for (final p in state.players) {
      for (final key in p.traitPile) {
        final c = byKey[key];
        if (c == null || !c.subtypes.contains('worlds_end')) continue;
        String? detail;
        if (key == 'trait-faith' && p.faithColorMap != null) {
          detail =
              '${doomlingsColorLabelDe(p.faithColorMap!['from']!)} → ${doomlingsColorLabelDe(p.faithColorMap!['to']!)}';
        } else if (key == 'trait-sentience' && p.sentienceColor != null) {
          detail = 'Farbe: ${doomlingsColorLabelDe(p.sentienceColor!)}';
        } else if (key == 'trait-viral' && p.viralColor != null) {
          detail = 'Gegner-Farbe: ${doomlingsColorLabelDe(p.viralColor!)}';
        }
        worldsEndTraits.add((player: p, card: c, detail: detail));
      }
    }

    if (catCard == null && worldsEndTraits.isEmpty) {
      return const SizedBox.shrink();
    }

    final isWorldEnding =
        state.catastrophesRevealed.length >= 3 ||
        state.effectiveFinalCatastropheKey != null;
    final wasChangedByPrepper =
        state.effectiveFinalCatastropheKey != null &&
        state.catastrophesRevealed.length >= 3 &&
        state.effectiveFinalCatastropheKey != state.catastrophesRevealed.last;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      padding: EdgeInsets.all(tokens.spaceMd),
      decoration: BoxDecoration(
        color: isWorldEnding
            ? tokens.warning.withValues(alpha: 0.14)
            : tokens.surfaceVariant.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        border: Border.all(
          color: isWorldEnding
              ? tokens.warning
              : tokens.warning.withValues(alpha: 0.55),
          width: isWorldEnding ? 2.0 : 1.2,
        ),
        boxShadow: isWorldEnding ? tokens.glowShadow : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.public_off_rounded, size: 20, color: tokens.warning),
              SizedBox(width: tokens.spaceXs),
              Expanded(
                child: DesignText(
                  isWorldEnding
                      ? "World's End – Aktive Weltende-Effekte"
                      : "World's End – Ausliegende Effekte",
                  style: DesignTextStyle.subtitle,
                  color: tokens.warning,
                  linkify: false,
                ),
              ),
              if (wasChangedByPrepper)
                DesignBadge(label: 'Prepper', color: tokens.warning),
            ],
          ),
          if (catCard != null) ...[
            SizedBox(height: tokens.spaceSm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DoomlingsCardTile(
                  card: catCard,
                  cache: cache,
                  width: 72,
                  onTap: () => showDoomlingsCardDetailSheet(
                    context,
                    card: catCard,
                    cache: cache,
                  ),
                ),
                SizedBox(width: tokens.spaceMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DesignBadge(
                        label: 'End-Katastrophe',
                        color: tokens.danger,
                      ),
                      SizedBox(height: tokens.spaceXs),
                      DesignText(
                        catCard.name(lang),
                        style: DesignTextStyle.subtitle,
                        linkify: false,
                      ),
                      if (catCard.finalCatastrophe(lang) != null &&
                          catCard.finalCatastrophe(lang)!.isNotEmpty) ...[
                        SizedBox(height: tokens.spaceXs),
                        DesignText(
                          catCard.finalCatastrophe(lang)!,
                          style: DesignTextStyle.body,
                          linkify: false,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ],
          if (worldsEndTraits.isNotEmpty) ...[
            if (catCard != null) ...[
              SizedBox(height: tokens.spaceSm),
              const DesignDivider(),
            ],
            SizedBox(height: tokens.spaceSm),
            DesignText(
              "World's-End-Eigenschaften im Spiel (${worldsEndTraits.length}):",
              style: DesignTextStyle.label,
              color: tokens.textLow,
              linkify: false,
            ),
            SizedBox(height: tokens.spaceXs),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: [
                for (final item in worldsEndTraits)
                  DesignChip(
                    label: item.detail != null
                        ? '${item.player.displayName}: ${item.card.name(lang)} (${item.detail})'
                        : '${item.player.displayName}: ${item.card.name(lang)}',
                    icon: '✦',
                    selected: isWorldEnding,
                    onTap: () => showDoomlingsCardDetailSheet(
                      context,
                      card: item.card,
                      cache: cache,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Öffnet die animierte Sieges-/Niederlagen-Wertung mit schrittweisem
/// Zusammenzählen von Basis-, Bonus- und Weltende-Punkten sowie Endplatzierung.
Future<void> showDoomlingsFinishCelebration(
  BuildContext context, {
  required DoomlingsGameState state,
  required Map<String, DoomlingsCard> byKey,
  required DoomlingsCardCacheService cache,
}) {
  final scores = state.scores;
  if (scores == null || scores.isEmpty) return Future<void>.value();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Endwertung schließen',
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, _, _) => _DoomlingsFinishCelebrationDialog(
      state: state,
      byKey: byKey,
      cache: cache,
    ),
  );
}

class _DoomlingsFinishCelebrationDialog extends StatefulWidget {
  const _DoomlingsFinishCelebrationDialog({
    required this.state,
    required this.byKey,
    required this.cache,
  });

  final DoomlingsGameState state;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardCacheService cache;

  @override
  State<_DoomlingsFinishCelebrationDialog> createState() =>
      _DoomlingsFinishCelebrationDialogState();
}

class _DoomlingsFinishCelebrationDialogState
    extends State<_DoomlingsFinishCelebrationDialog>
    with TickerProviderStateMixin {
  late final AnimationController _tallyCtrl;
  late final AnimationController _particleCtrl;
  bool _skipped = false;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _tallyCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    );
    _particleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      if (MediaQuery.disableAnimationsOf(context)) {
        _tallyCtrl.value = 1.0;
        _skipped = true;
      } else {
        unawaited(_tallyCtrl.forward());
        unawaited(_particleCtrl.repeat());
      }
    }
  }

  @override
  void dispose() {
    _tallyCtrl.dispose();
    _particleCtrl.dispose();
    super.dispose();
  }

  void _skipToEnd() {
    setState(() => _skipped = true);
    _tallyCtrl.value = 1.0;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final lang = widget.cache.language;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final rawScores = List<Map<String, dynamic>>.from(
      widget.state.scores ?? const [],
    );
    final sortedScores = List<Map<String, dynamic>>.from(rawScores)
      ..sort(
        (a, b) => ((a['placement'] as num?)?.toInt() ?? 99).compareTo(
          (b['placement'] as num?)?.toInt() ?? 99,
        ),
      );

    final viewerSeat = widget.state.viewerSeat;
    final viewerScore = viewerSeat != null
        ? sortedScores
              .where((s) => (s['seatIndex'] as num?)?.toInt() == viewerSeat)
              .firstOrNull
        : null;
    final isVictory = viewerScore?['isWinner'] == true;
    final isDefeat = viewerScore != null && !isVictory;
    final viewerPlacement = (viewerScore?['placement'] as num?)?.toInt();

    final winnerScore = sortedScores.firstOrNull;
    final winnerSeat = (winnerScore?['seatIndex'] as num?)?.toInt();
    final winnerPlayer = winnerSeat != null
        ? widget.state.players
              .where((p) => p.seatIndex == winnerSeat)
              .firstOrNull
        : null;

    final finalCatKey =
        widget.state.effectiveFinalCatastropheKey ??
        (widget.state.catastrophesRevealed.isNotEmpty
            ? widget.state.catastrophesRevealed.last
            : null);
    final finalCatCard = finalCatKey != null ? widget.byKey[finalCatKey] : null;

    return SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480, maxHeight: 720),
            child: AnimatedBuilder(
              animation: _tallyCtrl,
              builder: (ctx, _) {
                final t = _tallyCtrl.value;
                // Phasen:
                // 0.00 - 0.34: Basis-Punkte zählen
                // 0.34 - 0.66: Bonus-Punkte (Drop of Life) zählen
                // 0.66 - 0.88: Katastrophen- / Weltende-Punkte zählen
                // 0.88 - 1.00: Sieger- & Platzierungs-Reveal
                final faceT = Curves.easeOutCubic.transform(
                  (t / 0.34).clamp(0.0, 1.0),
                );
                final bonusT = Curves.easeOutCubic.transform(
                  ((t - 0.34) / 0.32).clamp(0.0, 1.0),
                );
                final catT = Curves.easeOutCubic.transform(
                  ((t - 0.66) / 0.22).clamp(0.0, 1.0),
                );
                final revealT = Curves.easeOutBack.transform(
                  ((t - 0.84) / 0.16).clamp(0.0, 1.0),
                );
                final isRevealed = t >= 0.86 || _skipped;

                final activePhaseLabel = t < 0.34
                    ? '1/3 · Basis-Punkte werden gezählt…'
                    : t < 0.66
                    ? '2/3 · Drop-of-Life-Boni werden addiert…'
                    : t < 0.86
                    ? "3/3 · World's End & Katastrophe…"
                    : 'Endstand & Platzierung';

                // Während des Zählens nach laufendem Zwischenstand sortieren,
                // am Ende exakt nach finaler Platzierung.
                final displayList = isRevealed
                    ? sortedScores
                    : (List<Map<String, dynamic>>.from(rawScores)..sort((a, b) {
                        final curA = _currentAnimatedTotal(
                          a,
                          faceT,
                          bonusT,
                          catT,
                        );
                        final curB = _currentAnimatedTotal(
                          b,
                          faceT,
                          bonusT,
                          catT,
                        );
                        return curB.compareTo(curA);
                      }));

                final headerAccent = !isRevealed
                    ? tokens.primary
                    : isVictory
                    ? tokens.warning
                    : isDefeat
                    ? tokens.danger
                    : tokens.warning;

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(tokens.radiusLg),
                        border: Border.all(color: headerAccent, width: 2.2),
                        boxShadow: tokens.glowShadow,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          tokens.radiusLg - 2,
                        ),
                        child: Stack(
                          children: [
                            if (isRevealed && !disableAnim)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: AnimatedBuilder(
                                    animation: _particleCtrl,
                                    builder: (_, _) => CustomPaint(
                                      painter: _CelebrationParticlePainter(
                                        progress: _particleCtrl.value,
                                        victory: !isDefeat,
                                        colors: isDefeat
                                            ? [
                                                tokens.danger,
                                                tokens.warning,
                                                tokens.textLow,
                                              ]
                                            : [
                                                tokens.warning,
                                                tokens.primary,
                                                tokens.success,
                                                tokens.accentA,
                                              ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Kopfzeile mit Sieges-/Niederlagen-Banner
                                Container(
                                  padding: EdgeInsets.all(tokens.spaceLg),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        headerAccent.withValues(alpha: 0.22),
                                        tokens.surface,
                                      ],
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Transform.scale(
                                        scale: isRevealed
                                            ? (0.85 + 0.15 * revealT)
                                            : 1.0,
                                        child: Icon(
                                          !isRevealed
                                              ? Icons.calculate_rounded
                                              : isVictory
                                              ? Icons.emoji_events_rounded
                                              : isDefeat
                                              ? Icons.public_off_rounded
                                              : Icons.emoji_events_rounded,
                                          size: 46,
                                          color: headerAccent,
                                        ),
                                      ),
                                      SizedBox(height: tokens.spaceXs),
                                      DesignText(
                                        !isRevealed
                                            ? 'Weltende – Auswertung'
                                            : isVictory
                                            ? 'Sieg! Platz 1'
                                            : isDefeat
                                            ? 'Platz #${viewerPlacement ?? '-'} – Weltuntergang'
                                            : '${winnerPlayer?.displayName ?? 'Gewinner'} gewinnt!',
                                        style: DesignTextStyle.title,
                                        color: isRevealed
                                            ? headerAccent
                                            : tokens.textHigh,
                                        textAlign: TextAlign.center,
                                        linkify: false,
                                      ),
                                      SizedBox(height: tokens.spaceXs / 2),
                                      DesignBadge(
                                        label: activePhaseLabel,
                                        color: headerAccent,
                                      ),
                                      if (finalCatCard != null) ...[
                                        SizedBox(height: tokens.spaceXs),
                                        DesignText(
                                          "World's End: ${finalCatCard.name(lang)}",
                                          style: DesignTextStyle.label,
                                          color: tokens.textLow,
                                          textAlign: TextAlign.center,
                                          linkify: false,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const DesignDivider(),
                                // Animierte Punktetabelle aller Spieler
                                Flexible(
                                  child: ListView(
                                    shrinkWrap: true,
                                    padding: EdgeInsets.all(tokens.spaceMd),
                                    children: [
                                      for (final (idx, sc)
                                          in displayList.indexed) ...[
                                        if (idx > 0)
                                          SizedBox(height: tokens.spaceSm),
                                        _AnimatedPlayerTallyCard(
                                          score: sc,
                                          player: widget.state.players
                                              .where(
                                                (p) =>
                                                    p.seatIndex ==
                                                    ((sc['seatIndex'] as num?)
                                                            ?.toInt() ??
                                                        -1),
                                              )
                                              .firstOrNull,
                                          isViewer:
                                              viewerSeat != null &&
                                              (sc['seatIndex'] as num?)
                                                      ?.toInt() ==
                                                  viewerSeat,
                                          faceT: faceT,
                                          bonusT: bonusT,
                                          catT: catT,
                                          isRevealed: isRevealed,
                                          byKey: widget.byKey,
                                          lang: lang,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const DesignDivider(),
                                Padding(
                                  padding: EdgeInsets.all(tokens.spaceMd),
                                  child: Row(
                                    children: [
                                      if (!isRevealed) ...[
                                        Expanded(
                                          child: DesignButton(
                                            label: 'Überspringen',
                                            variant:
                                                DesignButtonVariant.outlined,
                                            onPressed: _skipToEnd,
                                          ),
                                        ),
                                        SizedBox(width: tokens.spaceSm),
                                      ],
                                      Expanded(
                                        child: DesignButton(
                                          label: isRevealed
                                              ? 'Zum Endzustand'
                                              : 'Schließen',
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  int _currentAnimatedTotal(
    Map<String, dynamic> sc,
    double faceT,
    double bonusT,
    double catT,
  ) {
    final face = (((sc['faceValueScore'] as num?)?.toInt() ?? 0) * faceT)
        .round();
    final bonus = (((sc['bonusScore'] as num?)?.toInt() ?? 0) * bonusT).round();
    final cat = (((sc['catastropheScore'] as num?)?.toInt() ?? 0) * catT)
        .round();
    return face + bonus + cat;
  }
}

class _AnimatedPlayerTallyCard extends StatelessWidget {
  const _AnimatedPlayerTallyCard({
    required this.score,
    required this.player,
    required this.isViewer,
    required this.faceT,
    required this.bonusT,
    required this.catT,
    required this.isRevealed,
    required this.byKey,
    required this.lang,
  });

  final Map<String, dynamic> score;
  final DoomlingsPlayerState? player;
  final bool isViewer;
  final double faceT;
  final double bonusT;
  final double catT;
  final bool isRevealed;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardLanguage lang;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final faceVal = (score['faceValueScore'] as num?)?.toInt() ?? 0;
    final bonusVal = (score['bonusScore'] as num?)?.toInt() ?? 0;
    final catVal = (score['catastropheScore'] as num?)?.toInt() ?? 0;
    final placement = (score['placement'] as num?)?.toInt() ?? 1;
    final isWinner = score['isWinner'] == true;

    final animFace = (faceVal * faceT).round();
    final animBonus = (bonusVal * bonusT).round();
    final animCat = (catVal * catT).round();
    final animTotal = animFace + animBonus + animCat;

    final breakdown = (score['breakdown'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final bonusItems = breakdown
        .where((b) => ((b['bonus'] as num?)?.toInt() ?? 0) != 0)
        .toList();

    final borderColor = isRevealed && isWinner
        ? tokens.warning
        : isViewer
        ? tokens.primary
        : tokens.border;

    return Container(
      padding: EdgeInsets.all(tokens.spaceSm),
      decoration: BoxDecoration(
        color: isRevealed && isWinner
            ? tokens.warning.withValues(alpha: 0.12)
            : tokens.surfaceVariant.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: borderColor,
          width: isRevealed && isWinner ? 1.8 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DesignBadge(
                label: isRevealed ? '#$placement' : '···',
                color: isRevealed && isWinner
                    ? tokens.warning
                    : tokens.surfaceVariant,
              ),
              SizedBox(width: tokens.spaceSm),
              if (player != null) ...[
                DesignAvatar(
                  imageUrl: player!.avatarUrl,
                  name: player!.displayName,
                  size: 30,
                ),
                SizedBox(width: tokens.spaceSm),
              ],
              Expanded(
                child: DesignText(
                  isViewer
                      ? '${player?.displayName ?? 'Du'} (Du)'
                      : (player?.displayName ?? 'Spieler'),
                  style: DesignTextStyle.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
              ),
              DesignBadge(
                label: '$animTotal Pkt.',
                color: isRevealed && isWinner ? tokens.success : tokens.primary,
              ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          Wrap(
            spacing: tokens.spaceXs,
            runSpacing: tokens.spaceXs,
            children: [
              _ScorePartPill(
                label: 'Basis',
                value: animFace,
                active: faceT > 0,
                color: tokens.primary,
              ),
              _ScorePartPill(
                label: 'Bonus',
                value: animBonus,
                signed: true,
                active: bonusT > 0,
                color: animBonus >= 0 ? tokens.success : tokens.danger,
              ),
              _ScorePartPill(
                label: "World's End",
                value: animCat,
                signed: true,
                active: catT > 0,
                color: animCat >= 0 ? tokens.warning : tokens.danger,
              ),
            ],
          ),
          if (bonusT > 0.25 && bonusItems.isNotEmpty) ...[
            SizedBox(height: tokens.spaceXs),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: 4,
              children: [
                for (final item in bonusItems.take(6))
                  Builder(
                    builder: (_) {
                      final ck = item['cardKey'] as String? ?? '';
                      final b = (item['bonus'] as num?)?.toInt() ?? 0;
                      final name = byKey[ck]?.name(lang) ?? ck;
                      return DesignText(
                        '$name ${b >= 0 ? '+$b' : '$b'}',
                        style: DesignTextStyle.label,
                        color: b >= 0 ? tokens.success : tokens.danger,
                        linkify: false,
                      );
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ScorePartPill extends StatelessWidget {
  const _ScorePartPill({
    required this.label,
    required this.value,
    required this.active,
    required this.color,
    this.signed = false,
  });

  final String label;
  final int value;
  final bool active;
  final Color color;
  final bool signed;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final formatted = signed && value > 0 ? '+$value' : '$value';
    return Opacity(
      opacity: active ? 1.0 : 0.35,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: DesignText(
          '$label: $formatted',
          style: DesignTextStyle.label,
          color: tokens.textHigh,
          linkify: false,
        ),
      ),
    );
  }
}

class _CelebrationParticlePainter extends CustomPainter {
  const _CelebrationParticlePainter({
    required this.progress,
    required this.victory,
    required this.colors,
  });

  final double progress;
  final bool victory;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 28;
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < count; i++) {
      final seed = i * 1.6180339;
      final phase = (progress + (seed % 1.0)) % 1.0;
      final xFrac = ((seed * 7.13) % 1.0);
      final drift = math.sin(phase * math.pi * 2 + i) * (victory ? 18 : 8);
      final x = xFrac * size.width + drift;
      final y = phase * (size.height + 24) - 12;
      final alpha = (math.sin(phase * math.pi) * (victory ? 0.55 : 0.35)).clamp(
        0.0,
        0.6,
      );
      paint.color = colors[i % colors.length].withValues(alpha: alpha);

      canvas.save();
      canvas.translate(x, y);
      if (victory) {
        canvas.rotate(phase * math.pi * 4 + i);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-4, -2.5, 8, 5),
            const Radius.circular(1.5),
          ),
          paint,
        );
      } else {
        canvas.drawCircle(Offset.zero, 2.5 + (i % 3), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _CelebrationParticlePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.victory != victory;
}

/// Aufklappbare Detail-Punkteaufschlüsselung für einen Spieler (Basis + Bonus +
/// Katastrophe inkl. einzelner Kartenwerte).
class DoomlingsScoreboardCard extends StatefulWidget {
  const DoomlingsScoreboardCard({
    super.key,
    required this.state,
    required this.byKey,
    required this.cache,
    this.onReplayCelebration,
  });

  final DoomlingsGameState state;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardCacheService cache;
  final VoidCallback? onReplayCelebration;

  @override
  State<DoomlingsScoreboardCard> createState() =>
      _DoomlingsScoreboardCardState();
}

class _DoomlingsScoreboardCardState extends State<DoomlingsScoreboardCard> {
  final Set<int> _expandedSeats = <int>{};

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final lang = widget.cache.language;
    final scores = List<Map<String, dynamic>>.from(
      widget.state.scores ?? const [],
    );
    scores.sort(
      (a, b) => ((a['placement'] as num?)?.toInt() ?? 99).compareTo(
        (b['placement'] as num?)?.toInt() ?? 99,
      ),
    );

    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: DesignText(
                  'Endwertung',
                  style: DesignTextStyle.subtitle,
                  linkify: false,
                ),
              ),
              if (widget.onReplayCelebration != null)
                DesignChip(
                  label: 'Wertung abspielen',
                  icon: '▶',
                  onTap: widget.onReplayCelebration,
                ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          const DesignDivider(),
          SizedBox(height: tokens.spaceSm),
          for (final sc in scores) ...[
            Builder(
              builder: (_) {
                final seat = (sc['seatIndex'] as num?)?.toInt() ?? 0;
                final p = widget.state.players
                    .where((pl) => pl.seatIndex == seat)
                    .firstOrNull;
                final expanded = _expandedSeats.contains(seat);
                final breakdown =
                    (sc['breakdown'] as List<dynamic>? ?? const [])
                        .whereType<Map>()
                        .map((e) => Map<String, dynamic>.from(e))
                        .toList();

                return Padding(
                  padding: EdgeInsets.only(bottom: tokens.spaceSm),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: breakdown.isEmpty
                        ? null
                        : () => setState(() {
                            if (expanded) {
                              _expandedSeats.remove(seat);
                            } else {
                              _expandedSeats.add(seat);
                            }
                          }),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            DesignBadge(
                              label: '#${sc['placement']}',
                              color: sc['isWinner'] == true
                                  ? tokens.warning
                                  : tokens.surfaceVariant,
                            ),
                            SizedBox(width: tokens.spaceSm),
                            if (p != null) ...[
                              DesignAvatar(
                                imageUrl: p.avatarUrl,
                                name: p.displayName,
                                size: 30,
                              ),
                              SizedBox(width: tokens.spaceSm),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  DesignText(
                                    p?.displayName ?? 'Spieler $seat',
                                    style: DesignTextStyle.subtitle,
                                    linkify: false,
                                  ),
                                  DesignText(
                                    "Basis ${sc['faceValueScore']} · Bonus ${_fmtSigned(sc['bonusScore'])} · World's End ${_fmtSigned(sc['catastropheScore'])}",
                                    style: DesignTextStyle.label,
                                    color: tokens.textLow,
                                    linkify: false,
                                  ),
                                ],
                              ),
                            ),
                            DesignBadge(
                              label: '${sc['totalScore']} Pkt.',
                              color: sc['isWinner'] == true
                                  ? tokens.success
                                  : tokens.primary,
                            ),
                            if (breakdown.isNotEmpty) ...[
                              SizedBox(width: tokens.spaceXs),
                              Icon(
                                expanded
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                size: 18,
                                color: tokens.textLow,
                              ),
                            ],
                          ],
                        ),
                        if (expanded && breakdown.isNotEmpty) ...[
                          SizedBox(height: tokens.spaceXs),
                          Container(
                            padding: EdgeInsets.all(tokens.spaceSm),
                            decoration: BoxDecoration(
                              color: tokens.surfaceVariant.withValues(
                                alpha: 0.4,
                              ),
                              borderRadius: BorderRadius.circular(
                                tokens.radiusSm,
                              ),
                            ),
                            child: Column(
                              children: [
                                for (final item in breakdown)
                                  Builder(
                                    builder: (_) {
                                      final ck =
                                          item['cardKey'] as String? ?? '';
                                      final bonus =
                                          (item['bonus'] as num?)?.toInt() ?? 0;
                                      final cardName =
                                          widget.byKey[ck]?.name(lang) ?? ck;
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 2,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: DesignText(
                                                cardName,
                                                style: DesignTextStyle.label,
                                                linkify: false,
                                              ),
                                            ),
                                            DesignText(
                                              'Basis ${item['faceValue']}'
                                              '${bonus != 0 ? ' · Bonus ${_fmtSigned(bonus)}' : ''}',
                                              style: DesignTextStyle.label,
                                              color: tokens.textLow,
                                              linkify: false,
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  String _fmtSigned(Object? raw) {
    final v = (raw as num?)?.toInt() ?? 0;
    return v > 0 ? '+$v' : '$v';
  }
}
