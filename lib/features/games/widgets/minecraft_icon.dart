import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../utils/minecraft_icon_resolver.dart';

/// Eigener Disk-/Memory-Cache für Minecraft-Texturen (30 Tage TTL).
final CacheManager minecraftIconCacheManager = CacheManager(
  Config(
    'minecraft_assets_v1',
    stalePeriod: const Duration(days: 30),
    maxNrOfCacheObjects: 1000,
  ),
);

/// Lädt das passende Vanilla-Minecraft-Icon (Item, Block, Mob, Advancement)
/// von einem externen Asset-CDN und cached es lokal im Client.
///
/// Schlägt der erste Pfad (`item/` bzw. `block/`) fehl, wird automatisch der
/// nächste Kandidat versucht; bei unbekannten/Mod-IDs oder offline wird das
/// thematische [fallbackIcon] angezeigt.
class MinecraftIcon extends StatefulWidget {
  const MinecraftIcon({
    required this.minecraftId,
    required this.fallbackIcon,
    this.category,
    this.size = 20,
    this.fallbackColor,
    super.key,
  });

  final String? minecraftId;
  final String? category;
  final IconData fallbackIcon;
  final double size;
  final Color? fallbackColor;

  @override
  State<MinecraftIcon> createState() => _MinecraftIconState();
}

class _MinecraftIconState extends State<MinecraftIcon> {
  late List<String> _urls;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _urls = MinecraftIconResolver.candidateUrls(
      widget.minecraftId,
      category: widget.category,
    );
  }

  @override
  void didUpdateWidget(covariant MinecraftIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.minecraftId != widget.minecraftId ||
        oldWidget.category != widget.category) {
      _urls = MinecraftIconResolver.candidateUrls(
        widget.minecraftId,
        category: widget.category,
      );
      _index = 0;
    }
  }

  void _advanceCandidate() {
    if (!mounted) return;
    if (_index + 1 < _urls.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _index + 1 < _urls.length) {
          setState(() => _index++);
        }
      });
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

    if (_urls.isEmpty || _index >= _urls.length) {
      return SizedBox(width: widget.size, height: widget.size, child: fallback);
    }

    final url = _urls[_index];
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: CachedNetworkImage(
        key: ValueKey<String>(url),
        imageUrl: url,
        cacheManager: minecraftIconCacheManager,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        fadeInDuration: const Duration(milliseconds: 120),
        placeholder: (_, _) => fallback,
        errorWidget: (_, _, _) {
          if (_index + 1 < _urls.length) {
            _advanceCandidate();
          }
          return fallback;
        },
      ),
    );
  }
}
