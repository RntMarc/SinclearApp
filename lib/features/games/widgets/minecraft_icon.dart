import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../services/minecraft_icon_atlas_service.dart';

/// Zeichnet das passende Vanilla-Minecraft-Icon (Block, Item, Mob-Kopf oder
/// Advancement) direkt aus dem einmalig geladenen Sprite-Atlas des API-Servers.
///
/// Da alle Icons aus im RAM dekodierten `ui.Image`-Atlanten per `CustomPaint`
/// ausgeschnitten werden, entstehen beim Scrollen keine Einzel-Requests und
/// keine Rate-Limits. Bei nicht-Vanilla-/Mod-IDs oder solange der Atlas noch
/// lädt, wird das thematische [fallbackIcon] angezeigt.
class MinecraftIcon extends StatefulWidget {
  const MinecraftIcon({
    required this.minecraftId,
    required this.fallbackIcon,
    this.category,
    this.size = 20,
    this.fallbackColor,
    this.atlasService,
    super.key,
  });

  final String? minecraftId;
  final String? category;
  final IconData fallbackIcon;
  final double size;
  final Color? fallbackColor;

  /// Optionale explizite Atlas-Quelle (v. a. für Tests); Standard ist
  /// `AppScope.maybeOf(context)?.games.minecraftIcons`.
  final MinecraftIconAtlasService? atlasService;

  @override
  State<MinecraftIcon> createState() => _MinecraftIconState();
}

class _MinecraftIconState extends State<MinecraftIcon> {
  MinecraftIconAtlasService? _service;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next =
        widget.atlasService ?? AppScope.maybeOf(context)?.games.minecraftIcons;
    if (!identical(_service, next)) {
      _service = next;
      if (next != null) {
        unawaited(next.ensureLoaded());
      }
    }
  }

  @override
  void didUpdateWidget(covariant MinecraftIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.atlasService, widget.atlasService)) {
      final next =
          widget.atlasService ??
          AppScope.maybeOf(context)?.games.minecraftIcons;
      _service = next;
      if (next != null) {
        unawaited(next.ensureLoaded());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final fallback = Icon(
      widget.fallbackIcon,
      size: widget.size,
      color: widget.fallbackColor ?? tokens.primary,
    );

    final service = _service;
    if (service == null) {
      return SizedBox(width: widget.size, height: widget.size, child: fallback);
    }

    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final tile = service.tileFor(
          widget.minecraftId,
          category: widget.category,
        );
        if (tile == null) {
          return SizedBox(
            width: widget.size,
            height: widget.size,
            child: fallback,
          );
        }
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: CustomPaint(
            size: Size.square(widget.size),
            painter: _SpriteTilePainter(
              image: tile.image,
              srcRect: tile.srcRect,
            ),
          ),
        );
      },
    );
  }
}

class _SpriteTilePainter extends CustomPainter {
  const _SpriteTilePainter({required this.image, required this.srcRect});

  final ui.Image image;
  final ui.Rect srcRect;

  @override
  void paint(Canvas canvas, Size size) {
    final dstRect = Offset.zero & size;
    final paint = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false;
    canvas.drawImageRect(image, srcRect, dstRect, paint);
  }

  @override
  bool shouldRepaint(covariant _SpriteTilePainter oldDelegate) =>
      !identical(oldDelegate.image, image) || oldDelegate.srcRect != srcRect;
}
