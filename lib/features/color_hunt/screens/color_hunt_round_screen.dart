import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../moderation/models/moderation_models.dart';
import '../../moderation/widgets/moderation_request_sheet.dart';
import '../models/color_hunt_models.dart';
import '../services/color_hunt_color_analyzer.dart';
import '../services/color_hunt_image_processor.dart';
import '../widgets/color_hunt_camera_check_dialog.dart';
import '../widgets/color_hunt_mini_grid.dart';
import '../widgets/color_hunt_photo_tile.dart';
import 'color_hunt_export_sheet.dart';
import 'color_hunt_player_board_screen.dart';

/// Detail- und Spielansicht einer Color-Hunt-Runde (Board, Live-Kamera-Upload,
/// Soft-Farbcheck, Anti-Spoiler-Rangliste und Collage-Export).
class ColorHuntRoundScreen extends StatefulWidget {
  const ColorHuntRoundScreen({super.key, required this.roundId});

  final String roundId;

  @override
  State<ColorHuntRoundScreen> createState() => _ColorHuntRoundScreenState();
}

class _ColorHuntRoundScreenState extends State<ColorHuntRoundScreen> {
  ColorHuntRound? _round;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  int _tabIndex = 0;
  bool _loadedOnce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loadedOnce) {
      _loadedOnce = true;
      _load();
      _markRoundNotificationsRead();
    }
  }

  Future<void> _markRoundNotificationsRead() async {
    try {
      final scope = AppScope.of(context);
      final ids = scope.notification.unreadIdsForColorHuntRound(widget.roundId);
      if (ids.isNotEmpty) {
        final token = await scope.auth.getAccessToken();
        await scope.notification.markRead(ids, token: token);
      }
    } catch (_) {
      // Unkritisch beim Öffnen der Runde
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = _round == null;
      _error = null;
    });
    try {
      final round = await AppScope.of(
        context,
      ).colorHunt.getRound(widget.roundId);
      if (!mounted) return;
      setState(() {
        _round = round;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Runde konnte nicht geladen werden.';
        _loading = false;
      });
    }
  }

  Future<void> _captureSlot(int slotIndex) async {
    final round = _round;
    final targetColor = round?.myColor;
    if (round == null || targetColor == null || round.isEnded) return;

    while (mounted) {
      final photoBytes =
          await ColorHuntImageProcessor.captureAndPrepareSquarePhoto();
      if (photoBytes == null || !mounted) return;

      final analysis = ColorHuntColorAnalyzer.analyzeBytes(
        photoBytes,
        targetColor.key,
      );

      final action = await showColorHuntCameraCheckDialog(
        context,
        photoBytes: photoBytes,
        targetColor: targetColor,
        analysis: analysis,
        slotIndex: slotIndex,
      );
      if (!mounted || action == null || action == ColorHuntCheckAction.cancel) {
        return;
      }
      if (action == ColorHuntCheckAction.retake) {
        continue;
      }

      setState(() => _busy = true);
      try {
        final scope = AppScope.of(context);
        final res = await scope.colorHunt.uploadSlotPhoto(
          roundId: round.id,
          slotIndex: slotIndex,
          photoBytes: photoBytes,
          capturedAtUtc: DateTime.now().toUtc(),
          timezone: scope.timeZones.effective,
        );
        if (!mounted) return;
        showDesignToast(
          context,
          'Gespeichert! +${res.points} Pkt (${res.colorMatchPercent}% ${targetColor.name})',
        );
        await _load();
      } catch (_) {
        if (mounted) {
          showDesignToast(context, 'Foto konnte nicht hochgeladen werden.');
        }
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }
  }

  Future<void> _openOwnEntryDialog(ColorHuntEntry entry) async {
    final round = _round;
    if (round == null) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _OwnEntryDialog(
        entry: entry,
        roundEnded: round.isEnded,
        photosPurged: round.photosPurged,
        onRetake: () {
          Navigator.of(dialogContext).pop();
          _captureSlot(entry.slotIndex);
        },
        onDelete: () async {
          Navigator.of(dialogContext).pop();
          setState(() => _busy = true);
          try {
            await AppScope.of(
              context,
            ).colorHunt.deleteSlotPhoto(round.id, entry.slotIndex);
            if (!mounted) return;
            showDesignToast(context, 'Feld gelöscht.');
            await _load();
          } catch (_) {
            if (mounted) {
              showDesignToast(context, 'Löschen fehlgeschlagen.');
            }
          } finally {
            if (mounted) setState(() => _busy = false);
          }
        },
      ),
    );
  }

  Future<void> _join() async {
    setState(() => _busy = true);
    try {
      final updated = await AppScope.of(
        context,
      ).colorHunt.joinRound(widget.roundId);
      if (!mounted) return;
      setState(() => _round = updated);
      showDesignToast(context, 'Du bist der Runde beigetreten!');
    } catch (_) {
      if (mounted) showDesignToast(context, 'Beitritt fehlgeschlagen.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decline() async {
    setState(() => _busy = true);
    try {
      await AppScope.of(context).colorHunt.declineRound(widget.roundId);
      if (!mounted) return;
      showDesignToast(context, 'Einladung abgelehnt.');
      Navigator.of(context).maybePop();
    } catch (_) {
      if (mounted) showDesignToast(context, 'Aktion fehlgeschlagen.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rerollColor() async {
    setState(() => _busy = true);
    try {
      final updated = await AppScope.of(
        context,
      ).colorHunt.rerollColor(widget.roundId);
      if (!mounted) return;
      setState(() => _round = updated);
      showDesignToast(
        context,
        'Neue Zielfarbe: ${updated.myColor?.name ?? ''}',
      );
    } catch (_) {
      if (mounted) {
        showDesignToast(context, 'Farbe konnte nicht neu gewürfelt werden.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finishRound() async {
    setState(() => _busy = true);
    try {
      final updated = await AppScope.of(
        context,
      ).colorHunt.finishRound(widget.roundId);
      if (!mounted) return;
      setState(() => _round = updated);
      showDesignToast(context, 'Runde beendet — alle Boards sind sichtbar!');
    } catch (_) {
      if (mounted) showDesignToast(context, 'Beenden fehlgeschlagen.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteRound() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Runde löschen?'),
        content: const Text(
          'Alle Fotos und Scores dieser Runde werden unwiderruflich gelöscht.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await AppScope.of(context).colorHunt.deleteRound(widget.roundId);
      if (!mounted) return;
      showDesignToast(context, 'Runde gelöscht.');
      Navigator.of(context).maybePop(true);
    } catch (_) {
      if (mounted) showDesignToast(context, 'Löschen fehlgeschlagen.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openExport() async {
    final round = _round;
    final color = round?.myColor;
    if (round == null || color == null) return;
    final meName =
        round.leaderboard
            .where((p) => p.isMe)
            .map((p) => p.displayName)
            .firstOrNull ??
        'Ich';
    await showColorHuntExportSheet(
      context,
      roundTitle: round.title,
      gridSize: round.gridSize,
      targetColor: color,
      totalPoints: round.myPoints,
      playerName: meName,
      entries: round.myEntries,
    );
  }

  String _formatRemaining(ColorHuntRound round) {
    if (round.isEnded) return '✓ Beendet';
    final endsAt = round.endsAt;
    if (endsAt == null) return 'Ohne Zeitlimit';
    final diff = endsAt.difference(DateTime.now().toUtc());
    if (diff.isNegative) return '✓ Beendet';
    if (diff.inDays >= 1) {
      return 'Noch ${diff.inDays}T ${diff.inHours % 24}h';
    }
    if (diff.inHours >= 1) {
      return 'Noch ${diff.inHours}h ${diff.inMinutes % 60}m';
    }
    return 'Noch ${diff.inMinutes.clamp(1, 59)}m';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final round = _round;
    final meId = AppScope.of(context).auth.userId;
    final canManage = round != null && round.creatorId == meId;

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
                round?.title ?? 'Color Hunt',
                style: DesignTextStyle.title,
                color: tokens.textHigh,
              ),
              if (round != null)
                DesignText(
                  _formatRemaining(round),
                  style: DesignTextStyle.label,
                  color: round.isEnded ? tokens.textLow : Colors.green,
                ),
            ],
          ),
          actions: <Widget>[
            if (round != null && round.isJoined && !round.photosPurged)
              IconButton(
                tooltip: 'Board exportieren & teilen',
                icon: Icon(Icons.ios_share_rounded, color: tokens.textHigh),
                onPressed: _openExport,
              ),
            if (canManage)
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'finish') _finishRound();
                  if (value == 'delete') _deleteRound();
                },
                itemBuilder: (_) => <PopupMenuEntry<String>>[
                  if (!round.isEnded)
                    const PopupMenuItem<String>(
                      value: 'finish',
                      child: Text('Runde jetzt beenden'),
                    ),
                  const PopupMenuItem<String>(
                    value: 'delete',
                    child: Text('Runde löschen'),
                  ),
                ],
              ),
          ],
        ),
        body: _loading
            ? const Center(child: DesignSpinner())
            : _error != null || round == null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    DesignText(_error ?? 'Fehler', color: tokens.textLow),
                    const SizedBox(height: 12),
                    DesignButton(label: 'Erneut laden', onPressed: _load),
                  ],
                ),
              )
            : Stack(
                children: <Widget>[
                  DesignRefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                      children: <Widget>[
                        if (round.isInvited) _buildInviteCard(round, tokens),
                        if (!round.isJoined &&
                            !round.isInvited &&
                            !round.isEnded)
                          _buildJoinOpenCard(round, tokens),
                        if (round.isJoined && round.myColor != null)
                          _buildTargetColorBanner(round, tokens),
                        if (round.isEnded) _buildRetentionBanner(round, tokens),
                        const SizedBox(height: 12),
                        if (!round.isSolo) _buildSubTabs(round, tokens),
                        const SizedBox(height: 12),
                        if (_tabIndex == 0 && round.isJoined)
                          _buildOwnBoard(round)
                        else
                          _buildLeaderboard(round, tokens),
                        if (round.isJoined &&
                            !round.photosPurged &&
                            round.myFilledCount > 0) ...<Widget>[
                          const SizedBox(height: 20),
                          DesignButton(
                            label: 'Board speichern & teilen',
                            icon: Icons.share_rounded,
                            fullWidth: true,
                            onPressed: _openExport,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_busy)
                    const Positioned.fill(
                      child: ColoredBox(
                        color: Color(0x55000000),
                        child: Center(child: DesignSpinner()),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _buildInviteCard(ColorHuntRound round, DesignTokens tokens) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DesignCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            DesignText(
              'Einladung von ${round.creatorDisplayName}',
              style: DesignTextStyle.subtitle,
              color: tokens.textHigh,
            ),
            const SizedBox(height: 4),
            DesignText(
              '${round.gridSize}×${round.gridSize} Raster · ${round.colorMode == 'shared' ? 'Gemeinsame Farbe' : 'Individuelle Farben'}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: DesignButton(label: 'Beitreten', onPressed: _join),
                ),
                const SizedBox(width: 8),
                DesignButton(
                  label: 'Ablehnen',
                  variant: DesignButtonVariant.outlined,
                  onPressed: _decline,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJoinOpenCard(ColorHuntRound round, DesignTokens tokens) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DesignCard(
        child: Row(
          children: <Widget>[
            Expanded(
              child: DesignText(
                'Offene Community-Runde · ${round.joinedCount} Spieler aktiv',
                color: tokens.textHigh,
              ),
            ),
            DesignButton(label: 'Mitspielen', onPressed: _join),
          ],
        ),
      ),
    );
  }

  Widget _buildTargetColorBanner(ColorHuntRound round, DesignTokens tokens) {
    final color = round.myColor!;
    return DesignCard(
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.color,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                DesignText(
                  'Deine Farbe: ${color.name}',
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                ),
                DesignText(
                  '${round.myFilledCount}/${round.totalSlots} Felder · ${round.myPoints} Punkte',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          if (round.canRerollColor)
            DesignButton(
              label: 'Neu würfeln',
              variant: DesignButtonVariant.outlined,
              icon: Icons.casino_rounded,
              onPressed: _rerollColor,
            ),
        ],
      ),
    );
  }

  Widget _buildRetentionBanner(ColorHuntRound round, DesignTokens tokens) {
    final text = round.photosPurged
        ? 'Die Fotos dieser Runde wurden nach 60 Tagen gelöscht. Rangliste & Mini-Grids bleiben erhalten.'
        : _retentionCountdownText(round);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.amber.withValues(alpha: 0.35)),
        ),
        child: DesignText(
          text,
          style: DesignTextStyle.label,
          color: tokens.textHigh,
        ),
      ),
    );
  }

  String _retentionCountdownText(ColorHuntRound round) {
    final del = round.photosDeleteAt;
    if (del == null) {
      return 'Fotos werden 60 Tage nach Rundenende automatisch gelöscht.';
    }
    final days = del.difference(DateTime.now().toUtc()).inDays.clamp(0, 60);
    return 'Fotos noch ca. $days Tage gespeichert — exportiere dein Board bei Bedarf vorher.';
  }

  Widget _buildSubTabs(ColorHuntRound round, DesignTokens tokens) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.textLow.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: <Widget>[
          if (round.isJoined)
            Expanded(
              child: _TabPill(
                label: 'Mein Board',
                selected: _tabIndex == 0,
                onTap: () => setState(() => _tabIndex = 0),
              ),
            ),
          Expanded(
            child: _TabPill(
              label: 'Rangliste (${round.leaderboard.length})',
              selected: _tabIndex == 1 || !round.isJoined,
              onTap: () => setState(() => _tabIndex = 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOwnBoard(ColorHuntRound round) {
    final accent = round.myColor?.color ?? Colors.blue;
    final bySlot = <int, ColorHuntEntry>{
      for (final e in round.myEntries) e.slotIndex: e,
    };
    return Column(
      children: <Widget>[
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: round.totalSlots,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: round.gridSize,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemBuilder: (context, index) {
            final entry = bySlot[index];
            return ColorHuntPhotoTile(
              slotIndex: index,
              accentColor: accent,
              entry: entry,
              photosPurged: round.photosPurged,
              interactive: !round.isEnded,
              onTapEmpty: () => _captureSlot(index),
              onTapEntry: entry == null
                  ? null
                  : () => _openOwnEntryDialog(entry),
            );
          },
        ),
        if (!round.isEnded) ...<Widget>[
          const SizedBox(height: 10),
          DesignText(
            'Tippe ein leeres Feld für die Live-Kamera · Tippe ein Foto zum Ersetzen.',
            style: DesignTextStyle.label,
            color: DesignTheme.of(context).textLow,
          ),
        ],
      ],
    );
  }

  Widget _buildLeaderboard(ColorHuntRound round, DesignTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!round.isEnded)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: tokens.surfaceVariant,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.textLow.withValues(alpha: 0.2)),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.lock_outline_rounded,
                  size: 16,
                  color: tokens.textLow,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DesignText(
                    'Anti-Spoiler aktiv: Fremde Fotos werden erst nach Rundenende freigeschaltet.',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ),
              ],
            ),
          ),
        for (final player in round.leaderboard)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GestureDetector(
              onTap: round.isEnded
                  ? () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ColorHuntPlayerBoardScreen(
                            roundId: round.id,
                            roundTitle: round.title,
                            userId: player.userId,
                            playerName: player.displayName,
                          ),
                        ),
                      );
                    }
                  : null,
              child: DesignCard(
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 24,
                      child: DesignText(
                        '#${player.rank}',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                    ),
                    DesignAvatar(
                      name: player.displayName,
                      imageUrl: player.avatar,
                      userId: player.userId,
                      size: 36,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          DesignText(
                            player.isMe
                                ? '${player.displayName} (Du)'
                                : player.displayName,
                            style: DesignTextStyle.subtitle,
                            color: tokens.textHigh,
                          ),
                          DesignText(
                            round.isEnded
                                ? 'Board ansehen →'
                                : player.isMe
                                ? 'Dein Board'
                                : 'Fotos bis Ende verborgen',
                            style: DesignTextStyle.label,
                            color: round.isEnded
                                ? tokens.accentA
                                : tokens.textLow,
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        DesignText(
                          '${player.totalPoints} Pkt',
                          style: DesignTextStyle.subtitle,
                          color: player.color?.color ?? tokens.accentA,
                        ),
                        DesignText(
                          '${player.filledCount}/${round.totalSlots}',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                      ],
                    ),
                    const SizedBox(width: 10),
                    ColorHuntMiniGrid(
                      gridSize: round.gridSize,
                      filledSlots: player.filledSlots,
                      color: player.color?.color ?? tokens.accentA,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? tokens.accentA : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        alignment: Alignment.center,
        child: DesignText(
          label,
          style: DesignTextStyle.label,
          color: selected ? tokens.onPrimary : tokens.textLow,
        ),
      ),
    );
  }
}

class _OwnEntryDialog extends StatefulWidget {
  const _OwnEntryDialog({
    required this.entry,
    required this.roundEnded,
    required this.photosPurged,
    required this.onRetake,
    required this.onDelete,
  });

  final ColorHuntEntry entry;
  final bool roundEnded;
  final bool photosPurged;
  final VoidCallback onRetake;
  final VoidCallback onDelete;

  @override
  State<_OwnEntryDialog> createState() => _OwnEntryDialogState();
}

class _OwnEntryDialogState extends State<_OwnEntryDialog> {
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
              'Feld #${widget.entry.slotIndex + 1}',
              style: DesignTextStyle.title,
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
                objectName: 'Color-Hunt-Foto #${widget.entry.slotIndex + 1}',
                isOwn: true,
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
        if (!widget.roundEnded) ...<Widget>[
          TextButton(onPressed: widget.onDelete, child: const Text('Löschen')),
          DesignButton(
            label: 'Neu knipsen',
            icon: Icons.camera_alt_rounded,
            onPressed: widget.onRetake,
          ),
        ] else
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Schließen'),
          ),
      ],
    );
  }
}
