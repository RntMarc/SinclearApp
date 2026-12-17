import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:logging/logging.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/image/image_provider_helper.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_media_viewer.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/chat_models.dart';

final _log = Logger('chat.viewer');

/// Vollbild-Viewer für die Bild-Anhänge einer Chat-Nachricht.
///
/// Delegiert Vollbild-Chrome, Wisch-Navigation und Zähler an
/// [DesignMediaViewer]; lädt Vorschauen bei Bedarf über
/// `MediaService.loadChatAttachment` in voller Qualität nach.
class ChatImageViewer extends StatelessWidget {
  final List<ChatAttachment> attachments;
  final int initialIndex;

  const ChatImageViewer({
    super.key,
    required this.attachments,
    this.initialIndex = 0,
  });

  /// Öffnet den Viewer als Vollbild-Route.
  static Future<void> show(
    BuildContext context, {
    required List<ChatAttachment> attachments,
    int initialIndex = 0,
  }) {
    if (attachments.isEmpty) return Future.value();
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ChatImageViewer(
          attachments: attachments,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DesignMediaViewer(
        itemCount: attachments.length,
        initialIndex: initialIndex,
        itemBuilder: (context, i) => _AttachmentPage(attachments[i]),
      ),
    );
  }
}

class _AttachmentPage extends StatefulWidget {
  final ChatAttachment attachment;

  const _AttachmentPage(this.attachment);

  @override
  State<_AttachmentPage> createState() => _AttachmentPageState();
}

class _AttachmentPageState extends State<_AttachmentPage> {
  bool _loadingFull = false;
  String? _fullBase64;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.attachment.needsFullQuality) _loadFull();
  }

  Future<void> _loadFull() async {
    setState(() => _loadingFull = true);
    try {
      final bytes = await AppScope.of(
        context,
      ).media.loadChatAttachment(widget.attachment.id);
      if (!mounted || bytes == null) return;
      setState(() => _fullBase64 = base64Encode(bytes));
    } catch (e, st) {
      _log.warning('Loading chat attachment failed', e, st);
    } finally {
      if (mounted) setState(() => _loadingFull = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final provider = resolveImageProvider(
      _fullBase64 ?? widget.attachment.image,
    );
    if (provider == null) {
      if (_loadingFull) {
        return Center(child: DesignSpinner(color: tokens.mediaForeground));
      }
      return Center(
        child: Icon(
          Icons.broken_image_rounded,
          color: tokens.mediaForegroundSubtle,
          size: 48,
        ),
      );
    }
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: InteractiveViewer(
            maxScale: 4,
            child: Image(image: provider, fit: BoxFit.contain),
          ),
        ),
        if (_loadingFull)
          Positioned(
            bottom: tokens.spaceLg,
            right: tokens.spaceLg,
            child: DesignSpinner(
              size: 18,
              strokeWidth: 2,
              color: tokens.mediaForegroundMuted,
            ),
          ),
      ],
    );
  }
}
