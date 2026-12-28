import 'dart:typed_data';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../../core/image/image_provider_helper.dart';
import '../../effects/avatar_flame.dart';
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
    this.userId,
    this.showFlame = true,
    this.flameLevelOverride,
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

  /// Optional user ID used to resolve the active On Fire flame level (`1..10`)
  /// through [DesignScope.onFireLevelLookupOf].
  final String? userId;

  /// Set to `false` to suppress the On Fire flame ring at a specific call site.
  final bool showFlame;

  /// Optional explicit level override (`1..10`) for previews (e.g. Admin UI).
  final int? flameLevelOverride;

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

    final Widget wrapped =
        (showFlame &&
            (flameLevelOverride != null || (userId?.isNotEmpty ?? false)))
        ? _FlameOverlayWrapper(
            userId: userId,
            avatarSize: size,
            levelOverride: flameLevelOverride,
            child: avatar,
          )
        : avatar;

    if (label == null) return wrapped;
    return Semantics(image: true, label: label, child: wrapped);
  }
}

/// Hosts the avatar inside a [CompositedTransformTarget] and paints its On Fire
/// flame inside the nearest [Overlay] via [OverlayPortal] so tight cards, rows,
/// and list items never clip the flame tongues.
class _FlameOverlayWrapper extends StatefulWidget {
  const _FlameOverlayWrapper({
    required this.userId,
    required this.avatarSize,
    required this.child,
    this.levelOverride,
  });

  final String? userId;
  final double avatarSize;
  final int? levelOverride;
  final Widget child;

  @override
  State<_FlameOverlayWrapper> createState() => _FlameOverlayWrapperState();
}

class _FlameOverlayWrapperState extends State<_FlameOverlayWrapper> {
  final LayerLink _layerLink = LayerLink();
  final OverlayPortalController _portalController = OverlayPortalController();
  bool _portalShown = false;

  void _syncPortal(int level) {
    if (!mounted) return;
    final shouldShow = level > 0;
    if (shouldShow && !_portalShown) {
      _portalShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _portalShown && !_portalController.isShowing) {
          _portalController.show();
        }
      });
    } else if (!shouldShow && _portalShown) {
      _portalShown = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_portalShown && _portalController.isShowing) {
          _portalController.hide();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final override = widget.levelOverride;
    if (override != null) {
      return _wrapFlame(context, override);
    }

    final userId = widget.userId;
    final lookup = DesignScope.onFireLevelLookupOf(context);
    final listenable = DesignScope.onFireListenableOf(context);
    if (userId == null || userId.isEmpty || lookup == null) {
      _syncPortal(0);
      return widget.child;
    }

    if (listenable == null) {
      final level = lookup(userId);
      return _wrapFlame(context, level);
    }

    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final level = lookup(userId);
        return _wrapFlame(context, level);
      },
    );
  }

  Widget _wrapFlame(BuildContext context, int level) {
    final hasOverlay = Overlay.maybeOf(context) != null;
    if (!hasOverlay) {
      _syncPortal(0);
      if (level <= 0) return widget.child;
      final pad = avatarFlamePadding(widget.avatarSize, level.clamp(1, 10));
      final total = widget.avatarSize + pad * 2.0;
      final seed = ((widget.userId ?? 'preview').hashCode & 0xFFFF) / 1000.0;
      return Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          widget.child,
          Positioned(
            left: -pad,
            top: -pad,
            width: total,
            height: total,
            child: IgnorePointer(
              child: AvatarFlameCanvas(
                avatarSize: widget.avatarSize,
                level: level,
                phaseSeed: seed,
              ),
            ),
          ),
        ],
      );
    }

    _syncPortal(level);
    return _buildPortal(level);
  }

  Widget _buildPortal(int level) {
    final pad = avatarFlamePadding(widget.avatarSize, level.clamp(1, 10));
    final total = widget.avatarSize + pad * 2.0;
    final seed = ((widget.userId ?? 'preview').hashCode & 0xFFFF) / 1000.0;

    return CompositedTransformTarget(
      link: _layerLink,
      child: OverlayPortal(
        controller: _portalController,
        overlayChildBuilder: (overlayContext) {
          if (level <= 0) return const SizedBox.shrink();
          return Positioned(
            left: 0,
            top: 0,
            child: IgnorePointer(
              child: CompositedTransformFollower(
                link: _layerLink,
                showWhenUnlinked: false,
                offset: Offset(-pad, -pad),
                child: SizedBox(
                  width: total,
                  height: total,
                  child: AvatarFlameCanvas(
                    avatarSize: widget.avatarSize,
                    level: level,
                    phaseSeed: seed,
                  ),
                ),
              ),
            ),
          );
        },
        child: widget.child,
      ),
    );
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
