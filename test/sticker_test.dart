import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sinclear_beyond/features/chat/models/chat_models.dart';
import 'package:sinclear_beyond/features/chat/services/sticker_cache_service.dart';
import 'package:sinclear_beyond/features/chat/services/sticker_image_processor.dart';

/// 1x1 transparent PNG (RGBA, alpha = 0).
final Uint8List _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

/// 1x1 opaque PNG (RGB, no alpha channel).
final Uint8List _opaqueRgbPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
);

/// 1x1 opaque PNG (RGBA, alpha = 255).
final Uint8List _opaqueRgbaPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==',
);

/// Valid 1x1 JPEG (no alpha channel).
final Uint8List _opaqueJpeg = Uint8List.fromList(
  img.encodeJpg(img.Image(width: 1, height: 1)),
);

/// Corrupt/truncated JPEG bytes.
final Uint8List _corruptJpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA=',
);

Uint8List _buildApng() {
  final png = _transparentPng;
  var idatOffset = -1;
  for (var i = 0; i <= png.length - 4; i++) {
    if (png[i] == 0x49 &&
        png[i + 1] == 0x44 &&
        png[i + 2] == 0x41 &&
        png[i + 3] == 0x54) {
      idatOffset = i;
      break;
    }
  }
  final actl = Uint8List.fromList([
    0, 0, 0, 8, // length
    0x61, 0x63, 0x54, 0x4C, // acTL
    0, 0, 0, 2, // num_frames
    0, 0, 0, 0, // num_plays
    0, 0, 0, 0, // dummy CRC
  ]);
  final out = BytesBuilder()
    ..add(png.sublist(0, idatOffset - 4))
    ..add(actl)
    ..add(png.sublist(idatOffset - 4));
  return out.toBytes();
}

Uint8List _buildWebp({required bool animated}) {
  final flags = animated ? 0x12 : 0x10;
  final vp8x = Uint8List(10)..[0] = flags;
  final bodyLen = 4 + 4 + 4 + vp8x.length;
  final out = BytesBuilder()
    ..add(ascii.encode('RIFF'))
    ..add(_le32(bodyLen))
    ..add(ascii.encode('WEBP'))
    ..add(ascii.encode('VP8X'))
    ..add(_le32(vp8x.length))
    ..add(vp8x);
  return out.toBytes();
}

Uint8List _le32(int value) => Uint8List.fromList([
  value & 0xFF,
  (value >> 8) & 0xFF,
  (value >> 16) & 0xFF,
  (value >> 24) & 0xFF,
]);

void main() {
  group('sticker_image_processor', () {
    test('detects static and animated PNG/WebP accurately', () {
      expect(isAnimatedStickerBytes(_transparentPng), isFalse);
      expect(isAnimatedStickerBytes(_buildApng()), isTrue);
      expect(isAnimatedStickerBytes(_buildWebp(animated: false)), isFalse);
      expect(isAnimatedStickerBytes(_buildWebp(animated: true)), isTrue);
    });

    test('passes through valid transparent PNG unchanged', () async {
      final result = await prepareStickerImage(_transparentPng);
      expect(result, isA<StickerPrepared>());
      final prepared = result as StickerPrepared;
      expect(prepared.mimeType, 'image/png');
      expect(prepared.bytes, _transparentPng);
      expect(prepared.width, 1);
      expect(prepared.height, 1);
    });

    test('rejects opaque PNG and JPEG without alpha', () async {
      expect(
        await prepareStickerImage(_opaqueRgbPng),
        isA<StickerMissingAlphaError>(),
      );
      expect(
        await prepareStickerImage(_opaqueRgbaPng),
        isA<StickerMissingAlphaError>(),
      );
      expect(
        await prepareStickerImage(_opaqueJpeg),
        isA<StickerMissingAlphaError>(),
      );
      expect(
        await prepareStickerImage(_corruptJpeg),
        isA<StickerInvalidError>(),
      );
    });

    test('rejects APNG unless allowFirstFrame is true', () async {
      final apng = _buildApng();
      expect(await prepareStickerImage(apng), isA<StickerAnimatedError>());

      final extracted = await prepareStickerImage(apng, allowFirstFrame: true);
      expect(extracted, isA<StickerPrepared>());
    });
  });

  group('StickerCacheService', () {
    test(
      'deduplicates, updates LRU order, enforces limit, and removes',
      () async {
        var persisted = <Map<String, dynamic>>[];
        final cache = StickerCacheService(
          load: () async => persisted,
          save: (records) async => persisted = records,
          maxEntries: 2,
        );

        final a = Uint8List.fromList([1, 2, 3]);
        final b = Uint8List.fromList([4, 5, 6]);
        final c = Uint8List.fromList([7, 8, 9]);

        final sa = await cache.save(
          bytes: a,
          mimeType: 'image/png',
          width: 10,
          height: 10,
          now: DateTime.utc(2026, 1, 1, 10),
        );
        final sb = await cache.save(
          bytes: b,
          mimeType: 'image/png',
          width: 10,
          height: 10,
          now: DateTime.utc(2026, 1, 1, 11),
        );
        expect(cache.stickers.map((s) => s.id), [sb.id, sa.id]);

        // Touching A moves it to the front so B becomes the LRU eviction target.
        await cache.markUsed(sa.id, now: DateTime.utc(2026, 1, 1, 12));
        expect(cache.stickers.map((s) => s.id), [sa.id, sb.id]);

        final sc = await cache.save(
          bytes: c,
          mimeType: 'image/webp',
          width: 20,
          height: 20,
          now: DateTime.utc(2026, 1, 1, 13),
        );
        expect(cache.stickers.map((s) => s.id), [sc.id, sa.id]);
        expect(persisted, hasLength(2));

        await cache.remove(sa.id);
        expect(cache.stickers.map((s) => s.id), [sc.id]);
      },
    );
  });

  group('chat_models sticker helpers', () {
    test('sticker messages are not editable', () {
      final msg = DirectMessage(
        id: 'm1',
        seq: 1,
        conversationId: 'c1',
        senderId: 'u1',
        sender: const ChatUser(id: 'u1'),
        type: 'sticker',
        createdAt: DateTime.now(),
      );
      expect(msg.isSticker, isTrue);
      expect(canEditMessage(msg), isFalse);
    });
  });
}
