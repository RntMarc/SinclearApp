import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/doomlings_models.dart';
import '../services/doomlings_card_cache_service.dart';
import '../services/doomlings_service.dart';

/// Rendert eine Doomlings-Originalkarte aus dem geschützten lokalen Cache.
///
/// Ist in den Einstellungen Deutsch aktiv, blendet die Karte zusätzlich den
/// übersetzten Namen (und bei großen Karten den deutschen Text) kontrastreich
/// ein.
class DoomlingsCardTile extends StatefulWidget {
  const DoomlingsCardTile({
    super.key,
    required this.card,
    required this.cache,
    this.width = 128,
    this.thumb = true,
    this.highlighted = false,
    this.disabled = false,
    this.onTap,
    this.onLongPress,
  });

  final DoomlingsCard card;
  final DoomlingsCardCacheService cache;
  final double width;
  final bool thumb;
  final bool highlighted;
  final bool disabled;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<DoomlingsCardTile> createState() => _DoomlingsCardTileState();
}

class _DoomlingsCardTileState extends State<DoomlingsCardTile> {
  Uint8List? _bytes;
  bool _loading = true;
  int _loadedGen = -1;

  @override
  void initState() {
    super.initState();
    widget.cache.addListener(_onCacheChanged);
    _load();
  }

  @override
  void didUpdateWidget(covariant DoomlingsCardTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.card.cardKey != widget.card.cardKey ||
        oldWidget.thumb != widget.thumb ||
        _loadedGen != widget.cache.cacheGeneration) {
      _load();
    }
  }

  @override
  void dispose() {
    widget.cache.removeListener(_onCacheChanged);
    super.dispose();
  }

  void _onCacheChanged() {
    if (!mounted) return;
    if (_loadedGen != widget.cache.cacheGeneration) {
      _load();
    } else {
      setState(() {});
    }
  }

  Future<void> _load() async {
    final gen = widget.cache.cacheGeneration;
    _loadedGen = gen;
    if (mounted) {
      setState(() => _loading = true);
    }
    final bytes = await widget.cache.getCardImage(
      widget.card.cardKey,
      imageHash: widget.card.imageHash,
      thumb: widget.thumb,
    );
    if (!mounted || _loadedGen != gen) return;
    setState(() {
      _bytes = bytes;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final height = widget.width * 1.4;
    final lang = widget.cache.language;
    final isGerman = lang == DoomlingsCardLanguage.german;
    final borderColor = widget.highlighted ? tokens.primary : tokens.border;

    final cardBody = AnimatedOpacity(
      duration: tokens.durationFast,
      opacity: widget.disabled ? 0.5 : 1.0,
      child: Container(
        width: widget.width,
        height: height,
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          border: Border.all(
            color: borderColor,
            width: widget.highlighted ? 2.5 : 1.0,
          ),
          boxShadow: widget.highlighted
              ? tokens.glowShadow
              : tokens.surfaceShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusSm - 1),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_bytes != null)
                Image.memory(_bytes!, fit: BoxFit.cover, gaplessPlayback: true)
              else if (_loading)
                Center(child: DesignSpinner(size: 20, color: tokens.primary))
              else
                _FallbackCardFace(card: widget.card, lang: lang),
              if (isGerman && _bytes != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.spaceXs,
                      vertical: tokens.spaceXs,
                    ),
                    color: tokens.mediaScrim,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (widget.card.pointsLabel.isNotEmpty) ...[
                              DesignBadge(
                                label: widget.card.pointsLabel,
                                color: tokens.primary,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Expanded(
                              child: DesignText(
                                widget.card.nameDe,
                                style: DesignTextStyle.label,
                                color: tokens.mediaForeground,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                linkify: false,
                              ),
                            ),
                          ],
                        ),
                        if (widget.card.textDe.isNotEmpty &&
                            widget.width >= 150)
                          DesignText(
                            widget.card.textDe,
                            style: DesignTextStyle.label,
                            color: tokens.mediaForegroundMuted,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            linkify: false,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (widget.onTap == null && widget.onLongPress == null) {
      return cardBody;
    }

    return GestureDetector(
      onLongPress: widget.onLongPress,
      child: PressScale(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(tokens.radiusSm),
        semanticLabel: widget.card.name(lang),
        child: cardBody,
      ),
    );
  }
}

class _FallbackCardFace extends StatelessWidget {
  const _FallbackCardFace({required this.card, required this.lang});

  final DoomlingsCard card;
  final DoomlingsCardLanguage lang;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.all(tokens.spaceSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (card.pointsLabel.isNotEmpty)
                DesignBadge(label: card.pointsLabel, color: tokens.primary),
              const Spacer(),
              DesignText(
                doomlingsColorLabelDe(card.primaryColor),
                style: DesignTextStyle.label,
                color: tokens.textLow,
                linkify: false,
              ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          DesignText(
            card.name(lang),
            style: DesignTextStyle.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceXs),
          Expanded(
            child: DesignText(
              card.text(lang),
              style: DesignTextStyle.label,
              color: tokens.textLow,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              linkify: false,
            ),
          ),
        ],
      ),
    );
  }
}

