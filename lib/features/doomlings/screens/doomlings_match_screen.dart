import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_pulse_dot.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/doomlings_models.dart';
import '../services/doomlings_card_cache_service.dart';
import '../services/doomlings_service.dart';
import '../widgets/doomlings_card_widget.dart';
import '../widgets/doomlings_era_tracker.dart';
import '../widgets/doomlings_event_log.dart';
import '../widgets/doomlings_finish_celebration.dart';
import '../widgets/doomlings_table_animations.dart';
import '../widgets/doomlings_trait_piles.dart';

/// Prompt-Operationen, bei denen Karten direkt auf der eigenen Hand gewählt
/// werden (Abwerfen, Stabilisieren, Weitergeben, Ausspielen).
const Set<String> doomlingsOwnHandPromptOps = <String>{
  'discard_hand',
  'stabilize_discard',
  'age_enlightenment_discard',
  'age_alien_terraform',
  'give_hand_card_to_seat',
  'give_hand_card',
  'age_of_reason_keep',
  'play_hand_card_now',
  'we_eloquence',
};

/// Gibt `true` zurück, wenn der Prompt Karten aus der eigenen Hand auswählen
/// lässt (und deshalb direkt auf der normalen Hand selektiert wird).
bool isDoomlingsOwnHandPrompt(Map<String, dynamic>? prompt) {
  if (prompt == null) return false;
  final op = prompt['op'] as String?;
  return op != null && doomlingsOwnHandPromptOps.contains(op);
}

/// Online-Spieltisch & Lobby für Doomlings (`/arcade/doomlings/matches/:matchId`).
///
/// Unterstützt Live-Multiplayer (Echtzeit via Centrifugo `doomlings:<matchId>`)
/// und asynchrones Spielen. Das Karten-Compendium ist jederzeit über den Header
/// direkt aus der laufenden Partie aufrufbar.
class DoomlingsMatchScreen extends StatefulWidget {
  const DoomlingsMatchScreen({super.key, required this.matchId});

  final String matchId;

  @override
  State<DoomlingsMatchScreen> createState() => _DoomlingsMatchScreenState();
}

