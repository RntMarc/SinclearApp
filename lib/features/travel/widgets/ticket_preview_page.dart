import 'package:flutter/widgets.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screen_brightness/screen_brightness.dart';
import '../../../core/image/image_provider_helper.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_media_viewer.dart';
import '../../../design/widgets/foundation/design_text.dart';

class TicketPreviewPage extends StatefulWidget {
  final String? qrcode;
  final String? image;
  final String title;

  const TicketPreviewPage({
    super.key,
    this.qrcode,
    this.image,
    required this.title,
  });

  @override
  State<TicketPreviewPage> createState() => _TicketPreviewPageState();
}

class _TicketPreviewPageState extends State<TicketPreviewPage> {
  @override
  void initState() {
    super.initState();
    ScreenBrightness().setApplicationScreenBrightness(1.0);
  }

  @override
  void dispose() {
    ScreenBrightness().resetApplicationScreenBrightness();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final provider = widget.image != null
        ? resolveImageProvider(widget.image)
        : null;

    return DesignMediaViewer(
      itemCount: 1,
      title: widget.title,
      showCounter: false,
      itemBuilder: (context, _) {
        if (provider != null) {
          return InteractiveViewer(
            maxScale: 5,
            child: Image(
              image: provider,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          );
        }
        if (widget.qrcode != null) {
          return Padding(
            padding: EdgeInsets.all(tokens.spaceXl),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              child: QrImageView(
                data: widget.qrcode!,
                size: MediaQuery.sizeOf(context).width * 0.85,
                backgroundColor: tokens.mediaForeground,
              ),
            ),
          );
        }
        return DesignText(
          'Keine Vorschau',
          style: DesignTextStyle.body,
          color: tokens.mediaForeground,
        );
      },
    );
  }
}
