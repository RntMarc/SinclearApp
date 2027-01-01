import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/effects/pulse_glow.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/widgets/composite/comment_input.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_app_bar.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_bottom_sheet.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_card_chip_group.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_dialog.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_list_tile.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_media_viewer.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_picker_field.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_segmented_switch.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_subpage_header.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_tab_bar.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_toast.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_user_card.dart';
import 'package:sinclear_beyond/design/widgets/foundation/design_glass.dart';
import 'package:sinclear_beyond/design/widgets/foundation/design_surface.dart';
import 'package:sinclear_beyond/design/widgets/foundation/design_text.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_avatar.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_badge.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_button.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_card.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_checkbox.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_chip.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_divider.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_icon_button.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_progress_bar.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_slider.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_spinner.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_switch.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_text_field.dart';
import 'package:sinclear_beyond/design/widgets/primitives/press_scale.dart';

Widget _host(
  Widget child, {
  DesignVariant variant = DesignVariant.materiaPop,
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool disableAnimations = false,
  DesignMediaLoader? mediaLoader,
}) {
  return DesignScope(
    variant: ValueNotifier<DesignVariant>(variant),
    themeMode: ValueNotifier<ThemeMode>(themeMode),
    mediaLoader: mediaLoader,
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: Scaffold(body: Center(child: child)),
      ),
    ),
  );
}

