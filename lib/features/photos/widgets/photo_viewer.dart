import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/utils/url_helper.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_media_viewer.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/photo_models.dart';

/// Vollbild-Viewer für Fotos auf Basis von [DesignMediaViewer].
///
/// Horizontal wischbar durch alle geladenen Fotos; zeigt unten den
/// Sinclear-Autor und die Unsplash-Attribution (Fotograf + Link).
class PhotoViewer extends StatelessWidget {
  final List<Photo> photos;
  final int initialIndex;

  const PhotoViewer({
    super.key,
    required this.photos,
    required this.initialIndex,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DesignMediaViewer(
        itemCount: photos.length,
        initialIndex: initialIndex,
        showCounter: false,
        itemBuilder: (context, i) => _FullPhoto(photos[i]),
        footerBuilder: (context, i) => _PhotoCredit(photo: photos[i]),
      ),
    );
  }
}

class _FullPhoto extends StatelessWidget {
  final Photo photo;

  const _FullPhoto(this.photo);

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final lowData = AppScope.of(context).networkQuality.lowData;
    final url = (lowData ? photo.thumb : null) ?? photo.regular;
    if (url == null) {
      return Center(
        child: Icon(
          Icons.broken_image_rounded,
          color: tokens.mediaForegroundSubtle,
          size: 48,
        ),
      );
    }
    return InteractiveViewer(
      maxScale: 4,
      child: CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.contain,
        placeholder: (_, _) => Center(
          child: DesignSpinner(color: tokens.mediaForeground),
        ),
        errorWidget: (_, _, _) => Center(
          child: Icon(
            Icons.broken_image_rounded,
            color: tokens.mediaForegroundSubtle,
            size: 48,
          ),
        ),
      ),
    );
  }
}

class _PhotoCredit extends StatelessWidget {
  final Photo photo;

  const _PhotoCredit({required this.photo});

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final author = photo.author.displayName;
    final photographer = photo.photographer.displayName;
    final photographerUrl = photo.photographer.url;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (author != null)
          DesignText(
            author,
            style: DesignTextStyle.body,
            color: tokens.mediaForeground,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            linkify: false,
          ),
        if (photographer != null) ...<Widget>[
          SizedBox(height: tokens.spaceXs),
          PressScale(
            onTap: photographerUrl == null
                ? null
                : () => launchExternalUrl(photographerUrl),
            semanticLabel: photographerUrl == null
                ? null
                : 'Unsplash-Profil von $photographer öffnen',
            child: DesignText(
              photographerUrl == null
                  ? 'Foto: $photographer'
                  : 'Foto: $photographer · Unsplash',
              style: DesignTextStyle.label,
              color: tokens.mediaForegroundMuted,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }
}
