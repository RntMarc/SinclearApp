import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/features/admin/admin_helpers.dart';

void main() {
  group('adminObjectRoute', () {
    test('bildet direkt auflösbare Typen auf App-Routen ab', () {
      expect(adminObjectRoute('user', 'u1'), '/kontakte/u1');
      expect(adminObjectRoute('recipe', 'r1'), '/rezepte/r1');
      expect(adminObjectRoute('explore_place', 'p1'), '/entdecken/p1');
      expect(adminObjectRoute('travel_trip', 't1'), '/reisen/t1');
      expect(adminObjectRoute('calendar_event', 'c1'), '/kalender/c1');
      expect(adminObjectRoute('feedback_suggestion', 'f1'), '/feedback/f1');
      expect(adminObjectRoute('story', 's1'), '/stories/s1');
    });

    test('liefert für nicht auflösbare Typen null', () {
      expect(adminObjectRoute('forum_post', 'p1'), isNull);
      expect(adminObjectRoute('forum_comment', 'c1'), isNull);
      expect(adminObjectRoute('chat_message', 'm1'), isNull);
      expect(adminObjectRoute('travel_accommodation', 'a1'), isNull);
      expect(adminObjectRoute('unbekannt', 'x1'), isNull);
    });
  });

  group('parseAdminOsmId', () {
    test('akzeptiert positive Ganzzahlen', () {
      expect(parseAdminOsmId(' 123456789 '), 123456789);
      expect(parseAdminOsmId('1'), 1);
    });

    test('lehnt leere, negative und nicht-numerische Werte ab', () {
      expect(parseAdminOsmId(''), isNull);
      expect(parseAdminOsmId('-1'), isNull);
      expect(parseAdminOsmId('0'), isNull);
      expect(parseAdminOsmId('abc'), isNull);
      expect(parseAdminOsmId('12.5'), isNull);
    });
  });

  test('adminOsmTypeLabel beschreibt die API-Typen', () {
    expect(adminOsmTypeLabel('N'), 'Node (Punkt)');
    expect(adminOsmTypeLabel('W'), 'Way (Linie/Fläche)');
    expect(adminOsmTypeLabel('R'), 'Relation (Gebiet)');
    expect(adminOsmTypeLabel('X'), 'X');
  });

  test('adminSubmissionStatusLabel übersetzt die Status', () {
    expect(adminSubmissionStatusLabel('pending'), 'In Prüfung');
    expect(adminSubmissionStatusLabel('approved'), 'Freigegeben');
    expect(adminSubmissionStatusLabel('rejected'), 'Abgelehnt');
    expect(adminSubmissionStatusLabel('transferred'), 'Übernommen');
    expect(adminSubmissionStatusLabel('unknown'), 'unknown');
  });

  test('adminErrorMessage nennt die konkrete Ursache', () {
    expect(
      adminErrorMessage(
        const ApiException(
          errorCode: 'admin_step_up_required',
          statusCode: 403,
        ),
      ),
      'Admin-Bestätigung erforderlich.',
    );
    expect(
      adminErrorMessage(
        const ApiException(errorCode: 'admin_note_required', statusCode: 400),
      ),
      'Bitte eine Begründung angeben.',
    );
    expect(
      adminErrorMessage(
        const ApiException(errorCode: 'invalid_osm_data', statusCode: 400),
      ),
      'OSM-ID oder OSM-Typ ungültig.',
    );
  });

  test('adminErrorMessage deckt die neuen Admin-Codes ab', () {
    const expected = {
      'user_not_found': 'Nutzer ist nicht mehr vorhanden.',
      'email_required': 'Bitte eine E-Mail-Adresse angeben.',
      'invalid_email': 'Bitte eine gültige E-Mail-Adresse angeben.',
      'email_already_exists': 'Diese E-Mail-Adresse ist bereits vergeben.',
      'invalid_discord_id':
          'Die Discord-ID muss aus 17 bis 20 Ziffern bestehen.',
      'discord_id_already_exists': 'Diese Discord-ID ist bereits verknüpft.',
      'object_not_found':
          'Das Objekt gehört nicht zum angegebenen Elternobjekt.',
      'announcement_not_found': 'Ankündigung ist nicht mehr vorhanden.',
      'title_required': 'Bitte einen Titel angeben.',
      'text_required': 'Bitte einen Text angeben.',
      'invalid_validity_window': '„Gültig bis" muss nach „gültig ab" liegen.',
      'no_fields_to_update': 'Es gibt keine Änderungen zum Speichern.',
    };
    for (final entry in expected.entries) {
      expect(
        adminErrorMessage(ApiException(errorCode: entry.key, statusCode: 400)),
        entry.value,
      );
    }
  });

  group('isValidAdminEmail / isValidAdminDiscordId', () {
    test('validiert E-Mail-Adressen', () {
      expect(isValidAdminEmail('max@example.com'), isTrue);
      expect(isValidAdminEmail(' max.muster@sub.example.de '), isTrue);
      expect(isValidAdminEmail(''), isFalse);
      expect(isValidAdminEmail('max@example'), isFalse);
      expect(isValidAdminEmail('max example@test.de'), isFalse);
    });

    test('validiert Discord-Snowflake-IDs (17–20 Ziffern)', () {
      expect(isValidAdminDiscordId('12345678901234567'), isTrue);
      expect(isValidAdminDiscordId(' 123456789012345678 '), isTrue);
      expect(isValidAdminDiscordId('12345678901234567890'), isTrue);
      expect(isValidAdminDiscordId('1234567890123456'), isFalse);
      expect(isValidAdminDiscordId('123456789012345678901'), isFalse);
      expect(isValidAdminDiscordId('user#1234'), isFalse);
    });
  });

  test('adminVisibilityLabel und Feldlabels sind gesetzt', () {
    expect(adminVisibilityLabel(0), 'Nur ich');
    expect(adminVisibilityLabel(1), 'Alle');
    expect(adminVisibilityLabel(2), 'Enge Freunde');
    expect(adminVisibilityLabel(9), 'Unbekannt');

    expect(adminVisibilityFieldLabel('emailVisibility'), 'E-Mail');
    expect(adminVisibilityFieldLabel('twitchVisibility'), 'Twitch');
    expect(adminUserFieldLabel('signalNumber'), 'Signal');
    expect(adminTokenGroupLabel('pushSubscriptions'), 'Push-Subscriptions');
  });
}
