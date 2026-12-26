import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/features/stories/widgets/story_pinch_zoom.dart';

void main() {
  const childKey = Key('pinch-child');

  Widget wrap({VoidCallback? onDismissDrag, bool disableAnimations = false}) {
    return DesignScope(
      variant: ValueNotifier(DesignVariant.materiaPop),
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: disableAnimations),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragEnd: (_) => onDismissDrag?.call(),
            child: StoryPinchZoom(
              overlay: const SizedBox.expand(),
              child: Container(key: childKey, color: const Color(0xFF000000)),
            ),
          ),
        ),
      ),
    );
  }

  /// Scale factor of the [Transform] that [StoryPinchZoom] applies.
  double zoomScale(WidgetTester tester) {
    final transform = tester.widget<Transform>(
      find
          .ancestor(of: find.byKey(childKey), matching: find.byType(Transform))
          .first,
    );
    return transform.transform.getMaxScaleOnAxis();
  }

  testWidgets('zwei Finger zoomen, der erste losgelassene Finger resettet', (
    tester,
  ) async {
    await tester.pumpWidget(wrap());
    final center = tester.getCenter(find.byKey(childKey));
    expect(zoomScale(tester), 1);

    final left = await tester.startGesture(
      center - const Offset(50, 0),
      pointer: 1,
    );
    final right = await tester.startGesture(
      center + const Offset(50, 0),
      pointer: 2,
    );
    await tester.pump();

    await left.moveBy(const Offset(-50, 0));
    await right.moveBy(const Offset(50, 0));
    await tester.pump();
    expect(zoomScale(tester), closeTo(2, 0.01));

    await left.up();
    await tester.pumpAndSettle();
    expect(zoomScale(tester), 1);

    await right.up();
    await tester.pumpAndSettle();
  });

  testWidgets('ein Finger zoomt nicht und bedient weiter den Dismiss-Drag', (
    tester,
  ) async {
    var dismissed = false;
    await tester.pumpWidget(wrap(onDismissDrag: () => dismissed = true));

    await tester.drag(find.byKey(childKey), const Offset(0, 160));
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
    expect(zoomScale(tester), 1);
  });
}
