import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/bowling_models.dart';
import '../utils/bowling_score_engine.dart';

/// Klassisches Bowling-Scoreboard im gewählten **Variante A — Modern Classic Sheet**
/// Stil (Beyond-nativer Token-Look mit Kästchen-Raster, diagonaler Spare-Tönung
/// und immer sichtbarer `Spieler`- (links sticky) sowie `TOT`-Spalte (rechts sticky)).
class BowlingScoreboard extends StatelessWidget {
  const BowlingScoreboard({
    required this.round,
    this.headerDate,
    this.locationLabel,
    this.mode,
    this.selectedPlayerIndex,
    this.selectedFrameIndex,
    this.onTapFrame,
    this.onTapPlayer,
    this.onTapQuickScore,
    this.margin,
    super.key,
  });

  final BowlingRound round;
  final String? headerDate;
  final String? locationLabel;
  final BowlingMode? mode;

  /// Optionaler aktiver Spieler/Frame (für den Editor).
  final int? selectedPlayerIndex;
  final int? selectedFrameIndex;

  /// Callback beim Antippen eines Frames im 10-Frame-Modus.
  final void Function(int playerIndex, int frameIndex)? onTapFrame;

  /// Optionaler Callback beim Antippen eines Spielernamens (z. B. Profil oder Menü).
  final void Function(int playerIndex)? onTapPlayer;

  /// Optionaler Callback beim Antippen einer Schnell-Modus-Zeile.
  final void Function(int playerIndex)? onTapQuickScore;

  final EdgeInsetsGeometry? margin;

  static const double _playerColWidth = 128;
  static const double _totalColWidth = 60;
  static const double _regularFrameWidth = 52;
  static const double _tenthFrameWidth = 68;
  static const double _rowHeight = 62;
  static const double _headerHeight = 32;
  static const double _framesTotalWidth =
      9 * _regularFrameWidth + _tenthFrameWidth;

  static const List<FontFeature> _tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final lineColor = tokens.textHigh.withValues(
      alpha: tokens.isDark ? 0.18 : 0.14,
    );
    final headBg = Color.alphaBlend(
      tokens.primary.withValues(alpha: tokens.isDark ? 0.14 : 0.08),
      tokens.surface,
    );
    final totalBg = Color.alphaBlend(
      tokens.primary.withValues(alpha: tokens.isDark ? 0.18 : 0.11),
      tokens.surface,
    );
    final altRowBg = Color.alphaBlend(
      tokens.textHigh.withValues(alpha: 0.03),
      tokens.surface,
    );

    final metaParts = <String>[
      if (locationLabel != null && locationLabel!.trim().isNotEmpty)
        locationLabel!.trim(),
      if (mode != null && mode != BowlingMode.standard) mode!.label,
    ];

