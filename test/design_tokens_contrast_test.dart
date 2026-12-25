import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/app_design.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/tokens/custom_tokens.dart';

void main() {
  group('DesignTokens WCAG AA contrast (>= 4.5:1)', () {
    const staticVariants = <DesignVariant>[
      DesignVariant.materiaPop,
      DesignVariant.auroraGlass,
      DesignVariant.liquidPulse,
      DesignVariant.solstice,
    ];

    for (final variant in staticVariants) {
      for (final brightness in Brightness.values) {
        test('${variant.label} (${brightness.name}) meets WCAG AA', () {
          final tokens = AppDesign.resolve(variant, brightness);

          void expectReadable(String pair, Color fg, Color bg) {
            final ratio = DesignTokens.contrastRatio(fg, bg);
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason:
                  '${variant.label} ${brightness.name} $pair has contrast '
                  '${ratio.toStringAsFixed(2)}:1 (< 4.5:1)',
            );
          }

          expectReadable(
            'textHigh/background',
            tokens.textHigh,
            tokens.background,
          );
          expectReadable('textHigh/surface', tokens.textHigh, tokens.surface);
          expectReadable(
            'textHigh/surfaceVariant',
            tokens.textHigh,
            tokens.surfaceVariant,
          );
          expectReadable(
            'textLow/background',
            tokens.textLow,
            tokens.background,
          );
          expectReadable('textLow/surface', tokens.textLow, tokens.surface);
          expectReadable(
            'textLow/surfaceVariant',
            tokens.textLow,
            tokens.surfaceVariant,
          );
          expectReadable('onPrimary/primary', tokens.onPrimary, tokens.primary);
          expectReadable('primary/surface', tokens.primary, tokens.surface);
          expectReadable(
            'primary/background',
            tokens.primary,
            tokens.background,
          );
          expectReadable(
            'onSecondary/secondary',
            tokens.onSecondary,
            tokens.secondary,
          );
          expectReadable(
            'disabledForeground/disabledBackground',
            tokens.disabledForeground,
            tokens.disabledBackground,
          );
          expectReadable(
            'mediaForeground/mediaBackdrop',
            tokens.mediaForeground,
            tokens.mediaBackdrop,
          );
        });
      }
    }

    test('contrastForeground guarantees >= 4.5:1 across full HSL spectrum', () {
      for (var hue = 0.0; hue < 360.0; hue += 15.0) {
        for (final sat in <double>[0.0, 0.5, 1.0]) {
          for (final light in <double>[0.0, 0.25, 0.5, 0.75, 1.0]) {
            final bg = HSLColor.fromAHSL(1, hue, sat, light).toColor();
            final fg = DesignTokens.contrastForeground(bg);
            final ratio = DesignTokens.contrastRatio(fg, bg);
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason: 'HSL($hue, $sat, $light) got ratio $ratio',
            );
          }
        }
      }
    });

    test(
      'CustomTokens preserves readable base & button pairs in both modes',
      () {
        for (final brightness in Brightness.values) {
          final tokens = CustomTokens(const Color(0xFFFFCA28), brightness);
          expect(
            DesignTokens.contrastRatio(tokens.onPrimary, tokens.primary),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            DesignTokens.contrastRatio(tokens.onSecondary, tokens.secondary),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            DesignTokens.contrastRatio(tokens.textHigh, tokens.surface),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            DesignTokens.contrastRatio(tokens.textLow, tokens.surface),
            greaterThanOrEqualTo(4.5),
          );
        }
      },
    );
  });

  group('DesignTokens scale, typography & motion invariants', () {
    test(
      'all variants expose Chivo font, fontVariations, monotonic scales',
      () {
        for (final variant in AppDesign.all) {
          for (final brightness in Brightness.values) {
            final t = AppDesign.resolve(variant, brightness);
            expect(t.fontFamily, 'Chivo');
            expect(t.spaceXs, lessThan(t.spaceSm));
            expect(t.spaceSm, lessThan(t.spaceMd));
            expect(t.spaceMd, lessThan(t.spaceLg));
            expect(t.spaceLg, lessThan(t.spaceXl));
            expect(t.spaceXl, lessThan(t.spaceXxl));
            expect(t.radiusSm, lessThan(t.radiusMd));
            expect(t.radiusMd, lessThan(t.radiusLg));
            expect(t.radiusLg, lessThan(t.radiusXl));
            expect(t.radiusXl, lessThan(t.radiusPill));
            expect(t.durationFast, lessThan(t.durationNormal));
            expect(t.durationNormal, lessThan(t.durationSlow));

            for (final style in <TextStyle>[
              t.displayStyle(t.textHigh),
              t.titleStyle(t.textHigh),
              t.subtitleStyle(t.textHigh),
              t.bodyStyle(t.textHigh),
              t.labelStyle(t.textHigh),
            ]) {
              expect(style.fontFamily, 'Chivo');
              expect(style.fontVariations, isNotEmpty);
            }
          }
        }
      },
    );
  });

  group('DesignScope without Material Theme', () {
    testWidgets('resolves brightness from themeMode without MaterialApp', (
      tester,
    ) async {
      final variant = ValueNotifier<DesignVariant>(DesignVariant.auroraGlass);
      final mode = ValueNotifier<ThemeMode>(ThemeMode.light);
      DesignTokens? captured;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(platformBrightness: Brightness.light),
            child: DesignScope(
              variant: variant,
              themeMode: mode,
              child: Builder(
                builder: (context) {
                  captured = DesignTheme.of(context);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      );

      expect(captured, isNotNull);
      expect(captured!.isDark, isFalse);

      mode.value = ThemeMode.dark;
      await tester.pump();
      expect(captured!.isDark, isTrue);

      variant.dispose();
      mode.dispose();
    });

    testWidgets('disposes internally created notifiers cleanly on unmount', (
      tester,
    ) async {
      final variant = ValueNotifier<DesignVariant>(DesignVariant.materiaPop);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(),
            child: DesignScope(
              variant: variant,
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
      variant.dispose();
    });
  });
}
