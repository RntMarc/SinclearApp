import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_message_bubble.dart';

const _png =
    'data:image/png;base64,'
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8'
    'BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

Widget wrap(Widget child) => DesignScope(
  variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
  child: MaterialApp(
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  testWidgets('ein Bild wird mit Seitenverhältnis gerendert', (tester) async {
    int? tapped;
    await tester.pumpWidget(
      wrap(
        DesignMessageBubble(
          text: '',
          images: const [
            DesignMessageImage(source: _png, width: 400, height: 200),
          ],
          onImageTap: (index) => tapped = index,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AspectRatio), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);

    await tester.tap(find.byType(Image));
    expect(tapped, 0);
  });

  testWidgets('mehrere Bilder erscheinen als Raster mit Index', (tester) async {
    int? tapped;
    await tester.pumpWidget(
      wrap(
        DesignMessageBubble(
          text: 'Drei Bilder',
          images: const [
            DesignMessageImage(source: _png),
            DesignMessageImage(source: _png),
            DesignMessageImage(source: _png),
          ],
          onImageTap: (index) => tapped = index,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(GridView), findsNothing);
    expect(find.byType(Image), findsNWidgets(3));

    await tester.tap(find.byType(Image).at(2));
    expect(tapped, 2);
  });

  testWidgets('pending zeigt einen Spinner über den Bildern', (tester) async {
    await tester.pumpWidget(
      wrap(
        const DesignMessageBubble(
          text: '',
          pending: true,
          images: [DesignMessageImage(source: _png)],
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('Bild ohne Text erzeugt keine leere Textzeile', (tester) async {
    await tester.pumpWidget(
      wrap(
        const DesignMessageBubble(
          text: '',
          images: [DesignMessageImage(source: _png)],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    expect(find.text(''), findsNothing);
  });

  testWidgets('gebündelte Bubble zeigt keine eigene Uhrzeit', (tester) async {
    await tester.pumpWidget(
      wrap(
        DesignMessageBubble(
          text: 'Hallo',
          time: DateTime(2026, 8, 17, 10, 30),
          lastInGroup: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10:30'), findsNothing);
  });

  testWidgets('letzte Bubble einer Gruppe zeigt die Uhrzeit', (tester) async {
    await tester.pumpWidget(
      wrap(
        DesignMessageBubble(text: 'Hallo', time: DateTime(2026, 8, 17, 10, 30)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10:30'), findsOneWidget);
  });

  testWidgets('Zitat einer Bildnachricht zeigt ein Bild-Symbol', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const DesignMessageBubble(
          text: 'Antwort',
          replySenderName: 'Anna',
          replySnippet: '',
          replyAttachmentCount: 2,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.image_rounded), findsOneWidget);
    expect(find.text('2 Bilder'), findsOneWidget);
  });
}
