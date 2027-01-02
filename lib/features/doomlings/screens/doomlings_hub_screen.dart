import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_pulse_dot.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../user/models/user_models.dart';
import '../models/doomlings_models.dart';
import '../services/doomlings_service.dart';
import '../widgets/doomlings_card_widget.dart';

/// Haupt-Hub für Doomlings (Arcade-Einstieg `/arcade/doomlings`).
///
/// Enthält drei Tabs:
/// 1. Partien (Live & Asynchron, Lobbys, Einladungen)
/// 2. Compendium (alle 1st-Edition-Karten durchsuchen)
/// 3. Score-Rechner (Tischrunden bewerten & in Karriere speichern)
class DoomlingsHubScreen extends StatefulWidget {
  const DoomlingsHubScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<DoomlingsHubScreen> createState() => _DoomlingsHubScreenState();
}

class _DoomlingsHubScreenState extends State<DoomlingsHubScreen>
    with WidgetsBindingObserver {
  late int _tabIndex = widget.initialTab.clamp(0, 2);
  String _matchFilter = 'mine';
  List<DoomlingsMatchSummary> _matches = const [];
  DoomlingsCatalog? _catalog;
  bool _loadingMatches = true;
  String? _error;
  bool _hasLoaded = false;
  Future<void> Function()? _unwatchUser;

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
      unawaited(_bootstrap());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_loadMatches(silent: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_unwatchUser?.call());
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final scope = AppScope.of(context);
    final dl = scope.doomlings;
    await dl.cardCache.ensureInitialized();
    unawaited(_loadCatalog());
    await _loadMatches();
    if (!mounted) return;
    final userId = scope.auth.userId;
    if (userId != null && userId.isNotEmpty) {
      final cleanup = await dl.watchUserMatches(
        userId,
        () {
          if (mounted) unawaited(_loadMatches(silent: true));
        },
        onResync: () {
          if (mounted) unawaited(_loadMatches(silent: true));
        },
      );
      if (!mounted) {
        await cleanup();
      } else {
        _unwatchUser = cleanup;
      }
    }
  }

  Future<void> _loadCatalog() async {
    try {
      final cat = await AppScope.of(context).doomlings.getCatalog();
      if (!mounted) return;
      setState(() => _catalog = cat);
    } catch (_) {
      // Compendium-Tab zeigt bei Bedarf einen eigenen Fehlerstatus.
    }
  }

  Future<void> _loadMatches({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loadingMatches = true;
        _error = null;
      });
    }
    try {
      final list = await AppScope.of(
        context,
      ).doomlings.listMatches(filter: _matchFilter);
      if (!mounted) return;
      setState(() {
        _matches = list;
        _loadingMatches = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _error = describeApiError(
            e,
            fallback: 'Partien konnten nicht geladen werden.',
          );
          _loadingMatches = false;
        });
      }
    }
  }

  Future<void> _openSettingsSheet() async {
    final dl = AppScope.of(context).doomlings;
    await showDesignSheet<void>(
      context: context,
      child: Builder(
        builder: (ctx) {
          final tokens = DesignTheme.of(ctx);
          return StatefulBuilder(
            builder: (ctx, setSheetState) {
              final lang = dl.cardCache.language;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const DesignText(
                    'Doomlings-Einstellungen',
                    style: DesignTextStyle.subtitle,
                    linkify: false,
                  ),
                  SizedBox(height: tokens.spaceMd),
                  DesignText(
                    'Kartensprache (App-UI bleibt immer Deutsch)',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    linkify: false,
                  ),
                  SizedBox(height: tokens.spaceSm),
                  DesignTabBar(
                    items: const [
                      DesignTabBarItem(label: 'Englisch (Original)'),
                      DesignTabBarItem(label: 'Deutsch'),
                    ],
                    index: lang == DoomlingsCardLanguage.german ? 1 : 0,
                    onChanged: (idx) async {
                      final next = idx == 1
                          ? DoomlingsCardLanguage.german
                          : DoomlingsCardLanguage.english;
                      await dl.cardCache.setLanguage(next);
                      setSheetState(() {});
                      if (mounted) setState(() {});
                    },
                  ),
                  SizedBox(height: tokens.spaceLg),
                  const DesignDivider(),
                  SizedBox(height: tokens.spaceMd),
                  DesignText(
                    'Lokaler Karten-Cache (Generation v${dl.cardCache.cacheGeneration})',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    linkify: false,
                  ),
                  SizedBox(height: tokens.spaceSm),
                  DesignButton(
                    label: 'Lokalen Karten-Cache leeren & neu prüfen',
                    icon: Icons.refresh_rounded,
                    variant: DesignButtonVariant.outlined,
                    fullWidth: true,
                    onPressed: () async {
                      await dl.cardCache.clearLocalCache();
                      await dl.getCatalog(forceRefresh: true);
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      if (!mounted) return;
                      showDesignToast(
                        context,
                        'Karten-Cache aktualisiert.',
                        tone: DesignToastTone.success,
                      );
                    },
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _openCreateLobbySheet() async {
    final scope = AppScope.of(context);
    final titleCtrl = TextEditingController(text: 'Doomlings-Runde');
    var mode = 'live';
    List<UserBasePublic> contacts = const [];
    final selectedIds = <String>{};
    var submitting = false;

    try {
      contacts = await scope.user.listAll();
    } catch (_) {}

    if (!mounted) {
      titleCtrl.dispose();
      return;
    }

    final myId = scope.auth.userId;
    final candidates = contacts.where((u) => u.id != myId).toList();

    await showDesignSheet<void>(
      context: context,
      child: Builder(
        builder: (ctx) {
          final tokens = DesignTheme.of(ctx);
          return StatefulBuilder(
            builder: (ctx, setSheetState) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(ctx).bottom,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const DesignText(
                        'Neue Doomlings-Partie',
                        style: DesignTextStyle.subtitle,
                        linkify: false,
                      ),
                      SizedBox(height: tokens.spaceLg),
                      DesignTextField(
                        controller: titleCtrl,
                        label: 'Titel der Partie',
                        hint: 'z. B. Freitagsrunde',
                      ),
                      SizedBox(height: tokens.spaceMd),
                      DesignText(
                        'Spielmodus',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                        linkify: false,
                      ),
                      SizedBox(height: tokens.spaceXs),
                      DesignTabBar(
                        items: const [
                          DesignTabBarItem(
                            icon: Icons.bolt_rounded,
                            label: 'Live',
                          ),
                          DesignTabBarItem(
                            icon: Icons.schedule_rounded,
                            label: 'Asynchron',
                          ),
                        ],
                        index: mode == 'async' ? 1 : 0,
                        onChanged: (idx) => setSheetState(
                          () => mode = idx == 1 ? 'async' : 'live',
                        ),
                      ),
                      SizedBox(height: tokens.spaceXs),
                      DesignText(
                        mode == 'live'
                            ? 'Echtzeit-Synchronisation für gemeinsame Runden.'
                            : 'Züge über Stunden/Tage mit Push-Benachrichtigung „Du bist dran“.',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                        linkify: false,
                      ),
                      if (candidates.isNotEmpty) ...[
                        SizedBox(height: tokens.spaceMd),
                        DesignText(
                          'Mitspieler einladen (${selectedIds.length} gewählt)',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                          linkify: false,
                        ),
                        SizedBox(height: tokens.spaceXs),
                        Wrap(
                          spacing: tokens.spaceXs,
                          runSpacing: tokens.spaceXs,
                          children: [
                            for (final u in candidates.take(24))
                              DesignChip(
                                label: u.displayName,
                                selected: selectedIds.contains(u.id),
                                onTap: () {
                                  setSheetState(() {
                                    if (selectedIds.contains(u.id)) {
                                      selectedIds.remove(u.id);
                                    } else if (selectedIds.length < 7) {
                                      selectedIds.add(u.id);
                                    }
                                  });
                                },
                              ),
                          ],
                        ),
                      ],
                      SizedBox(height: tokens.spaceLg),
                      Row(
                        children: [
                          Expanded(
                            child: DesignButton(
                              label: 'Abbrechen',
                              variant: DesignButtonVariant.outlined,
                              onPressed: submitting
                                  ? null
                                  : () => Navigator.of(ctx).pop(),
                            ),
                          ),
                          SizedBox(width: tokens.spaceSm),
                          Expanded(
                            child: DesignButton(
                              label: 'Lobby erstellen',
                              loading: submitting,
                              onPressed: submitting
                                  ? null
                                  : () async {
                                      setSheetState(() => submitting = true);
                                      try {
                                        final created = await scope.doomlings
                                            .createMatch(
                                              title:
                                                  titleCtrl.text.trim().isEmpty
                                                  ? 'Doomlings-Runde'
                                                  : titleCtrl.text.trim(),
                                              mode: mode,
                                              timezone:
                                                  scope.timeZones.effective,
                                              inviteUserIds: selectedIds
                                                  .toList(),
                                            );
                                        if (!ctx.mounted) return;
                                        Navigator.of(ctx).pop();
                                        if (!mounted) return;
                                        await context.push(
                                          '/arcade/doomlings/matches/${created.id}',
                                        );
                                        unawaited(_loadMatches());
                                      } catch (e) {
                                        setSheetState(() => submitting = false);
                                        if (!ctx.mounted) return;
                                        showDesignToast(
                                          ctx,
                                          describeApiError(e),
                                          tone: DesignToastTone.danger,
                                        );
                                      }
                                    },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
    titleCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final dl = AppScope.of(context).doomlings;

    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            title: 'Doomlings',
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Zurück zur Arcade',
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/arcade');
                }
              },
            ),
            actions: [
              DesignIconButton(
                icon: Icons.emoji_events_rounded,
                tooltip: 'Doomlings-Karriere',
                onPressed: () => context.push('/karriere/doomlings'),
              ),
              DesignIconButton(
                icon: Icons.tune_rounded,
                tooltip: 'Sprache & Cache',
                onPressed: _openSettingsSheet,
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: DesignTabBar(
              items: const [
                DesignTabBarItem(icon: Icons.style_rounded, label: 'Partien'),
                DesignTabBarItem(
                  icon: Icons.menu_book_rounded,
                  label: 'Compendium',
                ),
                DesignTabBarItem(
                  icon: Icons.calculate_rounded,
                  label: 'Score-Rechner',
                ),
              ],
              index: _tabIndex,
              onChanged: (idx) => setState(() => _tabIndex = idx),
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          Expanded(
            child: switch (_tabIndex) {
              0 => _buildMatchesTab(tokens, dl),
              1 => Padding(
                padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                child: DoomlingsCompendiumBrowser(service: dl),
              ),
              _ => _DoomlingsScoreCalculatorTab(service: dl, catalog: _catalog),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMatchesTab(dynamic tokens, DoomlingsService dl) {
    return DesignRefreshIndicator(
      onRefresh: _loadMatches,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: tokens.spaceXl),
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Row(
              children: [
                Expanded(
                  child: DesignTabBar(
                    size: DesignTabBarSize.compact,
                    items: const [
                      DesignTabBarItem(label: 'Meine'),
                      DesignTabBarItem(label: 'Offen'),
                      DesignTabBarItem(label: 'Beendet'),
                    ],
                    index: switch (_matchFilter) {
                      'open' => 1,
                      'finished' => 2,
                      _ => 0,
                    },
                    onChanged: (i) {
                      setState(() {
                        _matchFilter = switch (i) {
                          1 => 'open',
                          2 => 'finished',
                          _ => 'mine',
                        };
                      });
                      unawaited(_loadMatches());
                    },
                  ),
                ),
                SizedBox(width: tokens.spaceSm),
                DesignButton(
                  label: 'Neu',
                  icon: Icons.add_rounded,
                  onPressed: _openCreateLobbySheet,
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          if (_loadingMatches)
            Padding(
              padding: EdgeInsets.all(tokens.spaceXl),
              child: const Center(child: DesignSpinner()),
            )
          else if (_error != null)
            DesignCard(
              child: DesignText(
                _error!,
                style: DesignTextStyle.body,
                color: tokens.danger,
                linkify: false,
              ),
            )
          else if (_matches.isEmpty)
            DesignCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const DesignText(
                    'Keine Partien gefunden',
                    style: DesignTextStyle.subtitle,
                    linkify: false,
                  ),
                  SizedBox(height: tokens.spaceXs),
                  DesignText(
                    'Starte eine Live- oder Asynchron-Lobby und lade deine Beyond-Freunde ein.',
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                    linkify: false,
                  ),
                  SizedBox(height: tokens.spaceMd),
                  DesignButton(
                    label: 'Erste Partie erstellen',
                    icon: Icons.add_rounded,
                    fullWidth: true,
                    onPressed: _openCreateLobbySheet,
                  ),
                ],
              ),
            )
          else
            for (final (idx, m) in _matches.indexed) ...[
              if (idx > 0) SizedBox(height: tokens.spaceMd),
              DesignCard(
                pulseColor: m.isMyTurn || m.myStatus == 'invited'
                    ? tokens.accentA
                    : null,
                onTap: () async {
                  await context.push('/arcade/doomlings/matches/${m.id}');
                  unawaited(_loadMatches());
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (m.isMyTurn || m.myStatus == 'invited') ...[
                          DesignPulseDot(color: tokens.accentA),
                          SizedBox(width: tokens.spaceSm),
                        ],
                        Expanded(
                          child: DesignText(
                            m.title,
                            style: DesignTextStyle.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            linkify: false,
                          ),
                        ),
                        SizedBox(width: tokens.spaceSm),
                        DesignBadge(
                          label: m.mode == 'async' ? 'Asynchron' : 'Live',
                          color: m.mode == 'async'
                              ? tokens.surfaceVariant
                              : tokens.primary,
                        ),
                      ],
                    ),
                    SizedBox(height: tokens.spaceXs),
                    Wrap(
                      spacing: tokens.spaceXs,
                      runSpacing: tokens.spaceXs,
                      children: [
                        DesignBadge(
                          label: switch (m.status) {
                            'lobby' => 'Lobby (${m.players.length} Spieler)',
                            'active' =>
                              'Ära ${m.currentEra} · Katastrophen ${m.catastropheCount}/3',
                            'finished' => 'Beendet',
                            _ => m.status,
                          },
                          color: tokens.surfaceVariant,
                        ),
                        if (m.isMyTurn)
                          DesignBadge(
                            label: 'Du bist dran!',
                            color: tokens.success,
                          ),
                        if (m.myStatus == 'invited')
                          DesignBadge(
                            label: 'Eingeladen',
                            color: tokens.warning,
                          ),
                      ],
                    ),
                    SizedBox(height: tokens.spaceSm),
                    DesignText(
                      m.players.map((p) => p.displayName).join(', '),
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      linkify: false,
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

/// Tischrunden-Score-Rechner (analog `ScoreDoomlings.com`) mit Speichern in Karriere.
class _DoomlingsScoreCalculatorTab extends StatefulWidget {
  const _DoomlingsScoreCalculatorTab({
    required this.service,
    required this.catalog,
  });

  final DoomlingsService service;
  final DoomlingsCatalog? catalog;

  @override
  State<_DoomlingsScoreCalculatorTab> createState() =>
      _DoomlingsScoreCalculatorTabState();
}

class _ScoreDraftPlayer {
  _ScoreDraftPlayer({this.userId, required this.label});

  final String? userId;
  final String label;
  int genePool = 5;
  int handCount = 0;
  final List<String> cards = <String>[];
  int totalScore = 0;
  int faceValueScore = 0;
  int bonusScore = 0;
  int catastropheScore = 0;
}

class _DoomlingsScoreCalculatorTabState
    extends State<_DoomlingsScoreCalculatorTab> {
  final TextEditingController _titleCtrl = TextEditingController(
    text: 'Tischrunde',
  );
  final List<_ScoreDraftPlayer> _players = <_ScoreDraftPlayer>[];
  String? _finalCatastropheKey;
  bool _calculating = false;
  bool _saving = false;
  DoomlingsCatalog? _localCatalog;

  DoomlingsCatalog? get _cat => widget.catalog ?? _localCatalog;

  @override
  void initState() {
    super.initState();
    if (widget.catalog == null) {
      unawaited(_loadCat());
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCat() async {
    try {
      final c = await widget.service.getCatalog();
      if (mounted) setState(() => _localCatalog = c);
    } catch (_) {}
  }

  Future<void> _addPlayer() async {
    final scope = AppScope.of(context);
    final guestCtrl = TextEditingController();
    List<UserBasePublic> users = const [];
    try {
      users = await scope.user.listAll();
    } catch (_) {}
    if (!mounted) {
      guestCtrl.dispose();
      return;
    }

    await showDesignSheet<void>(
      context: context,
      child: Builder(
        builder: (ctx) {
          final tokens = DesignTheme.of(ctx);
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const DesignText(
                    'Spieler hinzufügen',
                    style: DesignTextStyle.subtitle,
                    linkify: false,
                  ),
                  SizedBox(height: tokens.spaceMd),
                  for (final u in users.take(15))
                    DesignListTile(
                      title: u.displayName,
                      subtitle: 'Beyond-Nutzer',
                      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                      onTap: () {
                        setState(() {
                          _players.add(
                            _ScoreDraftPlayer(
                              userId: u.id,
                              label: u.displayName,
                            ),
                          );
                        });
                        Navigator.of(ctx).pop();
                        unawaited(_recalculate());
                      },
                    ),
                  SizedBox(height: tokens.spaceMd),
                  const DesignDivider(),
                  SizedBox(height: tokens.spaceMd),
                  DesignTextField(
                    controller: guestCtrl,
                    label: 'Oder Gast-Name',
                    hint: 'z. B. Alex',
                  ),
                  SizedBox(height: tokens.spaceSm),
                  DesignButton(
                    label: 'Gast hinzufügen',
                    fullWidth: true,
                    onPressed: () {
                      final g = guestCtrl.text.trim();
                      if (g.isEmpty) return;
                      setState(() => _players.add(_ScoreDraftPlayer(label: g)));
                      Navigator.of(ctx).pop();
                      unawaited(_recalculate());
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    guestCtrl.dispose();
  }

  Future<void> _pickCardForPlayer(_ScoreDraftPlayer player) async {
    await showDesignSheet<void>(
      context: context,
      child: Builder(
        builder: (ctx) => SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.78,
          child: DoomlingsCompendiumBrowser(
            service: widget.service,
            onPickCard: (card) {
              if (!card.isTrait) {
                showDesignToast(
                  ctx,
                  'Bitte eine Eigenschaft (Trait) wählen.',
                  tone: DesignToastTone.warning,
                );
                return;
              }
              setState(() => player.cards.add(card.cardKey));
              Navigator.of(ctx).pop();
              unawaited(_recalculate());
            },
          ),
        ),
      ),
    );
  }

  Future<void> _pickFinalCatastrophe() async {
    final cats = _cat?.cards.where((c) => c.isCatastrophe).toList() ?? const [];
    final lang = widget.service.cardCache.language;
    await showDesignSheet<void>(
      context: context,
      child: Builder(
        builder: (ctx) {
          final tokens = DesignTheme.of(ctx);
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const DesignText(
                  '3. Katastrophe (Weltende) wählen',
                  style: DesignTextStyle.subtitle,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceMd),
                DesignListTile(
                  title: 'Keine / Nicht angeben',
                  padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                  onTap: () {
                    setState(() => _finalCatastropheKey = null);
                    Navigator.of(ctx).pop();
                    unawaited(_recalculate());
                  },
                ),
                for (final c in cats)
                  DesignListTile(
                    title: c.name(lang),
                    subtitle: c.finalCatastrophe(lang) ?? '',
                    padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                    onTap: () {
                      setState(() => _finalCatastropheKey = c.cardKey);
                      Navigator.of(ctx).pop();
                      unawaited(_recalculate());
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _recalculate() async {
    if (_players.isEmpty) return;
    setState(() => _calculating = true);
    try {
      final res = await widget.service.previewScores(
        finalCatastropheKey: _finalCatastropheKey,
        players: _buildPlayersPayload(),
      );
      final list = res['players'] as List<dynamic>? ?? const [];
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < _players.length && i < list.length; i++) {
          final m = list[i] as Map<String, dynamic>;
          _players[i].faceValueScore =
              (m['faceValueScore'] as num?)?.toInt() ?? 0;
          _players[i].bonusScore = (m['bonusScore'] as num?)?.toInt() ?? 0;
          _players[i].catastropheScore =
              (m['catastropheScore'] as num?)?.toInt() ?? 0;
          _players[i].totalScore = (m['totalScore'] as num?)?.toInt() ?? 0;
        }
        _calculating = false;
      });
    } catch (_) {
      if (mounted) setState(() => _calculating = false);
    }
  }

  List<Map<String, dynamic>> _buildPlayersPayload() => [
    for (final p in _players)
      {
        if (p.userId != null) 'userId': p.userId else 'guestName': p.label,
        'entryMode': 'cards',
        'genePool': p.genePool,
        'handCount': p.handCount,
        'cards': p.cards,
      },
  ];

  Future<void> _saveToCareer() async {
    if (_players.isEmpty) return;
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final dateStr =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await widget.service.createTabletopMatch({
        'title': _titleCtrl.text.trim().isEmpty
            ? 'Doomlings-Tischrunde'
            : _titleCtrl.text.trim(),
        'playedDate': dateStr,
        'timezone': AppScope.of(context).timeZones.effective,
        'finalCatastropheKey': _finalCatastropheKey,
        'players': _buildPlayersPayload(),
      });
      if (!mounted) return;
      showDesignToast(
        context,
        'Tischrunde in der Karriere gespeichert!',
        tone: DesignToastTone.success,
      );
      setState(() {
        _saving = false;
        _players.clear();
        _finalCatastropheKey = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showDesignToast(
        context,
        describeApiError(e),
        tone: DesignToastTone.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final catMap = _cat?.byKey ?? const <String, DoomlingsCard>{};
    final lang = widget.service.cardCache.language;
    final catName = _finalCatastropheKey != null
        ? (catMap[_finalCatastropheKey!]?.name(lang) ?? _finalCatastropheKey!)
        : 'Nicht gewählt';

    return ListView(
      padding: EdgeInsets.only(bottom: tokens.spaceXl),
      children: [
        DesignCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DesignText(
                'Score-Rechner für Tischrunden',
                style: DesignTextStyle.subtitle,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                'Berechnet Basiswerte, Tropfen-des-Lebens-Boni (Schwarm, Niere, Winzig …) und die 3. Katastrophe automatisch nach 1st-Edition-Regeln.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceMd),
              DesignTextField(controller: _titleCtrl, label: 'Titel der Runde'),
              SizedBox(height: tokens.spaceSm),
              DesignButton(
                label: '3. Katastrophe: $catName',
                icon: Icons.public_off_rounded,
                variant: DesignButtonVariant.outlined,
                fullWidth: true,
                onPressed: _pickFinalCatastrophe,
              ),
              SizedBox(height: tokens.spaceSm),
              DesignButton(
                label: 'Spieler hinzufügen',
                icon: Icons.person_add_rounded,
                fullWidth: true,
                onPressed: _addPlayer,
              ),
            ],
          ),
        ),
        for (final (idx, p) in _players.indexed) ...[
          SizedBox(height: tokens.spaceMd),
          DesignCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DesignText(
                        p.label,
                        style: DesignTextStyle.subtitle,
                        linkify: false,
                      ),
                    ),
                    DesignBadge(
                      label: '${p.totalScore} Pkt.',
                      color: tokens.primary,
                    ),
                    SizedBox(width: tokens.spaceXs),
                    DesignIconButton(
                      icon: Icons.delete_outline_rounded,
                      tooltip: 'Spieler entfernen',
                      onPressed: () {
                        setState(() => _players.removeAt(idx));
                        unawaited(_recalculate());
                      },
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  'Basis ${p.faceValueScore} · Bonus ${p.bonusScore >= 0 ? '+${p.bonusScore}' : p.bonusScore} · Katastrophe ${p.catastropheScore >= 0 ? '+${p.catastropheScore}' : p.catastropheScore}',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceSm),
                Wrap(
                  spacing: tokens.spaceXs,
                  runSpacing: tokens.spaceXs,
                  children: [
                    DesignChip(
                      label: 'Genpool: ${p.genePool}',
                      onTap: () {
                        setState(
                          () =>
                              p.genePool = p.genePool >= 8 ? 1 : p.genePool + 1,
                        );
                        unawaited(_recalculate());
                      },
                    ),
                    DesignChip(
                      label: 'Handkarten: ${p.handCount}',
                      onTap: () {
                        setState(() => p.handCount = (p.handCount + 1) % 12);
                        unawaited(_recalculate());
                      },
                    ),
                    DesignChip(
                      label: '+ Karte hinzufügen',
                      selected: true,
                      onTap: () => _pickCardForPlayer(p),
                    ),
                  ],
                ),
                if (p.cards.isNotEmpty) ...[
                  SizedBox(height: tokens.spaceSm),
                  Wrap(
                    spacing: tokens.spaceXs,
                    runSpacing: tokens.spaceXs,
                    children: [
                      for (final (cIdx, key) in p.cards.indexed)
                        DesignChip(
                          label: '${catMap[key]?.name(lang) ?? key} ✕',
                          onTap: () {
                            setState(() => p.cards.removeAt(cIdx));
                            unawaited(_recalculate());
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
        if (_players.isNotEmpty) ...[
          SizedBox(height: tokens.spaceLg),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: DesignButton(
              label: _calculating
                  ? 'Berechne…'
                  : 'Tischrunde in Karriere speichern',
              icon: Icons.save_rounded,
              loading: _saving,
              fullWidth: true,
              onPressed: _saving ? null : _saveToCareer,
            ),
          ),
        ],
      ],
    );
  }
}
