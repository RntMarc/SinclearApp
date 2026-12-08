import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:logging/logging.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/image_provider_helper.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../models/chat_models.dart';

final _log = Logger('chat.viewer');

/// Vollbild-Viewer für die Bild-Anhänge einer Chat-Nachricht.
///
/// Horizontal wischbar durch alle Anhänge, Pinch-Zoom über
/// [InteractiveViewer], Schließen per Button oder Zurück-Geste. Echtzeit-
/// Events und der Low-Data-Modus liefern nur Vorschauen; das Original lädt
/// der Viewer über `GET /chat/attachments/{id}/full` nach (siehe
/// `MediaService.loadChatAttachment`).
class ChatImageViewer extends StatefulWidget {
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
  State<ChatImageViewer> createState() => _ChatImageViewerState();
}

class _ChatImageViewerState extends State<ChatImageViewer> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.attachments.length;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: total,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) =>
                  _AttachmentPage(widget.attachments[i]),
            ),
            const Positioned(top: 8, right: 8, child: _CloseButton()),
            if (total > 1)
              Positioned(
                left: 0,
                right: 0,
                bottom: 16,
                child: Center(
                  child: DesignText(
                    '${_index + 1} / $total',
                    style: DesignTextStyle.label,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Eine Seite: zeigt sofort die gelieferte Quelle (Vorschau) und tauscht sie
/// gegen das Original, sobald es nachgeladen ist.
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
      // Die Vorschau bleibt sichtbar; das Original ist nur ein Upgrade.
      _log.warning('Loading chat attachment failed', e, st);
    } finally {
      if (mounted) setState(() => _loadingFull = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = resolveImageProvider(
      _fullBase64 ?? widget.attachment.image,
    );
    if (provider == null) {
      if (_loadingFull) {
        return const Center(
          child: CircularProgressIndicator(color: Colors.white),
        );
      }
      return const Center(
        child: Icon(
          Icons.broken_image_rounded,
          color: Colors.white38,
          size: 48,
        ),
      );
    }
    return Stack(
      children: [
        Positioned.fill(
          child: InteractiveViewer(
            maxScale: 4,
            child: Image(image: provider, fit: BoxFit.contain),
          ),
        ),
        if (_loadingFull)
          const Positioned(
            top: 12,
            left: 12,
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white70,
              ),
            ),
          ),
      ],
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Schließen',
      child: GestureDetector(
        onTap: () => Navigator.of(context).pop(),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.5),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.close_rounded, color: Colors.white),
        ),
      ),
    );
  }
}
