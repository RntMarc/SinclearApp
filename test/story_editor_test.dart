import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/core/config/notification_config.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/features/notifications/models/notification_item.dart';
import 'package:sinclear_beyond/features/stories/models/stories_models.dart';
import 'package:sinclear_beyond/features/stories/models/story_editor_models.dart';
import 'package:sinclear_beyond/features/stories/screens/story_composer_screen.dart';
import 'package:sinclear_beyond/features/stories/screens/story_editor_screen.dart';
import 'package:sinclear_beyond/features/stories/services/story_canvas_exporter.dart';
import 'package:sinclear_beyond/features/stories/services/story_image_filters.dart';

final Uint8List _samplePngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFklEQVR4nGNgYGhIYWhgYEhpSElpAAAT3gOR5XXs+wAAAABJRU5ErkJggg==',
);

Widget _testHost(
  Widget child, {
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) {
  return DesignScope(
    variant: ValueNotifier(DesignVariant.materiaPop),
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: child,
      ),
    ),
  );
}

void main() {
  group('StoryEditHistory & StoryEditState', () {
    test('supports push, undo, redo and gesture checkpointing', () {
      final history = StoryEditHistory();
      expect(history.canUndo, isFalse);
      expect(history.canRedo, isFalse);

      final withFilter = history.current.copyWith(filterId: 'warm');
      history.push(withFilter);
      expect(history.canUndo, isTrue);
      expect(history.current.filterId, 'warm');

      // Kontinuierliche Geste: 1 Checkpoint + mehrere replaceCurrent-Schritte
      history.checkpoint();
      history.replaceCurrent(history.current.copyWith(filterIntensity: 0.6));
      history.replaceCurrent(history.current.copyWith(filterIntensity: 0.35));
      expect(history.current.filterIntensity, closeTo(0.35, 1e-6));

      history.undo();
      expect(history.current.filterIntensity, closeTo(1.0, 1e-6));
      expect(history.canRedo, isTrue);

      history.undo();
      expect(history.current.filterId, 'original');

      history.redo();
      expect(history.current.filterId, 'warm');
    });

    test('Snapchat bar locks x to center and rotation to zero', () {
      const bar = StoryTextLayer(
        id: 't1',
        x: 0.5,
        y: 0.6,
        text: 'Hallo Welt',
        color: Color(0xFFFFFFFF),
        styleMode: StoryTextStyleMode.snapchatBar,
      );
      final moved = bar.copyWithTransform(x: 0.2, y: 0.75, rotation: 0.9);
      expect(moved.isFullWidthBar, isTrue);
      expect(moved.canRotate, isFalse);
      expect(moved.x, 0.5);
      expect(moved.y, 0.75);
      expect(moved.rotation, 0.0);
    });

    test('clampLayersIntoSafeBounds pulls edge layers into safe area', () {
      const state = StoryEditState(
        layers: [StoryEmojiLayer(id: 'e1', x: 0.04, y: 0.96, emoji: '🔥')],
      );
      final clamped = state.clampLayersIntoSafeBounds();
      final layer = clamped.layers.single;
      expect(layer.x, closeTo(0.1, 1e-6));
      expect(layer.y, closeTo(0.9, 1e-6));
    });
  });

  group('StoryImageFilters', () {
    test('interpolates smoothly between identity and target preset', () {
      final warm = storyFilterById('warm');
      final zero = interpolateColorMatrix(warm.matrix, 0.0);
      final half = interpolateColorMatrix(warm.matrix, 0.5);
      final full = interpolateColorMatrix(warm.matrix, 1.0);

      expect(zero, kIdentityColorMatrix);
      expect(full, warm.matrix);
      expect(half[0], closeTo(1.05, 1e-6));
      expect(buildStoryColorFilter('original', 1.0), isNull);
      expect(buildStoryColorFilter('warm', 0.0), isNull);
      expect(buildStoryColorFilter('warm', 0.8), isNotNull);
    });
  });

  group('Hit-testing & StoryOverlay routes', () {
    test('hitTestStoryOverlay respects rotation and bounds', () {
      const overlay = StoryOverlay(
        id: 'ov1',
        type: StoryOverlayType.mention,
        targetId: 'u-2',
        label: 'Lisa',
        x: 0.5,
        y: 0.5,
        width: 0.4,
        height: 0.1,
        rotation: math.pi / 2,
      );
      const stage = Size(400, 400);

      // Um 90° gedreht: Ausdehnung ist nun vertikal (Höhe 160, Breite 40 -> min 44)
      expect(
        hitTestStoryOverlay(
          overlay: overlay,
          stageSize: stage,
          localPoint: const Offset(200, 270),
        ),
        isTrue,
      );
      expect(
        hitTestStoryOverlay(
          overlay: overlay,
          stageSize: stage,
          localPoint: const Offset(270, 200),
        ),
        isFalse,
      );
    });

    test('StoryOverlay resolves German routes and unavailable fallback', () {
      const mention = StoryOverlay(
        id: '1',
        type: StoryOverlayType.mention,
        targetId: 'u-9',
        label: 'Lisa',
        x: 0.5,
        y: 0.5,
        width: 0.2,
        height: 0.08,
      );
      expect(mention.route, '/kontakte/u-9');
      expect(mention.actionLabel, '@Lisa · Profil öffnen');

      const post = StoryOverlay(
        id: '2',
        type: StoryOverlayType.forumPost,
        targetId: 'p-3',
        parentId: 'f-1',
        label: 'Sommerfest',
        x: 0.5,
        y: 0.5,
        width: 0.4,
        height: 0.12,
      );
      expect(post.route, '/forum/f-1/beitrag/p-3');

      const place = StoryOverlay(
        id: '3',
        type: StoryOverlayType.explorePlace,
        targetId: 'pl-7',
        label: 'Eisdiele',
        x: 0.5,
        y: 0.5,
        width: 0.4,
        height: 0.12,
      );
      expect(place.route, '/entdecken/pl-7');

      const deletedRecipe = StoryOverlay(
        id: '4',
        type: StoryOverlayType.recipe,
        targetId: 'r-5',
        label: 'Kuchen',
        x: 0.5,
        y: 0.5,
        width: 0.4,
        height: 0.12,
        available: false,
      );
      expect(deletedRecipe.route, isNull);
      expect(deletedRecipe.actionLabel, 'Inhalt nicht mehr verfügbar');
    });

    test('story_mention is configured in NotificationTypeLabel', () {
      const data = [
        NotificationRelation(
          relation: 'story_author',
          object: 'User',
          identifier: 'u-1',
        ),
        NotificationRelation(
          relation: 'story',
          object: 'Story',
          identifier: 's-42',
        ),
        NotificationRelation(
          relation: 'mentioned_user',
          object: 'User',
          identifier: 'u-2',
        ),
      ];
      expect(
        NotificationTypeLabel.route('story_mention', data),
        '/stories/s-42',
      );
      expect(
        NotificationTypeLabel.title('story_mention'),
        'Du wurdest in einer Story erwähnt',
      );
      expect(NotificationTypeLabel.category('story_mention'), 'Stories');
      expect(NotificationTypeLabel.customDataKey('story_mention'), 'userIds');
    });
  });

  group('StoryCanvasExporter & Editor UI', () {
    testWidgets(
      'exports flattened PNG bytes and normalized interactive overlays',
      (tester) async {
        const state = StoryEditState(
          filterId: 'vivid',
          filterIntensity: 0.85,
          strokes: [
            StoryDrawStroke(
              mode: StoryBrushMode.pen,
              color: Color(0xFFFF3B5C),
              strokeWidthNormalized: 0.03,
              points: [Offset(0.1, 0.1), Offset(0.4, 0.3), Offset(0.7, 0.2)],
            ),
          ],
          layers: [
            StoryTextLayer(
              id: 'txt1',
              x: 0.5,
              y: 0.2,
              text: 'Abendstimmung',
              color: Color(0xFFFFFFFF),
            ),
            StorySpecialStickerLayer(
              id: 'clk1',
              x: 0.5,
              y: 0.4,
              kind: StorySpecialStickerKind.clock,
              iconEmoji: '🕒',
              primaryText: '20:15',
            ),
            StoryInteractiveLayer(
              id: 'men1',
              x: 0.5,
              y: 0.72,
              overlayType: StoryOverlayType.mention,
              targetId: 'user-77',
              title: '@Max',
            ),
          ],
        );

        final exported = await StoryCanvasExporter.export(
          baseBytes: _samplePngBytes,
          state: state,
        );

        expect(exported.imageBytes, isNotEmpty);
        // PNG Magic Header
        expect(exported.imageBytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
        expect(exported.overlays.length, 1);
        expect(exported.overlays.single.type, StoryOverlayType.mention);
        expect(exported.overlays.single.targetId, 'user-77');
        expect(exported.overlays.single.x, closeTo(0.5, 1e-3));
        expect(exported.overlays.single.y, closeTo(0.72, 1e-3));
        expect(exported.overlays.single.width, greaterThan(0.05));
        expect(exported.overlays.single.height, greaterThan(0.03));
      },
    );

    testWidgets(
      'StoryComposerScreen and StoryEditorScreen render without overflow on '
      'narrow 320 px viewport with 2.0x text scaling',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _testHost(
            StoryComposerScreen(
              initialBytes: _samplePngBytes,
              sourcePath: '/tmp/story.png',
            ),
            size: const Size(320, 640),
            textScale: 2.0,
          ),
        );
        await tester.pump();
        expect(find.text('Bearbeiten'), findsOneWidget);
        expect(find.text('Veröffentlichen'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          _testHost(
            StoryEditorScreen(
              initialDocument: StoryEditDocument(
                baseBytes: _samplePngBytes,
                baseSourcePath: '/tmp/story.png',
              ),
            ),
            size: const Size(320, 640),
            textScale: 2.0,
          ),
        );
        await tester.pump();
        expect(find.text('Text'), findsOneWidget);
        expect(find.text('Sticker'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
