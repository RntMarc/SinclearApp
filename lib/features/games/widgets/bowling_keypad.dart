import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/press_scale.dart';

/// Touch-optimiertes Bowling-Keypad für die schnelle Live-Eingabe auf der Bahn.
class BowlingKeypad extends StatelessWidget {
  const BowlingKeypad({
    required this.playerLabel,
    required this.frameIndex,
    required this.allowedSymbols,
    required this.canToggleSplit,
    required this.isSplitActive,
    required this.maxPossibleScore,
    required this.onRoll,
    required this.onBackspace,
    required this.onToggleSplit,
    required this.onNext,
    super.key,
  });

  final String playerLabel;
  final int frameIndex;
  final Set<String> allowedSymbols;
  final bool canToggleSplit;
  final bool isSplitActive;
  final int maxPossibleScore;
  final ValueChanged<String> onRoll;
  final VoidCallback onBackspace;
  final VoidCallback onToggleSplit;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      padding: EdgeInsets.all(tokens.spaceMd),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: DesignText(
                  '$playerLabel · Frame ${frameIndex + 1}',
                  style: DesignTextStyle.label,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DesignText(
                'Max: $maxPossibleScore',
                style: DesignTextStyle.label,
                color: tokens.primary,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          _row(context, const <String>['1', '2', '3', '4', '5']),
          SizedBox(height: tokens.spaceXs),
          _row(context, const <String>['6', '7', '8', '9', 'X']),
          SizedBox(height: tokens.spaceXs),
          Row(
            children: <Widget>[
              Expanded(child: _key(context, '-', subtitle: 'Rinne')),
              SizedBox(width: tokens.spaceXs),
              Expanded(
                child: _key(
                  context,
                  'F',
                  subtitle: 'Foul',
                  tone: tokens.danger,
                ),
              ),
              SizedBox(width: tokens.spaceXs),
              Expanded(
                child: _key(
                  context,
                  '/',
                  subtitle: 'Spare',
                  tone: tokens.success,
                ),
              ),
              SizedBox(width: tokens.spaceXs),
              Expanded(
                child: _actionKey(
                  context,
                  label: 'Split',
                  icon: Icons.circle_outlined,
                  active: isSplitActive,
                  enabled: canToggleSplit,
                  onTap: onToggleSplit,
                  activeColor: tokens.warning,
                ),
              ),
              SizedBox(width: tokens.spaceXs),
              Expanded(
                child: _actionKey(
                  context,
                  label: '←',
                  icon: Icons.backspace_outlined,
                  enabled: true,
                  onTap: onBackspace,
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          PressScale(
            onTap: onNext,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            semanticLabel: 'Weiter zum nächsten Feld',
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tokens.primary,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  DesignText(
                    'Weiter',
                    style: DesignTextStyle.label,
                    color: tokens.onPrimary,
                  ),
                  SizedBox(width: tokens.spaceXs),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 18,
                    color: tokens.onPrimary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, List<String> symbols) {
    final tokens = DesignTheme.of(context);
    return Row(
      children: <Widget>[
        for (var i = 0; i < symbols.length; i++) ...<Widget>[
          if (i > 0) SizedBox(width: tokens.spaceXs),
          Expanded(
            child: _key(
              context,
              symbols[i],
              tone: symbols[i] == 'X' ? tokens.primary : null,
            ),
          ),
        ],
      ],
    );
  }

  Widget _key(
    BuildContext context,
    String symbol, {
    String? subtitle,
    Color? tone,
  }) {
    final tokens = DesignTheme.of(context);
    final enabled = allowedSymbols.contains(symbol);
    final bg = enabled
        ? (tone != null
              ? tone.withValues(alpha: tokens.isDark ? 0.22 : 0.14)
              : tokens.surfaceVariant)
        : tokens.disabledBackground.withValues(alpha: 0.45);
    final fg = enabled
        ? (tone ?? tokens.textHigh)
        : tokens.disabledForeground.withValues(alpha: 0.5);

    return PressScale(
      onTap: enabled ? () => onRoll(symbol) : null,
      borderRadius: BorderRadius.circular(tokens.radiusSm),
      semanticLabel: subtitle ?? symbol,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          border: Border.all(
            color: enabled && tone != null
                ? tone.withValues(alpha: 0.45)
                : tokens.border.withValues(alpha: 0.6),
          ),
        ),
        child: DesignText(
          symbol,
          style: DesignTextStyle.subtitle,
          color: fg,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Widget _actionKey(
    BuildContext context, {
    required String label,
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
    bool active = false,
    Color? activeColor,
  }) {
    final tokens = DesignTheme.of(context);
    final accent = activeColor ?? tokens.primary;
    final bg = active
        ? accent.withValues(alpha: 0.22)
        : (enabled
              ? tokens.surfaceVariant
              : tokens.disabledBackground.withValues(alpha: 0.45));
    final fg = active
        ? accent
        : (enabled
              ? tokens.textHigh
              : tokens.disabledForeground.withValues(alpha: 0.5));

    return PressScale(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(tokens.radiusSm),
      semanticLabel: label,
      semanticSelected: active,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          border: Border.all(
            color: active ? accent : tokens.border.withValues(alpha: 0.6),
          ),
        ),
        child: Icon(icon, size: 20, color: fg),
      ),
    );
  }
}
