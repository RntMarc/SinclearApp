import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_chat_composer.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_spinner.dart';

Widget wrap(Widget child) {
  return DesignScope(
    variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

String fieldText(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

/// Minimaler Parent, der den Vertrag von [DesignChatComposer] nachbildet:
/// Edit-Modus über `editInitialText`, Erfolg beendet den Modus.
class Harness extends StatefulWidget {
  final Future<bool> Function(String) onSend;

  const Harness({required this.onSend, super.key});

  @override
  State<Harness> createState() => HarnessState();
}

class HarnessState extends State<Harness> {
  String? editing;

  void startEdit(String text) => setState(() => editing = text);

  void stopEdit() => setState(() => editing = null);

  Future<bool> _handleSend(String text) async {
    final sent = await widget.onSend(text);
    if (sent && mounted) stopEdit();
    return sent;
  }

  @override
  Widget build(BuildContext context) => DesignChatComposer(
    editInitialText: editing,
    onSend: _handleSend,
    onCancelEdit: stopEdit,
  );
}

void main() {
  const png =
      'data:image/png;base64,'
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8'
      'BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

  testWidgets('nach dem Speichern einer Bearbeitung ist das Feld leer', (
    tester,
  ) async {
    final key = GlobalKey<HarnessState>();
    await tester.pumpWidget(wrap(Harness(key: key, onSend: (_) async => true)));

    key.currentState!.startEdit('Bearbeitet');
    await tester.pump();
    expect(fieldText(tester), 'Bearbeitet');

    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pumpAndSettle();

    expect(fieldText(tester), '');
    expect(find.byIcon(Icons.check_rounded), findsNothing);
  });

  testWidgets('Abbrechen stellt den vorherigen Entwurf wieder her', (
    tester,
  ) async {
    final key = GlobalKey<HarnessState>();
    await tester.pumpWidget(wrap(Harness(key: key, onSend: (_) async => true)));

    await tester.enterText(find.byType(TextField), 'Entwurf');
    key.currentState!.startEdit('Bearbeitet');
    await tester.pump();
    expect(fieldText(tester), 'Bearbeitet');

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    expect(fieldText(tester), 'Entwurf');
  });

  testWidgets('Wechsel des Bearbeitungsziels füllt den neuen Text ein', (
    tester,
  ) async {
    final key = GlobalKey<HarnessState>();
    await tester.pumpWidget(wrap(Harness(key: key, onSend: (_) async => true)));

    key.currentState!.startEdit('Nachricht A');
    await tester.pump();
    key.currentState!.startEdit('Nachricht B');
    await tester.pump();

    expect(fieldText(tester), 'Nachricht B');
  });

  testWidgets('fehlgeschlagenes Speichern lässt Text und Modus stehen', (
    tester,
  ) async {
    final key = GlobalKey<HarnessState>();
    await tester.pumpWidget(
      wrap(Harness(key: key, onSend: (_) async => false)),
    );

    key.currentState!.startEdit('Bearbeitet');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pumpAndSettle();

    expect(fieldText(tester), 'Bearbeitet');
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.byType(DesignSpinner), findsNothing);
  });

  testWidgets('während des Sendens ist ein zweiter Versand gesperrt', (
    tester,
  ) async {
    final completer = Completer<bool>();
    var calls = 0;
    final key = GlobalKey<HarnessState>();
    await tester.pumpWidget(
      wrap(
        Harness(
          key: key,
          onSend: (_) {
            calls++;
            return completer.future;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Hallo');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.tap(find.byIcon(Icons.send_rounded));
    expect(calls, 1);

    await tester.pump();
    expect(find.byType(DesignSpinner), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsNothing);

    completer.complete(true);
    await tester.pumpAndSettle();
    expect(fieldText(tester), '');
  });

  testWidgets('Anhänge erlauben leeres Senden (Bild ohne Unterschrift)', (
    tester,
  ) async {
    final sent = <String>[];
    await tester.pumpWidget(
      wrap(
        DesignChatComposer(
          onSend: (text) async {
            sent.add(text);
            return true;
          },
          attachments: const [DesignComposerImage(source: png)],
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(sent, ['']);
  });

  testWidgets('ohne Anhänge bleibt leeres Senden gesperrt', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      wrap(
        DesignChatComposer(
          onSend: (_) async {
            calls++;
            return true;
          },
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(calls, 0);
  });

  testWidgets('Anhang-Leiste meldet den Index des entfernten Bildes', (
    tester,
  ) async {
    int? removed;
    await tester.pumpWidget(
      wrap(
        DesignChatComposer(
          onSend: (_) async => true,
          attachments: const [
            DesignComposerImage(source: png),
            DesignComposerImage(source: png),
          ],
          onRemoveAttachment: (index) => removed = index,
        ),
      ),
    );

    expect(find.byIcon(Icons.close_rounded), findsNWidgets(2));
    await tester.tap(find.byIcon(Icons.close_rounded).last);
    await tester.pump();

    expect(removed, 1);
  });

  testWidgets('Anhang-Button erscheint nur außerhalb des Edit-Modus', (
    tester,
  ) async {
    Widget composer({String? editing}) => DesignChatComposer(
      onSend: (_) async => true,
      onAttach: () {},
      editInitialText: editing,
    );

    await tester.pumpWidget(wrap(composer()));
    expect(find.byIcon(Icons.add_photo_alternate_rounded), findsOneWidget);

    await tester.pumpWidget(wrap(composer(editing: 'Text')));
    await tester.pump();
    expect(find.byIcon(Icons.add_photo_alternate_rounded), findsNothing);
  });

  testWidgets(
    'allowEmptySend erlaubt leeres Speichern einer Bildunterschrift',
    (tester) async {
      final sent = <String>[];
      await tester.pumpWidget(
        wrap(
          DesignChatComposer(
            onSend: (text) async {
              sent.add(text);
              return true;
            },
            editInitialText: '',
            onCancelEdit: () {},
            allowEmptySend: true,
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.check_rounded));
      await tester.pumpAndSettle();

      expect(sent, ['']);
    },
  );

  testWidgets('Enter sendet die Nachricht und leert das Feld', (tester) async {
    final sent = <String>[];
    await tester.pumpWidget(
      wrap(
        DesignChatComposer(
          onSend: (text) async {
            sent.add(text);
            return true;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Hallo');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(sent, ['Hallo']);
    expect(fieldText(tester), '');
  });

  testWidgets('Numpad-Enter sendet ebenfalls', (tester) async {
    final sent = <String>[];
    await tester.pumpWidget(
      wrap(
        DesignChatComposer(
          onSend: (text) async {
            sent.add(text);
            return true;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Hallo');
    await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
    await tester.pumpAndSettle();

    expect(sent, ['Hallo']);
  });

  testWidgets('Shift+Enter fügt einen Zeilenumbruch ein und sendet nicht', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      wrap(
        DesignChatComposer(
          onSend: (_) async {
            calls++;
            return true;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Zeile');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();

    expect(calls, 0);
    expect(fieldText(tester), 'Zeile\n');
  });

  testWidgets('Enter sendet nicht während IME-Komposition', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      wrap(
        DesignChatComposer(
          onSend: (_) async {
            calls++;
            return true;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Hallo');
    final controller = tester
        .widget<TextField>(find.byType(TextField))
        .controller!;
    controller.value = const TextEditingValue(
      text: 'Hallo',
      selection: TextSelection.collapsed(offset: 5),
      composing: TextRange(start: 0, end: 5),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(calls, 0);
    expect(controller.text, 'Hallo');
  });

  testWidgets('Senden-Aktion der Tastatur sendet und hält den Fokus', (
    tester,
  ) async {
    final sent = <String>[];
    await tester.pumpWidget(
      wrap(
        DesignChatComposer(
          onSend: (text) async {
            sent.add(text);
            return true;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Hallo');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    expect(sent, ['Hallo']);
    expect(fieldText(tester), '');
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );
  });

  testWidgets('einzeiliger Text ist vertikal zentriert', (tester) async {
    await tester.pumpWidget(
      wrap(DesignChatComposer(onSend: (_) async => true)),
    );
    await tester.enterText(find.byType(TextField), 'Hallo');
    await tester.pump();

    final textCenter = tester.getCenter(find.byType(TextField)).dy;
    final sendCenter = tester.getCenter(find.byIcon(Icons.send_rounded)).dy;
    expect(textCenter, closeTo(sendCenter, 0.01));
  });

  testWidgets('mehrzeiliger Text wächst ohne Zentrierung', (tester) async {
    await tester.pumpWidget(
      wrap(DesignChatComposer(onSend: (_) async => true)),
    );
    await tester.enterText(
      find.byType(TextField),
      List.filled(120, 'Wort').join(' '),
    );
    await tester.pump();

    final field = find.byType(TextField);
    expect(tester.getSize(field).height, greaterThan(44));
    expect(
      tester.getTopLeft(field).dy,
      lessThan(tester.getTopLeft(find.byIcon(Icons.send_rounded)).dy),
    );
  });
}
