import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_chat_date.dart';

Widget wrap(Widget child) => DesignScope(
  variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
  child: MaterialApp(
    home: Scaffold(
      body: Center(child: SizedBox(width: 400, child: child)),
    ),
  ),
);

void main() {
  testWidgets('Datums-Trenner zeigt das Label bei rund 88 % Breite', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const DesignChatDateDivider(label: 'Heute')));

    expect(find.text('Heute'), findsOneWidget);
    final line = find.descendant(
      of: find.byType(DesignChatDateDivider),
      matching: find.byType(Row),
    );
    expect(tester.getSize(line).width, closeTo(352, 1));
  });

  testWidgets('schwebendes Datum erscheint und verschwindet', (tester) async {
    await tester.pumpWidget(wrap(const DesignChatFloatingDate()));
    expect(find.text('Gestern'), findsNothing);

    await tester.pumpWidget(
      wrap(const DesignChatFloatingDate(label: 'Gestern')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gestern'), findsOneWidget);

    await tester.pumpWidget(wrap(const DesignChatFloatingDate()));
    await tester.pumpAndSettle();
    expect(find.text('Gestern'), findsNothing);
  });
}