class _DoomlingsMatchScreenState extends State<DoomlingsMatchScreen>
    with WidgetsBindingObserver {
  DoomlingsMatchDetail? _match;
  DoomlingsCatalog? _catalog;
  bool _loading = true;
  bool _submitting = false;
  bool _reloading = false;
  bool _reloadQueued = false;
  String? _error;
  bool _hasLoaded = false;

  Future<void> Function()? _unwatch;
  Timer? _fallbackPoll;

  // Lokale Auswahlzustände für interaktive Prompts
  final List<String> _promptMultiSelection = <String>[];
  final Set<int> _selectedHandIndices = <int>{};
  final Set<int> _selectedOptionIndices = <int>{};
  String? _promptSecondaryChoice;
  int? _promptOpponentChoice;

  // Anker & Overlays für Spieltisch-Animationen
  final GlobalKey _deckKey = GlobalKey();
  final GlobalKey _discardKey = GlobalKey();
  final GlobalKey _handKey = GlobalKey();
  final GlobalKey _traitPileKey = GlobalKey();
  final List<OverlayEntry> _activeOverlays = <OverlayEntry>[];
  String? _recentlyPlayedCardKey;
  Timer? _highlightClearTimer;
  bool _finishCelebrationShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_init());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_reloadMatchOnly());
      unawaited(_restartWatch());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fallbackPoll?.cancel();
    _highlightClearTimer?.cancel();
    for (final entry in _activeOverlays) {
      if (entry.mounted) entry.remove();
    }
    _activeOverlays.clear();
    unawaited(_unwatch?.call());
    super.dispose();
  }

  Future<void> _init() async {
    final scope = AppScope.of(context);

    // Ungelesene Benachrichtigungen für diese Partie als gelesen markieren
    final unreadIds = scope.notification.unreadIdsForDoomlingsMatch(
      widget.matchId,
    );
    if (unreadIds.isNotEmpty) {
      unawaited(
        scope.auth.getAccessToken().then(
          (tok) => scope.notification.markRead(unreadIds, token: tok),
        ),
      );
    }

    await _loadAll();
    if (!mounted) return;

    _fallbackPoll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && _match?.status != 'finished' && !_submitting) {
        unawaited(_reloadMatchOnly());
      }
    });

    await _restartWatch();
  }

  Future<void> _restartWatch() async {
    final previous = _unwatch;
    _unwatch = null;
    if (previous != null) {
      await previous();
    }
    if (!mounted || _match?.status == 'finished') return;

    final dl = AppScope.of(context).doomlings;
    final cleanup = await dl.watchMatch(
      widget.matchId,
      (remoteVersion, eventType) {
        if (!mounted) return;
        if (DoomlingsService.shouldReloadMatch(
          current: _match,
          remoteVersion: remoteVersion,
          eventType: eventType,
        )) {
          unawaited(_reloadMatchOnly());
        }
      },
      onResync: () {
        if (mounted) unawaited(_reloadMatchOnly());
      },
    );
    if (!mounted) {
      await cleanup();
      return;
    }
    _unwatch = cleanup;
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final dl = AppScope.of(context).doomlings;
      final results = await Future.wait([
        dl.getCatalog(),
        dl.getMatch(widget.matchId),
      ]);
      if (!mounted) return;
      setState(() {
        _catalog = results[0] as DoomlingsCatalog;
        _match = results[1] as DoomlingsMatchDetail;
        _resetPromptSelections();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  Future<void> _reloadMatchOnly() async {
    if (_reloading) {
      _reloadQueued = true;
      return;
    }
    _reloading = true;
    try {
      final detail = await AppScope.of(
        context,
      ).doomlings.getMatch(widget.matchId);
      if (!mounted) return;
      final prev = _match;
      final stateChanged =
          prev == null ||
          detail.stateVersion != prev.stateVersion ||
          detail.status != prev.status;
      setState(() {
        _match = detail;
        if (stateChanged) {
          _resetPromptSelections();
        }
      });
      if (stateChanged) {
        _scheduleTransitionAnimations(prev, detail);
      }
    } on ApiException catch (e) {
      if (e.statusCode == 404 && mounted) {
        showDesignToast(
          context,
          'Diese Partie wurde gelöscht.',
          tone: DesignToastTone.warning,
        );
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/arcade/doomlings');
        }
      }
    } catch (_) {
    } finally {
      _reloading = false;
      if (_reloadQueued && mounted) {
        _reloadQueued = false;
        unawaited(_reloadMatchOnly());
      }
    }
  }

  void _resetPromptSelections() {
    _promptMultiSelection.clear();
    _selectedHandIndices.clear();
    _selectedOptionIndices.clear();
    _promptSecondaryChoice = null;
    _promptOpponentChoice = null;
  }

  void _trackOverlay(OverlayEntry? entry) {
    if (entry == null) return;
    _activeOverlays.removeWhere((e) => !e.mounted);
    _activeOverlays.add(entry);
  }

  void _scheduleTransitionAnimations(
    DoomlingsMatchDetail? prev,
    DoomlingsMatchDetail next,
  ) {
    final byKey = _catalog?.byKey ?? const <String, DoomlingsCard>{};
    final diff = analyzeDoomlingsTransition(prev, next, byKey);
    if (diff.isEmpty) return;

    if (diff.viewerPlayedCardKeys.isNotEmpty) {
      _highlightClearTimer?.cancel();
      setState(() => _recentlyPlayedCardKey = diff.viewerPlayedCardKeys.last);
      _highlightClearTimer = Timer(const Duration(milliseconds: 1400), () {
        if (mounted) setState(() => _recentlyPlayedCardKey = null);
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final dl = AppScope.of(context).doomlings;
      final nextState = next.state;
      if (nextState == null) return;

      // 1. Ausgelegte eigene Karte: Hand → Trait Pile
      if (diff.viewerPlayedCardKeys.isNotEmpty) {
        showDoomlingsFlyingCards(
          context,
          fromKey: _handKey,
          toKey: _traitPileKey,
          cards: [for (final k in diff.viewerPlayedCardKeys) byKey[k]],
          cache: dl.cardCache,
          fallbackFromFraction: const Offset(0.5, 0.65),
          fallbackToFraction: const Offset(0.5, 0.85),
        );
      }

      // 2. Abgeworfene eigene Karte(n): Hand → Ablagestapel
      if (diff.viewerDiscardedCardKeys.isNotEmpty) {
        showDoomlingsFlyingCards(
          context,
          fromKey: _handKey,
          toKey: _discardKey,
          cards: [for (final k in diff.viewerDiscardedCardKeys) byKey[k]],
          cache: dl.cardCache,
          fallbackFromFraction: const Offset(0.5, 0.68),
          fallbackToFraction: const Offset(0.74, 0.34),
        );
      }

      // 3. Gezogene Karte(n): Nachziehstapel → Hand
      if (diff.viewerDrawnCount > 0) {
        showDoomlingsFlyingCards(
          context,
          fromKey: _deckKey,
          toKey: _handKey,
          cards: List<DoomlingsCard?>.filled(diff.viewerDrawnCount, null),
          cache: dl.cardCache,
          fallbackFromFraction: const Offset(0.26, 0.34),
          fallbackToFraction: const Offset(0.5, 0.68),
        );
      }

      // 4. Gegner-Zug kurz oben einblenden
      if (diff.opponentPlayed.isNotEmpty) {
        final ev = diff.opponentPlayed.last;
        final player = nextState.players
            .where((p) => p.seatIndex == ev.seatIndex)
            .firstOrNull;
        final card = byKey[ev.cardKey];
        if (player != null && card != null) {
          _trackOverlay(
            showDoomlingsOpponentMoveOverlay(
              context,
              player: player,
              card: card,
              cache: dl.cardCache,
            ),
          );
        }
      }

      // 5. Neue Ära / Katastrophe oder Spielerwechsel-Overlay
      if (diff.revealedAgeKey != null) {
        final ageCard = byKey[diff.revealedAgeKey!];
        if (ageCard != null) {
          _trackOverlay(
            showDoomlingsAgeRevealOverlay(
              context,
              card: ageCard,
              cache: dl.cardCache,
              era: nextState.currentEra,
              isCatastrophe: diff.revealedIsCatastrophe,
              catastropheCount: nextState.catastrophesRevealed.length,
            ),
          );
          return;
        }
      }

      // 6. Abschluss-Animation (Sieges-/Niederlagen-Wertung) beim Übergang
      // auf 'finished' einmalig automatisch abspielen.
      if (prev != null &&
          prev.status != 'finished' &&
          nextState.phase == 'finished' &&
          nextState.scores != null &&
          !_finishCelebrationShown) {
        _finishCelebrationShown = true;
        unawaited(
          showDoomlingsFinishCelebration(
            context,
            state: nextState,
            byKey: byKey,
            cache: dl.cardCache,
          ),
        );
        return;
      }

      if (diff.turnChangedToSeat != null) {
        final isViewerTurn =
            nextState.viewerSeat != null &&
            nextState.viewerSeat == diff.turnChangedToSeat;
        final subtitle = switch (nextState.phase) {
          'play_when' => 'Reaktionsfenster (Play When)',
          'prompt' => 'Entscheidung erforderlich',
          _ => null,
        };
        _trackOverlay(
          showDoomlingsTurnOverlay(
            context,
            players: nextState.players,
            previousSeat: diff.turnChangedFromSeat,
            activeSeat: diff.turnChangedToSeat!,
            isViewer: isViewerTurn,
            subtitle: subtitle,
          ),
        );
      }
    });
  }

  Future<void> _sendAction({
    required String type,
    String? cardKey,
    int? targetSeat,
    dynamic selection,
  }) async {
    final m = _match;
    if (m == null || _submitting) return;
    setState(() => _submitting = true);
    try {
      final updated = await AppScope.of(context).doomlings.applyAction(
        m.id,
        expectedVersion: m.stateVersion,
        type: type,
        cardKey: cardKey,
        targetSeat: targetSeat,
        selection: selection,
      );
      if (!mounted) return;
      setState(() {
        _match = updated;
        _resetPromptSelections();
        _submitting = false;
      });
      _scheduleTransitionAnimations(m, updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showDesignToast(
        context,
        describeApiError(e),
        tone: DesignToastTone.danger,
      );
      unawaited(_reloadMatchOnly());
    }
  }

  Future<void> _confirmAndPlayTrait(DoomlingsCard card) async {
    final lang = AppScope.of(context).doomlings.cardCache.language;
    final ok = await showDesignDialog<bool>(
      context: context,
      title: '${card.name(lang)} ausspielen?',
      message: card.text(lang).isNotEmpty
          ? card.text(lang)
          : 'Eigenschaft (${card.pointsLabel} Pkt.) in deinen Trait Pile legen.',
      confirmLabel: 'Ausspielen',
      cancelLabel: 'Abbrechen',
    );
    if (ok == true && mounted) {
      await _sendAction(type: 'play_trait', cardKey: card.cardKey);
    }
  }

  Future<void> _playSelfAwareness(DoomlingsGameState state) async {
    final opponents = state.players
        .where((p) => p.seatIndex != state.viewerSeat)
        .toList();
    if (opponents.isEmpty) return;

    await showDesignSheet<void>(
      context: context,
      child: Builder(
        builder: (ctx) {
          final tokens = DesignTheme.of(ctx);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DesignText(
                'Selbstbewusstsein in gegnerischen Trait Pile spielen',
                style: DesignTextStyle.subtitle,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceMd),
              for (final opp in opponents) ...[
                DesignButton(
                  label: '${opp.displayName} (-1 Pkt.)',
                  variant: DesignButtonVariant.outlined,
                  fullWidth: true,
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    unawaited(
                      _sendAction(
                        type: 'play_when',
                        cardKey: 'trait-self-awareness',
                        targetSeat: opp.seatIndex,
                      ),
                    );
                  },
                ),
                SizedBox(height: tokens.spaceSm),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _showPlayerPileSheet(DoomlingsPlayerState player) async {
    final dl = AppScope.of(context).doomlings;
    final byKey = _catalog?.byKey ?? const <String, DoomlingsCard>{};

    await showDesignSheet<void>(
      context: context,
      child: Builder(
        builder: (ctx) {
          final tokens = DesignTheme.of(ctx);
          return SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.65,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    DesignAvatar(
                      imageUrl: player.avatarUrl,
                      name: player.displayName,
                      size: 36,
                    ),
                    SizedBox(width: tokens.spaceSm),
                    Expanded(
                      child: DesignText(
                        '${player.displayName} – Trait Pile (${player.traitPile.length})',
                        style: DesignTextStyle.subtitle,
                        linkify: false,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  'Genpool: ${player.genePool} · Handkarten: ${player.handCount} · Dominants: ${player.dominantCount}/2',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceMd),
                Expanded(
                  child: player.traitPile.isEmpty
                      ? Center(
                          child: DesignText(
                            'Noch keine Eigenschaften im Trait Pile.',
                            style: DesignTextStyle.body,
                            color: tokens.textLow,
                            linkify: false,
                          ),
                        )
                      : SingleChildScrollView(
                          padding: EdgeInsets.only(bottom: tokens.spaceXl),
                          child: DoomlingsColorTraitPiles(
                            traitKeys: player.traitPile,
                            byKey: byKey,
                            cache: dl.cardCache,
                            cardWidth: 112,
                            overlapStep: 44,
                            padding: EdgeInsets.zero,
                          ),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final dl = AppScope.of(context).doomlings;

    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            title: _match?.title ?? 'Doomlings',
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Zurück',
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/arcade/doomlings');
                }
              },
            ),
            actions: [
              // Chronologisches Zuglogbuch direkt aus dem Header aufrufbar
              if (_match != null && _match!.status != 'lobby')
                DesignIconButton(
                  icon: Icons.receipt_long_rounded,
                  tooltip: 'Zuglogbuch öffnen',
                  onPressed: () => showDoomlingsEventLogSheet(
                    context,
                    events: _match!.events,
                    players: _match!.players,
                    byKey: _catalog?.byKey ?? const <String, DoomlingsCard>{},
                    cache: dl.cardCache,
                  ),
                ),
              // Compendium immer direkt aus laufender Partie zugreifbar!
              DesignIconButton(
                icon: Icons.menu_book_rounded,
                tooltip: 'Karten-Compendium öffnen',
                onPressed: () =>
                    showDoomlingsCompendiumSheet(context, service: dl),
              ),
              DesignIconButton(
                icon: Icons.refresh_rounded,
                tooltip: 'Aktualisieren',
                onPressed: _loadAll,
              ),
            ],
          ),
          Expanded(
            child: _loading
                ? const Center(child: DesignSpinner())
                : _error != null
                ? Center(
                    child: DesignCard(
                      child: DesignText(
                        _error!,
                        style: DesignTextStyle.body,
                        color: tokens.danger,
                        linkify: false,
                      ),
                    ),
                  )
                : _match == null
                ? const SizedBox.shrink()
                : _match!.status == 'lobby'
                ? _buildLobbyView(tokens, _match!)
                : _buildGameTableView(tokens, dl, _match!),
          ),
        ],
      ),
    );
  }

  Widget _buildLobbyView(dynamic tokens, DoomlingsMatchDetail m) {
    final scope = AppScope.of(context);
    final myId = scope.auth.userId;
    final isCreator = m.createdByUserId == myId;
    final joined = m.players.where((p) => p.status == 'joined').toList();
    final me = m.players.where((p) => p.userId == myId).firstOrNull;

    return DesignRefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: tokens.spaceXl),
        children: [
          DesignCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: tokens.spaceXs,
                  runSpacing: tokens.spaceXs,
                  children: [
                    DesignBadge(
                      label: m.mode == 'async'
                          ? 'Asynchron (Push)'
                          : 'Live (Echtzeit)',
                      color: tokens.primary,
                    ),
                    DesignBadge(
                      label: '${joined.length} / 8 bereit',
                      color: tokens.surfaceVariant,
                    ),
                    const DesignBadge(label: '1st Edition · Standard'),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                const DesignText(
                  'Spieler in der Lobby',
                  style: DesignTextStyle.subtitle,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceSm),
                for (final p in m.players) ...[
                  Row(
                    children: [
                      DesignAvatar(
                        imageUrl: p.avatarUrl,
                        name: p.displayName,
                        size: 36,
                      ),
                      SizedBox(width: tokens.spaceSm),
                      Expanded(
                        child: DesignText(
                          p.displayName,
                          style: DesignTextStyle.body,
                          linkify: false,
                        ),
                      ),
                      DesignBadge(
                        label: switch (p.status) {
                          'joined' => 'Bereit',
                          'invited' => 'Eingeladen',
                          'declined' => 'Abgelehnt',
                          _ => p.status,
                        },
                        color: p.status == 'joined'
                            ? tokens.success
                            : tokens.surfaceVariant,
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spaceSm),
                ],
                SizedBox(height: tokens.spaceMd),
                if (me == null || me.status != 'joined') ...[
                  DesignButton(
                    label: 'Lobby beitreten',
                    icon: Icons.login_rounded,
                    fullWidth: true,
                    loading: _submitting,
                    onPressed: _submitting
                        ? null
                        : () async {
                            setState(() => _submitting = true);
                            try {
                              final updated = await scope.doomlings.joinMatch(
                                m.id,
                              );
                              if (mounted) {
                                setState(() {
                                  _match = updated;
                                  _submitting = false;
                                });
                                unawaited(_restartWatch());
                              }
                            } catch (e) {
                              if (mounted) {
                                setState(() => _submitting = false);
                                showDesignToast(
                                  context,
                                  describeApiError(e),
                                  tone: DesignToastTone.danger,
                                );
                              }
                            }
                          },
                  ),
                  if (me?.status == 'invited') ...[
                    SizedBox(height: tokens.spaceSm),
                    DesignButton(
                      label: 'Einladung ablehnen',
                      variant: DesignButtonVariant.outlined,
                      fullWidth: true,
                      onPressed: () async {
                        await scope.doomlings.declineMatch(m.id);
                        if (mounted) context.pop();
                      },
                    ),
                  ],
                ],
                if (isCreator) ...[
                  SizedBox(height: tokens.spaceSm),
                  DesignButton(
                    label: joined.length >= 2
                        ? 'Partie starten (${joined.length} Spieler)'
                        : 'Mindestens 2 Spieler nötig',
                    icon: Icons.play_arrow_rounded,
                    fullWidth: true,
                    loading: _submitting,
                    onPressed: joined.length >= 2 && !_submitting
                        ? () async {
                            setState(() => _submitting = true);
                            try {
                              final started = await scope.doomlings.startMatch(
                                m.id,
                              );
                              if (mounted) {
                                setState(() {
                                  _match = started;
                                  _submitting = false;
                                });
                              }
                            } catch (e) {
                              if (mounted) {
                                setState(() => _submitting = false);
                                showDesignToast(
                                  context,
                                  describeApiError(e),
                                  tone: DesignToastTone.danger,
                                );
                              }
                            }
                          }
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGameTableView(
    dynamic tokens,
    DoomlingsService dl,
    DoomlingsMatchDetail m,
  ) {
    final state = m.state;
    if (state == null) {
      return const Center(child: DesignSpinner());
    }

    final byKey = _catalog?.byKey ?? const <String, DoomlingsCard>{};
    final lang = dl.cardCache.language;
    final currentAge = byKey[state.currentAgeKey];
    final viewer = state.viewerPlayer;
    final waitingPlayer = state.waitingOnSeat != null
        ? state.players
              .where((p) => p.seatIndex == state.waitingOnSeat)
              .firstOrNull
        : null;
    final isMyDecision =
        state.viewerSeat != null && state.waitingOnSeat == state.viewerSeat;

    return DesignRefreshIndicator(
      onRefresh: _reloadMatchOnly,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: tokens.spaceXl),
        children: [
          // Status & Ära-Kopfzeile
          DesignCard(
            pulseColor: isMyDecision ? tokens.accentA : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (isMyDecision) ...[
                      DesignPulseDot(color: tokens.accentA),
                      SizedBox(width: tokens.spaceSm),
                    ],
                    Expanded(
                      child: DesignText(
                        state.phase == 'finished'
                            ? 'Weltende – Partie abgeschlossen!'
                            : (isMyDecision
                                  ? 'Du bist dran!'
                                  : 'Wartet auf ${waitingPlayer?.displayName ?? 'Spieler'}…'),
                        style: DesignTextStyle.subtitle,
                        linkify: false,
                      ),
                    ),
                    DesignBadge(
                      label: 'Ära ${state.currentEra}/3',
                      color: tokens.primary,
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceSm),
                Wrap(
                  spacing: tokens.spaceXs,
                  runSpacing: tokens.spaceXs,
                  children: [
                    DesignBadge(
                      label:
                          'Katastrophen: ${state.catastrophesRevealed.length}/3',
                      color: state.catastrophesRevealed.length >= 2
                          ? tokens.danger
                          : tokens.surfaceVariant,
                    ),
                    DesignBadge(
                      label: 'Deck: ${state.traitDeckCount}',
                      color: tokens.surfaceVariant,
                    ),
                    GestureDetector(
                      onTap: () => showDoomlingsDiscardPileSheet(
                        context,
                        state: state,
                        byKey: byKey,
                        cache: dl.cardCache,
                      ),
                      child: DesignBadge(
                        label: 'Ablage: ${state.discardPileCount}',
                        color: tokens.surfaceVariant,
                      ),
                    ),
                    GestureDetector(
                      onTap: () => showDoomlingsEventLogSheet(
                        context,
                        events: m.events,
                        players: m.players,
                        byKey: byKey,
                        cache: dl.cardCache,
                      ),
                      child: DesignBadge(
                        label: 'Logbuch (${m.events.length})',
                        color: tokens.primary,
                      ),
                    ),
                  ],
                ),
                if (currentAge != null) ...[
                  SizedBox(height: tokens.spaceMd),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DoomlingsCardTile(
                        card: currentAge,
                        cache: dl.cardCache,
                        width: 84,
                        onTap: () => showDoomlingsCardDetailSheet(
                          context,
                          card: currentAge,
                          cache: dl.cardCache,
                        ),
                      ),
                      SizedBox(width: tokens.spaceMd),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DesignText(
                              currentAge.name(lang),
                              style: DesignTextStyle.subtitle,
                              linkify: false,
                            ),
                            SizedBox(height: tokens.spaceXs),
                            DesignText(
                              currentAge.text(lang),
                              style: DesignTextStyle.body,
                              color: tokens.textLow,
                              linkify: false,
                            ),
                            if (currentAge.finalCatastrophe(lang) != null &&
                                currentAge
                                    .finalCatastrophe(lang)!
                                    .isNotEmpty) ...[
                              SizedBox(height: tokens.spaceSm),
                              Container(
                                width: double.infinity,
                                padding: EdgeInsets.all(tokens.spaceSm),
                                decoration: BoxDecoration(
                                  color: tokens.warning.withValues(
                                    alpha:
                                        state.effectiveFinalCatastropheKey ==
                                            currentAge.cardKey
                                        ? 0.18
                                        : 0.10,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    tokens.radiusSm,
                                  ),
                                  border: Border.all(
                                    color: tokens.warning.withValues(
                                      alpha:
                                          state.effectiveFinalCatastropheKey ==
                                              currentAge.cardKey
                                          ? 0.9
                                          : 0.45,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.public_off_rounded,
                                          size: 14,
                                          color: tokens.warning,
                                        ),
                                        SizedBox(width: tokens.spaceXs / 2),
                                        Expanded(
                                          child: DesignText(
                                            state.effectiveFinalCatastropheKey ==
                                                    currentAge.cardKey
                                                ? "WORLD'S END (AKTIV)"
                                                : "World's End (bei 3. Katastrophe)",
                                            style: DesignTextStyle.label,
                                            color: tokens.warning,
                                            linkify: false,
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: tokens.spaceXs / 2),
                                    DesignText(
                                      currentAge.finalCatastrophe(lang)!,
                                      style: DesignTextStyle.body,
                                      linkify: false,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
                if (state.peekedNextAgeKey != null) ...[
                  SizedBox(height: tokens.spaceSm),
                  DesignBadge(
                    label:
                        'Vorschau nächste Ära: ${byKey[state.peekedNextAgeKey!]?.name(lang) ?? state.peekedNextAgeKey!}',
                    color: tokens.warning,
                  ),
                ],
                SizedBox(height: tokens.spaceMd),
                DoomlingsEraTracker(
                  state: state,
                  byKey: byKey,
                  cache: dl.cardCache,
                ),
              ],
            ),
          ),

          // World's End Übersicht (prominent bei 3. Katastrophe oder World's-End-Karten)
          if (state.catastrophesRevealed.length >= 3 ||
              state.effectiveFinalCatastropheKey != null ||
              state.players.any(
                (p) => p.traitPile.any(
                  (k) => byKey[k]?.subtypes.contains('worlds_end') == true,
                ),
              )) ...[
            SizedBox(height: tokens.spaceMd),
            DoomlingsWorldsEndCard(
              state: state,
              byKey: byKey,
              cache: dl.cardCache,
            ),
          ],

          // Endstand bei beendeter Partie (inkl. Punkte-Aufschlüsselung & Replay)
          if (state.phase == 'finished' && state.scores != null) ...[
            SizedBox(height: tokens.spaceMd),
            DoomlingsScoreboardCard(
              state: state,
              byKey: byKey,
              cache: dl.cardCache,
              onReplayCelebration: () => showDoomlingsFinishCelebration(
                context,
                state: state,
                byKey: byKey,
                cache: dl.cardCache,
              ),
            ),
          ],

          // Kompaktes Spieltisch-Feld: Nachziehstapel & Ablagestapel
          SizedBox(height: tokens.spaceMd),
          DoomlingsTablePilesCard(
            state: state,
            byKey: byKey,
            cache: dl.cardCache,
            deckKey: _deckKey,
            discardKey: _discardKey,
          ),

          // Spieler-Leiste (horizontal, clipBehavior: Clip.none!)
          SizedBox(height: tokens.spaceMd),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Row(
              children: [
                for (final (idx, p) in state.players.indexed) ...[
                  if (idx > 0) SizedBox(width: tokens.spaceMd),
                  SizedBox(
                    width: 172,
                    child: DesignCard(
                      margin: EdgeInsets.zero,
                      pulseColor: p.seatIndex == state.waitingOnSeat
                          ? tokens.accentA
                          : null,
                      onTap: () => _showPlayerPileSheet(p),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              DesignAvatar(
                                imageUrl: p.avatarUrl,
                                name: p.displayName,
                                size: 28,
                              ),
                              SizedBox(width: tokens.spaceXs),
                              Expanded(
                                child: DesignText(
                                  p.displayName,
                                  style: DesignTextStyle.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  linkify: false,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: tokens.spaceXs),
                          DesignText(
                            'Genpool ${p.genePool} · Hand ${p.handCount}',
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                            linkify: false,
                          ),
                          DesignText(
                            'Trait Pile ${p.traitPile.length} · Dom ${p.dominantCount}/2',
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                            linkify: false,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Play-When Reaktionsfenster (Chromatophores / Parasitic)
          if (state.playWhenWindow != null) ...[
            SizedBox(height: tokens.spaceMd),
            _buildPlayWhenCard(tokens, dl, state.playWhenWindow!, byKey, lang),
          ],

          // Interaktiver Effekt- / Stabilisieren-Prompt
          if (state.pendingPrompt != null) ...[
            SizedBox(height: tokens.spaceMd),
            _buildPromptCard(
              tokens,
              dl,
              state,
              state.pendingPrompt!,
              byKey,
              lang,
            ),
          ],

          // Eigene Hand (nur bei laufender Partie & aktivem Teilnehmer)
          if (state.phase != 'finished' &&
              viewer != null &&
              viewer.hand != null) ...[
            SizedBox(height: tokens.spaceLg),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: Row(
                children: [
                  Expanded(
                    child: DesignText(
                      'Deine Hand (${viewer.hand!.length} · Genpool ${viewer.genePool})',
                      style: DesignTextStyle.subtitle,
                      linkify: false,
                    ),
                  ),
                  if (state.canPlaySelfAwareness)
                    DesignButton(
                      label: 'Selbstbewusstsein',
                      variant: DesignButtonVariant.outlined,
                      onPressed: () => _playSelfAwareness(state),
                    ),
                ],
              ),
            ),
            SizedBox(height: tokens.spaceSm),
            if (state.canSkipOptionalPlay)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  tokens.spaceLg,
                  0,
                  tokens.spaceLg,
                  tokens.spaceSm,
                ),
                child: DesignButton(
                  label: 'Optionalen Bonus-Zug überspringen',
                  variant: DesignButtonVariant.outlined,
                  fullWidth: true,
                  loading: _submitting,
                  onPressed: () => _sendAction(type: 'skip_optional_play'),
                ),
              ),
            if (state.canSkipUnplayable)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  tokens.spaceLg,
                  0,
                  tokens.spaceLg,
                  tokens.spaceSm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: DesignButton(
                        label: 'Zug überspringen',
                        variant: DesignButtonVariant.outlined,
                        loading: _submitting,
                        onPressed: () => _sendAction(type: 'skip_unplayable'),
                      ),
                    ),
                    if (state.canDiscardHandDraw3) ...[
                      SizedBox(width: tokens.spaceSm),
                      Expanded(
                        child: DesignButton(
                          label: 'Hand abwerfen & 3 ziehen',
                          loading: _submitting,
                          onPressed: () =>
                              _sendAction(type: 'discard_hand_draw_3'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            KeyedSubtree(
              key: _handKey,
              child: _buildHandStrip(tokens, dl, state, viewer, byKey),
            ),

            // Eigener Trait Pile (Dominants + farblich getrennte Stapel)
            SizedBox(height: tokens.spaceLg),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: DesignText(
                'Dein Trait Pile (${viewer.traitPile.length} · Dominants ${viewer.dominantCount}/2)',
                style: DesignTextStyle.subtitle,
                linkify: false,
              ),
            ),
            SizedBox(height: tokens.spaceSm),
            KeyedSubtree(
              key: _traitPileKey,
              child: DoomlingsColorTraitPiles(
                traitKeys: viewer.traitPile,
                byKey: byKey,
                cache: dl.cardCache,
                cardWidth: 108,
                overlapStep: 44,
                highlightedCardKey: _recentlyPlayedCardKey,
                emptyText:
                    'Tippe eine hervorgehobene Handkarte an, um sie auszuspielen (lange drücken für Details).',
              ),
            ),
          ],

          // Vollständiger Endzustand bei beendeter Partie (Trait Piles aller
          // Spieler + chronologisches Zuglogbuch – auch aus Karriere abrufbar)
          if (state.phase == 'finished') ...[
            SizedBox(height: tokens.spaceLg),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: const DesignText(
                'Alle Trait Piles (Endzustand)',
                style: DesignTextStyle.subtitle,
                linkify: false,
              ),
            ),
            for (final p in state.players) ...[
              SizedBox(height: tokens.spaceMd),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                child: Row(
                  children: [
                    DesignAvatar(
                      imageUrl: p.avatarUrl,
                      name: p.displayName,
                      size: 28,
                    ),
                    SizedBox(width: tokens.spaceSm),
                    Expanded(
                      child: DesignText(
                        '${p.displayName} – Trait Pile (${p.traitPile.length})',
                        style: DesignTextStyle.subtitle,
                        linkify: false,
                      ),
                    ),
                    DesignBadge(
                      label: 'Genpool ${p.genePool}',
                      color: tokens.surfaceVariant,
                    ),
                  ],
                ),
              ),
              SizedBox(height: tokens.spaceXs),
              DoomlingsColorTraitPiles(
                traitKeys: p.traitPile,
                byKey: byKey,
                cache: dl.cardCache,
                cardWidth: 104,
                overlapStep: 44,
                emptyText: 'Keine Karten im Trait Pile.',
              ),
            ],
            SizedBox(height: tokens.spaceLg),
            DesignCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: DesignText(
                          'Zuglogbuch (chronologisch)',
                          style: DesignTextStyle.subtitle,
                          linkify: false,
                        ),
                      ),
                      DesignBadge(
                        label: '${m.events.length} Einträge',
                        color: tokens.primary,
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spaceSm),
                  const DesignDivider(),
                  SizedBox(height: tokens.spaceSm),
                  DoomlingsEventLogEmbedded(
                    events: m.events,
                    players: m.players,
                    byKey: byKey,
                    cache: dl.cardCache,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHandStrip(
    dynamic tokens,
    DoomlingsService dl,
    DoomlingsGameState state,
    DoomlingsPlayerState viewer,
    Map<String, DoomlingsCard> byKey,
  ) {
    final hand = viewer.hand ?? const <String>[];
    final prompt = state.pendingPrompt;
    final ownHandSelection = isDoomlingsOwnHandPrompt(prompt);

    final eligibleKeys = <String>{};
    var maxSelect = 1;
    if (ownHandSelection && prompt != null) {
      final options = (prompt['options'] as List<dynamic>? ?? const []);
      for (final raw in options) {
        if (raw is Map) {
          final k = (raw['cardKey'] ?? raw['id'])?.toString();
          if (k != null && k.isNotEmpty) eligibleKeys.add(k);
        }
      }
      final minSel = (prompt['minSelect'] as num?)?.toInt() ?? 1;
      maxSelect = (prompt['maxSelect'] as num?)?.toInt() ?? minSel;
      if (prompt['kind'] == 'select_hand_and_opponent') {
        maxSelect = 1;
      }
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        ownHandSelection ? tokens.spaceMd : tokens.spaceXs,
        tokens.spaceLg,
        tokens.spaceXs,
      ),
      child: Row(
        children: [
          for (final (idx, key) in hand.indexed) ...[
            if (idx > 0) SizedBox(width: tokens.spaceMd),
            if (byKey[key] != null)
              if (ownHandSelection)
                _SelectableCardTile(
                  card: byKey[key]!,
                  cache: dl.cardCache,
                  width: 136,
                  selected: _selectedHandIndices.contains(idx),
                  eligible: eligibleKeys.contains(key),
                  onTap: () {
                    if (!eligibleKeys.contains(key)) {
                      showDoomlingsCardDetailSheet(
                        context,
                        card: byKey[key]!,
                        cache: dl.cardCache,
                      );
                      return;
                    }
                    setState(() {
                      if (_selectedHandIndices.contains(idx)) {
                        _selectedHandIndices.remove(idx);
                      } else if (maxSelect == 1) {
                        _selectedHandIndices
                          ..clear()
                          ..add(idx);
                      } else if (_selectedHandIndices.length < maxSelect) {
                        _selectedHandIndices.add(idx);
                      }
                    });
                  },
                  onLongPress: () => showDoomlingsCardDetailSheet(
                    context,
                    card: byKey[key]!,
                    cache: dl.cardCache,
                  ),
                )
              else
                DoomlingsCardTile(
                  card: byKey[key]!,
                  cache: dl.cardCache,
                  width: 136,
                  highlighted: state.playableCardKeys.contains(key),
                  disabled:
                      state.phase == 'player_turn' &&
                      state.activePlayerSeat == state.viewerSeat &&
                      !state.playableCardKeys.contains(key),
                  onTap: state.playableCardKeys.contains(key)
                      ? () => _confirmAndPlayTrait(byKey[key]!)
                      : () => showDoomlingsCardDetailSheet(
                          context,
                          card: byKey[key]!,
                          cache: dl.cardCache,
                        ),
                  onLongPress: () => showDoomlingsCardDetailSheet(
                    context,
                    card: byKey[key]!,
                    cache: dl.cardCache,
                  ),
                ),
          ],
        ],
      ),
    );
  }

  Widget _buildPlayWhenCard(
    dynamic tokens,
    DoomlingsService dl,
    Map<String, dynamic> pw,
    Map<String, DoomlingsCard> byKey,
    DoomlingsCardLanguage lang,
  ) {
    final playedKey = pw['cardKey'] as String? ?? '';
    final playedCard = byKey[playedKey];
    final options = (pw['options'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();

    return DesignCard(
      pulseColor: tokens.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DesignText(
            'Reaktionsfenster (Play When)',
            style: DesignTextStyle.subtitle,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceSm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (playedCard != null) ...[
                DoomlingsCardTile(
                  card: playedCard,
                  cache: dl.cardCache,
                  width: 78,
                  onTap: () => showDoomlingsCardDetailSheet(
                    context,
                    card: playedCard,
                    cache: dl.cardCache,
                  ),
                ),
                SizedBox(width: tokens.spaceMd),
              ],
              Expanded(
                child: DesignText(
                  'Gespielt wird: ${playedCard?.name(lang) ?? playedKey}. Möchtest du reagieren?',
                  style: DesignTextStyle.body,
                  color: tokens.textLow,
                  linkify: false,
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final (idx, opt) in options.indexed) ...[
                  if (idx > 0) SizedBox(width: tokens.spaceMd),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (byKey[opt] != null) ...[
                        DoomlingsCardTile(
                          card: byKey[opt]!,
                          cache: dl.cardCache,
                          width: 108,
                          highlighted: true,
                          onTap: _submitting
                              ? null
                              : () => _sendAction(
                                  type: 'play_when',
                                  cardKey: opt,
                                ),
                          onLongPress: () => showDoomlingsCardDetailSheet(
                            context,
                            card: byKey[opt]!,
                            cache: dl.cardCache,
                          ),
                        ),
                        SizedBox(height: tokens.spaceXs),
                      ],
                      DesignButton(
                        label: '${byKey[opt]?.name(lang) ?? opt} spielen',
                        loading: _submitting,
                        onPressed: _submitting
                            ? null
                            : () =>
                                  _sendAction(type: 'play_when', cardKey: opt),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          DesignButton(
            label: 'Passen',
            variant: DesignButtonVariant.outlined,
            fullWidth: true,
            loading: _submitting,
            onPressed: _submitting
                ? null
                : () => _sendAction(type: 'pass_play_when'),
          ),
        ],
      ),
    );
  }

  Widget _buildPromptCard(
    dynamic tokens,
    DoomlingsService dl,
    DoomlingsGameState state,
    Map<String, dynamic> prompt,
    Map<String, DoomlingsCard> byKey,
    DoomlingsCardLanguage lang,
  ) {
    final kind = prompt['kind'] as String? ?? '';
    final op = prompt['op'] as String? ?? '';
    final title = prompt['titleDe'] as String? ?? 'Entscheidung erforderlich';
    final isWorldsEndPrompt = op.startsWith('we_');
    final sourceKey = prompt['sourceCardKey'] as String?;
    final sourceCard = sourceKey != null ? byKey[sourceKey] : null;
    final promptPulse = isWorldsEndPrompt ? tokens.warning : tokens.accentA;

    Widget promptHeader() {
      if (!isWorldsEndPrompt && sourceCard == null) {
        return DesignText(
          title,
          style: DesignTextStyle.subtitle,
          linkify: false,
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isWorldsEndPrompt) ...[
            Row(
              children: [
                Icon(Icons.public_off_rounded, size: 16, color: tokens.warning),
                SizedBox(width: tokens.spaceXs / 2),
                DesignBadge(label: "WORLD'S END EFFEKT", color: tokens.warning),
              ],
            ),
            SizedBox(height: tokens.spaceXs),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (sourceCard != null) ...[
                DoomlingsCardTile(
                  card: sourceCard,
                  cache: dl.cardCache,
                  width: 58,
                  onTap: () => showDoomlingsCardDetailSheet(
                    context,
                    card: sourceCard,
                    cache: dl.cardCache,
                  ),
                ),
                SizedBox(width: tokens.spaceSm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      title,
                      style: DesignTextStyle.subtitle,
                      linkify: false,
                    ),
                    if (sourceCard != null &&
                        sourceCard.text(lang).isNotEmpty) ...[
                      SizedBox(height: tokens.spaceXs / 2),
                      DesignText(
                        sourceCard.text(lang),
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                        linkify: false,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    }

    final options = (prompt['options'] as List<dynamic>? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final minSelect = (prompt['minSelect'] as num?)?.toInt() ?? 1;
    final maxSelect = (prompt['maxSelect'] as num?)?.toInt() ?? minSelect;

    String optionLabel(Map<String, dynamic> opt) {
      if (opt['labelDe'] is String) return opt['labelDe'] as String;
      final ck = opt['cardKey'] as String?;
      final seat = (opt['seat'] as num?)?.toInt();
      if (ck != null) {
        final cName = byKey[ck]?.name(lang) ?? ck;
        if (seat != null) {
          final p = state.players
              .where((pl) => pl.seatIndex == seat)
              .firstOrNull;
          return '${p?.displayName ?? 'Spieler $seat'}: $cName';
        }
        return cName;
      }
      if (seat != null) {
        final p = state.players.where((pl) => pl.seatIndex == seat).firstOrNull;
        return p?.displayName ?? 'Spieler $seat';
      }
      return opt['id']?.toString() ?? '';
    }

    if (kind == 'confirm') {
      return DesignCard(
        pulseColor: promptPulse,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            promptHeader(),
            SizedBox(height: tokens.spaceMd),
            for (final (i, opt) in options.indexed) ...[
              if (i > 0) SizedBox(height: tokens.spaceSm),
              DesignButton(
                label: optionLabel(opt),
                variant: i == 0
                    ? DesignButtonVariant.filled
                    : DesignButtonVariant.outlined,
                fullWidth: true,
                loading: _submitting,
                onPressed: _submitting
                    ? null
                    : () => _sendAction(
                        type: 'resolve_prompt',
                        selection: opt['id'],
                      ),
              ),
            ],
          ],
        ),
      );
    }

    if (kind == 'select_faith_swap') {
      final fromColor = _promptMultiSelection.isNotEmpty
          ? _promptMultiSelection.first
          : null;
      return DesignCard(
        pulseColor: promptPulse,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            promptHeader(),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              'Von Farbe:',
              style: DesignTextStyle.label,
              color: tokens.textLow,
              linkify: false,
            ),
            SizedBox(height: tokens.spaceXs),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: [
                for (final opt in options)
                  DesignChip(
                    label: optionLabel(opt),
                    dotColor: doomlingsBucketAccentColor(
                      opt['id'].toString(),
                      tokens,
                    ),
                    selected: fromColor == opt['id'],
                    onTap: () => setState(() {
                      _promptMultiSelection
                        ..clear()
                        ..add(opt['id'].toString());
                    }),
                  ),
              ],
            ),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              'Zu neuer Farbe:',
              style: DesignTextStyle.label,
              color: tokens.textLow,
              linkify: false,
            ),
            SizedBox(height: tokens.spaceXs),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: [
                for (final opt in options)
                  DesignChip(
                    label: optionLabel(opt),
                    dotColor: doomlingsBucketAccentColor(
                      opt['id'].toString(),
                      tokens,
                    ),
                    selected: _promptSecondaryChoice == opt['id'],
                    onTap: () => setState(
                      () => _promptSecondaryChoice = opt['id'].toString(),
                    ),
                  ),
              ],
            ),
            SizedBox(height: tokens.spaceMd),
            Row(
              children: [
                Expanded(
                  child: DesignButton(
                    label: 'Nicht ändern',
                    variant: DesignButtonVariant.outlined,
                    onPressed: _submitting
                        ? null
                        : () => _sendAction(
                            type: 'resolve_prompt',
                            selection: {},
                          ),
                  ),
                ),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: DesignButton(
                    label: 'Farbe ändern',
                    loading: _submitting,
                    onPressed:
                        fromColor != null &&
                            _promptSecondaryChoice != null &&
                            fromColor != _promptSecondaryChoice &&
                            !_submitting
                        ? () => _sendAction(
                            type: 'resolve_prompt',
                            selection: {
                              'from': fromColor,
                              'to': _promptSecondaryChoice,
                            },
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // Direkte Auswahl auf der eigenen Hand (Abwerfen, Stabilisieren, Weitergeben, Ausspielen)
    if (isDoomlingsOwnHandPrompt(prompt) && state.viewerPlayer?.hand != null) {
      final hand = state.viewerPlayer!.hand!;
      final isGiveWithOpponent = kind == 'select_hand_and_opponent';
      final oppSeats = (prompt['opponentSeats'] as List<dynamic>? ?? const [])
          .map((e) => (e as num).toInt())
          .toList();
      final effectiveMin = isGiveWithOpponent ? 1 : minSelect;
      final effectiveMax = isGiveWithOpponent ? 1 : maxSelect;
      final selectedKeys = [
        for (final idx in _selectedHandIndices)
          if (idx >= 0 && idx < hand.length) hand[idx],
      ];
      final countOk =
          selectedKeys.length >= effectiveMin &&
          selectedKeys.length <= effectiveMax;
      final canSubmit =
          !_submitting &&
          countOk &&
          (!isGiveWithOpponent || _promptOpponentChoice != null);

      final actionLabel = _ownHandActionLabel(op, selectedKeys.length);

      return DesignCard(
        pulseColor: promptPulse,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            promptHeader(),
            SizedBox(height: tokens.spaceXs),
            DesignText(
              effectiveMin == effectiveMax
                  ? 'Direkt in deiner Hand antippen · Gewählt: ${selectedKeys.length} / $effectiveMin'
                  : 'Direkt in deiner Hand antippen · Gewählt: ${selectedKeys.length} ($effectiveMin–$effectiveMax)',
              style: DesignTextStyle.label,
              color: tokens.textLow,
              linkify: false,
            ),
            if (isGiveWithOpponent) ...[
              SizedBox(height: tokens.spaceMd),
              DesignText(
                'Gegner wählen:',
                style: DesignTextStyle.label,
                color: tokens.textLow,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceXs),
              Wrap(
                spacing: tokens.spaceXs,
                runSpacing: tokens.spaceXs,
                children: [
                  for (final s in oppSeats)
                    DesignChip(
                      label:
                          state.players
                              .where((p) => p.seatIndex == s)
                              .firstOrNull
                              ?.displayName ??
                          'Spieler $s',
                      selected: _promptOpponentChoice == s,
                      onTap: () => setState(() => _promptOpponentChoice = s),
                    ),
                ],
              ),
            ],
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              label: actionLabel,
              fullWidth: true,
              loading: _submitting,
              onPressed: canSubmit
                  ? () {
                      final dynamic payload;
                      if (isGiveWithOpponent) {
                        payload = {
                          'cardKey': selectedKeys.first,
                          'targetSeat': _promptOpponentChoice,
                        };
                      } else if (effectiveMax == 1 &&
                          selectedKeys.length == 1) {
                        payload = selectedKeys.first;
                      } else {
                        payload = selectedKeys;
                      }
                      unawaited(
                        _sendAction(type: 'resolve_prompt', selection: payload),
                      );
                    }
                  : null,
            ),
          ],
        ),
      );
    }

    if (kind == 'select_own_trait_and_opponent') {
      final oppSeats = (prompt['opponentSeats'] as List<dynamic>? ?? const [])
          .map((e) => (e as num).toInt())
          .toList();
      final selectedIdx = _selectedOptionIndices.isNotEmpty
          ? _selectedOptionIndices.first
          : null;
      final selectedCard = selectedIdx != null && selectedIdx < options.length
          ? options[selectedIdx]['id'].toString()
          : null;
      return DesignCard(
        pulseColor: tokens.accentA,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignText(title, style: DesignTextStyle.subtitle, linkify: false),
            SizedBox(height: tokens.spaceSm),
            _buildCardOptionGallery(
              tokens: tokens,
              dl: dl,
              state: state,
              options: options,
              byKey: byKey,
              maxSelect: 1,
            ),
            SizedBox(height: tokens.spaceMd),
            DesignText(
              'Gegner wählen:',
              style: DesignTextStyle.label,
              color: tokens.textLow,
              linkify: false,
            ),
            SizedBox(height: tokens.spaceXs),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: [
                for (final s in oppSeats)
                  DesignChip(
                    label:
                        state.players
                            .where((p) => p.seatIndex == s)
                            .firstOrNull
                            ?.displayName ??
                        'Spieler $s',
                    selected: _promptOpponentChoice == s,
                    onTap: () => setState(() => _promptOpponentChoice = s),
                  ),
              ],
            ),
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              label: 'Bestätigen',
              fullWidth: true,
              loading: _submitting,
              onPressed:
                  selectedCard != null &&
                      _promptOpponentChoice != null &&
                      !_submitting
                  ? () => _sendAction(
                      type: 'resolve_prompt',
                      selection: {
                        'cardKey': selectedCard,
                        'targetSeat': _promptOpponentChoice,
                      },
                    )
                  : null,
            ),
          ],
        ),
      );
    }

    final hasCardOptions = options.any((o) => o['cardKey'] is String);
    if (hasCardOptions) {
      final selectedIds = [
        for (final idx in _selectedOptionIndices)
          if (idx >= 0 && idx < options.length) options[idx]['id'].toString(),
      ];
      return DesignCard(
        pulseColor: promptPulse,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            promptHeader(),
            SizedBox(height: tokens.spaceXs),
            DesignText(
              minSelect == maxSelect
                  ? 'Gewählt: ${selectedIds.length} / $minSelect (lange drücken für Details)'
                  : 'Gewählt: ${selectedIds.length} ($minSelect–$maxSelect · lange drücken für Details)',
              style: DesignTextStyle.label,
              color: tokens.textLow,
              linkify: false,
            ),
            SizedBox(height: tokens.spaceSm),
            _buildCardOptionGallery(
              tokens: tokens,
              dl: dl,
              state: state,
              options: options,
              byKey: byKey,
              maxSelect: maxSelect,
            ),
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              label: selectedIds.isEmpty && minSelect == 0
                  ? 'Überspringen'
                  : 'Auswahl bestätigen',
              fullWidth: true,
              loading: _submitting,
              onPressed:
                  !_submitting &&
                      selectedIds.length >= minSelect &&
                      selectedIds.length <= maxSelect
                  ? () => _sendAction(
                      type: 'resolve_prompt',
                      selection: maxSelect == 1 && selectedIds.length == 1
                          ? selectedIds.first
                          : selectedIds,
                    )
                  : null,
            ),
          ],
        ),
      );
    }

    // Nicht-Karten-Auswahl (Farben, Gegner)
    final isColorPrompt = kind == 'select_color';
    return DesignCard(
      pulseColor: promptPulse,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          promptHeader(),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            minSelect == maxSelect
                ? 'Gewählt: ${_promptMultiSelection.length} / $minSelect'
                : 'Gewählt: ${_promptMultiSelection.length} ($minSelect–$maxSelect)',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceXs,
            runSpacing: tokens.spaceXs,
            children: [
              for (final opt in options)
                DesignChip(
                  label: optionLabel(opt),
                  dotColor: isColorPrompt
                      ? doomlingsBucketAccentColor(opt['id'].toString(), tokens)
                      : null,
                  selected: _promptMultiSelection.contains(
                    opt['id'].toString(),
                  ),
                  onTap: () {
                    final id = opt['id'].toString();
                    setState(() {
                      if (_promptMultiSelection.contains(id)) {
                        _promptMultiSelection.remove(id);
                      } else if (_promptMultiSelection.length < maxSelect) {
                        _promptMultiSelection.add(id);
                      } else if (maxSelect == 1) {
                        _promptMultiSelection
                          ..clear()
                          ..add(id);
                      }
                    });
                  },
                ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          DesignButton(
            label: 'Auswahl bestätigen',
            fullWidth: true,
            loading: _submitting,
            onPressed:
                !_submitting &&
                    _promptMultiSelection.length >= minSelect &&
                    _promptMultiSelection.length <= maxSelect
                ? () => _sendAction(
                    type: 'resolve_prompt',
                    selection:
                        maxSelect == 1 && _promptMultiSelection.length == 1
                        ? _promptMultiSelection.first
                        : List<String>.from(_promptMultiSelection),
                  )
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildCardOptionGallery({
    required dynamic tokens,
    required DoomlingsService dl,
    required DoomlingsGameState state,
    required List<Map<String, dynamic>> options,
    required Map<String, DoomlingsCard> byKey,
    required int maxSelect,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: EdgeInsets.only(top: tokens.spaceSm, bottom: tokens.spaceXs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (idx, opt) in options.indexed) ...[
            if (idx > 0) SizedBox(width: tokens.spaceSm),
            Builder(
              builder: (_) {
                final cardKey = opt['cardKey'] as String?;
                final card = cardKey != null ? byKey[cardKey] : null;
                final seat = (opt['seat'] as num?)?.toInt();
                final owner = seat != null
                    ? state.players
                          .where((p) => p.seatIndex == seat)
                          .firstOrNull
                    : null;
                final selected = _selectedOptionIndices.contains(idx);

                void toggle() {
                  setState(() {
                    if (_selectedOptionIndices.contains(idx)) {
                      _selectedOptionIndices.remove(idx);
                    } else if (maxSelect == 1) {
                      _selectedOptionIndices
                        ..clear()
                        ..add(idx);
                    } else if (_selectedOptionIndices.length < maxSelect) {
                      _selectedOptionIndices.add(idx);
                    }
                  });
                }

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (owner != null) ...[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DesignAvatar(
                            imageUrl: owner.avatarUrl,
                            name: owner.displayName,
                            size: 18,
                          ),
                          SizedBox(width: tokens.spaceXs / 2),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 88),
                            child: DesignText(
                              owner.displayName,
                              style: DesignTextStyle.label,
                              color: tokens.textLow,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              linkify: false,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.spaceXs),
                    ],
                    if (card != null)
                      _SelectableCardTile(
                        card: card,
                        cache: dl.cardCache,
                        width: 112,
                        selected: selected,
                        eligible: true,
                        onTap: toggle,
                        onLongPress: () => showDoomlingsCardDetailSheet(
                          context,
                          card: card,
                          cache: dl.cardCache,
                        ),
                      )
                    else
                      DesignChip(
                        label:
                            opt['labelDe']?.toString() ??
                            cardKey ??
                            opt['id'].toString(),
                        selected: selected,
                        onTap: toggle,
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  String _ownHandActionLabel(String op, int selectedCount) {
    if (selectedCount == 0 &&
        (op == 'age_enlightenment_discard' ||
            op == 'age_alien_terraform' ||
            op == 'play_hand_card_now' ||
            op == 'we_eloquence')) {
      return 'Überspringen';
    }
    return switch (op) {
      'discard_hand' || 'age_enlightenment_discard' =>
        selectedCount > 1 ? '$selectedCount Karten abwerfen' : 'Abwerfen',
      'stabilize_discard' || 'age_alien_terraform' =>
        selectedCount > 1
            ? '$selectedCount abwerfen & stabilisieren'
            : 'Abwerfen & stabilisieren',
      'give_hand_card' || 'give_hand_card_to_seat' => 'Karte weitergeben',
      'age_of_reason_keep' => 'Karte behalten',
      'play_hand_card_now' || 'we_eloquence' => 'Karte ausspielen',
      _ => 'Auswahl bestätigen',
    };
  }
}

/// Auswahlkarte mit sanftem Anheben & Häkchen-Badge für Hand- und Prompt-Auswahl.
class _SelectableCardTile extends StatelessWidget {
  const _SelectableCardTile({
    required this.card,
    required this.cache,
    required this.width,
    required this.selected,
    required this.eligible,
    required this.onTap,
    required this.onLongPress,
  });

  final DoomlingsCard card;
  final DoomlingsCardCacheService cache;
  final double width;
  final bool selected;
  final bool eligible;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final disableAnim = MediaQuery.disableAnimationsOf(context);

    return AnimatedContainer(
      duration: disableAnim ? Duration.zero : tokens.durationFast,
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(0, selected ? -10 : 0, 0),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          DoomlingsCardTile(
            card: card,
            cache: cache,
            width: width,
            highlighted: selected,
            disabled: !eligible,
            onTap: onTap,
            onLongPress: onLongPress,
          ),
          if (selected)
            Positioned(
              top: -6,
              right: -6,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: tokens.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: tokens.surface, width: 2),
                  boxShadow: tokens.surfaceShadow,
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: tokens.onPrimary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
