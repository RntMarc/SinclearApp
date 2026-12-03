// ignore_for_file: prefer_initializing_formals

import 'dart:developer' as developer;

import '../../../core/network/api_client.dart';
import '../../auth/services/auth_service.dart';
import '../models/announcement.dart';

/// Liest die aktuell gültigen Admin-Ankündigungen.
///
/// Fehler (offline, ältere API ohne Endpoint) werden wie „keine
/// Ankündigungen“ behandelt: Das Widget bleibt dann einfach ausgeblendet und
/// zeigt keine Fehlerkarte.
class AnnouncementService {
  AnnouncementService({required ApiClient api, required AuthService auth})
    : _api = api,
      _auth = auth;

  final ApiClient _api;
  final AuthService _auth;

  Future<List<Announcement>> listActive() async {
    try {
      final data = await _api.get(
        '/announcements',
        token: await _auth.getAccessToken(),
      );
      final list = data['data'];
      if (list is! List) return const <Announcement>[];
      return list
          .whereType<Map<String, dynamic>>()
          .map(Announcement.fromJson)
          .where((announcement) => announcement.title.isNotEmpty)
          .toList();
    } catch (error, stackTrace) {
      developer.log(
        'Failed to load announcements',
        error: error,
        stackTrace: stackTrace,
        name: 'announcements',
      );
      return const <Announcement>[];
    }
  }
}
