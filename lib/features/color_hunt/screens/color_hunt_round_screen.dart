import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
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
          tone: DesignToastTone.success,
        );
        await _load();
      } catch (_) {
        if (mounted) {
          showDesignToast(
            context,
            'Foto konnte nicht hochgeladen werden.',
            tone: DesignToastTone.danger,
          );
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
    final tokens = DesignTheme.of(context);

    await showDesignDialog<void>(
      context: context,
      title: 'Feld #${entry.slotIndex + 1}',
      content: _OwnEntryDialogContent(
        entry: entry,
        photosPurged: round.photosPurged,
      ),
      actions: round.isEnded
          ? <Widget>[
              Expanded(
                child: DesignButton(
                  label: 'Schließen',
                  onPressed: () =>
                      Navigator.of(context, rootNavigator: true).pop(),
                ),
              ),
            ]
          : <Widget>[
              Expanded(
                child: DesignButton(
                  label: 'Löschen',
                  variant: DesignButtonVariant.outlined,
                  onPressed: () async {
                    Navigator.of(context, rootNavigator: true).pop();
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
                        showDesignToast(
                          context,
                          'Löschen fehlgeschlagen.',
                          tone: DesignToastTone.danger,
                        );
                      }
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignButton(
                  label: 'Neu knipsen',
                  icon: Icons.camera_alt_rounded,
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).pop();
                    _captureSlot(entry.slotIndex);
                  },
                ),
              ),
            ],
    );
  }

  Future<void> _openManageSheet(ColorHuntRound round) async {
    final tokens = DesignTheme.of(context);
    final action = await showDesignSheet<String>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesignText(
            'Runde verwalten',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceLg),
          if (!round.isEnded) ...<Widget>[
            DesignListTile(
              leading: Icon(Icons.flag_circle_rounded, color: tokens.primary),
              title: 'Runde jetzt beenden',
              subtitle: 'Schaltet alle Boards und die Rangliste sofort frei.',
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              onTap: () => Navigator.of(context).pop('finish'),
            ),
            SizedBox(height: tokens.spaceMd),
            const DesignDivider(),
            SizedBox(height: tokens.spaceMd),
          ],
          DesignListTile(
            leading: Icon(Icons.delete_outline_rounded, color: tokens.danger),
            title: 'Runde löschen',
            subtitle: 'Entfernt alle Fotos und Scores unwiderruflich.',
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            onTap: () => Navigator.of(context).pop('delete'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'finish') await _finishRound();
    if (action == 'delete') await _deleteRound();
  }

  Future<void> _join() async {
    setState(() => _busy = true);
    try {
      final updated = await AppScope.of(
        context,
      ).colorHunt.joinRound(widget.roundId);
      if (!mounted) return;
      setState(() => _round = updated);
      showDesignToast(
        context,
        'Du bist der Runde beigetreten!',
        tone: DesignToastTone.success,
      );
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Beitritt fehlgeschlagen.',
          tone: DesignToastTone.danger,
        );
      }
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
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/arcade/color-hunt');
      }
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Aktion fehlgeschlagen.',
          tone: DesignToastTone.danger,
        );
      }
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
        tone: DesignToastTone.success,
      );
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Farbe konnte nicht neu gewürfelt werden.',
          tone: DesignToastTone.danger,
        );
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
      showDesignToast(
        context,
        'Runde beendet — alle Boards sind sichtbar!',
        tone: DesignToastTone.success,
      );
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Beenden fehlgeschlagen.',
          tone: DesignToastTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteRound() async {
    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: 'Runde löschen?',
      message:
          'Alle Fotos und Scores dieser Runde werden unwiderruflich gelöscht.',
      cancelLabel: 'Abbrechen',
      confirmLabel: 'Löschen',
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await AppScope.of(context).colorHunt.deleteRound(widget.roundId);
      if (!mounted) return;
      showDesignToast(context, 'Runde gelöscht.');
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('/arcade/color-hunt');
      }
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Löschen fehlgeschlagen.',
          tone: DesignToastTone.danger,
        );
      }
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

  bool _isRoundEnded(ColorHuntRound round) {
    if (round.isEnded) return true;
    final endsAt = round.endsAt;
    return endsAt != null &&
        endsAt.difference(DateTime.now().toUtc()).isNegative;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final round = _round;
    final meId = AppScope.of(context).auth.userId;
    final canManage = round != null && round.creatorId == meId;

    return DesignSurface(
      child: Stack(
        children: <Widget>[
          Column(
            children: <Widget>[
              DesignSubpageHeader(
                leading: DesignIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Zurück',
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/arcade/color-hunt');
                    }
                  },
                ),
                title: round?.title ?? 'Color Hunt',
                actions: <Widget>[
                  if (round != null && round.isJoined && !round.photosPurged)
                    DesignIconButton(
                      icon: Icons.ios_share_rounded,
                      tooltip: 'Board exportieren & teilen',
                      onPressed: _openExport,
                    ),
                  if (canManage)
                    DesignIconButton(
                      icon: Icons.more_vert_rounded,
                      tooltip: 'Runde verwalten',
                      onPressed: () => _openManageSheet(round),
                    ),
                ],
              ),
              Expanded(
                child: _loading
                    ? const Center(child: DesignSpinner())
                    : _error != null || round == null
                    ? Center(
                        child: Padding(
                          padding: EdgeInsets.all(tokens.spaceXl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              DesignText(
                                _error ?? 'Fehler',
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
                    : DesignRefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(
                            tokens.spaceLg,
                            tokens.spaceSm,
                            tokens.spaceLg,
                            tokens.spaceXl,
                          ),
                          children: <Widget>[
                            if (round.isInvited) ...<Widget>[
                              _buildInviteCard(round, tokens),
                              SizedBox(height: tokens.spaceMd),
                            ],
                            if (!round.isJoined &&
                                !round.isInvited &&
                                !round.isEnded) ...<Widget>[
                              _buildJoinOpenCard(round, tokens),
                              SizedBox(height: tokens.spaceMd),
                            ],
                            if (round.isJoined && round.myColor != null)
                              _buildTargetColorBanner(round, tokens)
                            else
                              _buildStatusRow(round, tokens),
                            if (round.isEnded) ...<Widget>[
                              SizedBox(height: tokens.spaceMd),
                              _buildRetentionBanner(round, tokens),
                            ],
                            if (!round.isSolo) ...<Widget>[
                              SizedBox(height: tokens.spaceLg),
                              _buildSubTabs(round),
                            ],
                            SizedBox(height: tokens.spaceMd),
                            if (_tabIndex == 0 && round.isJoined)
                              _buildOwnBoard(round, tokens)
                            else
                              _buildLeaderboard(round, tokens),
                            if (round.isJoined &&
                                !round.photosPurged &&
                                round.myFilledCount > 0) ...<Widget>[
                              SizedBox(height: tokens.spaceXl),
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
              ),
            ],
          ),
          if (_busy)
            Positioned.fill(
              child: ColoredBox(
                color: tokens.mediaScrim.withValues(alpha: 0.55),
                child: Center(
                  child: DesignSpinner(color: tokens.mediaForeground),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusRow(ColorHuntRound round, DesignTokens tokens) {
    final ended = _isRoundEnded(round);
    return Align(
      alignment: Alignment.centerLeft,
      child: DesignBadge(
        label: _formatRemaining(round),
        color: ended ? tokens.surfaceVariant : tokens.success,
      ),
    );
  }

  Widget _buildInviteCard(ColorHuntRound round, DesignTokens tokens) {
    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DesignText(
            'Einladung von ${round.creatorDisplayName}',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            '${round.gridSize}×${round.gridSize} Raster · ${round.colorMode == 'shared' ? 'Gemeinsame Farbe' : 'Individuelle Farben'}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          Row(
            children: <Widget>[
              Expanded(
                child: DesignButton(label: 'Beitreten', onPressed: _join),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignButton(
                  label: 'Ablehnen',
                  variant: DesignButtonVariant.outlined,
                  onPressed: _decline,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildJoinOpenCard(ColorHuntRound round, DesignTokens tokens) {
    return DesignCard(
      margin: EdgeInsets.zero,
      child: Row(
        children: <Widget>[
          Expanded(
            child: DesignText(
              'Offene Community-Runde · ${round.joinedCount} Spieler aktiv',
              color: tokens.textHigh,
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          DesignButton(label: 'Mitspielen', onPressed: _join),
        ],
      ),
    );
  }

  Widget _buildTargetColorBanner(ColorHuntRound round, DesignTokens tokens) {
    final color = round.myColor!;
    final ended = _isRoundEnded(round);
    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.color,
                  borderRadius: BorderRadius.circular(tokens.radiusSm),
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
                      'Deine Farbe: ${color.name}',
                      style: DesignTextStyle.subtitle,
                      color: tokens.textHigh,
                    ),
                    SizedBox(height: tokens.spaceXs / 2),
                    DesignText(
                      '${round.myFilledCount}/${round.totalSlots} Felder · ${round.myPoints} Punkte',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              DesignBadge(
                label: _formatRemaining(round),
                color: ended ? tokens.surfaceVariant : tokens.success,
              ),
            ],
          ),
          if (round.canRerollColor) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              label: 'Neu würfeln',
              variant: DesignButtonVariant.outlined,
              icon: Icons.casino_rounded,
              fullWidth: true,
              onPressed: _rerollColor,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRetentionBanner(ColorHuntRound round, DesignTokens tokens) {
    final text = round.photosPurged
        ? 'Die Fotos dieser Runde wurden nach 60 Tagen gelöscht. Rangliste & Mini-Grids bleiben erhalten.'
        : _retentionCountdownText(round);
    return Container(
      padding: EdgeInsets.all(tokens.spaceMd),
      decoration: BoxDecoration(
        color: tokens.warning.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: tokens.warning.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.info_outline_rounded, size: 18, color: tokens.warning),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: DesignText(
              text,
              style: DesignTextStyle.label,
              color: tokens.textHigh,
            ),
          ),
        ],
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

  Widget _buildSubTabs(ColorHuntRound round) {
    final items = <DesignTabBarItem>[
      if (round.isJoined) const DesignTabBarItem(label: 'Mein Board'),
      DesignTabBarItem(label: 'Rangliste (${round.leaderboard.length})'),
    ];
    final activeIndex = round.isJoined ? _tabIndex.clamp(0, 1) : 0;

    return DesignTabBar(
      items: items,
      index: activeIndex,
      padding: EdgeInsets.zero,
      onChanged: (i) => setState(() => _tabIndex = round.isJoined ? i : 1),
    );
  }

  Widget _buildOwnBoard(ColorHuntRound round, DesignTokens tokens) {
    final accent = round.myColor?.color ?? tokens.primary;
    final bySlot = <int, ColorHuntEntry>{
      for (final e in round.myEntries) e.slotIndex: e,
    };
    return Column(
      children: <Widget>[
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          clipBehavior: Clip.none,
          itemCount: round.totalSlots,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: round.gridSize,
            crossAxisSpacing: tokens.spaceSm,
            mainAxisSpacing: tokens.spaceSm,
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
          SizedBox(height: tokens.spaceMd),
          DesignText(
            'Tippe ein leeres Feld für die Live-Kamera · Tippe ein Foto zum Ersetzen.',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }

  Widget _buildLeaderboard(ColorHuntRound round, DesignTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!round.isEnded) ...<Widget>[
          Container(
            padding: EdgeInsets.all(tokens.spaceMd),
            decoration: BoxDecoration(
              color: tokens.surfaceVariant,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: Border.all(color: tokens.border.withValues(alpha: 0.6)),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.lock_outline_rounded,
                  size: 16,
                  color: tokens.textLow,
                ),
                SizedBox(width: tokens.spaceSm),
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
          SizedBox(height: tokens.spaceMd),
        ],
        for (final (index, player) in round.leaderboard.indexed) ...<Widget>[
          if (index > 0) SizedBox(height: tokens.spaceMd),
          DesignCard(
            margin: EdgeInsets.zero,
            semanticLabel:
                'Rang ${player.rank}, ${player.displayName}, ${player.totalPoints} Punkte',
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
            child: Row(
              children: <Widget>[
                DesignText(
                  '#${player.rank}',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                SizedBox(width: tokens.spaceSm),
                DesignAvatar(
                  name: player.displayName,
                  imageUrl: player.avatar,
                  userId: player.userId,
                  size: 36,
                ),
                SizedBox(width: tokens.spaceMd),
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Row(
                        children: <Widget>[
                          if (player.color != null) ...<Widget>[
                            Container(
                              width: tokens.spaceSm,
                              height: tokens.spaceSm,
                              decoration: BoxDecoration(
                                color: player.color!.color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: tokens.border.withValues(alpha: 0.7),
                                ),
                              ),
                            ),
                            SizedBox(width: tokens.spaceXs),
                          ],
                          Expanded(
                            child: DesignText(
                              round.isEnded
                                  ? 'Board ansehen →'
                                  : player.isMe
                                  ? 'Dein Board'
                                  : 'Fotos bis Ende verborgen',
                              style: DesignTextStyle.label,
                              color: round.isEnded
                                  ? tokens.primary
                                  : tokens.textLow,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                SizedBox(width: tokens.spaceSm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    DesignText(
                      '${player.totalPoints} Pkt',
                      style: DesignTextStyle.subtitle,
                      color: tokens.textHigh,
                    ),
                    DesignText(
                      '${player.filledCount}/${round.totalSlots}',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
                SizedBox(width: tokens.spaceMd),
                ColorHuntMiniGrid(
                  gridSize: round.gridSize,
                  filledSlots: player.filledSlots,
                  color: player.color?.color ?? tokens.accentA,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _OwnEntryDialogContent extends StatefulWidget {
  const _OwnEntryDialogContent({
    required this.entry,
    required this.photosPurged,
  });

  final ColorHuntEntry entry;
  final bool photosPurged;

  @override
  State<_OwnEntryDialogContent> createState() => _OwnEntryDialogContentState();
}

class _OwnEntryDialogContentState extends State<_OwnEntryDialogContent> {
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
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
        SizedBox(height: tokens.spaceMd),
        Row(
          children: <Widget>[
            Expanded(
              child: DesignText(
                '${widget.entry.colorMatchPercent}% Farbanteil · ${widget.entry.points}/10 Punkte',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            DesignIconButton(
              icon: Icons.flag_rounded,
              tooltip: 'Melden',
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
      ],
    );
  }
}
