import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/color_hunt_models.dart';
import '../widgets/color_hunt_photo_tile.dart';

/// Ansicht eines fremden Color-Hunt-Boards nach Rundenende inkl. Vollbild-Viewer
/// und Melden-Button (`ModerationObjectType.colorHuntEntry`).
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

    await showDialog<void>(
      context: context,
      builder: (_) => _FullPhotoDialog(
        entry: entry,
        playerName: board.player.displayName,
        isOwn: isOwn,
        photosPurged: board.photosPurged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final board = _board;
    final accent = board?.player.color?.color ?? tokens.accentA;

    return DesignSurface(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DesignText(
                board?.player.displayName ?? widget.playerName,
                style: DesignTextStyle.title,
                color: tokens.textHigh,
              ),
              if (board != null)
                DesignText(
                  '${board.player.color?.name ?? ''} · ${board.player.totalPoints} Pkt',
                  style: DesignTextStyle.label,
                  color: accent,
                ),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: DesignSpinner())
            : _error != null || board == null
            ? Center(
                child: DesignText(
                  _error ?? 'Nicht verfügbar',
                  color: tokens.textLow,
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  if (board.photosPurged)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: tokens.surfaceVariant,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: tokens.textLow.withValues(alpha: 0.2),
                        ),
                      ),
                      child: DesignText(
                        'Die Fotos dieser Runde wurden nach 60 Tagen automatisch gelöscht. Punkte und Raster bleiben erhalten.',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                    ),
                  _buildGrid(board, accent),
                ],
              ),
      ),
    );
  }

  Widget _buildGrid(ColorHuntPlayerBoard board, Color accent) {
    final bySlot = <int, ColorHuntEntry>{
      for (final e in board.entries) e.slotIndex: e,
    };
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: board.gridSize * board.gridSize,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: board.gridSize,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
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

class _FullPhotoDialog extends StatefulWidget {
  const _FullPhotoDialog({
    required this.entry,
    required this.playerName,
    required this.isOwn,
    required this.photosPurged,
  });

  final ColorHuntEntry entry;
  final String playerName;
  final bool isOwn;
  final bool photosPurged;

  @override
  State<_FullPhotoDialog> createState() => _FullPhotoDialogState();
}

class _FullPhotoDialogState extends State<_FullPhotoDialog> {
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
    return AlertDialog(
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: <Widget>[
          Expanded(
            child: DesignText(
              '${widget.playerName} · Feld #${widget.entry.slotIndex + 1}',
              style: DesignTextStyle.subtitle,
              color: tokens.textHigh,
            ),
          ),
          IconButton(
            tooltip: 'Melden',
            icon: Icon(Icons.flag_rounded, size: 20, color: tokens.textLow),
            onPressed: () {
              showModerationRequestSheet(
                context,
                objectType: ModerationObjectType.colorHuntEntry,
                objectId: widget.entry.id,
                objectName:
                    'Color-Hunt-Foto #${widget.entry.slotIndex + 1} (${widget.playerName})',
                isOwn: widget.isOwn,
              );
            },
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AspectRatio(
            aspectRatio: 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: _loading
                  ? const Center(child: DesignSpinner())
                  : _bytes != null
                  ? Image.memory(_bytes!, fit: BoxFit.cover)
                  : Center(
                      child: DesignText(
                        'Foto nicht mehr verfügbar',
                        color: tokens.textLow,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          DesignText(
            '${widget.entry.colorMatchPercent}% Farbanteil · ${widget.entry.points}/10 Punkte',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Schließen'),
        ),
      ],
    );
  }
}
