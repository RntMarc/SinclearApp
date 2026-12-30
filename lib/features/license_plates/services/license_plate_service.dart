import 'dart:convert';
import 'dart:typed_data';

import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../auth/services/auth_service.dart';
import '../models/license_plate_models.dart';

// ignore_for_file: prefer_initializing_formals

/// API-Client für das Flutter-native Arcade-Spiel Kennzeichensammler.
///
/// Beweisfotos werden niemals in Listen geladen, sondern ausschließlich über
/// [getCatchPhoto] on-demand abgerufen und für die laufende Sitzung im
/// Speicher zwischengespeichert.
class LicensePlateService {
  LicensePlateService({required ApiClient api, required AuthService auth})
    : _api = api,
      _auth = auth;

  final ApiClient _api;
  final AuthService _auth;
  final Map<String, LicensePlateCatchPhoto> _photoCache =
      <String, LicensePlateCatchPhoto>{};

  Future<String> _token() => _auth.getAccessToken();

  Future<List<LicensePlateCountry>> listCountries() async {
    final json = await _api.get(
      '/arcade/license-plates/countries',
      token: await _token(),
    );
    final data = json['data'] as List<dynamic>? ?? const <dynamic>[];
    return data
        .map((e) => LicensePlateCountry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<LicensePlateCatalogResponse> listCatalog({
    required String country,
    String? subdivision,
    String? category,
    String? search,
  }) async {
    final query = <String, String>{
      'country': country,
      if (subdivision != null && subdivision.isNotEmpty)
        'subdivision': subdivision,
      if (category != null && category.isNotEmpty) 'category': category,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
    };
    final json = await _api.get(
      '/arcade/license-plates/catalog',
      queryParams: query,
      token: await _token(),
    );
    final data = json['data'] as List<dynamic>? ?? const <dynamic>[];
    final subdivisions =
        (json['subdivisions'] as List<dynamic>? ?? const <dynamic>[])
            .map((e) => e.toString())
            .toList();
    return LicensePlateCatalogResponse(
      items: data
          .map(
            (e) => LicensePlateCatalogItem.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      subdivisions: subdivisions,
    );
  }

  Future<LicensePlateDetail> getPlateDetail(String plateId) async {
    final json = await _api.get(
      '/arcade/license-plates/plates/$plateId',
      token: await _token(),
    );
    return LicensePlateDetail.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<void> createCatch({
    required String plateId,
    required Uint8List photoBytes,
    required DateTime caughtAtUtc,
    required String timezone,
    double? latitude,
    double? longitude,
  }) async {
    final body = <String, dynamic>{
      'plateId': plateId,
      'image': base64Encode(photoBytes),
      'caughtAt': toApiInstant(caughtAtUtc, timezone),
      'timezone': timezone,
      if (latitude != null && longitude != null) ...<String, dynamic>{
        'latitude': latitude,
        'longitude': longitude,
      },
    };
    await _api.post(
      '/arcade/license-plates/catches',
      body: body,
      token: await _token(),
    );
  }

  Future<void> deleteCatch(String catchId) async {
    await _api.delete(
      '/arcade/license-plates/catches/$catchId',
      token: await _token(),
    );
    _photoCache.remove(catchId);
  }

  Future<LicensePlateCatchPhoto> getCatchPhoto(String catchId) async {
    final cached = _photoCache[catchId];
    if (cached != null) return cached;

    final json = await _api.get(
      '/arcade/license-plates/catches/$catchId/photo',
      token: await _token(),
    );
    final photo = LicensePlateCatchPhoto.fromJson(
      json['data'] as Map<String, dynamic>,
    );
    _photoCache[catchId] = photo;
    return photo;
  }

  Future<List<LicensePlateMapPin>> getMapPins({
    required String country,
    required String scope,
    String? userId,
  }) async {
    final json = await _api.get(
      '/arcade/license-plates/map',
      queryParams: <String, String>{
        'country': country,
        'scope': scope,
        if (userId != null && userId.isNotEmpty) 'userId': userId,
      },
      token: await _token(),
    );
    final data = json['data'] as List<dynamic>? ?? const <dynamic>[];
    return data
        .map((e) => LicensePlateMapPin.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<LicensePlateUserProfile> getUserProfile(
    String userId, {
    String country = 'DE',
  }) async {
    final json = await _api.get(
      '/arcade/license-plates/users/$userId',
      queryParams: <String, String>{'country': country},
      token: await _token(),
    );
    return LicensePlateUserProfile.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  Future<LicensePlateLeaderboard> getLeaderboard({
    required String country,
    int page = 1,
    int limit = 20,
  }) async {
    final json = await _api.get(
      '/arcade/license-plates/leaderboard',
      queryParams: <String, String>{
        'country': country,
        'page': page.toString(),
        'limit': limit.toString(),
      },
      token: await _token(),
    );
    return LicensePlateLeaderboard.fromJson(json);
  }

  Future<LicensePlateSettings> getSettings() async {
    final json = await _api.get(
      '/arcade/license-plates/settings',
      token: await _token(),
    );
    return LicensePlateSettings.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// Fragt auf expliziten Nutzer-Knopfdruck OCR-Kürzelvorschläge an.
  Future<LicensePlateOcrResult> recognizePlate({
    required Uint8List photoBytes,
    String country = 'DE',
  }) async {
    final json = await _api.post(
      '/arcade/license-plates/recognize',
      body: <String, dynamic>{
        'image': base64Encode(photoBytes),
        'country': country,
      },
      token: await _token(),
    );
    return LicensePlateOcrResult.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<LicensePlateSettings> updateSettings({
    required LicensePlateGpsMode gpsMode,
    required LicensePlateGpsVisibility gpsVisibility,
    bool onboardingCompleted = true,
    String applyToExisting = 'keep',
  }) async {
    final json = await _api.put(
      '/arcade/license-plates/settings',
      body: <String, dynamic>{
        'gpsMode': gpsMode.apiValue,
        'gpsVisibility': gpsVisibility.apiValue,
        'onboardingCompleted': onboardingCompleted,
        'applyToExisting': applyToExisting,
      },
      token: await _token(),
    );
    return LicensePlateSettings.fromJson(json['data'] as Map<String, dynamic>);
  }
}
