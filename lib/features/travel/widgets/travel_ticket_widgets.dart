import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/image/image_provider_helper.dart';
import '../../../core/utils/url_helper.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/travel_models.dart';
import 'ticket_preview_page.dart';

/// Zeigt die allgemeinen Ticket-Informationen (Freitext + optionale URL)
/// einer Reise oder eines Events.
class TravelTicketInfoCard extends StatelessWidget {
  final String? ticket;
  final String? ticketUrl;
  final EdgeInsetsGeometry? margin;

  const TravelTicketInfoCard({
    super.key,
    this.ticket,
    this.ticketUrl,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final hasUrl = ticketUrl != null && ticketUrl!.isNotEmpty;
    return DesignCard(
      onTap: hasUrl ? () => launchExternalUrl(ticketUrl!) : null,
      margin: margin ?? EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceMd),
      semanticLabel: hasUrl ? 'Ticket-Info öffnen' : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.confirmation_number_rounded,
                color: tokens.primary,
                size: 20,
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  'Ticket-Info',
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  linkify: false,
                ),
              ),
              if (hasUrl)
                Icon(
                  Icons.open_in_new_rounded,
                  size: 16,
                  color: tokens.primary,
                ),
            ],
          ),
          if (ticket != null && ticket!.isNotEmpty) ...[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              ticket!,
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          if (hasUrl) ...[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              ticketUrl!,
              style: DesignTextStyle.label,
              color: tokens.primary,
            ),
          ],
        ],
      ),
    );
  }
}

/// Einheitliche Ticket-Karte für Reisen und Events mit QR-/Bild-Vorschau
/// über `rootNavigator`, Melde-Button (`travel_ticket`) und optionalem
/// Löschen für persönliche Tickets.
class TravelTicketCard extends StatelessWidget {
  final TravelEventTicket ticket;
  final String fallbackLabel;
  final Future<void> Function(TravelEventTicket ticket)? onDelete;
  final EdgeInsetsGeometry? margin;

  const TravelTicketCard({
    super.key,
    required this.ticket,
    this.fallbackLabel = 'Ticket',
    this.onDelete,
    this.margin,
  });

  Future<void> _report(BuildContext context, String title) async {
    await showModerationRequestSheet(
      context,
      objectType: ModerationObjectType.travelTicket,
      objectId: ticket.id,
      objectName: title,
      isOwn: ticket.type == 'user',
    );
  }

  void _openPreview(BuildContext context, {String? qrcode, String? image}) {
    final title = ticket.title ?? fallbackLabel;
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            TicketPreviewPage(qrcode: qrcode, image: image, title: title),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final title = ticket.title ?? fallbackLabel;
    final hasQr = ticket.qrcode != null && ticket.qrcode!.isNotEmpty;
    final imageProvider = ticket.image != null
        ? resolveImageProvider(ticket.image)
        : null;
    final hasImg = imageProvider != null;

    return DesignCard(
      margin: margin ?? EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.confirmation_number_rounded,
                color: tokens.primary,
                size: 20,
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  title,
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
              ),
              DesignIconButton(
                icon: Icons.flag_rounded,
                semanticLabel: 'Ticket melden',
                tooltip: 'Ticket melden',
                onPressed: () => _report(context, title),
              ),
              if (ticket.type == 'user' && onDelete != null) ...[
                SizedBox(width: tokens.spaceXs),
                DesignIconButton(
                  icon: Icons.delete_outline_rounded,
                  semanticLabel: 'Ticket löschen',
                  tooltip: 'Ticket löschen',
                  onPressed: () => onDelete!(ticket),
                ),
              ],
            ],
          ),
          if (hasQr || hasImg) ...[
            SizedBox(height: tokens.spaceSm),
            SizedBox(
              height: 120,
              child: Row(
                children: [
                  if (hasQr)
                    Expanded(
                      child: PressScale(
                        onTap: () =>
                            _openPreview(context, qrcode: ticket.qrcode),
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                        semanticLabel: 'QR-Code für $title vergrößern',
                        child: Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              tokens.radiusSm,
                            ),
                            child: QrImageView(
                              data: ticket.qrcode!,
                              size: 120,
                              backgroundColor: tokens.mediaForeground,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (hasQr && hasImg) SizedBox(width: tokens.spaceSm),
                  if (hasImg)
                    Expanded(
                      child: PressScale(
                        onTap: () => _openPreview(context, image: ticket.image),
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                        semanticLabel: 'Ticket-Bild für $title vergrößern',
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(tokens.radiusSm),
                          child: Image(
                            image: imageProvider,
                            height: 120,
                            width: double.infinity,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
