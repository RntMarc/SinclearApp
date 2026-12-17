import 'dart:typed_data';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../../core/image/image_provider_helper.dart';
import '../../theme/design_theme.dart';
import 'design_spinner.dart';
import 'press_scale.dart';

/// Ein Inhaltsbild, das bei schlechter Verbindung zunächst das von der API
/// mitgelieferte Vorschaubild zeigt und auf Wunsch die volle Qualität nachlädt.
///
/// Erkennt Vorschau-Quellen (`data:...;preview=1;hash=...;base64,...`) über
/// [parseImageSource]. Ist [enableHd] aktiv, blendet es einen „HD laden“-Button
/// ein, der die volle Qualität über [onLoadFullQuality] (bzw.
/// [DesignScope.mediaLoaderOf]) nachlädt und auf das Original umschaltet.
class DesignAdaptiveImage extends StatefulWidget {
  final String? source;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Widget? placeholder;
  final bool enableHd;
  final DesignMediaLoader? onLoadFullQuality;

  const DesignAdaptiveImage({
    super.key,
    this.source,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.placeholder,
    this.enableHd = true,
    this.onLoadFullQuality,
  });

  @override
  State<DesignAdaptiveImage> createState() => _DesignAdaptiveImageState();
}

class _DesignAdaptiveImageState extends State<DesignAdaptiveImage> {
  Uint8List? _fullBytes;
  bool _loading = false;

  @override
  void didUpdateWidget(covariant DesignAdaptiveImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _fullBytes = null;
    }
  }

  Future<void> _loadFull(DesignMediaLoader? loader) async {
    final hash = parseImageSource(widget.source).fullQualityHash;
    if (hash == null || _loading || loader == null) return;
    setState(() => _loading = true);
    try {
      final bytes = await loader(hash);
      if (!mounted) return;
      setState(() => _fullBytes = bytes);
    } catch (_) {
      // Still ignorieren; das Vorschaubild bleibt sichtbar.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final parsed = parseImageSource(widget.source);
    final loader =
        widget.onLoadFullQuality ?? DesignScope.mediaLoaderOf(context);
    final provider = _fullBytes != null
        ? MemoryImage(_fullBytes!)
        : resolveImageProvider(widget.source);
    final showHd = widget.enableHd && parsed.isPreview && _fullBytes == null;

    final Widget content;
    if (provider == null) {
      content = widget.placeholder ?? const SizedBox.shrink();
    } else {
      content = Image(
        image: provider,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        errorBuilder: (_, _, _) =>
            widget.placeholder ?? const SizedBox.shrink(),
      );
    }

    final image = ClipRRect(
      borderRadius: widget.borderRadius ?? BorderRadius.zero,
      child: content,
    );

    if (!showHd) return image;

    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        image,
        Positioned(
          right: tokens.spaceSm,
          bottom: tokens.spaceSm,
          child: _HdButton(
            loading: _loading,
            onTap: () => _loadFull(loader),
            tokens: tokens,
          ),
        ),
      ],
    );
  }
}

class _HdButton extends StatelessWidget {
  const _HdButton({
    required this.loading,
    required this.onTap,
    required this.tokens,
  });

  final bool loading;
  final VoidCallback onTap;
  final DesignTokens tokens;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: loading ? null : onTap,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      semanticLabel: 'Volle Qualität laden',
      semanticButton: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        padding: EdgeInsets.all(tokens.spaceSm),
        decoration: BoxDecoration(
          color: tokens.mediaScrim,
          shape: BoxShape.circle,
          border: Border.all(
            color: tokens.mediaForeground.withValues(alpha: 0.6),
          ),
        ),
        alignment: Alignment.center,
        child: loading
            ? DesignSpinner(
                size: 18,
                strokeWidth: 2,
                color: tokens.mediaForeground,
              )
            : Icon(Icons.hd_rounded, size: 20, color: tokens.mediaForeground),
      ),
    );
  }
}