String doomlingsColorLabelDe(String color) => switch (color) {
  'blue' => 'Blau',
  'green' => 'Grün',
  'red' => 'Rot',
  'purple' => 'Violett',
  _ => 'Farblos',
};

String doomlingsTypeLabelDe(String type) => switch (type) {
  'trait' => 'Eigenschaft',
  'age' => 'Ära',
  'catastrophe' => 'Katastrophe',
  _ => type,
};

String doomlingsSubtypeLabelDe(String subtype) => switch (subtype) {
  'dominant' => 'Dominant ★',
  'action' => 'Aktion (A)',
  'play_when' => 'Play When',
  'drop_of_life' => 'Tropfen des Lebens',
  'persistent' => 'Dauerhaft',
  'gene_pool' => 'Genpool',
  'catastrophe' => 'Katastrophe',
  'worlds_end' => 'Weltende',
  'effectless' => 'Ohne Effekt',
  'requirement' => 'Voraussetzung',
  _ => subtype,
};

/// Öffnet das Detail-Sheet für eine Karte (großes Originalbild + EN/DE-Texte).
Future<void> showDoomlingsCardDetailSheet(
  BuildContext context, {
  required DoomlingsCard card,
  required DoomlingsCardCacheService cache,
}) {
  return showDesignSheet<void>(
    context: context,
    child: Builder(
      builder: (ctx) {
        final tokens = DesignTheme.of(ctx);
        final lang = cache.language;
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DesignText(
                card.name(lang),
                style: DesignTextStyle.subtitle,
                linkify: false,
              ),
              if (card.nameEn != card.nameDe) ...[
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  lang == DoomlingsCardLanguage.german
                      ? card.nameEn
                      : card.nameDe,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  linkify: false,
                ),
              ],
              SizedBox(height: tokens.spaceMd),
              Center(
                child: DoomlingsCardTile(
                  card: card,
                  cache: cache,
                  width: 220,
                  thumb: false,
                ),
              ),
              SizedBox(height: tokens.spaceMd),
              Wrap(
                spacing: tokens.spaceXs,
                runSpacing: tokens.spaceXs,
                children: [
                  DesignBadge(label: doomlingsTypeLabelDe(card.cardType)),
                  for (final col in card.colors)
                    DesignBadge(
                      label: doomlingsColorLabelDe(col),
                      color: tokens.surfaceVariant,
                    ),
                  if (card.pointsLabel.isNotEmpty)
                    DesignBadge(
                      label: '${card.pointsLabel} Pkt.',
                      color: tokens.primary,
                    ),
                  for (final sub in card.subtypes)
                    DesignBadge(
                      label: doomlingsSubtypeLabelDe(sub),
                      color: sub == 'dominant'
                          ? tokens.warning
                          : tokens.surfaceVariant,
                    ),
                ],
              ),
              SizedBox(height: tokens.spaceMd),
              const DesignDivider(),
              SizedBox(height: tokens.spaceMd),
              if (card.text(lang).isNotEmpty) ...[
                DesignText(
                  lang == DoomlingsCardLanguage.german
                      ? 'Effekt (Deutsch)'
                      : 'Effect (English – Original)',
                  style: DesignTextStyle.label,
                  color: tokens.primary,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  card.text(lang),
                  style: DesignTextStyle.body,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceMd),
              ],
              if (card.finalCatastrophe(lang) != null &&
                  card.finalCatastrophe(lang)!.isNotEmpty) ...[
                DesignText(
                  lang == DoomlingsCardLanguage.german
                      ? 'Letzte Katastrophe (Weltende)'
                      : "Final Catastrophe (World's End)",
                  style: DesignTextStyle.label,
                  color: tokens.warning,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  card.finalCatastrophe(lang)!,
                  style: DesignTextStyle.body,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceMd),
              ],
              // Zeige jeweils die andere Sprache als Referenz darunter
              if (card.textEn.isNotEmpty && card.textDe.isNotEmpty) ...[
                DesignText(
                  lang == DoomlingsCardLanguage.german
                      ? 'Originaltext (Englisch)'
                      : 'Deutsche Übersetzung',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  lang == DoomlingsCardLanguage.german
                      ? card.textEn
                      : card.textDe,
                  style: DesignTextStyle.body,
                  color: tokens.textLow,
                  linkify: false,
                ),
                if (card.finalCatastropheEn != null &&
                    card.finalCatastropheDe != null) ...[
                  SizedBox(height: tokens.spaceXs),
                  DesignText(
                    lang == DoomlingsCardLanguage.german
                        ? 'Final Catastrophe: ${card.finalCatastropheEn!}'
                        : 'Letzte Katastrophe: ${card.finalCatastropheDe!}',
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                    linkify: false,
                  ),
                ],
              ],
              SizedBox(height: tokens.spaceMd),
              DesignText(
                'Karten-Key: ${card.cardKey}',
                style: DesignTextStyle.label,
                color: tokens.textLow,
                linkify: false,
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Immer zugreifbares Compendium-Sheet (auch direkt aus einer laufenden Partie).
Future<void> showDoomlingsCompendiumSheet(
  BuildContext context, {
  required DoomlingsService service,
}) {
  return showDesignSheet<void>(
    context: context,
    child: Builder(
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.78,
        child: DoomlingsCompendiumBrowser(service: service),
      ),
    ),
  );
}

/// Wiederverwendbarer Compendium-Browser für den Hub-Tab und das In-Game-Sheet.
class DoomlingsCompendiumBrowser extends StatefulWidget {
  const DoomlingsCompendiumBrowser({
    super.key,
    required this.service,
    this.onPickCard,
  });

  final DoomlingsService service;
  final ValueChanged<DoomlingsCard>? onPickCard;

  @override
  State<DoomlingsCompendiumBrowser> createState() =>
      _DoomlingsCompendiumBrowserState();
}

class _DoomlingsCompendiumBrowserState
    extends State<DoomlingsCompendiumBrowser> {
  final TextEditingController _search = TextEditingController();
  DoomlingsCatalog? _catalog;
  bool _loading = true;
  String? _error;
  String _typeFilter = 'all';
  String _colorFilter = 'all';

  @override
  void initState() {
    super.initState();
    widget.service.cardCache.addListener(_onCacheChange);
    _load();
  }

  @override
  void dispose() {
    widget.service.cardCache.removeListener(_onCacheChange);
    _search.dispose();
    super.dispose();
  }

  void _onCacheChange() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cat = await widget.service.getCatalog();
      if (!mounted) return;
      setState(() {
        _catalog = cat;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Kartenkatalog konnte nicht geladen werden.';
        _loading = false;
      });
    }
  }

  List<DoomlingsCard> _filtered() {
    final cards = _catalog?.cards ?? const <DoomlingsCard>[];
    final q = _search.text.trim().toLowerCase();
    return cards.where((c) {
      if (_typeFilter != 'all' && c.cardType != _typeFilter) return false;
      if (_colorFilter != 'all' && !c.colors.contains(_colorFilter)) {
        return false;
      }
      if (q.isEmpty) return true;
      return c.nameEn.toLowerCase().contains(q) ||
          c.nameDe.toLowerCase().contains(q) ||
          c.textEn.toLowerCase().contains(q) ||
          c.textDe.toLowerCase().contains(q) ||
          c.cardKey.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (_loading) {
      return const Center(child: DesignSpinner());
    }
    if (_error != null) {
      return Center(
        child: DesignText(_error!, style: DesignTextStyle.body, linkify: false),
      );
    }

    final items = _filtered();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignTextField(
          controller: _search,
          label: 'Karten durchsuchen (EN & DE)',
          hint: 'z. B. Echolocation, Schwarm, Supervulkan…',
          prefixIcon: Icons.search_rounded,
          onChanged: (_) => setState(() {}),
        ),
        SizedBox(height: tokens.spaceSm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final entry in const [
                ('all', 'Alle'),
                ('trait', 'Traits'),
                ('age', 'Ages'),
                ('catastrophe', 'Katastrophen'),
              ]) ...[
                DesignChip(
                  label: entry.$2,
                  selected: _typeFilter == entry.$1,
                  onTap: () => setState(() => _typeFilter = entry.$1),
                ),
                SizedBox(width: tokens.spaceXs),
              ],
              SizedBox(width: tokens.spaceSm),
              for (final col in const [
                ('all', 'Alle Farben'),
                ('blue', 'Blau'),
                ('green', 'Grün'),
                ('red', 'Rot'),
                ('purple', 'Violett'),
                ('colorless', 'Farblos'),
              ]) ...[
                DesignChip(
                  label: col.$2,
                  selected: _colorFilter == col.$1,
                  onTap: () => setState(() => _colorFilter = col.$1),
                ),
                SizedBox(width: tokens.spaceXs),
              ],
            ],
          ),
        ),
        SizedBox(height: tokens.spaceSm),
        DesignText(
          '${items.length} Karten (1st Edition · Cache v${widget.service.cardCache.cacheGeneration})',
          style: DesignTextStyle.label,
          color: tokens.textLow,
          linkify: false,
        ),
        SizedBox(height: tokens.spaceSm),
        Expanded(
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              final cols = (constraints.maxWidth / 138).floor().clamp(2, 6);
              return GridView.builder(
                padding: EdgeInsets.only(bottom: tokens.spaceXl),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: tokens.spaceMd,
                  crossAxisSpacing: tokens.spaceMd,
                  childAspectRatio: 1 / 1.4,
                ),
                itemCount: items.length,
                itemBuilder: (ctx, idx) {
                  final card = items[idx];
                  return DoomlingsCardTile(
                    card: card,
                    cache: widget.service.cardCache,
                    width:
                        (constraints.maxWidth - (cols - 1) * tokens.spaceMd) /
                        cols,
                    onTap: () {
                      if (widget.onPickCard != null) {
                        widget.onPickCard!(card);
                      } else {
                        showDoomlingsCardDetailSheet(
                          context,
                          card: card,
                          cache: widget.service.cardCache,
                        );
                      }
                    },
                    onLongPress: () => showDoomlingsCardDetailSheet(
                      context,
                      card: card,
                      cache: widget.service.cardCache,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
