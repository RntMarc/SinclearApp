import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_media_viewer.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/color_hunt_models.dart';
import '../widgets/color_hunt_mini_grid.dart';
import '../widgets/color_hunt_photo_tile.dart';

/// Ansicht eines fremden Color-Hunt-Boards nach Rundenende inkl. Vollbild-Viewer
/// ([DesignMediaViewer]) und Melden-Button (`ModerationObjectType.colorHuntEntry`).
class ColorHuntPlayerBoardScreen extends StatefulWidget {
  const ColorHuntPlayerBoardScreen({
    super.key,
    required this.roundId,
    required this.roundTitle,
    required this.userId,
    required this.playerName,
  });

  final String roundId;
  final String roundTitle;
  final String userId;
  final String playerName;

  @override
  State<ColorHuntPlayerBoardScreen> createState() =>
      _ColorHuntPlayerBoardScreenState();
}

class _ColorHuntPlayerBoardScreenState
    extends State<ColorHuntPlayerBoardScreen> {
  ColorHuntPlayerBoard? _board;
  bool _loading = true;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_board == null && _loading) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final board = await AppScope.of(
        context,
      ).colorHunt.getPlayerBoard(widget.roundId, widget.userId);
      if (!mounted) return;
      setState(() {
        _board = board;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Board konnte nicht geladen werden.';
        _loading = false;
      });
    }
  }

  Future<void> _openFullPhoto(ColorHuntEntry entry) async {
    final board = _board;
    if (board == null) return;
    final currentUserId = AppScope.of(context).auth.userId;
    final isOwn = currentUserId == board.player.userId;
    final entries = board.entries.toList()
      ..sort((a, b) => a.slotIndex.compareTo(b.slotIndex));
    final initialIndex = entries
        .indexWhere((e) => e.id == entry.id)
        .clamp(0, entries.length - 1);

    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => _ColorHuntBoardMediaViewer(
          entries: entries,
          initialIndex: initialIndex,
          playerName: board.player.displayName,
          isOwn: isOwn,
          photosPurged: board.photosPurged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final board = _board;
    final playerColor = board?.player.color;
    final accent = playerColor?.color ?? tokens.accentA;

    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Zurück',
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            title: board?.player.displayName ?? widget.playerName,
          ),
          Expanded(
            child: _loading
                ? const Center(child: DesignSpinner())
                : _error != null || board == null
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.spaceXl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          DesignText(
                            _error ?? 'Nicht verfügbar',
                            color: tokens.textLow,
                            textAlign: TextAlign.center,
                          ),
                          SizedBox(height: tokens.spaceMd),
                          DesignButton(
                            label: 'Erneut laden',
                            variant: DesignButtonVariant.outlined,
                            onPressed: _load,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: EdgeInsets.fromLTRB(
                      tokens.spaceLg,
                      tokens.spaceSm,
                      tokens.spaceLg,
                      tokens.spaceXl,
                    ),
                    children: <Widget>[
                      DesignCard(
                        margin: EdgeInsets.zero,
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusSm,
                                ),
                                border: Border.all(
                                  color: tokens.border.withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                            SizedBox(width: tokens.spaceMd),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  DesignText(
                                    '${board.player.totalPoints} Punkte',
                                    style: DesignTextStyle.subtitle,
                                    color: tokens.textHigh,
                                  ),
                                  DesignText(
                                    playerColor != null
                                        ? '${playerColor.name} · ${board.player.filledCount}/${board.gridSize * board.gridSize} Felder'
                                        : '${board.player.filledCount}/${board.gridSize * board.gridSize} Felder',
                                    style: DesignTextStyle.label,
                                    color: tokens.textLow,
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(width: tokens.spaceSm),
                            ColorHuntMiniGrid(
                              gridSize: board.gridSize,
                              filledSlots: board.player.filledSlots,
                              color: accent,
                            ),
                          ],
                        ),
                      ),
                      if (board.photosPurged) ...<Widget>[
                        SizedBox(height: tokens.spaceMd),
                        Container(
                          padding: EdgeInsets.all(tokens.spaceMd),
                          decoration: BoxDecoration(
                            color: tokens.surfaceVariant,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusMd,
                            ),
                            border: Border.all(
                              color: tokens.border.withValues(alpha: 0.6),
                            ),
                          ),
                          child: DesignText(
                            'Die Fotos dieser Runde wurden nach 60 Tagen automatisch gelöscht. Punkte und Raster bleiben erhalten.',
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                          ),
                        ),
                      ],
                      SizedBox(height: tokens.spaceMd),
                      _buildGrid(board, accent, tokens),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(
    ColorHuntPlayerBoard board,
    Color accent,
    DesignTokens tokens,
  ) {
    final bySlot = <int, ColorHuntEntry>{
      for (final e in board.entries) e.slotIndex: e,
    };
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      clipBehavior: Clip.none,
      itemCount: board.gridSize * board.gridSize,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: board.gridSize,
        crossAxisSpacing: tokens.spaceSm,
        mainAxisSpacing: tokens.spaceSm,
      ),
      itemBuilder: (context, index) {
        final entry = bySlot[index];
        return ColorHuntPhotoTile(
          slotIndex: index,
          accentColor: accent,
          entry: entry,
          photosPurged: board.photosPurged,
          interactive: false,
          onTapEntry: entry == null ? null : () => _openFullPhoto(entry),
        );
      },
    );
  }
}