    return DesignCard(
      margin: margin ?? EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Top-Leiste (Runde · Ort · Modus · Datum/Zeit)
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.spaceMd,
                vertical: tokens.spaceSm,
              ),
              decoration: BoxDecoration(
                color: headBg,
                border: Border(bottom: BorderSide(color: lineColor)),
              ),
              child: Row(
                children: <Widget>[
                  DesignBadge(
                    label: 'RUNDE ${round.roundNumber}',
                    color: tokens.primary,
                  ),
                  if (metaParts.isNotEmpty) ...<Widget>[
                    SizedBox(width: tokens.spaceSm),
                    Expanded(
                      child: DesignText(
                        metaParts.join(' · '),
                        style: DesignTextStyle.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ] else
                    const Spacer(),
                  if (headerDate != null && headerDate!.isNotEmpty) ...<Widget>[
                    SizedBox(width: tokens.spaceSm),
                    DesignText(
                      headerDate!,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      fontFeatures: _tabular,
                    ),
                  ],
                ],
              ),
            ),

            // Scoreboard-Matrix: Links sticky (Spieler) | Mitte scrollbar (Frames 1–10) | Rechts sticky (TOT)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // Sticky Left: Spieler
                SizedBox(
                  width: _playerColWidth,
                  child: Column(
                    children: <Widget>[
                      _headerCell(
                        height: _headerHeight,
                        bg: headBg,
                        lineColor: lineColor,
                        rightBorder: true,
                        alignment: Alignment.centerLeft,
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.spaceSm,
                        ),
                        child: DesignText(
                          'Spieler',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                      ),
                      for (var pi = 0; pi < round.entries.length; pi++)
                        _playerCell(
                          context: context,
                          entry: round.entries[pi],
                          playerIndex: pi,
                          bg: pi.isOdd ? altRowBg : tokens.surface,
                          lineColor: lineColor,
                        ),
                    ],
                  ),
                ),

                // Scrollable Middle: Frames 1–10
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: _framesTotalWidth,
                      child: Column(
                        children: <Widget>[
                          // Frame-Kopfzeile 1..10
                          Row(
                            children: <Widget>[
                              for (var fi = 0; fi < 10; fi++)
                                _headerCell(
                                  width: fi == 9
                                      ? _tenthFrameWidth
                                      : _regularFrameWidth,
                                  height: _headerHeight,
                                  bg: headBg,
                                  lineColor: lineColor,
                                  rightBorder: fi < 9,
                                  alignment: Alignment.center,
                                  child: DesignText(
                                    '${fi + 1}',
                                    style: DesignTextStyle.label,
                                    color: tokens.textLow,
                                    fontFeatures: _tabular,
                                  ),
                                ),
                            ],
                          ),
                          // Spieler-Frame-Zeilen
                          for (var pi = 0; pi < round.entries.length; pi++)
                            _framesRow(
                              context: context,
                              entry: round.entries[pi],
                              playerIndex: pi,
                              bg: pi.isOdd ? altRowBg : tokens.surface,
                              lineColor: lineColor,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Sticky Right: TOT (immer sichtbar!)
                SizedBox(
                  width: _totalColWidth,
                  child: Column(
                    children: <Widget>[
                      _headerCell(
                        height: _headerHeight,
                        bg: headBg,
                        lineColor: lineColor,
                        leftBorder: true,
                        alignment: Alignment.center,
                        child: DesignText(
                          'TOT',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                          fontFeatures: _tabular,
                        ),
                      ),
                      for (var pi = 0; pi < round.entries.length; pi++)
                        _totalCell(
                          context: context,
                          entry: round.entries[pi],
                          bg: totalBg,
                          lineColor: lineColor,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _headerCell({
    double? width,
    required double height,
    required Color bg,
    required Color lineColor,
    bool leftBorder = false,
    bool rightBorder = false,
    required Alignment alignment,
    EdgeInsetsGeometry? padding,
    required Widget child,
  }) {
    return Container(
      width: width,
      height: height,
      padding: padding,
      alignment: alignment,
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          bottom: BorderSide(color: lineColor),
          left: leftBorder ? BorderSide(color: lineColor) : BorderSide.none,
          right: rightBorder ? BorderSide(color: lineColor) : BorderSide.none,
        ),
      ),
      child: child,
    );
  }

  Widget _playerCell({
    required BuildContext context,
    required BowlingPlayerEntry entry,
    required int playerIndex,
    required Color bg,
    required Color lineColor,
  }) {
    final tokens = DesignTheme.of(context);
    final isLast = playerIndex == round.entries.length - 1;
    final content = Container(
      height: _rowHeight,
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceSm),
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          right: BorderSide(color: lineColor),
          bottom: isLast ? BorderSide.none : BorderSide(color: lineColor),
        ),
      ),
      child: Row(
        children: <Widget>[
          DesignAvatar(
            imageUrl: entry.isGuest ? null : entry.avatarUrl,
            name: entry.label,
            size: 28,
          ),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                DesignText(
                  entry.label,
                  style: DesignTextStyle.label,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                // Bei Beyond-Nutzern bewusst KEIN Zusatz; bei Gästen nur „Gast".
                if (entry.isGuest)
                  DesignText(
                    'Gast',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    if (onTapPlayer == null) return content;
    return PressScale(
      onTap: () => onTapPlayer!(playerIndex),
      showHoverOverlay: true,
      semanticLabel: '${entry.label} Optionen',
      child: content,
    );
  }

  Widget _framesRow({
    required BuildContext context,
    required BowlingPlayerEntry entry,
    required int playerIndex,
    required Color bg,
    required Color lineColor,
  }) {
    final tokens = DesignTheme.of(context);
    final isLast = playerIndex == round.entries.length - 1;

    if (entry.entryMode == BowlingEntryMode.quick) {
      final quickContent = Container(
        width: _framesTotalWidth,
        height: _rowHeight,
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceMd),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: bg,
          border: Border(
            bottom: isLast ? BorderSide.none : BorderSide(color: lineColor),
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.bolt_rounded, size: 16, color: tokens.primary),
            SizedBox(width: tokens.spaceXs),
            DesignText(
              entry.handicap > 0
                  ? 'Schnell-Modus · Endscore ${entry.totalScore} (+${entry.handicap} Handicap)'
                  : 'Schnell-Modus · Endscore ${entry.totalScore}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
              fontFeatures: _tabular,
            ),
          ],
        ),
      );
      if (onTapQuickScore == null) return quickContent;
      return PressScale(
        onTap: () => onTapQuickScore!(playerIndex),
        semanticLabel: '${entry.label} Endscore bearbeiten',
        child: quickContent,
      );
    }

    final calc = BowlingScoreEngine.calculate(
      entry.frames ?? BowlingScoreEngine.emptyFrames(),
    );

    return Row(
      children: <Widget>[
        for (var fi = 0; fi < 10; fi++)
          _frameCell(
            context: context,
            playerIndex: playerIndex,
            frameIndex: fi,
            frame: calc.frames[fi],
            baseBg: bg,
            lineColor: lineColor,
            isLastRow: isLast,
            isSelected:
                selectedPlayerIndex == playerIndex && selectedFrameIndex == fi,
          ),
      ],
    );
  }

  Widget _frameCell({
    required BuildContext context,
    required int playerIndex,
    required int frameIndex,
    required BowlingFrame frame,
    required Color baseBg,
    required Color lineColor,
    required bool isLastRow,
    required bool isSelected,
  }) {
    final tokens = DesignTheme.of(context);
    final isTenth = frameIndex == 9;
    final width = isTenth ? _tenthFrameWidth : _regularFrameWidth;

    final strikeBg = Color.alphaBlend(
      tokens.primary.withValues(alpha: tokens.isDark ? 0.16 : 0.10),
      baseBg,
    );
    final cellBg = !isTenth && frame.isStrike ? strikeBg : baseBg;

    final rollCount = frame.rolls.length;
    final r0 = rollCount > 0 ? frame.rolls[0] : '';
    final r1 = rollCount > 1 ? frame.rolls[1] : '';
    final r2 = rollCount > 2 ? frame.rolls[2] : '';

    final body = CustomPaint(
      painter: (!isTenth && frame.isSpare)
          ? _SpareDiagonalPainter(
              color: tokens.success.withValues(
                alpha: tokens.isDark ? 0.22 : 0.16,
              ),
            )
          : null,
      child: Container(
        width: width,
        height: _rowHeight,
        decoration: BoxDecoration(
          color: (!isTenth && frame.isSpare) ? Colors.transparent : cellBg,
          border: Border(
            right: frameIndex < 9
                ? BorderSide(color: lineColor)
                : BorderSide.none,
            bottom: isLastRow ? BorderSide.none : BorderSide(color: lineColor),
          ),
        ),
        foregroundDecoration: isSelected
            ? BoxDecoration(
                border: Border.all(color: tokens.primary, width: 2),
                color: tokens.primary.withValues(alpha: 0.08),
              )
            : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            // Obere Wurf-Kästchen
            SizedBox(
              height: 26,
              child: isTenth
                  ? Row(
                      children: <Widget>[
                        Expanded(
                          child: _rollSymbol(
                            context,
                            r0,
                            isSplit: frame.isSplitAt(0),
                          ),
                        ),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border(
                                left: BorderSide(color: lineColor),
                                bottom: BorderSide(color: lineColor),
                              ),
                            ),
                            child: _rollSymbol(
                              context,
                              r1,
                              isSplit: frame.isSplitAt(1),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border(
                                left: BorderSide(color: lineColor),
                                bottom: BorderSide(color: lineColor),
                              ),
                            ),
                            child: _rollSymbol(
                              context,
                              r2,
                              isSplit: frame.isSplitAt(2),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Expanded(
                          child: r0 == 'X'
                              ? const SizedBox.shrink()
                              : _rollSymbol(
                                  context,
                                  r0,
                                  isSplit: frame.isSplitAt(0),
                                ),
                        ),
                        Container(
                          width: 26,
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.only(
                              bottomLeft: Radius.circular(6),
                            ),
                            border: Border(
                              left: BorderSide(color: lineColor),
                              bottom: BorderSide(color: lineColor),
                            ),
                          ),
                          child: _rollSymbol(context, r0 == 'X' ? 'X' : r1),
                        ),
                      ],
                    ),
            ),
            // Kumulierte Punktzahl unten rechts
            Padding(
              padding: const EdgeInsets.only(right: 6, bottom: 5),
              child: Align(
                alignment: Alignment.bottomRight,
                child: DesignText(
                  frame.score != null ? '${frame.score}' : '',
                  style: DesignTextStyle.label,
                  color: tokens.textHigh,
                  fontFeatures: _tabular,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (onTapFrame == null) return body;
    return PressScale(
      onTap: () => onTapFrame!(playerIndex, frameIndex),
      showHoverOverlay: true,
      semanticLabel:
          'Frame ${frameIndex + 1}, ${frame.rolls.isEmpty ? "leer" : frame.rolls.join(" ")}, ${frame.score ?? ""}',
      child: body,
    );
  }

  Widget _rollSymbol(
    BuildContext context,
    String symbol, {
    bool isSplit = false,
  }) {
    if (symbol.isEmpty) return const SizedBox.shrink();
    final tokens = DesignTheme.of(context);
    final color = switch (symbol) {
      'X' => tokens.primary,
      '/' => tokens.success,
      'F' => tokens.danger,
      '-' => tokens.textLow,
      _ => isSplit ? tokens.warning : tokens.textHigh,
    };

    final text = DesignText(
      symbol,
      style: DesignTextStyle.label,
      color: color,
      fontFeatures: _tabular,
    );

    return Center(
      child: isSplit
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: tokens.warning, width: 1.4),
              ),
              child: text,
            )
          : text,
    );
  }

  Widget _totalCell({
    required BuildContext context,
    required BowlingPlayerEntry entry,
    required Color bg,
    required Color lineColor,
  }) {
    final tokens = DesignTheme.of(context);
    final isLast = round.entries.indexOf(entry) == round.entries.length - 1;
    final total = entry.entryMode == BowlingEntryMode.quick
        ? entry.totalScore
        : BowlingScoreEngine.calculate(
            entry.frames ?? BowlingScoreEngine.emptyFrames(),
          ).totalScore;
    final showHandicap = entry.handicap > 0;

    return Container(
      height: _rowHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          left: BorderSide(color: lineColor),
          bottom: isLast ? BorderSide.none : BorderSide(color: lineColor),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          DesignText(
            '$total',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
            fontFeatures: _tabular,
          ),
          if (showHandicap)
            DesignText(
              '${total + entry.handicap}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
              fontFeatures: _tabular,
            ),
        ],
      ),
    );
  }
}

class _SpareDiagonalPainter extends CustomPainter {
  const _SpareDiagonalPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = Path()
      ..moveTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SpareDiagonalPainter oldDelegate) =>
      oldDelegate.color != color;
}
