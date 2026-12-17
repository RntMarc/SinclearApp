import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_adaptive_image.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';

/// 1×1-PNG als Vorschau-Quelle (`preview=1` + Hash) — rendert den HD-Zweig.
const _previewSource =
    'data:image/png;preview=1;'
    'hash=0123456789abcdef0123456789abcdef;'
    'base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8'
    'z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg==';

/// Dieselben Bytes ohne Vorschau-Marker: volle Qualität, kein HD-Button.
const _fullSource =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAF'
    'AAH/q842iQAAAABJRU5ErkJggg==';

Widget _host(Widget child) {
  return MaterialApp(
    home: DesignScope(
      variant: ValueNotifier<DesignVariant>(DesignVariant.solstice),
      child: Center(child: child),
    ),
  );
}

void main() {
  testWidgets('Vorschaubild füllt feste Constraints statt intrinsisch klein '
      'zu bleiben', (tester) async {
    await tester.pumpWidget(
      _host(
        const SizedBox(
          width: 300,
          height: 500,
          child: DesignAdaptiveImage(source: _previewSource),
        ),
      ),
    );
    await tester.pump();

    expect(tester.getSize(find.byType(RawImage)), const Size(300, 500));
    expect(find.byIcon(Icons.hd_rounded), findsOneWidget);
  });

  testWidgets('Bild ohne Vorschau-Marker füllt die Box ohne HD-Button', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const SizedBox(
          width: 300,
          height: 500,
          child: DesignAdaptiveImage(source: _fullSource),
        ),
      ),
    );
    await tester.pump();

    expect(tester.getSize(find.byType(RawImage)), const Size(300, 500));
    expect(find.byIcon(Icons.hd_rounded), findsNothing);
  });
}
