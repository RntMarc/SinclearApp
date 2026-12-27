import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/stories/models/stories_models.dart';
import 'package:sinclear_beyond/features/stories/screens/story_composer_screen.dart';
import 'package:sinclear_beyond/features/stories/screens/story_viewer_screen.dart';
import 'package:sinclear_beyond/features/stories/services/stories_service.dart';

const String _pixelBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

class _FakeApi extends ApiClient {
  _FakeApi() : super(baseUrl: 'http://localhost');

  final List<String> viewedPaths = [];

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? queryParams,
    String? token,
  }) async {
    if (path.endsWith('/reactions')) {
      return {'data': <Map<String, dynamic>>[]};
    }
    if (path.endsWith('/viewers')) {
      return {'data': <Map<String, dynamic>>[]};
    }
    if (path.startsWith('/stories/')) {
      final id = path.split('/')[2];
      return {
        'data': {
          'id': id,
          'userId': 'u1',
          'user': {'id': 'u1', 'displayName': 'Alice', 'avatar': null},
          'image': _pixelBase64,
          'caption': null,
          'createdAt': '2026-08-15 10:00:00',
          'expiresAt': '2099-08-22 10:00:00',
          'viewed': true,
          'viewCount': 4,
        },
      };
    }
    return {'data': <Map<String, dynamic>>[]};
  }

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    if (path.endsWith('/view')) viewedPaths.add(path);
    return {};
  }
}

class _FakeAuth extends AuthService {
  _FakeAuth(ApiClient api) : super(api: api, storage: TokenStorage());

  @override
  Future<String> getAccessToken() async => 'token';
}

Story _story(
  String id,
  String caption,
  String createdAt, {
  bool viewed = false,
  String image = _pixelBase64,
}) => Story(
  id: id,
  image: image,
  caption: caption,
  createdAt: createdAt,
  expiresAt: '2099-08-22 10:00:00',
  viewed: viewed,
);

Widget _host(
  Widget child, {
  Size size = const Size(400, 800),
  double textScale = 1.0,
  bool disableAnimations = false,
  DesignMediaLoader? mediaLoader,
}) {
  return DesignScope(
    variant: ValueNotifier(DesignVariant.materiaPop),
    mediaLoader: mediaLoader,
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: child,
      ),
    ),
  );
}

