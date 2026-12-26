import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_client.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../models/travel_models.dart';
import '../services/travel_service.dart';
import '../travel_error_messages.dart';

/// Confirms and deletes a `user`-type ticket via the self-service endpoint.
///
/// Admin tickets (`trip`/`event`) are group-scoped and only manageable by
/// admins, so they never pass through here. Returns `true` when the ticket
/// was deleted, `false` when the user cancelled or the request failed.
Future<bool> deleteUserTicketFlow({
  required BuildContext context,
  required TravelService service,
  required TravelEventTicket ticket,
}) async {
  final confirmed = await showDesignDialog<bool>(
    context: context,
    title: 'Ticket löschen?',
    message: 'Möchtest du dieses Ticket wirklich löschen?',
    cancelLabel: 'Abbrechen',
    confirmLabel: 'Löschen',
  );
  if (confirmed != true) return false;
  try {
    await service.deleteUserTicket(ticket.id);
    return true;
  } on ApiException catch (e) {
    developer.log('Delete ticket failed', error: e);
    if (context.mounted) {
      showDesignToast(context, travelErrorMessage(e));
    }
    return false;
  } catch (e, st) {
    developer.log('Delete ticket failed', error: e, stackTrace: st);
    if (context.mounted) {
      showDesignToast(context, 'Ticket konnte nicht gelöscht werden.');
    }
    return false;
  }
}
