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
import '../services/doomlings_service.dart';
import '../widgets/doomlings_card_widget.dart';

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

class _DoomlingsMatchScreenState extends State<DoomlingsMatchScreen> {
  DoomlingsMatchDetail? _match;
  DoomlingsCatalog? _catalog;
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  bool _hasLoaded = false;

  Future<void> Function()? _unwatch;
  Timer? _fallbackPoll;

  // Lokale Auswahlzustände für interaktive Prompts
  final List<String> _promptMultiSelection = <String>[];
  String? _promptSecondaryChoice;
  int? _promptOpponentChoice;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_init());
    }
  }

  @override
  void dispose() {
    _fallbackPoll?.cancel();
    unawaited(_unwatch?.call());
    super.dispose();
  }

  Future<void> _init() async {
    final scope = AppScope.of(context);
    final dl = scope.doomlings;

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

    _unwatch = await dl.watchMatch(widget.matchId, (remoteVersion) {
      if (!mounted) return;
      if (_match == null || remoteVersion > _match!.stateVersion) {
        unawaited(_reloadMatchOnly());
      }
    });

    _fallbackPoll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && _match?.status != 'finished' && !_submitting) {
        unawaited(_reloadMatchOnly());
      }
    });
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
    try {
      final detail = await AppScope.of(
        context,
      ).doomlings.getMatch(widget.matchId);
      if (!mounted) return;
      setState(() {
        _match = detail;
        _resetPromptSelections();
      });
    } catch (_) {}
  }

  void _resetPromptSelections() {
    _promptMultiSelection.clear();
    _promptSecondaryChoice = null;
    _promptOpponentChoice = null;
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
          : 'Eigenschaft (${card.pointsLabel} Pkt.) in deinen Stapel legen.',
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
                'Selbstbewusstsein in gegnerischen Stapel spielen',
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
                        '${player.displayName} – Eigenschaftsstapel (${player.traitPile.length})',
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
                            'Noch keine Eigenschaften ausgespielt.',
                            style: DesignTextStyle.body,
                            color: tokens.textLow,
                            linkify: false,
                          ),
                        )
                      : GridView.builder(
                          padding: EdgeInsets.only(bottom: tokens.spaceXl),
                          gridDelegate:
                              SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 145,
                                mainAxisSpacing: tokens.spaceSm,
                                crossAxisSpacing: tokens.spaceSm,
                                childAspectRatio: 1 / 1.4,
                              ),
                          itemCount: player.traitPile.length,
                          itemBuilder: (ctx, i) {
                            final key = player.traitPile[i];
                            final card = byKey[key];
                            if (card == null) {
                              return DesignBadge(label: key);
                            }
                            return DoomlingsCardTile(
                              card: card,
                              cache: dl.cardCache,
                              width: 130,
                              onTap: () => showDoomlingsCardDetailSheet(
                                ctx,
                                card: card,
                                cache: dl.cardCache,
                              ),
                            );
                          },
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
                    DesignBadge(
                      label: 'Ablage: ${state.discardPileCount}',
                      color: tokens.surfaceVariant,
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
                            if (currentAge.finalCatastrophe(lang) != null) ...[
                              SizedBox(height: tokens.spaceXs),
                              DesignText(
                                'Weltende: ${currentAge.finalCatastrophe(lang)!}',
                                style: DesignTextStyle.label,
                                color: tokens.warning,
                                linkify: false,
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
              ],
            ),
          ),

          // Endstand bei beendeter Partie
          if (state.phase == 'finished' && state.scores != null) ...[
            SizedBox(height: tokens.spaceMd),
            _buildScoreboardCard(tokens, state),
          ],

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
                            'Stapel ${p.traitPile.length} · Dom ${p.dominantCount}/2',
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
            _buildPlayWhenCard(tokens, state.playWhenWindow!, byKey, lang),
          ],

          // Interaktiver Effekt- / Stabilisieren-Prompt
          if (state.pendingPrompt != null) ...[
            SizedBox(height: tokens.spaceMd),
            _buildPromptCard(tokens, state, state.pendingPrompt!, byKey, lang),
          ],

          // Eigene Hand (falls aktiver Teilnehmer)
          if (viewer != null && viewer.hand != null) ...[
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
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: EdgeInsets.symmetric(
                horizontal: tokens.spaceLg,
                vertical: tokens.spaceXs,
              ),
              child: Row(
                children: [
                  for (final (idx, key) in viewer.hand!.indexed) ...[
                    if (idx > 0) SizedBox(width: tokens.spaceMd),
                    if (byKey[key] != null)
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
            ),

            // Eigener Eigenschaftsstapel
            SizedBox(height: tokens.spaceLg),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: DesignText(
                'Dein Eigenschaftsstapel (${viewer.traitPile.length} · Dominants ${viewer.dominantCount}/2)',
                style: DesignTextStyle.subtitle,
                linkify: false,
              ),
            ),
            SizedBox(height: tokens.spaceSm),
            if (viewer.traitPile.isEmpty)
              DesignCard(
                child: DesignText(
                  'Tippe eine hervorgehobene Handkarte an, um sie auszuspielen (lange drücken für Details).',
                  style: DesignTextStyle.body,
                  color: tokens.textLow,
                  linkify: false,
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.spaceLg,
                  vertical: tokens.spaceXs,
                ),
                child: Row(
                  children: [
                    for (final (idx, key) in viewer.traitPile.indexed) ...[
                      if (idx > 0) SizedBox(width: tokens.spaceSm),
                      if (byKey[key] != null)
                        DoomlingsCardTile(
                          card: byKey[key]!,
                          cache: dl.cardCache,
                          width: 108,
                          onTap: () => showDoomlingsCardDetailSheet(
                            context,
                            card: byKey[key]!,
                            cache: dl.cardCache,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildPlayWhenCard(
    dynamic tokens,
    Map<String, dynamic> pw,
    Map<String, DoomlingsCard> byKey,
    DoomlingsCardLanguage lang,
  ) {
    final playedKey = pw['cardKey'] as String? ?? '';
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
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Gespielt wird: ${byKey[playedKey]?.name(lang) ?? playedKey}. Möchtest du reagieren?',
            style: DesignTextStyle.body,
            color: tokens.textLow,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceMd),
          for (final opt in options) ...[
            DesignButton(
              label: '${byKey[opt]?.name(lang) ?? opt} spielen',
              fullWidth: true,
              loading: _submitting,
              onPressed: _submitting
                  ? null
                  : () => _sendAction(type: 'play_when', cardKey: opt),
            ),
            SizedBox(height: tokens.spaceSm),
          ],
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
    DoomlingsGameState state,
    Map<String, dynamic> prompt,
    Map<String, DoomlingsCard> byKey,
    DoomlingsCardLanguage lang,
  ) {
    final kind = prompt['kind'] as String? ?? '';
    final title = prompt['titleDe'] as String? ?? 'Entscheidung erforderlich';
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
        pulseColor: tokens.accentA,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignText(title, style: DesignTextStyle.subtitle, linkify: false),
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
        pulseColor: tokens.accentA,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignText(title, style: DesignTextStyle.subtitle, linkify: false),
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

    if (kind == 'select_own_trait_and_opponent' ||
        kind == 'select_hand_and_opponent') {
      final oppSeats = (prompt['opponentSeats'] as List<dynamic>? ?? const [])
          .map((e) => (e as num).toInt())
          .toList();
      final selectedCard = _promptMultiSelection.isNotEmpty
          ? _promptMultiSelection.first
          : null;
      return DesignCard(
        pulseColor: tokens.accentA,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignText(title, style: DesignTextStyle.subtitle, linkify: false),
            SizedBox(height: tokens.spaceSm),
            Wrap(
              spacing: tokens.spaceXs,
              runSpacing: tokens.spaceXs,
              children: [
                for (final opt in options)
                  DesignChip(
                    label: optionLabel(opt),
                    selected: selectedCard == opt['id'],
                    onTap: () => setState(() {
                      _promptMultiSelection
                        ..clear()
                        ..add(opt['id'].toString());
                    }),
                  ),
              ],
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

    // Standard single or multi-select prompt
    return DesignCard(
      pulseColor: tokens.accentA,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(title, style: DesignTextStyle.subtitle, linkify: false),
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

  Widget _buildScoreboardCard(dynamic tokens, DoomlingsGameState state) {
    final scores = List<Map<String, dynamic>>.from(state.scores ?? const []);
    scores.sort(
      (a, b) => ((a['placement'] as num?)?.toInt() ?? 99).compareTo(
        (b['placement'] as num?)?.toInt() ?? 99,
      ),
    );

    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DesignText(
            'Endwertung',
            style: DesignTextStyle.subtitle,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceSm),
          const DesignDivider(),
          SizedBox(height: tokens.spaceSm),
          for (final sc in scores) ...[
            Builder(
              builder: (_) {
                final seat = (sc['seatIndex'] as num?)?.toInt() ?? 0;
                final p = state.players
                    .where((pl) => pl.seatIndex == seat)
                    .firstOrNull;
                return Padding(
                  padding: EdgeInsets.only(bottom: tokens.spaceSm),
                  child: Row(
                    children: [
                      DesignBadge(
                        label: '#${sc['placement']}',
                        color: sc['isWinner'] == true
                            ? tokens.warning
                            : tokens.surfaceVariant,
                      ),
                      SizedBox(width: tokens.spaceSm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DesignText(
                              p?.displayName ?? 'Spieler $seat',
                              style: DesignTextStyle.subtitle,
                              linkify: false,
                            ),
                            DesignText(
                              'Basis ${sc['faceValueScore']} · Bonus ${sc['bonusScore']} · Katastrophe ${sc['catastropheScore']}',
                              style: DesignTextStyle.label,
                              color: tokens.textLow,
                              linkify: false,
                            ),
                          ],
                        ),
                      ),
                      DesignBadge(
                        label: '${sc['totalScore']} Pkt.',
                        color: sc['isWinner'] == true
                            ? tokens.success
                            : tokens.primary,
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
