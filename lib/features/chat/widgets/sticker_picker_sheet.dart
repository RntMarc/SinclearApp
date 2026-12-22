import 'package:material_ui/material_ui.dart';

import '../../../core/image/image_provider_helper.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../services/sticker_cache_service.dart';

/// Auswahl-Ergebnis aus dem [StickerPickerSheet].
sealed class StickerPickerResult {
  const StickerPickerResult();
}

final class StickerPickedFromCache extends StickerPickerResult {
  final CachedSticker sticker;

  const StickerPickedFromCache(this.sticker);
}

final class StickerAddFromGallery extends StickerPickerResult {
  const StickerAddFromGallery();
}

/// Bottom Sheet für lokal gespeicherte Sticker (analog zum Bild-Anhang-Menü).
class StickerPickerSheet extends StatefulWidget {
  final StickerCacheService cache;

  const StickerPickerSheet({super.key, required this.cache});

  static Future<StickerPickerResult?> show(
    BuildContext context, {
    required StickerCacheService cache,
  }) => showDesignSheet<StickerPickerResult>(
    context: context,
    child: StickerPickerSheet(cache: cache),
  );

  @override
  State<StickerPickerSheet> createState() => _StickerPickerSheetState();
}

class _StickerPickerSheetState extends State<StickerPickerSheet> {
  @override
  void initState() {
    super.initState();
    widget.cache.init();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return ListenableBuilder(
      listenable: widget.cache,
      builder: (context, _) {
        final stickers = widget.cache.stickers;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.65,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DesignListTile(
                leading: Icon(
                  Icons.add_photo_alternate_rounded,
                  color: tokens.primary,
                ),
                title: 'Sticker hinzufügen',
                subtitle: 'PNG oder WebP mit transparentem Hintergrund',
                onTap: () =>
                    Navigator.pop(context, const StickerAddFromGallery()),
              ),
              Divider(height: 1, color: tokens.border),
              if (stickers.isEmpty)
                Padding(
                  padding: EdgeInsets.all(tokens.spaceXl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sticky_note_2_outlined,
                        size: 40,
                        color: tokens.textLow,
                      ),
                      SizedBox(height: tokens.spaceSm),
                      DesignText(
                        'Noch keine gespeicherten Sticker',
                        style: DesignTextStyle.subtitle,
                        color: tokens.textHigh,
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: tokens.spaceXs),
                      DesignText(
                        'Füge ein transparentes Bild hinzu oder nutze Sticker '
                        'direkt über deine Tastatur oder Drag & Drop.',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    padding: EdgeInsets.all(tokens.spaceMd),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                        ),
                    itemCount: stickers.length,
                    itemBuilder: (context, index) {
                      final sticker = stickers[index];
                      return _StickerTile(
                        sticker: sticker,
                        onTap: () => Navigator.pop(
                          context,
                          StickerPickedFromCache(sticker),
                        ),
                        onRemove: () => widget.cache.remove(sticker.id),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _StickerTile extends StatelessWidget {
  final CachedSticker sticker;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _StickerTile({
    required this.sticker,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final provider = resolveImageProvider(sticker.dataUri);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: PressScale(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: provider == null
                  ? Icon(Icons.broken_image_rounded, color: tokens.textLow)
                  : Image(
                      image: provider,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    ),
            ),
          ),
        ),
        Positioned(
          top: -2,
          right: -2,
          child: Semantics(
            button: true,
            label: 'Sticker entfernen',
            child: PressScale(
              onTap: onRemove,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: tokens.surfaceVariant.withValues(alpha: 0.92),
                ),
                child: Icon(
                  Icons.close_rounded,
                  size: 13,
                  color: tokens.textHigh,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
