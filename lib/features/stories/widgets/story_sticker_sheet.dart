import 'dart:async';
import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/di/app_scope.dart';
import '../../../../core/image/image_provider_helper.dart';
import '../../../../core/services/location_service.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../design/theme/design_theme.dart';
import '../../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../../design/widgets/composite/design_list_tile.dart';
import '../../../../design/widgets/composite/design_tab_bar.dart';
import '../../../../design/widgets/composite/design_toast.dart';
import '../../../../design/widgets/foundation/design_text.dart';
import '../../../../design/widgets/primitives/design_avatar.dart';
import '../../../../design/widgets/primitives/design_button.dart';
import '../../../../design/widgets/primitives/design_divider.dart';
import '../../../../design/widgets/primitives/design_spinner.dart';
import '../../../../design/widgets/primitives/design_text_field.dart';
import '../../../../design/widgets/primitives/press_scale.dart';
import '../../chat/services/sticker_cache_service.dart';
import '../../chat/services/sticker_image_processor.dart';
import '../../explore/models/explore_models.dart';
import '../../forum/models/forum_models.dart';
import '../../recipes/models/recipes_models.dart';
import '../../user/models/user_models.dart';
import '../../weather/models/user_weather_location.dart';
import '../../weather/models/weather_models.dart';
import '../models/stories_models.dart';
import '../models/story_editor_models.dart';

/// Öffnet das 4-Tab-Sticker-Sheet des Story-Editors (`Chat`, `Emojis`,
/// `Spezial`, `Interaktiv`) und liefert die neu erzeugte [StoryLayer].
Future<StoryLayer?> showStoryStickerSheet(BuildContext context) {
  return showDesignSheet<StoryLayer>(
    context: context,
    child: const _StoryStickerSheetContent(),
  );
}

String _nextLayerId(String prefix) =>
    '${prefix}_${DateTime.now().microsecondsSinceEpoch}';

class _StoryStickerSheetContent extends StatefulWidget {
  const _StoryStickerSheetContent();

  @override
  State<_StoryStickerSheetContent> createState() =>
      _StoryStickerSheetContentState();
}

