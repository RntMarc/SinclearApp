import 'dart:convert';
import 'dart:typed_data';

import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../auth/services/auth_service.dart';
import '../models/color_hunt_models.dart';

// ignore_for_file: prefer_initializing_formals

/// API-Client für das Flutter-native Arcade-Spiel Color Hunt.
///
/// Fotos werden niemals in Runden-Listen eingebettet, sondern on-demand über
/// [getEntryPhoto] (`thumb` fürs Raster, `full` für Vollbild/Export) geladen
/// und für die Sitzung zwischengespeichert.
class ColorHuntService {
  ColorHuntService({required ApiClient api, required AuthService auth})
    : _api = api,
      _auth = auth;

  final ApiClient _api;
  final AuthService _auth;

  List<ColorHuntColor>? _paletteCache;
  final Map<String, ColorHuntPhotoData> _photoCache =
      <String, ColorHuntPhotoData>{};

  Future<String> _token() => _auth.getAccessToken();

  Future<List<ColorHuntColor>> getPalette() async {
    if (_paletteCache != null) return _paletteCache!;
    final json = await _api.get(
      '/arcade/color-hunt/palette',
      token: await _token(),
    );
    final data = json['data'] as List<dynamic>? ?? const <dynamic>[];
    final palette = data
        .map((e) => ColorHuntColor.fromJson(e as Map<String, dynamic>))
        .toList();
    _paletteCache = palette;
    return palette;
  }

  Future<List<ColorHuntRound>> listRounds({
    String filter = 'mine',
    int page = 1,
    int limit = 25,
  }) async {
    final json = await _api.get(
      '/arcade/color-hunt/rounds',
      queryParams: <String, String>{
        'filter': filter,
        'page': '$page',
        'limit': '$limit',
      },
      token: await _token(),
    );
    final data = json['data'] as List<dynamic>? ?? const <dynamic>[];
    return data
        .map((e) => ColorHuntRound.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ColorHuntRound> createRound({
    required String title,
    required String mode,
    required String colorMode,
    String? sharedColorKey,
    required int gridSize,
    int? durationHours,
    required String timezone,
    List<String> inviteUserIds = const <String>[],
  }) async {
    final body = <String, dynamic>{
      'title': title,
      'mode': mode,
      'colorMode': colorMode,
      if (sharedColorKey != null && sharedColorKey.isNotEmpty)
        'sharedColorKey': sharedColorKey,
      'gridSize': gridSize,
      'durationHours': ?durationHours,
      'timezone': timezone,
      if (inviteUserIds.isNotEmpty) 'inviteUserIds': inviteUserIds,
    };
    final json = await _api.post(
      '/arcade/color-hunt/rounds',
      body: body,
      token: await _token(),
    );
    return ColorHuntRound.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<ColorHuntRound> getRound(String roundId) async {
    final json = await _api.get(
      '/arcade/color-hunt/rounds/$roundId',
      token: await _token(),
    );
    return ColorHuntRound.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<ColorHuntRound> joinRound(String roundId) async {
    final json = await _api.post(
      '/arcade/color-hunt/rounds/$roundId/join',
      token: await _token(),
    );
    return ColorHuntRound.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<void> declineRound(String roundId) async {
    await _api.post(
      '/arcade/color-hunt/rounds/$roundId/decline',
      token: await _token(),
    );
  }

  Future<ColorHuntRound> inviteUsers(
    String roundId,
    List<String> userIds,
  ) async {
    final json = await _api.post(
      '/arcade/color-hunt/rounds/$roundId/invite',
      body: <String, dynamic>{'userIds': userIds},
      token: await _token(),
    );
    return ColorHuntRound.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<ColorHuntRound> rerollColor(String roundId) async {
    final json = await _api.post(
      '/arcade/color-hunt/rounds/$roundId/reroll-color',
      token: await _token(),
    );
    return ColorHuntRound.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<ColorHuntRound> finishRound(String roundId) async {
    final json = await _api.post(
      '/arcade/color-hunt/rounds/$roundId/finish',
      token: await _token(),
    );
    return ColorHuntRound.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<void> deleteRound(String roundId) async {
    await _api.delete(
      '/arcade/color-hunt/rounds/$roundId',
      token: await _token(),
    );
  }

  Future<ColorHuntUploadResult> uploadSlotPhoto({
    required String roundId,
    required int slotIndex,
    required Uint8List photoBytes,
    required DateTime capturedAtUtc,
    required String timezone,
  }) async {
    final json = await _api.put(
      '/arcade/color-hunt/rounds/$roundId/slots/$slotIndex',
      body: <String, dynamic>{
        'image': base64Encode(photoBytes),
        'capturedAt': toApiInstant(capturedAtUtc, timezone),
        'timezone': timezone,
      },
      token: await _token(),
    );
    final result = ColorHuntUploadResult.fromJson(
      json['data'] as Map<String, dynamic>,
    );
    _photoCache.remove('${result.entryId}:thumb');
    _photoCache.remove('${result.entryId}:full');
    return result;
  }

  Future<void> deleteSlotPhoto(String roundId, int slotIndex) async {
    await _api.delete(
      '/arcade/color-hunt/rounds/$roundId/slots/$slotIndex',
      token: await _token(),
    );
  }

  Future<ColorHuntPlayerBoard> getPlayerBoard(
    String roundId,
    String userId,
  ) async {
    final json = await _api.get(
      '/arcade/color-hunt/rounds/$roundId/players/$userId',
      token: await _token(),
    );
    return ColorHuntPlayerBoard.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<ColorHuntPhotoData> getEntryPhoto(
    String entryId, {
    String variant = 'full',
  }) async {
    final cacheKey = '$entryId:$variant';
    final cached = _photoCache[cacheKey];
    if (cached != null) return cached;

    final json = await _api.get(
      '/arcade/color-hunt/entries/$entryId/photo',
      queryParams: <String, String>{'variant': variant},
      token: await _token(),
    );
    final data = json['data'] as Map<String, dynamic>;
    final bytes = base64Decode(data['image'] as String);
    final photo = ColorHuntPhotoData(
      entryId: entryId,
      mimeType: data['mimeType']?.toString() ?? 'image/jpeg',
      variant: variant,
      bytes: bytes,
    );
    _photoCache[cacheKey] = photo;
    return photo;
  }

  void clearPhotoCache() => _photoCache.clear();
}