void main() {
  testWidgets(
    'startet bei ältester ungelesener Story, erlaubt Rückwärtsblättern, '
    'wechselt zur nächsten ungelesenen Person und schließt vor gelesener Gruppe',
    (tester) async {
      final api = _FakeApi();
      final service = StoriesService(api: api, auth: _FakeAuth(api));
      await service.markViewed('a1');
      await service.markViewed('b1');
      await service.markViewed('c1');

      final groups = [
        StoryFeedGroup(
          userId: 'alice',
          displayName: 'Alice',
          stories: [
            // Bewusst umgekehrt übergeben -> Viewer sortiert defensiv alt -> neu
            _story('a3', 'Alice 3', '2026-08-15 12:00:00'),
            _story('a1', 'Alice 1', '2026-08-15 10:00:00', viewed: true),
            _story('a2', 'Alice 2', '2026-08-15 11:00:00'),
          ],
        ),
        StoryFeedGroup(
          userId: 'bob',
          displayName: 'Bob',
          stories: [
            _story('b1', 'Bob 1', '2026-08-15 09:00:00', viewed: true),
            _story('b2', 'Bob 2', '2026-08-15 10:00:00'),
          ],
        ),
        StoryFeedGroup(
          userId: 'clara',
          displayName: 'Clara',
          stories: [
            _story('c1', 'Clara 1', '2026-08-15 08:00:00', viewed: true),
          ],
        ),
      ];

      var closed = false;
      await tester.pumpWidget(
        _host(
          StoryViewerScreen(
            groups: groups,
            initialGroupIndex: 0,
            service: service,
            currentUserId: 'me',
            isAdmin: false,
            onClose: () => closed = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Einstieg direkt bei Alice 2 (älteste ungelesene Story, a1 war gesehen)
      expect(find.text('Alice 2'), findsOneWidget);

      // 2. Kein Auto-Timer: nach 15 Sekunden bleibt Alice 2 stehen
      await tester.pump(const Duration(seconds: 15));
      expect(find.text('Alice 2'), findsOneWidget);

      // 3. Links tippen geht zurück zu Alice 1 (bereits gesehene ältere Story)
      await tester.tapAt(const Offset(40, 400));
      await tester.pumpAndSettle();
      expect(find.text('Alice 1'), findsOneWidget);

      // 4. Rechts tippen: Alice 2 -> Alice 3
      await tester.tapAt(const Offset(320, 400));
      await tester.pumpAndSettle();
      expect(find.text('Alice 2'), findsOneWidget);

      await tester.tapAt(const Offset(320, 400));
      await tester.pumpAndSettle();
      expect(find.text('Alice 3'), findsOneWidget);

      // 5. Rechts tippen am Ende von Alice springt direkt zu Bob 2 (älteste ungelesene von Bob)
      await tester.tapAt(const Offset(320, 400));
      await tester.pumpAndSettle();
      expect(find.text('Bob 2'), findsOneWidget);
      expect(closed, isFalse);

      // 6. Rechts tippen am Ende von Bob: Clara ist komplett gelesen -> Viewer schließt!
      await tester.tapAt(const Offset(320, 400));
      await tester.pumpAndSettle();
      expect(closed, isTrue);

      // 7. Erneutes Öffnen von Alice (jetzt alle 3 gelesen) beginnt wieder bei Alice 1
      await tester.pumpWidget(
        _host(
          StoryViewerScreen(
            key: const ValueKey('reopened'),
            groups: groups,
            initialGroupIndex: 0,
            service: service,
            currentUserId: 'me',
            isAdmin: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Alice 1'), findsOneWidget);

      service.dispose();
    },
  );

  testWidgets(
    'Inline-Antwort sendet im Hintergrund ohne Viewer zu schließen; '
    'Admin sieht Krone und Melde-Flag ist sichtbar; 320px/2.0x overflow-frei',
    (tester) async {
      final api = _FakeApi();
      final service = StoriesService(api: api, auth: _FakeAuth(api));
      final sentReplies = <(String, String, String)>[];
      var closed = false;

      final group = StoryFeedGroup(
        userId: 'alice',
        displayName: 'Alice',
        stories: [_story('a1', 'Toller Ausblick!', '2026-08-15 10:00:00')],
      );

      await tester.pumpWidget(
        _host(
          StoryViewerScreen(
            groups: [group],
            initialGroupIndex: 0,
            service: service,
            currentUserId: 'admin-user',
            isAdmin: true,
            onClose: () => closed = true,
            onSendReply: (authorId, storyId, text) async {
              sentReplies.add((authorId, storyId, text));
            },
          ),
          size: const Size(320, 640),
          textScale: 2.0,
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('Story melden'), findsOneWidget);
      expect(find.textContaining('👑'), findsOneWidget);

      // Inline-Antwort eingeben und absenden
      await tester.enterText(find.byType(EditableText), 'Mega Foto!');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Antwort senden'));
      await tester.pumpAndSettle();

      expect(sentReplies, [('alice', 'a1', 'Mega Foto!')]);
      expect(closed, isFalse);

      // Admin-Optionen zeigen Krone bei fremder Story
      await tester.tap(find.bySemanticsLabel('Weitere Optionen'));
      await tester.pumpAndSettle();
      expect(find.text('👑 Story löschen'), findsOneWidget);

      service.dispose();
    },
  );

  testWidgets(
    'StoryComposerScreen zeigt das Bild unüberlagert zwischen Kopf- und Fußzeile',
    (tester) async {
      final bytes = base64Decode(_pixelBase64);
      await tester.pumpWidget(
        _host(
          StoryComposerScreen(initialBytes: bytes, sourcePath: 'test.png'),
          size: const Size(360, 720),
        ),
      );
      await tester.pumpAndSettle();

      final headerBottom = tester.getBottomLeft(find.text('Neue Story')).dy;
      final imageRect = tester.getRect(find.byType(Image));
      final captionTop = tester.getTopLeft(find.byType(EditableText)).dy;

      expect(imageRect.top, greaterThanOrEqualTo(headerBottom));
      expect(imageRect.bottom, lessThanOrEqualTo(captionTop));
    },
  );

  testWidgets(
    'HD-Button im Viewer-Overlay liegt oberhalb des Footers und lädt volle Qualität ohne Weiterblättern',
    (tester) async {
      final api = _FakeApi();
      final service = StoriesService(api: api, auth: _FakeAuth(api));
      final loadedHashes = <String>[];
      final fullBytes = base64Decode(_pixelBase64);
      const hash = '0123456789abcdef0123456789abcdef';
      const previewUri =
          'data:image/png;preview=1;hash=$hash;base64,$_pixelBase64';

      final group = StoryFeedGroup(
        userId: 'alice',
        displayName: 'Alice',
        stories: [
          _story(
            'p1',
            'Vorschau-Story',
            '2026-08-15 10:00:00',
            image: previewUri,
          ),
          _story('p2', 'Nächste Story', '2026-08-15 11:00:00'),
        ],
      );

      await tester.pumpWidget(
        _host(
          StoryViewerScreen(
            groups: [group],
            initialGroupIndex: 0,
            service: service,
            currentUserId: 'me',
            isAdmin: false,
          ),
          mediaLoader: (requestedHash) async {
            loadedHashes.add(requestedHash);
            return fullBytes;
          },
        ),
      );
      await tester.pumpAndSettle();

      final hdButton = find.bySemanticsLabel('Volle Qualität laden');
      expect(hdButton, findsOneWidget);

      // Auch winzige Preview-Bilder füllen per BoxFit.contain dieselbe Bühnengröße
      final viewerSize = tester.getSize(find.byType(StoryViewerScreen));
      final previewSize = tester.getSize(find.byKey(const ValueKey('p1')));
      expect(previewSize, viewerSize);

      // Muss oberhalb von Caption und Footer liegen
      final hdBottom = tester.getBottomLeft(hdButton).dy;
      final captionTop = tester.getTopLeft(find.text('Vorschau-Story')).dy;
      expect(hdBottom, lessThanOrEqualTo(captionTop));

      // Tippen lädt HD nach und blättert NICHT weiter
      await tester.tap(hdButton);
      await tester.pumpAndSettle();

      expect(loadedHashes, [hash]);
      expect(find.text('Vorschau-Story'), findsOneWidget);
      expect(find.text('Nächste Story'), findsNothing);
      expect(find.bySemanticsLabel('Volle Qualität laden'), findsNothing);
      expect(find.byKey(const ValueKey('p1_full')), findsOneWidget);

      service.dispose();
    },
  );

  testWidgets(
    'Reaktions-Popup ist auf breiten Bildschirmen rechtsbündig und scrollt auf schmalen horizontal',
    (tester) async {
      final api = _FakeApi();
      final service = StoriesService(api: api, auth: _FakeAuth(api));
      final group = StoryFeedGroup(
        userId: 'alice',
        displayName: 'Alice',
        stories: [_story('r1', 'Hey', '2026-08-15 10:00:00')],
      );

      // Breiter Bildschirm: rechtsbündig über dem Reaktions-Button
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1000, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _host(
          StoryViewerScreen(
            groups: [group],
            initialGroupIndex: 0,
            service: service,
            currentUserId: 'me',
            isAdmin: false,
          ),
          size: const Size(1000, 700),
        ),
      );
      await tester.pumpAndSettle();

      final toggle = find.bySemanticsLabel('Reaktion auswählen');
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      final toggleRight = tester.getTopRight(toggle).dx;
      final lastEmojiRight = tester.getTopRight(find.text('👏')).dx;
      final firstEmojiLeft = tester.getTopLeft(find.text('👍')).dx;
      expect(firstEmojiLeft, greaterThan(400));
      expect((lastEmojiRight - toggleRight).abs(), lessThan(40));

      // Schmaler Bildschirm: kein Overflow, horizontal scrollbar
      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpWidget(
        _host(
          StoryViewerScreen(
            key: const ValueKey('narrow'),
            groups: [group],
            initialGroupIndex: 0,
            service: service,
            currentUserId: 'me',
            isAdmin: false,
          ),
          size: const Size(320, 640),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Reaktion auswählen'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final scrollable = tester.widget<SingleChildScrollView>(
        find
            .ancestor(
              of: find.text('👍'),
              matching: find.byType(SingleChildScrollView),
            )
            .first,
      );
      expect(scrollable.scrollDirection, Axis.horizontal);
      expect(scrollable.reverse, isFalse);

      service.dispose();
    },
  );

  testWidgets(
    'interaktive StoryOverlay-Hitbox öffnet beim 1. Tap die Bestätigungs-Pill '
    'ohne weiterzublättern und navigiert beim 2. Tap zum Ziel',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeApi();
      final service = StoriesService(api: api, auth: _FakeAuth(api));
      String? navigatedRoute;

      final group = StoryFeedGroup(
        userId: 'u1',
        displayName: 'Alice',
        stories: [
          const Story(
            id: 's1',
            image: _pixelBase64,
            caption: 'Mit Rezept-Link',
            overlays: [
              StoryOverlay(
                id: 'ov1',
                type: StoryOverlayType.recipe,
                targetId: 'rec-42',
                label: 'Lasagne',
                x: 0.5,
                y: 0.5,
                width: 0.5,
                height: 0.14,
              ),
            ],
            createdAt: '2026-08-15 10:00:00',
            expiresAt: '2099-08-22 10:00:00',
          ),
          _story('s2', 'Nächste Story', '2026-08-15 11:00:00'),
        ],
      );

      await tester.pumpWidget(
        _host(
          StoryViewerScreen(
            groups: [group],
            initialGroupIndex: 0,
            service: service,
            currentUserId: 'me',
            isAdmin: false,
            onNavigateToRoute: (route) => navigatedRoute = route,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Tap mittig auf das Overlay: Pill erscheint, Story blättert NICHT weiter.
      await tester.tapAt(const Offset(200, 400));
      await tester.pumpAndSettle();

      expect(find.text('Mit Rezept-Link'), findsOneWidget);
      expect(find.text('Rezept ansehen'), findsOneWidget);
      expect(navigatedRoute, isNull);

      // 2. Tap auf die Pill: navigiert zur Rezept-Route.
      await tester.tap(find.text('Rezept ansehen'));
      await tester.pumpAndSettle();

      expect(navigatedRoute, '/rezepte/rec-42');
      service.dispose();
    },
  );
}