class _StoryStickerSheetContentState extends State<_StoryStickerSheetContent> {
  int _tabIndex = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cache = AppScope.maybeOf(context)?.chat.stickerCache;
    if (cache != null) {
      unawaited(cache.init());
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const DesignText(
              'Sticker hinzufügen',
              style: DesignTextStyle.subtitle,
            ),
            SizedBox(height: tokens.spaceMd),
            DesignTabBar(
              size: DesignTabBarSize.compact,
              scrollable: true,
              index: _tabIndex,
              onChanged: (idx) => setState(() => _tabIndex = idx),
              items: const [
                DesignTabBarItem(
                  icon: Icons.sticky_note_2_rounded,
                  label: 'Chat',
                ),
                DesignTabBarItem(
                  icon: Icons.emoji_emotions_rounded,
                  label: 'Emojis',
                ),
                DesignTabBarItem(
                  icon: Icons.auto_awesome_rounded,
                  label: 'Spezial',
                ),
                DesignTabBarItem(
                  icon: Icons.touch_app_rounded,
                  label: 'Interaktiv',
                ),
              ],
            ),
            SizedBox(height: tokens.spaceMd),
            Flexible(
              child: switch (_tabIndex) {
                0 => const _ChatStickerTab(),
                1 => const _EmojiStickerTab(),
                2 => const _SpecialStickerTab(),
                _ => const _InteractiveStickerTab(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Tab 0: Chat-Sticker (aus StickerCacheService + neu aus Galerie)
// =============================================================================

class _ChatStickerTab extends StatefulWidget {
  const _ChatStickerTab();

  @override
  State<_ChatStickerTab> createState() => _ChatStickerTabState();
}

class _ChatStickerTabState extends State<_ChatStickerTab> {
  bool _picking = false;

  Future<void> _addFromGallery(StickerCacheService cache) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      final rawBytes = await file.readAsBytes();
      if (!mounted) return;
      final processed = await prepareStickerImage(
        rawBytes,
        allowFirstFrame: true,
      );
      if (!mounted) return;

      switch (processed) {
        case StickerPrepared():
          final saved = await cache.save(
            bytes: processed.bytes,
            mimeType: processed.mimeType,
            width: processed.width,
            height: processed.height,
            base64Data: processed.base64,
          );
          if (!mounted) return;
          final ar = processed.width > 0 && processed.height > 0
              ? processed.width / processed.height
              : 1.0;
          Navigator.of(context).pop(
            StoryImageStickerLayer(
              id: _nextLayerId('sticker'),
              x: 0.5,
              y: 0.5,
              stickerId: saved.id,
              bytes: processed.bytes,
              aspectRatio: ar,
            ),
          );
        case StickerMissingAlphaError():
          showDesignToast(
            context,
            'Sticker benötigen einen transparenten Hintergrund (PNG oder WebP).',
            tone: DesignToastTone.warning,
          );
        case StickerAnimatedError():
          showDesignToast(
            context,
            'Animierte Sticker werden nicht unterstützt.',
            tone: DesignToastTone.warning,
          );
        case StickerTooLargeError():
          showDesignToast(
            context,
            'Sticker ist zu groß (max. 200 KB).',
            tone: DesignToastTone.danger,
          );
        case StickerInvalidError():
          showDesignToast(
            context,
            'Bild konnte nicht als Sticker gelesen werden.',
            tone: DesignToastTone.danger,
          );
      }
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Bildauswahl fehlgeschlagen.',
          tone: DesignToastTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _pickCached(StickerCacheService cache, CachedSticker sticker) {
    final bytes = base64Decode(sticker.base64);
    unawaited(cache.markUsed(sticker.id));
    final ar = sticker.width > 0 && sticker.height > 0
        ? sticker.width / sticker.height
        : 1.0;
    Navigator.of(context).pop(
      StoryImageStickerLayer(
        id: _nextLayerId('sticker'),
        x: 0.5,
        y: 0.5,
        stickerId: sticker.id,
        bytes: bytes,
        aspectRatio: ar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final cache = AppScope.maybeOf(context)?.chat.stickerCache;
    if (cache == null) {
      return Padding(
        padding: EdgeInsets.all(tokens.spaceLg),
        child: DesignText(
          'Sticker-Speicher nicht verfügbar.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
      );
    }

    return ListenableBuilder(
      listenable: cache,
      builder: (context, _) {
        final stickers = cache.stickers;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: _picking
                  ? const DesignSpinner(size: 20, strokeWidth: 2)
                  : Icon(
                      Icons.add_photo_alternate_rounded,
                      color: tokens.primary,
                    ),
              title: 'Sticker aus Galerie hinzufügen',
              subtitle: 'PNG oder WebP mit transparentem Hintergrund',
              onTap: _picking ? null : () => _addFromGallery(cache),
            ),
            const DesignDivider(),
            if (stickers.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: tokens.spaceXl),
                child: DesignText(
                  'Noch keine gespeicherten Chat-Sticker vorhanden.',
                  style: DesignTextStyle.body,
                  color: tokens.textLow,
                  textAlign: TextAlign.center,
                ),
              )
            else
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.only(
                    top: tokens.spaceMd,
                    bottom: tokens.spaceXl,
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: tokens.spaceMd,
                    crossAxisSpacing: tokens.spaceMd,
                  ),
                  itemCount: stickers.length,
                  itemBuilder: (context, index) {
                    final sticker = stickers[index];
                    final provider = resolveImageProvider(sticker.dataUri);
                    return PressScale(
                      onTap: () => _pickCached(cache, sticker),
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                      semanticLabel: 'Chat-Sticker ${index + 1}',
                      child: Padding(
                        padding: EdgeInsets.all(tokens.spaceXs),
                        child: provider == null
                            ? Icon(
                                Icons.broken_image_rounded,
                                color: tokens.textLow,
                              )
                            : Image(
                                image: provider,
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                              ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

// =============================================================================
// Tab 1: Emojis
// =============================================================================

class _EmojiStickerTab extends StatefulWidget {
  const _EmojiStickerTab();

  @override
  State<_EmojiStickerTab> createState() => _EmojiStickerTabState();
}

class _EmojiStickerTabState extends State<_EmojiStickerTab> {
  final _customController = TextEditingController();

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  void _pickEmoji(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final firstCluster = trimmed.characters.first;
    Navigator.of(context).pop(
      StoryEmojiLayer(
        id: _nextLayerId('emoji'),
        x: 0.5,
        y: 0.5,
        emoji: firstCluster,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: tokens.spaceXl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DesignTextField(
                  controller: _customController,
                  hint: 'Eigenes Emoji eingeben …',
                  onSubmitted: _pickEmoji,
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              DesignButton(
                variant: DesignButtonVariant.filled,
                label: 'Einfügen',
                onPressed: () => _pickEmoji(_customController.text),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            clipBehavior: Clip.none,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 6,
              mainAxisSpacing: tokens.spaceSm,
              crossAxisSpacing: tokens.spaceSm,
            ),
            itemCount: kStoryStickerEmojis.length,
            itemBuilder: (context, index) {
              final emoji = kStoryStickerEmojis[index];
              return PressScale(
                onTap: () => _pickEmoji(emoji),
                borderRadius: BorderRadius.circular(tokens.radiusSm),
                semanticLabel: 'Emoji $emoji',
                child: Center(
                  child: DesignText(
                    emoji,
                    style: DesignTextStyle.title,
                    linkify: false,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Tab 2: Spezial-Sticker (Snapshot zum Zeitpunkt des Posts)
// =============================================================================

enum _SpecialSubView { menu, location, weather }

class _SpecialStickerTab extends StatefulWidget {
  const _SpecialStickerTab();

  @override
  State<_SpecialStickerTab> createState() => _SpecialStickerTabState();
}

class _SpecialStickerTabState extends State<_SpecialStickerTab> {
  _SpecialSubView _view = _SpecialSubView.menu;
  final _searchController = TextEditingController();
  bool _loadingSaved = false;
  bool _busy = false;
  List<UserWeatherLocation> _savedLocations = const [];
  List<LocationSearchResult> _searchResults = const [];
  Timer? _debounce;

  static const _weekdays = [
    'Montag',
    'Dienstag',
    'Mittwoch',
    'Donnerstag',
    'Freitag',
    'Samstag',
    'Sonntag',
  ];

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  String _currentFormattedTime() {
    final scope = AppScope.maybeOf(context);
    final zone = scope?.timeZones.effective ?? 'UTC';
    final wall = instantToWallTime(DateTime.now().toUtc(), zone);
    final hh = wall.hour.toString().padLeft(2, '0');
    final mm = wall.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _currentWeekday() {
    final scope = AppScope.maybeOf(context);
    final zone = scope?.timeZones.effective ?? 'UTC';
    final wall = instantToWallTime(DateTime.now().toUtc(), zone);
    return _weekdays[(wall.weekday - 1).clamp(0, 6)];
  }

  void _insertClockSticker() {
    Navigator.of(context).pop(
      StorySpecialStickerLayer(
        id: _nextLayerId('clock'),
        x: 0.5,
        y: 0.25,
        kind: StorySpecialStickerKind.clock,
        iconEmoji: '🕒',
        primaryText: _currentFormattedTime(),
        secondaryText: _currentWeekday(),
      ),
    );
  }

  Future<void> _openLocationMode(_SpecialSubView mode) async {
    setState(() {
      _view = mode;
      _searchController.clear();
      _searchResults = const [];
    });
    if (_savedLocations.isEmpty && !_loadingSaved) {
      final scope = AppScope.maybeOf(context);
      if (scope == null) return;
      setState(() => _loadingSaved = true);
      try {
        final list = await scope.weatherLocations.list();
        if (mounted) setState(() => _savedLocations = list);
      } catch (_) {
        // Unkritisch; manuelle Suche steht weiterhin bereit.
      } finally {
        if (mounted) setState(() => _loadingSaved = false);
      }
    }
  }

  void _onSearchChanged(String raw) {
    _debounce?.cancel();
    final q = raw.trim();
    if (q.length < 2) {
      setState(() => _searchResults = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 280), () async {
      final scope = AppScope.maybeOf(context);
      if (scope == null || !mounted) return;
      try {
        final found = await scope.weather.searchLocations(q);
        if (mounted) setState(() => _searchResults = found);
      } catch (_) {
        // Ignorieren; Freitext-Übernahme bleibt bei Standort möglich.
      }
    });
  }

  void _selectLocationForSticker({
    required String label,
    String? citySlug,
    double? lat,
    double? lon,
  }) {
    if (_view == _SpecialSubView.location) {
      Navigator.of(context).pop(
        StorySpecialStickerLayer(
          id: _nextLayerId('loc'),
          x: 0.5,
          y: 0.3,
          kind: StorySpecialStickerKind.location,
          iconEmoji: '📍',
          primaryText: label,
        ),
      );
      return;
    }
    unawaited(
      _fetchAndInsertWeather(
        label: label,
        citySlug: citySlug,
        lat: lat,
        lon: lon,
      ),
    );
  }

  Future<void> _useCurrentGps() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final pos = await LocationService.determinePosition();
      if (!mounted) return;
      if (_view == _SpecialSubView.location) {
        final coords =
            '${pos.latitude.toStringAsFixed(3)}°, '
            '${pos.longitude.toStringAsFixed(3)}°';
        Navigator.of(context).pop(
          StorySpecialStickerLayer(
            id: _nextLayerId('loc'),
            x: 0.5,
            y: 0.3,
            kind: StorySpecialStickerKind.location,
            iconEmoji: '📍',
            primaryText: coords,
          ),
        );
        return;
      }
      await _fetchAndInsertWeather(
        label: 'Aktueller Standort',
        lat: pos.latitude,
        lon: pos.longitude,
      );
    } on LocationServicesOffException {
      if (mounted) {
        showDesignToast(
          context,
          'Standortdienste sind deaktiviert. Bitte Ort unten suchen.',
          tone: DesignToastTone.warning,
        );
      }
    } on LocationPermissionDeniedException {
      if (mounted) {
        showDesignToast(
          context,
          'Standortberechtigung abgelehnt. Bitte Ort unten suchen.',
          tone: DesignToastTone.warning,
        );
      }
    } on LocationPermissionDeniedForeverException {
      if (mounted) {
        showDesignToast(
          context,
          'Standort dauerhaft gesperrt. Bitte Ort unten suchen.',
          tone: DesignToastTone.warning,
        );
      }
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'GPS-Standort konnte nicht ermittelt werden.',
          tone: DesignToastTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _fetchAndInsertWeather({
    required String label,
    String? citySlug,
    double? lat,
    double? lon,
  }) async {
    final scope = AppScope.maybeOf(context);
    if (scope == null) return;
    setState(() => _busy = true);
    try {
      final response = await scope.weather.getWeather(
        citySlug: citySlug,
        lat: lat,
        lon: lon,
      );
      if (!mounted) return;
      final current = response.data.current;
      final temp = current?.temperatureC;
      final tempLabel = temp != null ? '${temp.round()} °C' : '-- °C';
      final emoji = _weatherCodeEmoji(current?.weatherCode);
      final cond = current?.condition?.trim();
      final subtitle = (cond != null && cond.isNotEmpty)
          ? '$label · $cond'
          : label;

      Navigator.of(context).pop(
        StorySpecialStickerLayer(
          id: _nextLayerId('weather'),
          x: 0.5,
          y: 0.28,
          kind: StorySpecialStickerKind.weather,
          iconEmoji: emoji,
          primaryText: tempLabel,
          secondaryText: subtitle,
        ),
      );
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Wetterdaten konnten nicht geladen werden.',
          tone: DesignToastTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _weatherCodeEmoji(int? code) {
    if (code == null) return '🌤️';
    if (code == 0) return '☀️';
    if (code <= 2) return '⛅';
    if (code == 3) return '☁️';
    if (code >= 45 && code <= 48) return '🌫️';
    if (code >= 51 && code <= 67) return '🌧️';
    if (code >= 71 && code <= 77) return '❄️';
    if (code >= 80 && code <= 82) return '🌦️';
    if (code >= 85 && code <= 86) return '❄️';
    if (code >= 95) return '⛈️';
    return '🌤️';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (_view == _SpecialSubView.menu) {
      return SingleChildScrollView(
        padding: EdgeInsets.only(bottom: tokens.spaceXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignText(
              'Momentaufnahmen zum Zeitpunkt des Posts (werden fest ins Bild eingebettet).',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceMd),
            DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(Icons.schedule_rounded, color: tokens.primary),
              title: 'Uhrzeit (${_currentFormattedTime()})',
              subtitle: 'Aktuelle Uhrzeit in deiner Zeitzone',
              onTap: _insertClockSticker,
            ),
            const DesignDivider(),
            DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(Icons.place_rounded, color: tokens.primary),
              title: 'Standort',
              subtitle: 'GPS-Position, Ortssuche oder eigener Ortsname',
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tokens.textLow,
              ),
              onTap: () => _openLocationMode(_SpecialSubView.location),
            ),
            const DesignDivider(),
            DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(Icons.wb_sunny_rounded, color: tokens.primary),
              title: 'Wetter am Standort',
              subtitle: 'Aktuelle Temperatur & Wetterlage als Snapshot',
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tokens.textLow,
              ),
              onTap: () => _openLocationMode(_SpecialSubView.weather),
            ),
          ],
        ),
      );
    }

    final isWeather = _view == _SpecialSubView.weather;
    final typed = _searchController.text.trim();

    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: tokens.spaceXl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DesignButton(
                variant: DesignButtonVariant.ghost,
                label: 'Zurück',
                icon: Icons.arrow_back_rounded,
                onPressed: _busy
                    ? null
                    : () => setState(() => _view = _SpecialSubView.menu),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  isWeather ? 'Ort für Wetter wählen' : 'Standort wählen',
                  style: DesignTextStyle.label,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_busy) const DesignSpinner(size: 18, strokeWidth: 2),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          DesignListTile(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            leading: Icon(Icons.my_location_rounded, color: tokens.primary),
            title: 'Aktuellen GPS-Standort nutzen',
            onTap: _busy ? null : _useCurrentGps,
          ),
          SizedBox(height: tokens.spaceSm),
          DesignTextField(
            controller: _searchController,
            hint: isWeather
                ? 'Stadt suchen (z. B. Berlin) …'
                : 'Ort suchen oder frei eingeben …',
            prefixIcon: Icons.search_rounded,
            enabled: !_busy,
            onChanged: (v) {
              setState(() {});
              _onSearchChanged(v);
            },
          ),
          if (!isWeather && typed.isNotEmpty) ...[
            SizedBox(height: tokens.spaceSm),
            DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(
                Icons.edit_location_alt_rounded,
                color: tokens.primary,
              ),
              title: '„$typed“ verwenden',
              subtitle: 'Als freien Standort-Text übernehmen',
              onTap: _busy
                  ? null
                  : () => _selectLocationForSticker(label: typed),
            ),
          ],
          if (_searchResults.isNotEmpty) ...[
            SizedBox(height: tokens.spaceMd),
            for (final loc in _searchResults)
              DesignListTile(
                padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                leading: Icon(
                  Icons.location_city_rounded,
                  color: tokens.textLow,
                ),
                title: loc.name,
                subtitle: loc.state,
                onTap: _busy
                    ? null
                    : () => _selectLocationForSticker(
                        label: loc.name,
                        citySlug: loc.slug,
                        lat: loc.lat,
                        lon: loc.lon,
                      ),
              ),
          ] else if (_savedLocations.isNotEmpty) ...[
            SizedBox(height: tokens.spaceMd),
            DesignText(
              'Gespeicherte Wetter-Orte',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceXs),
            for (final saved in _savedLocations)
              DesignListTile(
                padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                leading: Icon(Icons.bookmark_rounded, color: tokens.primary),
                title: saved.name,
                onTap: _busy
                    ? null
                    : () => _selectLocationForSticker(
                        label: saved.name,
                        citySlug: saved.slug,
                        lat: saved.lat,
                        lon: saved.lon,
                      ),
              ),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// Tab 3: Interaktive Sticker (@Mention, öffentl. Forum-Post, Entdecken, Rezept)
// =============================================================================

enum _InteractiveSubView { menu, mention, forum, explore, recipe }

class _InteractiveStickerTab extends StatefulWidget {
  const _InteractiveStickerTab();

  @override
  State<_InteractiveStickerTab> createState() => _InteractiveStickerTabState();
}

class _InteractiveStickerTabState extends State<_InteractiveStickerTab> {
  _InteractiveSubView _view = _InteractiveSubView.menu;
  final _searchController = TextEditingController();
  bool _loading = false;

  List<UserBasePublic> _users = const [];
  List<FeedPost> _publicPosts = const [];
  List<ExplorePlace> _places = const [];
  List<RecipeListItem> _recipes = const [];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openMode(_InteractiveSubView view) async {
    setState(() {
      _view = view;
      _searchController.clear();
      _loading = true;
    });
    final scope = AppScope.maybeOf(context);
    if (scope == null) {
      setState(() => _loading = false);
      return;
    }

    try {
      switch (view) {
        case _InteractiveSubView.mention:
          final users = await scope.user.listAll();
          if (mounted) setState(() => _users = users);
        case _InteractiveSubView.forum:
          final forums = await scope.forum.listAll();
          final publicForumNames = <String, String>{
            for (final f in forums)
              if (!f.isTripLinked) f.id: f.name,
          };
          final feed = await scope.forum.getFeed(limit: 40);
          final filtered = [
            for (final post in feed.data)
              if (!post.isDraft && publicForumNames.containsKey(post.forumId))
                post,
          ];
          if (mounted) setState(() => _publicPosts = filtered);
        case _InteractiveSubView.explore:
          final resp = await scope.explore.list(limit: 40);
          if (mounted) setState(() => _places = resp.data);
        case _InteractiveSubView.recipe:
          final resp = await scope.recipes.list(limit: 40);
          final published = [
            for (final r in resp.data)
              if (!r.isDraft) r,
          ];
          if (mounted) setState(() => _recipes = published);
        case _InteractiveSubView.menu:
          break;
      }
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Inhalte konnten nicht geladen werden.',
          tone: DesignToastTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static String _postPreviewLabel(FeedPost post) {
    final title = post.title?.trim();
    if (title != null && title.isNotEmpty) return title;
    final text = post.text?.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text != null && text.isNotEmpty) {
      return text.length > 72 ? '${text.substring(0, 72)}…' : text;
    }
    return switch (post.type) {
      'music' => 'Musik-Beitrag',
      'video' => 'Video-Beitrag',
      'web' => 'Web-Beitrag',
      _ => 'Foren-Beitrag',
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (_view == _InteractiveSubView.menu) {
      return SingleChildScrollView(
        padding: EdgeInsets.only(bottom: tokens.spaceXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignText(
              'Im Story-Viewer antippbar – öffnet nach Bestätigung direkt das Ziel.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceMd),
            DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(
                Icons.alternate_email_rounded,
                color: tokens.primary,
              ),
              title: 'Person erwähnen (@Mention)',
              subtitle: 'Benachrichtigt die Person und verlinkt ihr Profil',
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tokens.textLow,
              ),
              onTap: () => _openMode(_InteractiveSubView.mention),
            ),
            const DesignDivider(),
            DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(Icons.forum_rounded, color: tokens.primary),
              title: 'Foren-Beitrag verlinken',
              subtitle: 'Vorschaukarte aus öffentlichen Foren',
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tokens.textLow,
              ),
              onTap: () => _openMode(_InteractiveSubView.forum),
            ),
            const DesignDivider(),
            DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(Icons.explore_rounded, color: tokens.primary),
              title: 'Entdecken-Empfehlung verlinken',
              subtitle: 'Gastronomie- oder Freizeit-Ort mit Vorschau',
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tokens.textLow,
              ),
              onTap: () => _openMode(_InteractiveSubView.explore),
            ),
            const DesignDivider(),
            DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(
                Icons.restaurant_menu_rounded,
                color: tokens.primary,
              ),
              title: 'Rezept verlinken',
              subtitle: 'Veröffentlichtes Rezept mit Vorschaukarte',
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tokens.textLow,
              ),
              onTap: () => _openMode(_InteractiveSubView.recipe),
            ),
          ],
        ),
      );
    }

    final query = _searchController.text.trim().toLowerCase();
    final headerTitle = switch (_view) {
      _InteractiveSubView.mention => 'Person erwähnen',
      _InteractiveSubView.forum => 'Öffentlichen Beitrag wählen',
      _InteractiveSubView.explore => 'Entdecken-Ort wählen',
      _InteractiveSubView.recipe => 'Rezept wählen',
      _InteractiveSubView.menu => '',
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            DesignButton(
              variant: DesignButtonVariant.ghost,
              label: 'Zurück',
              icon: Icons.arrow_back_rounded,
              onPressed: () => setState(() => _view = _InteractiveSubView.menu),
            ),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: DesignText(
                headerTitle,
                style: DesignTextStyle.label,
                color: tokens.textHigh,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.spaceSm),
        DesignTextField(
          controller: _searchController,
          hint: 'Filtern …',
          prefixIcon: Icons.search_rounded,
          onChanged: (_) => setState(() {}),
        ),
        SizedBox(height: tokens.spaceSm),
        if (_loading)
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceXl),
            child: const Center(child: DesignSpinner()),
          )
        else
          Flexible(child: _buildFilteredList(context, query)),
      ],
    );
  }

  Widget _buildFilteredList(BuildContext context, String query) {
    final tokens = DesignTheme.of(context);
    switch (_view) {
      case _InteractiveSubView.mention:
        final items = [
          for (final u in _users)
            if (query.isEmpty || u.displayName.toLowerCase().contains(query)) u,
        ];
        if (items.isEmpty) return _emptyHint(tokens);
        return ListView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.only(bottom: tokens.spaceXl),
          itemCount: items.length,
          itemBuilder: (context, idx) {
            final u = items[idx];
            return DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: DesignAvatar(
                imageUrl: u.image,
                name: u.displayName,
                size: 36,
              ),
              title: u.displayName,
              onTap: () => Navigator.of(context).pop(
                StoryInteractiveLayer(
                  id: _nextLayerId('mention'),
                  x: 0.5,
                  y: 0.45,
                  overlayType: StoryOverlayType.mention,
                  targetId: u.id,
                  title: '@${u.displayName}',
                ),
              ),
            );
          },
        );

      case _InteractiveSubView.forum:
        final items = [
          for (final p in _publicPosts)
            if (query.isEmpty ||
                _postPreviewLabel(p).toLowerCase().contains(query) ||
                (p.forumName?.toLowerCase().contains(query) ?? false))
              p,
        ];
        if (items.isEmpty) return _emptyHint(tokens);
        return ListView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.only(bottom: tokens.spaceXl),
          itemCount: items.length,
          itemBuilder: (context, idx) {
            final p = items[idx];
            final label = _postPreviewLabel(p);
            final forumLabel = p.forumName?.trim().isNotEmpty == true
                ? 'Forum · ${p.forumName}'
                : 'Foren-Beitrag';
            return DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(Icons.forum_rounded, color: tokens.primary),
              title: label,
              subtitle: forumLabel,
              onTap: () => Navigator.of(context).pop(
                StoryInteractiveLayer(
                  id: _nextLayerId('post'),
                  x: 0.5,
                  y: 0.65,
                  overlayType: StoryOverlayType.forumPost,
                  targetId: p.id,
                  parentId: p.forumId,
                  title: label,
                  subtitle: forumLabel,
                ),
              ),
            );
          },
        );

      case _InteractiveSubView.explore:
        final items = [
          for (final p in _places)
            if (query.isEmpty ||
                p.name.toLowerCase().contains(query) ||
                (p.address?.toLowerCase().contains(query) ?? false))
              p,
        ];
        if (items.isEmpty) return _emptyHint(tokens);
        return ListView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.only(bottom: tokens.spaceXl),
          itemCount: items.length,
          itemBuilder: (context, idx) {
            final p = items[idx];
            final catLabel = p.category == 'gastronomy'
                ? 'Entdecken · Gastronomie'
                : 'Entdecken · Freizeit';
            return DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(Icons.place_rounded, color: tokens.primary),
              title: p.name,
              subtitle: p.address ?? catLabel,
              onTap: () => Navigator.of(context).pop(
                StoryInteractiveLayer(
                  id: _nextLayerId('place'),
                  x: 0.5,
                  y: 0.65,
                  overlayType: StoryOverlayType.explorePlace,
                  targetId: p.id,
                  title: p.name,
                  subtitle: catLabel,
                ),
              ),
            );
          },
        );

      case _InteractiveSubView.recipe:
        final items = [
          for (final r in _recipes)
            if (query.isEmpty ||
                r.title.toLowerCase().contains(query) ||
                r.categoryLabel.toLowerCase().contains(query))
              r,
        ];
        if (items.isEmpty) return _emptyHint(tokens);
        return ListView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.only(bottom: tokens.spaceXl),
          itemCount: items.length,
          itemBuilder: (context, idx) {
            final r = items[idx];
            final sub = 'Rezept · ${r.categoryLabel}';
            return DesignListTile(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              leading: Icon(
                Icons.restaurant_menu_rounded,
                color: tokens.primary,
              ),
              title: r.title,
              subtitle: sub,
              onTap: () => Navigator.of(context).pop(
                StoryInteractiveLayer(
                  id: _nextLayerId('recipe'),
                  x: 0.5,
                  y: 0.65,
                  overlayType: StoryOverlayType.recipe,
                  targetId: r.id,
                  title: r.title,
                  subtitle: sub,
                ),
              ),
            );
          },
        );

      case _InteractiveSubView.menu:
        return const SizedBox.shrink();
    }
  }

  Widget _emptyHint(dynamic tokens) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.spaceXl),
      child: DesignText(
        'Keine passenden Einträge gefunden.',
        style: DesignTextStyle.body,
        color: tokens.textLow,
        textAlign: TextAlign.center,
      ),
    );
  }
}
