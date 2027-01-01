import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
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
  static const List<String> _filters = <String>['mine', 'open', 'ended'];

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
      if (mounted) {
        showDesignToast(
          context,
          'Beitritt fehlgeschlagen.',
          tone: DesignToastTone.danger,
        );
      }
    }
  }

  Future<void> _quickDecline(ColorHuntRound round) async {
    try {
      await AppScope.of(context).colorHunt.declineRound(round.id);
      if (!mounted) return;
      showDesignToast(context, 'Einladung abgelehnt.');
      _load();
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Aktion fehlgeschlagen.',
          tone: DesignToastTone.danger,
        );
      }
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

  bool _isRoundEnded(ColorHuntRound round) {
    if (round.isEnded) return true;
    final endsAt = round.endsAt;
    return endsAt != null &&
        endsAt.difference(DateTime.now().toUtc()).isNegative;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final notifications = AppScope.of(context).notification;

    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Zurück',
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/arcade');
                }
              },
            ),
            title: 'Color Hunt',
            actions: <Widget>[
              DesignIconButton(
                icon: Icons.add_rounded,
                tinted: true,
                tooltip: 'Neue Runde',
                onPressed: _createNewRound,
              ),
            ],
          ),
          DesignTabBar(
            items: const <DesignTabBarItem>[
              DesignTabBarItem(label: 'Meine'),
              DesignTabBarItem(label: 'Offen'),
              DesignTabBarItem(label: 'Beendet'),
            ],
            index: _filters.indexOf(_filter).clamp(0, _filters.length - 1),
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceMd,
            ),
            onChanged: (i) {
              final next = _filters[i];
              if (_filter == next) return;
              setState(() => _filter = next);
              _load();
            },
          ),
          Expanded(
            child: _loading
                ? const Center(child: DesignSpinner())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.spaceXl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          DesignText(
                            _error!,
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
                : _rounds.isEmpty
                ? _buildEmptyState(tokens)
                : ListenableBuilder(
                    listenable: notifications,
                    builder: (context, _) {
                      final unreadIds = notifications.unreadColorHuntRoundIds;
                      return DesignRefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: EdgeInsets.fromLTRB(
                            tokens.spaceLg,
                            tokens.spaceSm,
                            tokens.spaceLg,
                            tokens.spaceXl,
                          ),
                          itemCount: _rounds.length,
                          separatorBuilder: (_, _) =>
                              SizedBox(height: tokens.spaceMd),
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
        padding: EdgeInsets.all(tokens.spaceXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.palette_outlined, size: 42, color: tokens.textLow),
            SizedBox(height: tokens.spaceMd),
            DesignText(msg, textAlign: TextAlign.center, color: tokens.textLow),
            SizedBox(height: tokens.spaceLg),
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
    final ended = _isRoundEnded(round);

    return DesignCard(
      margin: EdgeInsets.zero,
      pulseColor: hasUnread ? tokens.accentA : null,
      semanticLabel: round.title,
      onTap: () => _openRound(round.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                    SizedBox(height: tokens.spaceXs / 2),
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
              SizedBox(width: tokens.spaceSm),
              DesignBadge(
                label: _statusLabel(round),
                color: ended ? tokens.surfaceVariant : tokens.success,
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          if (round.isInvited)
            Row(
              children: <Widget>[
                Expanded(
                  child: DesignButton(
                    label: 'Beitreten',
                    onPressed: () => _quickJoin(round),
                  ),
                ),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: DesignButton(
                    label: 'Ablehnen',
                    variant: DesignButtonVariant.outlined,
                    onPressed: () => _quickDecline(round),
                  ),
                ),
              ],
            )
          else
            Row(
              children: <Widget>[
                ColorHuntMiniGrid(
                  gridSize: round.gridSize,
                  filledSlots: round.myFilledSlots,
                  color: accent,
                ),
                SizedBox(width: tokens.spaceMd),
                Expanded(
                  child: Column(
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
                ),
                if (round.playersPreview.isNotEmpty) ...<Widget>[
                  SizedBox(width: tokens.spaceSm),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (final p in round.playersPreview.take(3))
                        Padding(
                          padding: EdgeInsets.only(left: tokens.spaceXs),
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
              ],
            ),
        ],
      ),
    );
  }
}