class _ColorHuntBoardMediaViewer extends StatefulWidget {
  const _ColorHuntBoardMediaViewer({
    required this.entries,
    required this.initialIndex,
    required this.playerName,
    required this.isOwn,
    required this.photosPurged,
  });

  final List<ColorHuntEntry> entries;
  final int initialIndex;
  final String playerName;
  final bool isOwn;
  final bool photosPurged;

  @override
  State<_ColorHuntBoardMediaViewer> createState() =>
      _ColorHuntBoardMediaViewerState();
}

class _ColorHuntBoardMediaViewerState
    extends State<_ColorHuntBoardMediaViewer> {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final currentEntry = widget.entries[_currentIndex];

    return Scaffold(
      backgroundColor: tokens.mediaBackdrop,
      body: DesignMediaViewer(
        itemCount: widget.entries.length,
        initialIndex: widget.initialIndex,
        showCounter: true,
        onPageChanged: (index) => setState(() => _currentIndex = index),
        actions: <Widget>[
          PressScale(
            onTap: () {
              showModerationRequestSheet(
                context,
                objectType: ModerationObjectType.colorHuntEntry,
                objectId: currentEntry.id,
                objectName:
                    'Color-Hunt-Foto #${currentEntry.slotIndex + 1} (${widget.playerName})',
                isOwn: widget.isOwn,
              );
            },
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            semanticLabel: 'Melden',
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: tokens.mediaScrim,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.flag_rounded,
                color: tokens.mediaForeground,
                size: 20,
              ),
            ),
          ),
        ],
        itemBuilder: (context, index) => _FullEntryPhoto(
          entry: widget.entries[index],
          photosPurged: widget.photosPurged,
        ),
        footerBuilder: (context, index) {
          final entry = widget.entries[index];
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DesignText(
                '${widget.playerName} · Feld #${entry.slotIndex + 1}',
                style: DesignTextStyle.body,
                color: tokens.mediaForeground,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                '${entry.colorMatchPercent}% Farbanteil · ${entry.points}/10 Punkte',
                style: DesignTextStyle.label,
                color: tokens.mediaForegroundMuted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FullEntryPhoto extends StatefulWidget {
  const _FullEntryPhoto({required this.entry, required this.photosPurged});

  final ColorHuntEntry entry;
  final bool photosPurged;

  @override
  State<_FullEntryPhoto> createState() => _FullEntryPhotoState();
}

class _FullEntryPhotoState extends State<_FullEntryPhoto> {
  Uint8List? _bytes;
  bool _loading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading && _bytes == null && !widget.photosPurged) {
      _load();
    } else if (widget.photosPurged) {
      _loading = false;
    }
  }

  Future<void> _load() async {
    try {
      final data = await AppScope.of(
        context,
      ).colorHunt.getEntryPhoto(widget.entry.id, variant: 'full');
      if (!mounted) return;
      setState(() {
        _bytes = data.bytes;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (_loading) {
      return Center(child: DesignSpinner(color: tokens.mediaForeground));
    }
    if (_bytes == null) {
      return Center(
        child: DesignText(
          'Foto nicht mehr verfügbar',
          color: tokens.mediaForegroundMuted,
        ),
      );
    }
    return InteractiveViewer(
      maxScale: 4,
      child: Image.memory(_bytes!, fit: BoxFit.contain),
    );
  }
}
