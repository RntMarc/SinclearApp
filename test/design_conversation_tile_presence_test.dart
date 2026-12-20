import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_conversation_tile.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_pulse_dot.dart';

Widget wrap(Widget child) => DesignScope(
  variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
  child: MaterialApp(
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  testWidgets('Online-Punkt kennzeichnet Minecraft-Verbindungen', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const DesignConversationTile(
          name: 'Anna',
          isOnline: true,
          isOnlineViaMinecraft: true,
        ),
      ),
    );
    await tester.pump();

    final dot = tester.widget<DesignPulseDot>(find.byType(DesignPulseDot));
    expect(dot.semanticLabel, 'Online in Minecraft');
  });

  testWidgets('Online-Punkt ohne Minecraft nutzt die normale Semantik', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const DesignConversationTile(name: 'Anna', isOnline: true)),
    );
    await tester.pump();

    final dot = tester.widget<DesignPulseDot>(find.byType(DesignPulseDot));
    expect(dot.semanticLabel, 'Online');
  });
}
