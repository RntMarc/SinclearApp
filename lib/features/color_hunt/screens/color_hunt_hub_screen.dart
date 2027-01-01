import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/color_hunt_models.dart';
import '../widgets/color_hunt_mini_grid.dart';
import 'color_hunt_create_sheet.dart';

/// Hub-Screen für Color Hunt (`/arcade/color-hunt`):
/// Zeigt eigene aktive Runden & Einladungen, offene Community-Runden und
/// beendete Runden sowie den Einstieg zum Erstellen neuer Runden.
class ColorHuntHubScreen extends StatefulWidget {
  const ColorHuntHubScreen({super.key});

  @override
  State<ColorHuntHubScreen> createState() => _ColorHuntHubScreenState();
}

class _ColorHuntHubScreenState extends State<ColorHuntHubScreen> {
  String _filter = 'mine';
  List<ColorHuntRound> _rounds = const <ColorHuntRound>[];
  List<ColorHuntColor> _palette = const <ColorHuntColor>[];
  bool _loading = true;
  String? _error;
  bool _loadedOnce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loadedOnce) {
      _loadedOnce = true;
      _refreshUnread();
      _load();
    }
  }

  Future<void> _refreshUnread() async {
    try {
      final scope = AppScope.of(context);
      final token = await scope.auth.getAccessToken();
      await scope.notification.refreshUnread(token: token);
    } catch (_) {
      // Unkritisch für Hub-Anzeige
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final service = AppScope.of(context).colorHunt;
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        service.listRounds(filter: _filter),
        service.getPalette(),
      ]);
      if (!mounted) return;
      setState(() {
        _rounds = results[0] as List<ColorHuntRound>;
        _palette = results[1] as List<ColorHuntColor>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Runden konnten nicht geladen werden.';
        _loading = false;
      });
    }
  }

  Future<void> _createNewRound() async {
    final created = await showColorHuntCreateSheet(context, palette: _palette);
    if (created == null || !mounted) return;
    await context.push('/arcade/color-hunt/${created.id}');
    if (mounted) _load();
  }

  Future<void> _openRound(String roundId) async {
    await context.push('/arcade/color-hunt/$roundId');
    if (mounted) _load();
  }

  Future<void> _quickJoin(ColorHuntRound round) async {
    try {
      await AppScope.of(context).colorHunt.joinRound(round.id);
      if (!mounted) return;
      await _openRound(round.id);
    } catch (_) {
      if (mounted) showDesignToast(context, 'Beitritt fehlgeschlagen.');
    }
  }

  Future<void> _quickDecline(ColorHuntRound round) async {
    try {
      await AppScope.of(context).colorHunt.declineRound(round.id);
      if (!mounted) return;
      showDesignToast(context, 'Einladung abgelehnt.');
      _load();
    } catch (_) {
      if (mounted) showDesignToast(context, 'Aktion fehlgeschlagen.');
    }
  }

  String _statusLabel(ColorHuntRound round) {
    if (round.isEnded) return '✓ Beendet';
    final endsAt = round.endsAt;
    if (endsAt == null) return 'Kein Limit';
    final diff = endsAt.difference(DateTime.now().toUtc());
    if (diff.isNegative) return '✓ Beendet';
    if (diff.inDays >= 1) return 'Noch ${diff.inDays}T';
    if (diff.inHours >= 1) return 'Noch ${diff.inHours}h';
    return 'Noch ${diff.inMinutes.clamp(1, 59)}m';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final notifications = AppScope.of(context).notification;

    return DesignSurface(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: DesignText(
            'Color Hunt',
            style: DesignTextStyle.title,
            color: tokens.textHigh,
          ),
          actions: <Widget>[
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: DesignButton(
                label: 'Neue Runde',
                icon: Icons.add_rounded,
                onPressed: _createNewRound,
              ),
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: tokens.textLow.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    _FilterTab(
                      label: 'Meine',
                      selected: _filter == 'mine',
                      onTap: () {
                        if (_filter == 'mine') return;
                        setState(() => _filter = 'mine');
                        _load();
                      },
                    ),
                    _FilterTab(
                      label: 'Offen',
                      selected: _filter == 'open',
                      onTap: () {
                        if (_filter == 'open') return;
                        setState(() => _filter = 'open');
                        _load();
                      },
                    ),
                    _FilterTab(
                      label: 'Beendet',
                      selected: _filter == 'ended',
                      onTap: () {
                        if (_filter == 'ended') return;
                        setState(() => _filter = 'ended');
                        _load();
                      },
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: DesignSpinner())
                  : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          DesignText(_error!, color: tokens.textLow),
                          const SizedBox(height: 12),
                          DesignButton(label: 'Erneut laden', onPressed: _load),
                        ],
                      ),
                    )
                  : _rounds.isEmpty
                  ? _buildEmptyState(tokens)
                  : ListenableBuilder(
                      listenable: notifications,
                      builder: (context, _) {
                        final unreadIds = notifications.unreadColorHuntRoundIds;
                        return DesignRefreshIndicator(
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                            itemCount: _rounds.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final round = _rounds[index];
                              return _buildRoundCard(
                                round,
                                tokens,
                                hasUnread: unreadIds.contains(round.id),
                              );
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(DesignTokens tokens) {
    final msg = switch (_filter) {
      'open' => 'Aktuell gibt es keine offenen Community-Runden.',
      'ended' => 'Du hast noch keine beendeten Runden.',
      _ => 'Noch keine aktiven Runden. Starte deine erste Farbenjagd!',
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.palette_outlined, size: 42, color: tokens.textLow),
            const SizedBox(height: 12),
            DesignText(msg, textAlign: TextAlign.center, color: tokens.textLow),
            const SizedBox(height: 16),
            DesignButton(
              label: 'Neue Runde starten',
              icon: Icons.add_rounded,
              onPressed: _createNewRound,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoundCard(
    ColorHuntRound round,
    DesignTokens tokens, {
    required bool hasUnread,
  }) {
    final myColor = round.myColor ?? round.sharedColor;
    final accent = myColor?.color ?? tokens.accentA;

    return GestureDetector(
      onTap: () => _openRound(round.id),
      child: DesignCard(
        pulseColor: hasUnread ? tokens.accentA : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      DesignText(
                        round.title,
                        style: DesignTextStyle.subtitle,
                        color: tokens.textHigh,
                      ),
                      const SizedBox(height: 2),
                      DesignText(
                        myColor != null
                            ? '${round.isSolo ? 'Solo' : '${round.joinedCount} Spieler'} · ${myColor.name} · ${round.gridSize}×${round.gridSize}'
                            : '${round.joinedCount} Spieler · ${round.gridSize}×${round.gridSize}',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (round.isEnded ? tokens.textLow : Colors.green)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: DesignText(
                    _statusLabel(round),
                    style: DesignTextStyle.label,
                    color: round.isEnded ? tokens.textLow : Colors.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (round.isInvited)
              Row(
                children: <Widget>[
                  Expanded(
                    child: DesignButton(
                      label: 'Beitreten',
                      onPressed: () => _quickJoin(round),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DesignButton(
                    label: 'Ablehnen',
                    variant: DesignButtonVariant.outlined,
                    onPressed: () => _quickDecline(round),
                  ),
                ],
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      ColorHuntMiniGrid(
                        gridSize: round.gridSize,
                        filledSlots: round.myFilledSlots,
                        color: accent,
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          DesignText(
                            round.isJoined
                                ? '${round.myFilledCount}/${round.totalSlots} Felder'
                                : 'Offene Runde',
                            style: DesignTextStyle.subtitle,
                            color: tokens.textHigh,
                          ),
                          DesignText(
                            round.isJoined
                                ? '${round.myPoints} Punkte'
                                : 'Tippen zum Mitspielen',
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                          ),
                        ],
                      ),
                    ],
                  ),
                  Row(
                    children: <Widget>[
                      for (final p in round.playersPreview.take(3))
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ColorHuntMiniGrid(
                            gridSize: round.gridSize,
                            filledSlots: p.filledSlots,
                            color: p.color?.color ?? tokens.accentA,
                            cellSize: 5,
                            spacing: 1.5,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterTab extends StatelessWidget {
  const _FilterTab({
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
    return Expanded(
      child: GestureDetector(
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
      ),
    );
  }
}
