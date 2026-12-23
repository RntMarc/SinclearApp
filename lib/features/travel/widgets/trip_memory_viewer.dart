import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/image_provider_helper.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/base64_helper.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_media_viewer.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/trip_memory_models.dart';
import '../services/memory_downloader.dart';
import '../travel_error_messages.dart';

/// Vollbild-Viewer für Reise-Erinnerungen auf Basis von [DesignMediaViewer].
///
/// Lädt bei Low-Data-Vorschaubildern automatisch die volle Qualität nach,
/// erlaubt das direkte Speichern auf dem Gerät, Melden sowie (für Ersteller,
/// Reiseleiter oder Admins) das Lösen aus den Reise-Erinnerungen.
class TripMemoryViewer extends StatefulWidget {
  final List<TripMemory> memories;
  final int initialIndex;
  final String timezone;
  final VoidCallback? onDetached;

  const TripMemoryViewer({
    super.key,
    required this.memories,
    required this.initialIndex,
    required this.timezone,
    this.onDetached,
  });

  @override
  State<TripMemoryViewer> createState() => _TripMemoryViewerState();
}

class _TripMemoryViewerState extends State<TripMemoryViewer> {
  late final List<TripMemory> _items;
  late int _currentIndex;
  final Map<String, Uint8List> _fullBytesById = {};
  final Set<String> _loadingFullIds = {};
  bool _saving = false;
  bool _detaching = false;

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.memories);
    _currentIndex = widget.initialIndex.clamp(0, _items.length - 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_ensureFullLoaded(_items[_currentIndex]));
    });
  }

  Future<Uint8List?> _ensureFullLoaded(TripMemory memory) async {
    final cached = _fullBytesById[memory.id];
    if (cached != null) return cached;

    final parsed = parseImageSource(memory.image);
    if (!parsed.isPreview || parsed.fullQualityHash == null) {
      if (memory.image.isEmpty) return null;
      try {
        final bytes = decodeBase64Image(memory.image);
        _fullBytesById[memory.id] = bytes;
        return bytes;
      } catch (_) {
        return null;
      }
    }

    if (!_loadingFullIds.add(memory.id)) return null;
    try {
      final bytes = await AppScope.of(
        context,
      ).media.loadFullQuality(parsed.fullQualityHash!);
      if (!mounted) return bytes;
      if (bytes != null) {
        setState(() => _fullBytesById[memory.id] = bytes);
      }
      return bytes;
    } catch (_) {
      return null;
    } finally {
      _loadingFullIds.remove(memory.id);
    }
  }

  Future<void> _saveCurrent() async {
    if (_saving || _items.isEmpty) return;
    final memory = _items[_currentIndex];
    setState(() => _saving = true);
    try {
      final bytes = await _ensureFullLoaded(memory);
      if (bytes == null || bytes.isEmpty) {
        throw StateError('Bilddaten konnten nicht geladen werden.');
      }
      final ext = _detectExtension(bytes);
      final mime = switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
      final shortId = memory.id.length > 8
          ? memory.id.substring(0, 8)
          : memory.id;
      final filename = 'erinnerung_${memory.displayDay}_$shortId.$ext';
      await saveMemoryImageToDevice(
        bytes: bytes,
        filename: filename,
        mimeType: mime,
      );
      if (!mounted) return;
      showDesignToast(context, 'Bild gespeichert.');
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, 'Speichern fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _reportCurrent() async {
    final memory = _items[_currentIndex];
    final currentUserId = AppScope.of(context).auth.userId;
    await showModerationRequestSheet(
      context,
      objectType: ModerationObjectType.story,
      objectId: memory.id,
      objectName: memory.displayName.isNotEmpty
          ? 'Erinnerung von ${memory.displayName}'
          : 'Reise-Erinnerung',
      isOwn: currentUserId == memory.userId,
    );
  }

  Future<void> _confirmDetach() async {
    final memory = _items[_currentIndex];
    if (!memory.canDetach || _detaching) return;
    final tokens = DesignTheme.of(context);
    final confirmed = await showDesignSheet<bool>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DesignText(
            'Aus Erinnerungen entfernen?',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceSm),
          DesignText(
            'Die Verknüpfung zur Reise wird gelöst. Die Story selbst wird '
            'dadurch nicht sofort gelöscht.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceLg),
          Row(
            children: [
              Expanded(
                child: DesignButton(
                  variant: DesignButtonVariant.outlined,
                  label: 'Abbrechen',
                  onPressed: () => Navigator.pop(context, false),
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: DesignButton(
                  variant: DesignButtonVariant.filled,
                  label: 'Entfernen',
                  onPressed: () => Navigator.pop(context, true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _detaching = true);
    try {
      await AppScope.of(context).stories.removeMemoryTrip(memory.id);
      if (!mounted) return;
      widget.onDetached?.call();
      showDesignToast(context, 'Aus Erinnerungen entfernt.');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _detaching = false);
      showDesignToast(context, travelErrorMessage(e));
    } catch (_) {
      if (!mounted) return;
      setState(() => _detaching = false);
      showDesignToast(context, 'Konnte nicht entfernt werden.');
    }
  }

  static String _detectExtension(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'webp';
    }
    return 'jpg';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final current = _items[_currentIndex];

    return Scaffold(
      body: DesignMediaViewer(
        itemCount: _items.length,
        initialIndex: _currentIndex,
        onPageChanged: (index) {
          setState(() => _currentIndex = index);
          unawaited(_ensureFullLoaded(_items[index]));
        },
        actions: [
          PressScale(
            onTap: _saving ? null : _saveCurrent,
            semanticLabel: 'Bild speichern',
            child: Padding(
              padding: EdgeInsets.all(tokens.spaceXs),
              child: _saving
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: DesignSpinner(
                        strokeWidth: 2,
                        color: tokens.mediaForeground,
                      ),
                    )
                  : Icon(Icons.download_rounded, color: tokens.mediaForeground),
            ),
          ),
          if (current.canDetach)
            PressScale(
              onTap: _detaching ? null : _confirmDetach,
              semanticLabel: 'Aus Erinnerungen entfernen',
              child: Padding(
                padding: EdgeInsets.all(tokens.spaceXs),
                child: Icon(
                  Icons.link_off_rounded,
                  color: tokens.mediaForeground,
                ),
              ),
            ),
          PressScale(
            onTap: _reportCurrent,
            semanticLabel: 'Erinnerung melden',
            child: Padding(
              padding: EdgeInsets.all(tokens.spaceXs),
              child: Icon(Icons.flag_rounded, color: tokens.mediaForeground),
            ),
          ),
        ],
        itemBuilder: (context, index) {
          final memory = _items[index];
          final full = _fullBytesById[memory.id];
          final provider = full != null
              ? MemoryImage(full)
              : resolveImageProvider(memory.image);
          if (provider == null) {
            return Icon(
              Icons.broken_image_rounded,
              color: tokens.mediaForegroundSubtle,
              size: 48,
            );
          }
          return InteractiveViewer(
            maxScale: 4,
            child: Image(
              image: provider,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Icon(
                Icons.broken_image_rounded,
                color: tokens.mediaForegroundSubtle,
                size: 48,
              ),
            ),
          );
        },
        footerBuilder: (context, index) {
          final memory = _items[index];
          final formattedTime = _formatTimestamp(memory.createdAt);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (memory.displayName.isNotEmpty)
                DesignText(
                  memory.displayName,
                  style: DesignTextStyle.body,
                  color: tokens.mediaForeground,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                '$formattedTime · ${widget.timezone}',
                style: DesignTextStyle.label,
                color: tokens.mediaForegroundMuted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                linkify: false,
              ),
              if (memory.caption != null && memory.caption!.isNotEmpty) ...[
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  memory.caption!,
                  style: DesignTextStyle.body,
                  color: tokens.mediaForeground,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  String _formatTimestamp(String rawUtc) {
    try {
      final normalized = rawUtc.contains('T')
          ? rawUtc
          : '${rawUtc.replaceFirst(' ', 'T')}Z';
      final instant = parseApiInstant(normalized);
      return formatDateTimeInZone(instant, widget.timezone);
    } catch (_) {
      return rawUtc;
    }
  }
}
