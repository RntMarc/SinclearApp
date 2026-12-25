import 'dart:typed_data';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../../core/image/image_provider_helper.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import 'design_spinner.dart';
import 'press_scale.dart';

/// Circular avatar showing an image or initials. Builds on the token palette
/// for the fallback background and supports HTTP(S), `data:` and raw base64
/// image sources via [resolveImageProvider].
///
/// Bei Vorschaubildern (`data:...;preview=1;hash=...;base64,...`) zeigt der
/// Avatar automatisch das kleine Vorschaubild. Große Avatare (`size >= 64`,
/// z. B. Profil) bieten zusätzlich einen „HD laden“-Button, der die volle
/// Qualität über [onLoadFullQuality] (oder den [DesignScope.mediaLoaderOf]
/// Callback) nachlädt.
class DesignAvatar extends StatelessWidget {
  const DesignAvatar({
    this.imageUrl,
    this.name = '',
    this.size = 48,
    this.onLoadFullQuality,
    this.semanticLabel,
    super.key,
  });

  final String? imageUrl;
  final String name;
  final double size;

  /// Optional override for loading full-quality image bytes by hash.
  /// Defaults to [DesignScope.mediaLoaderOf].
  final DesignMediaLoader? onLoadFullQuality;

  /// Optional screen-reader label; defaults to [name] when non-empty.
  final String? semanticLabel;

  static String computeInitials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty);
    return parts.map((e) => e[0]).take(2).join().toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final initials = computeInitials(name);
    final label =
        semanticLabel ?? (name.trim().isNotEmpty ? name.trim() : null);

    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: tokens.border.withValues(alpha: 0.6)),
        boxShadow: tokens.surfaceShadow,
      ),
      child: ClipOval(
        child: _AvatarImage(
          imageUrl: imageUrl,
          initials: initials,
          size: size,
          onLoadFullQuality: onLoadFullQuality,
        ),
      ),
    );

    if (label == null) return avatar;
    return Semantics(image: true, label: label, child: avatar);
  }
}

class _AvatarImage extends StatefulWidget {
  const _AvatarImage({
    required this.imageUrl,
    required this.initials,
    required this.size,
    this.onLoadFullQuality,
  });

  final String? imageUrl;
  final String initials;
  final double size;
  final DesignMediaLoader? onLoadFullQuality;

  @override
  State<_AvatarImage> createState() => _AvatarImageState();
}

class _AvatarImageState extends State<_AvatarImage> {
  Uint8List? _fullBytes;
  bool _loading = false;

  @override
  void didUpdateWidget(covariant _AvatarImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _fullBytes = null;
    }
  }

  Future<void> _loadFull(DesignMediaLoader loader) async {
    final hash = parseImageSource(widget.imageUrl).fullQualityHash;
    if (hash == null || _loading) return;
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
    final parsed = parseImageSource(widget.imageUrl);
    final loader =
        widget.onLoadFullQuality ?? DesignScope.mediaLoaderOf(context);
    final provider = _fullBytes != null
        ? MemoryImage(_fullBytes!)
        : resolveImageProvider(widget.imageUrl);

    final Widget child;
    if (provider == null) {
      child = _initials(tokens);
    } else {
      child = Image(
        image: provider,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _initials(tokens),
      );
    }

    final showHd =
        parsed.isPreview &&
        widget.size >= 64 &&
        _fullBytes == null &&
        loader != null;
    if (!showHd) return child;

    return Stack(
      alignment: Alignment.bottomRight,
      children: <Widget>[
        child,
        Padding(
          padding: EdgeInsets.all(tokens.spaceXs),
          child: PressScale(
            onTap: _loading ? null : () => _loadFull(loader),
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            semanticLabel: 'HD-Bild laden',
            child: Container(
              padding: EdgeInsets.all(tokens.spaceXs),
              decoration: BoxDecoration(
                color: tokens.mediaScrim,
                shape: BoxShape.circle,
                border: Border.all(
                  color: tokens.mediaForeground.withValues(alpha: 0.6),
                ),
              ),
              child: _loading
                  ? DesignSpinner(
                      size: 14,
                      strokeWidth: 2,
                      color: tokens.mediaForeground,
                    )
                  : Icon(
                      Icons.hd_rounded,
                      size: 16,
                      color: tokens.mediaForeground,
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _initials(DesignTokens tokens) {
    return Container(
      width: widget.size,
      height: widget.size,
      color: tokens.surfaceVariant,
      alignment: Alignment.center,
      child: DesignText(
        widget.initials,
        style: DesignTextStyle.label,
        color: tokens.primary,
      ),
    );
  }
}