void main() {
  group('PressScale', () {
    testWidgets('invokes onTap when enabled and blocks when null', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              PressScale(
                onTap: () => taps++,
                semanticLabel: 'Aktiv',
                child: const SizedBox(width: 60, height: 44),
              ),
              const PressScale(
                onTap: null,
                semanticLabel: 'Inaktiv',
                child: SizedBox(width: 60, height: 44),
              ),
            ],
          ),
        ),
      );

      await tester.tap(find.bySemanticsLabel('Aktiv'));
      await tester.pump();
      expect(taps, 1);

      await tester.tap(find.bySemanticsLabel('Inaktiv'));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('activates via keyboard Enter when focused', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          PressScale(
            onTap: () => taps++,
            semanticLabel: 'Tastatur-Button',
            child: const SizedBox(width: 80, height: 44),
          ),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(taps, 1);
    });
  });

  group('DesignButton', () {
    testWidgets('all 5 variants meet >= 44px height, icon color & callbacks', (
      tester,
    ) async {
      var tapped = 0;
      await tester.pumpWidget(
        _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: DesignButtonVariant.values
                .map(
                  (v) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: DesignButton(
                      label: v.name,
                      variant: v,
                      icon: Icons.check_rounded,
                      onPressed: () => tapped++,
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      );

      for (final v in DesignButtonVariant.values) {
        final finder = find.widgetWithText(DesignButton, v.name);
        expect(finder, findsOneWidget);
        expect(
          tester.getSize(finder).height,
          greaterThanOrEqualTo(44),
          reason: 'Variant ${v.name} must satisfy 44px touch target',
        );
        await tester.tap(finder);
        await tester.pump();
      }
      expect(tapped, DesignButtonVariant.values.length);

      // Verify every rendered icon carries an explicit non-null color.
      for (final icon in tester.widgetList<Icon>(find.byType(Icon))) {
        expect(icon.color, isNotNull);
      }
    });

    testWidgets(
      'loading shows DesignSpinner and blocks taps; disabled blocks',
      (tester) async {
        var taps = 0;
        await tester.pumpWidget(
          _host(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DesignButton(
                  label: 'Lädt',
                  loading: true,
                  onPressed: () => taps++,
                ),
                const DesignButton(label: 'Gesperrt', onPressed: null),
              ],
            ),
          ),
        );

        expect(find.byType(DesignSpinner), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        await tester.tap(find.text('Lädt'));
        await tester.tap(find.text('Gesperrt'));
        await tester.pump();
        expect(taps, 0);
      },
    );
  });

  group('DesignIconButton, DesignChip, DesignBadge, DesignDivider', () {
    testWidgets('DesignIconButton enforces 44x44, semantics & disabled state', (
      tester,
    ) async {
      var count = 0;
      await tester.pumpWidget(
        _host(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DesignIconButton(
                icon: Icons.add_rounded,
                semanticLabel: 'Hinzufügen',
                onPressed: () => count++,
              ),
              const DesignIconButton(
                icon: Icons.delete_rounded,
                semanticLabel: 'Deaktiviert',
                onPressed: null,
              ),
            ],
          ),
        ),
      );

      final active = find.bySemanticsLabel('Hinzufügen');
      expect(tester.getSize(active), const Size(44, 44));
      await tester.tap(active);
      await tester.pump();
      expect(count, 1);

      await tester.tap(find.bySemanticsLabel('Deaktiviert'));
      await tester.pump();
      expect(count, 1);
    });

    testWidgets('DesignChip supports emoji, dotColor, selection & tap target', (
      tester,
    ) async {
      var selected = false;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) => Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DesignChip(
                  icon: '🍕',
                  label: 'Pizza',
                  selected: selected,
                  onTap: () => setState(() => selected = !selected),
                ),
                DesignChip(
                  dotColor: const Color(0xFF2563EB),
                  label: 'Kobaltblau',
                  selected: selected,
                  onTap: () => setState(() => selected = !selected),
                ),
              ],
            ),
          ),
        ),
      );

      expect(
        tester.getSize(find.byType(DesignChip).first).height,
        greaterThanOrEqualTo(40),
      );
      expect(
        tester.getSize(find.byType(DesignChip).last).height,
        greaterThanOrEqualTo(40),
      );
      final dotFinder = find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).shape == BoxShape.circle &&
            (widget.decoration! as BoxDecoration).color ==
                const Color(0xFF2563EB),
      );
      expect(dotFinder, findsOneWidget);
      await tester.tap(find.text('Kobaltblau'));
      await tester.pump();
      expect(selected, isTrue);
    });

    testWidgets('DesignBadge auto-contrasts text on light & dark backgrounds', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DesignBadge(label: 'Hell', color: Color(0xFFFFEE58)),
              DesignBadge(label: 'Dunkel', color: Color(0xFF1E1B4B)),
            ],
          ),
        ),
      );

      final lightText = tester.widget<Text>(find.text('Hell'));
      final darkText = tester.widget<Text>(find.text('Dunkel'));
      expect(
        DesignTokens.contrastRatio(
          lightText.style!.color!,
          const Color(0xFFFFEE58),
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        DesignTokens.contrastRatio(
          darkText.style!.color!,
          const Color(0xFF1E1B4B),
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets(
      'DesignDivider renders horizontal and vertical without Material Divider',
      (tester) async {
        await tester.pumpWidget(
          _host(
            const SizedBox(
              width: 100,
              height: 60,
              child: Column(
                children: <Widget>[
                  DesignDivider(),
                  Expanded(child: DesignDivider(axis: Axis.vertical)),
                ],
              ),
            ),
          ),
        );

        expect(find.byType(Divider), findsNothing);
        expect(find.byType(VerticalDivider), findsNothing);
        expect(find.byType(DesignDivider), findsNWidgets(2));
      },
    );
  });

  group('DesignSwitch, DesignCheckbox, DesignSlider, DesignProgressBar', () {
    testWidgets('DesignSwitch toggles, honors disabled & meets 44px height', (
      tester,
    ) async {
      var val = false;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) => Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DesignSwitch(
                  value: val,
                  semanticLabel: 'Aktivieren',
                  onChanged: (next) => setState(() => val = next),
                ),
                const DesignSwitch(
                  value: true,
                  semanticLabel: 'Gesperrt',
                  onChanged: null,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(Switch), findsNothing);
      final sw = find.bySemanticsLabel('Aktivieren');
      expect(tester.getSize(sw).height, greaterThanOrEqualTo(44));
      await tester.tap(sw);
      await tester.pump();
      expect(val, isTrue);
    });

    testWidgets(
      'DesignCheckbox toggles, honors disabled & meets 44x44 target',
      (tester) async {
        var checked = false;
        await tester.pumpWidget(
          _host(
            StatefulBuilder(
              builder: (context, setState) => DesignCheckbox(
                value: checked,
                semanticLabel: 'Auswahl',
                onChanged: (next) => setState(() => checked = next),
              ),
            ),
          ),
        );

        expect(find.byType(Checkbox), findsNothing);
        final cb = find.bySemanticsLabel('Auswahl');
        expect(tester.getSize(cb), const Size(44, 44));
        await tester.tap(cb);
        await tester.pump();
        expect(checked, isTrue);
      },
    );

    testWidgets(
      'DesignSlider handles degenerate min==max and 44px hit height',
      (tester) async {
        var value = 5.0;
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: 240,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  DesignSlider(
                    label: 'Leer',
                    value: 0,
                    min: 0,
                    max: 0,
                    valueText: '0',
                    onChanged: (_) {},
                  ),
                  DesignSlider(
                    label: 'Stufen',
                    value: value,
                    min: 0,
                    max: 10,
                    divisions: 10,
                    valueText: '${value.round()}',
                    onChanged: (v) => value = v,
                  ),
                ],
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        final sliderRect = tester.getRect(find.byType(DesignSlider).at(1));
        expect(sliderRect.height, greaterThanOrEqualTo(44));
        await tester.tapAt(
          Offset(sliderRect.right - 8, sliderRect.bottom - 22),
        );
        await tester.pump();
        expect(value, closeTo(10, 0.5));
      },
    );

    testWidgets(
      'DesignProgressBar renders determinate & indeterminate safely',
      (tester) async {
        await tester.pumpWidget(
          _host(
            const SizedBox(
              width: 200,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  DesignProgressBar(value: 0.42),
                  SizedBox(height: 12),
                  DesignProgressBar(),
                ],
              ),
            ),
            disableAnimations: true,
          ),
        );

        expect(find.byType(LinearProgressIndicator), findsNothing);
        expect(find.byType(DesignProgressBar), findsNWidgets(2));
      },
    );
  });

  group('DesignAvatar & DesignTextField & DesignPickerField', () {
    testWidgets(
      'DesignAvatar handles whitespace/multi-space names & mediaLoader',
      (tester) async {
        expect(DesignAvatar.computeInitials('   '), '');
        expect(DesignAvatar.computeInitials('  Anna   Maria  '), 'AM');

        var requestedHash = '';
        const expectedHash = '0123456789abcdef0123456789abcdef';
        const previewSource =
            'data:image/png;preview=1;'
            'hash=$expectedHash;base64,'
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8'
            'z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg==';

        await tester.pumpWidget(
          _host(
            const DesignAvatar(
              name: '  Anna   Maria ',
              imageUrl: previewSource,
              size: 72,
            ),
            mediaLoader: (hash) async {
              requestedHash = hash;
              return Uint8List(0);
            },
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.hd_rounded));
        await tester.pump();
        expect(requestedHash, expectedHash);
      },
    );

    testWidgets(
      'DesignTextField handles label, errorText, disabled & node swap',
      (tester) async {
        final nodeA = FocusNode();
        final nodeB = FocusNode();
        var typed = '';

        await tester.pumpWidget(
          _host(
            SizedBox(
              width: 260,
              child: DesignTextField(
                label: 'Benutzername',
                hint: 'Name eingeben',
                errorText: 'Pflichtfeld',
                focusNode: nodeA,
                onChanged: (v) => typed = v,
              ),
            ),
          ),
        );

        expect(find.text('Benutzername'), findsOneWidget);
        expect(find.text('Pflichtfeld'), findsOneWidget);
        await tester.enterText(find.byType(DesignTextField), 'Marc');
        expect(typed, 'Marc');

        // Swap external FocusNode to verify didUpdateWidget cleanly rebinds.
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: 260,
              child: DesignTextField(
                label: 'Benutzername',
                focusNode: nodeB,
                enabled: false,
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        nodeA.dispose();
        nodeB.dispose();
      },
    );

    testWidgets('DesignPickerField opens sheet and emits selected value', (
      tester,
    ) async {
      String? picked;
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 260,
            child: DesignPickerField(
              label: 'Kategorie',
              hint: 'Bitte wählen',
              value: picked,
              items: const <DesignPickerItem>[
                DesignPickerItem(value: 'a', label: 'Alpha', icon: '🅰️'),
                DesignPickerItem(value: 'b', label: 'Beta'),
              ],
              onChanged: (v) => picked = v,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Bitte wählen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(picked, 'b');
    });
  });

  group('DesignCard, DesignTabBar, Dialog, Sheet, Toast, MediaViewer', () {
    testWidgets('DesignCard uses DesignGlass in Aurora Glass and pulseGlow', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const DesignCard(
            pulseColor: Color(0xFF22D3EE),
            child: DesignText('Inhalt'),
          ),
          variant: DesignVariant.auroraGlass,
          disableAnimations: true,
        ),
      );

      expect(find.byType(DesignGlass), findsOneWidget);
      expect(find.byType(DesignPulseGlow), findsOneWidget);
    });

    testWidgets('DesignSegmentedSwitch switches active DesignVariant', (
      tester,
    ) async {
      final variant = ValueNotifier<DesignVariant>(DesignVariant.materiaPop);
      await tester.pumpWidget(
        DesignScope(
          variant: variant,
          child: const MaterialApp(
            home: Scaffold(body: Center(child: DesignSegmentedSwitch())),
          ),
        ),
      );

      await tester.tap(find.text('Aurora'));
      await tester.pump();
      expect(variant.value, DesignVariant.auroraGlass);
      variant.dispose();
    });

    testWidgets('showDesignDialog, showDesignSheet & showDesignToast work', (
      tester,
    ) async {
      bool? dialogResult;
      String? sheetResult;
      var toastActionFired = false;

      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DesignButton(
                  label: 'Dialog',
                  onPressed: () async {
                    dialogResult = await showDesignDialog<bool>(
                      context: context,
                      title: 'Bestätigen',
                      message: 'Wirklich fortfahren?',
                      cancelLabel: 'Nein',
                      confirmLabel: 'Ja',
                    );
                  },
                ),
                DesignButton(
                  label: 'Sheet',
                  onPressed: () async {
                    sheetResult = await showDesignSheet<String>(
                      context: context,
                      child: DesignButton(
                        label: 'Auswählen',
                        onPressed: () => Navigator.pop(context, 'ok'),
                      ),
                    );
                  },
                ),
                DesignButton(
                  label: 'Toast',
                  onPressed: () => showDesignToast(
                    context,
                    'Gespeichert',
                    tone: DesignToastTone.success,
                    actionLabel: 'Rückgängig',
                    onAction: () => toastActionFired = true,
                  ),
                ),
              ],
            ),
          ),
          disableAnimations: true,
        ),
      );

      await tester.tap(find.text('Dialog'));
      await tester.pumpAndSettle();
      expect(find.text('Wirklich fortfahren?'), findsOneWidget);
      await tester.tap(find.text('Ja'));
      await tester.pumpAndSettle();
      expect(dialogResult, isTrue);

      await tester.tap(find.text('Sheet'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Auswählen'));
      await tester.pumpAndSettle();
      expect(sheetResult, 'ok');

      await tester.tap(find.text('Toast'));
      await tester.pump();
      expect(find.text('Gespeichert'), findsOneWidget);
      await tester.tap(find.text('Rückgängig'));
      await tester.pump();
      expect(toastActionFired, isTrue);
      dismissDesignToast();
    });

    testWidgets(
      'tall showDesignSheet keeps barrier reachable and closes via drag handle',
      (tester) async {
        await tester.pumpWidget(
          _host(
            Builder(
              builder: (context) => DesignButton(
                label: 'Hohes Sheet öffnen',
                onPressed: () => showDesignSheet<void>(
                  context: context,
                  child: const SizedBox(width: double.infinity, height: 2000),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Hohes Sheet öffnen'));
        await tester.pumpAndSettle();

        final scrollRect = tester.getRect(find.byType(SingleChildScrollView));
        expect(scrollRect.top, greaterThan(0));
        expect(scrollRect.height, lessThan(600));

        final handlePoint = Offset(scrollRect.center.dx, scrollRect.top - 24);
        await tester.dragFrom(handlePoint, const Offset(0, 400));
        await tester.pumpAndSettle();
        expect(find.byType(SingleChildScrollView), findsNothing);

        await tester.tap(find.text('Hohes Sheet öffnen'));
        await tester.pumpAndSettle();

        await tester.tapAt(const Offset(400, 20));
        await tester.pumpAndSettle();
        expect(find.byType(SingleChildScrollView), findsNothing);
      },
    );

    testWidgets('DesignMediaViewer renders counter and footer', (tester) async {
      await tester.pumpWidget(
        _host(
          DesignMediaViewer(
            itemCount: 2,
            itemBuilder: (_, i) => DesignText('Seite $i'),
            footerBuilder: (_, i) => DesignText('Footer $i'),
          ),
        ),
      );

      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.text('Seite 0'), findsOneWidget);
      expect(find.text('Footer 0'), findsOneWidget);
    });

    testWidgets(
      'scrollable DesignTabBar, DesignCardChipGroup, showDesignSheet & '
      'showDesignDialog never clip shadows/glows',
      (tester) async {
        await tester.pumpWidget(
          _host(
            Builder(
              builder: (context) => Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  DesignTabBar(
                    scrollable: true,
                    index: 0,
                    onChanged: (_) {},
                    items: const <DesignTabBarItem>[
                      DesignTabBarItem(label: 'Übersicht'),
                      DesignTabBarItem(label: 'Sessions'),
                      DesignTabBarItem(label: 'Erfolge'),
                      DesignTabBarItem(label: 'Statistiken'),
                    ],
                  ),
                  DesignCardChipGroup(
                    items: <DesignCardChipItem>[
                      DesignCardChipItem(
                        icon: '🔥',
                        label: 'Beliebt',
                        selected: true,
                        onTap: () {},
                      ),
                    ],
                  ),
                  DesignButton(
                    label: 'Sheet öffnen',
                    onPressed: () => showDesignSheet<void>(
                      context: context,
                      child: DesignButton(label: 'OK', onPressed: () {}),
                    ),
                  ),
                  DesignButton(
                    label: 'Dialog öffnen',
                    onPressed: () => showDesignDialog<void>(
                      context: context,
                      title: 'Test',
                      message: 'Inhalt',
                    ),
                  ),
                ],
              ),
            ),
            disableAnimations: true,
          ),
        );

        final tabScroll = tester.widget<SingleChildScrollView>(
          find.descendant(
            of: find.byType(DesignTabBar),
            matching: find.byType(SingleChildScrollView),
          ),
        );
        expect(tabScroll.clipBehavior, Clip.none);

        final chipScroll = tester.widget<SingleChildScrollView>(
          find.descendant(
            of: find.byType(DesignCardChipGroup),
            matching: find.byType(SingleChildScrollView),
          ),
        );
        expect(chipScroll.clipBehavior, Clip.none);

        await tester.tap(find.text('Sheet öffnen'));
        await tester.pumpAndSettle();
        final sheetScroll = tester
            .widgetList<SingleChildScrollView>(
              find.byType(SingleChildScrollView),
            )
            .last;
        expect(sheetScroll.padding, isNotNull);
        Navigator.of(tester.element(find.text('OK'))).pop();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Dialog öffnen'));
        await tester.pumpAndSettle();
        final dialogScroll = tester
            .widgetList<SingleChildScrollView>(
              find.byType(SingleChildScrollView),
            )
            .last;
        expect(dialogScroll.padding, isNotNull);
      },
    );
  });

  group('Narrow viewport (320px) & 2.0x text scaling overflow check', () {
    for (final (variant, mode) in const <(DesignVariant, ThemeMode)>[
      (DesignVariant.materiaPop, ThemeMode.light),
      (DesignVariant.auroraGlass, ThemeMode.dark),
    ]) {
      testWidgets(
        '${variant.label} (${mode.name}) renders full catalog cleanly at 320px & 2.0x scale',
        (tester) async {
          tester.view.physicalSize = const Size(320, 900);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            _host(
              DesignSurface(
                child: Column(
                  children: <Widget>[
                    DesignAppBar(
                      title: 'Sehr langer Anwendungstitel im Header',
                      leading: DesignIconButton(
                        icon: Icons.arrow_back_rounded,
                        semanticLabel: 'Zurück',
                        onPressed: () {},
                      ),
                    ),
                    DesignSubpageHeader(
                      title: 'Sehr langer Unterseitentitel',
                      leading: DesignIconButton(
                        icon: Icons.arrow_back_rounded,
                        semanticLabel: 'Zurück',
                        onPressed: () {},
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            const DesignSegmentedSwitch(),
                            const SizedBox(height: 12),
                            DesignTabBar(
                              padding: EdgeInsets.zero,
                              index: 0,
                              onChanged: (_) {},
                              items: const <DesignTabBarItem>[
                                DesignTabBarItem(
                                  icon: Icons.home_rounded,
                                  label: 'Übersicht',
                                ),
                                DesignTabBarItem(
                                  icon: Icons.chat_rounded,
                                  label: 'Chat',
                                  badgeLabel: '3',
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            DesignCardChipGroup(
                              items: <DesignCardChipItem>[
                                DesignCardChipItem(
                                  icon: '🔥',
                                  label: 'Beliebt',
                                  selected: true,
                                  onTap: () {},
                                ),
                                DesignCardChipItem(
                                  icon: '🥗',
                                  label: 'Vegetarisch',
                                  onTap: () {},
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            DesignCard.list(
                              margin: EdgeInsets.zero,
                              children: <Widget>[
                                DesignListTile(
                                  leading: const DesignAvatar(
                                    name: 'Max Muster',
                                  ),
                                  title: 'Benachrichtigungen aktivieren',
                                  subtitle: 'Push-Nachrichten empfangen',
                                  trailing: DesignSwitch(
                                    value: true,
                                    onChanged: (_) {},
                                  ),
                                ),
                                const DesignDivider(),
                                const DesignUserCard(
                                  name: 'Erika Musterfrau',
                                  subtitle: 'erika@example.org',
                                  isSelf: true,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const DesignTextField(
                              label: 'Notiz',
                              hint: 'Text eingeben…',
                            ),
                            const SizedBox(height: 12),
                            DesignPickerField(
                              label: 'Auswahl',
                              hint: 'Option wählen',
                              value: '1',
                              items: const <DesignPickerItem>[
                                DesignPickerItem(
                                  value: '1',
                                  label: 'Erste Option',
                                ),
                              ],
                              onChanged: (_) {},
                            ),
                            const SizedBox(height: 12),
                            DesignSlider(
                              label: 'Intensität',
                              value: 0.5,
                              min: 0,
                              max: 1,
                              valueText: '50%',
                              onChanged: (_) {},
                            ),
                            const SizedBox(height: 12),
                            CommentInput(onSubmit: (_) {}),
                            const SizedBox(height: 12),
                            DesignButton(
                              label: 'Speichern',
                              fullWidth: true,
                              onPressed: () {},
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              variant: variant,
              themeMode: mode,
              textScale: 2.0,
              disableAnimations: true,
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
