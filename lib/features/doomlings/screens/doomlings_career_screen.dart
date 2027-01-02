import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_stat_tile.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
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
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/doomlings_models.dart';
import '../widgets/doomlings_card_widget.dart';
import '../widgets/doomlings_trait_piles.dart';

/// Karriere-Ansicht für Doomlings (`/karriere/doomlings`, analog Bowling).
///
/// Vereint Online-Partien und gespeicherte Tischrunden (Score-Rechner):
/// Übersicht, Rangliste und Tischrunden-Historie.
class DoomlingsCareerScreen extends StatefulWidget {
  const DoomlingsCareerScreen({super.key});

  @override
  State<DoomlingsCareerScreen> createState() => _DoomlingsCareerScreenState();
}

class _DoomlingsCareerScreenState extends State<DoomlingsCareerScreen> {
  int _tab = 0;
  String _source = 'all';
  String _sort = 'wins';
  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;

  DoomlingsUserStats? _myStats;
  List<DoomlingsLeaderboardEntry> _leaderboard = const [];
  List<Map<String, dynamic>> _tabletop = const [];
  DoomlingsCatalog? _catalog;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_load());
    }
  }

  Future<DoomlingsCatalog?> _ensureCatalog() async {
    if (_catalog != null) return _catalog;
    try {
      final cat = await AppScope.of(context).doomlings.getCatalog();
      if (mounted) setState(() => _catalog = cat);
      return cat;
    } catch (_) {
      return null;
    }
  }

  Future<void> _openHistoryMatch(Map<String, dynamic> h) async {
    final matchId = h['matchId'] as String? ?? '';
    if (matchId.isEmpty) return;
    if (h['source'] == 'online') {
      await context.push('/arcade/doomlings/matches/$matchId');
      return;
    }
    await _openTabletopMatchDetail(matchId);
  }

  Future<void> _openTabletopMatchDetail(
    String matchId, {
    Map<String, dynamic>? initialData,
  }) async {
    final dl = AppScope.of(context).doomlings;
    Map<String, dynamic>? match = initialData;
    DoomlingsCatalog? catalog;
    try {
      final results = await Future.wait([
        _ensureCatalog(),
        if (match == null)
          dl.getTabletopMatch(matchId)
        else
          Future.value(match),
      ]);
      catalog = results[0] as DoomlingsCatalog?;
      match = results[1] as Map<String, dynamic>?;
    } catch (e) {
      if (!mounted) return;
      showDesignToast(
        context,
        describeApiError(
          e,
          fallback: 'Tischrunde konnte nicht geladen werden.',
        ),
        tone: DesignToastTone.danger,
      );
      return;
    }
    if (!mounted || match == null) return;
    final detail = match;
    final byKey = catalog?.byKey ?? const <String, DoomlingsCard>{};
    final lang = dl.cardCache.language;
    final finalCatKey = detail['finalCatastropheKey'] as String?;
    final finalCat = finalCatKey != null ? byKey[finalCatKey] : null;
    final players = (detail['players'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    await showDesignSheet<void>(
      context: context,
      child: Builder(
        builder: (ctx) {
          final tokens = DesignTheme.of(ctx);
          return SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.82,
            child: ListView(
              padding: EdgeInsets.only(bottom: tokens.spaceXl),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DesignText(
                        detail['title'] as String? ?? 'Tischrunde',
                        style: DesignTextStyle.subtitle,
                        linkify: false,
                      ),
                    ),
                    DesignBadge(
                      label: detail['playedDate'] as String? ?? 'Tischrunde',
                      color: tokens.surfaceVariant,
                    ),
                  ],
                ),
                if (detail['locationName'] is String &&
                    (detail['locationName'] as String).isNotEmpty) ...[
                  SizedBox(height: tokens.spaceXs),
                  DesignText(
                    'Ort: ${detail['locationName']}',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    linkify: false,
                  ),
                ],
                if (detail['notes'] is String &&
                    (detail['notes'] as String).isNotEmpty) ...[
                  SizedBox(height: tokens.spaceXs),
                  DesignText(
                    detail['notes'] as String,
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                    linkify: false,
                  ),
                ],
                if (finalCat != null) ...[
                  SizedBox(height: tokens.spaceMd),
                  Container(
                    padding: EdgeInsets.all(tokens.spaceSm),
                    decoration: BoxDecoration(
                      color: tokens.warning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(tokens.radiusMd),
                      border: Border.all(
                        color: tokens.warning.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DoomlingsCardTile(
                          card: finalCat,
                          cache: dl.cardCache,
                          width: 64,
                          onTap: () => showDoomlingsCardDetailSheet(
                            ctx,
                            card: finalCat,
                            cache: dl.cardCache,
                          ),
                        ),
                        SizedBox(width: tokens.spaceSm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DesignBadge(
                                label: "World's End",
                                color: tokens.warning,
                              ),
                              SizedBox(height: tokens.spaceXs / 2),
                              DesignText(
                                finalCat.name(lang),
                                style: DesignTextStyle.subtitle,
                                linkify: false,
                              ),
                              if (finalCat.finalCatastrophe(lang) != null)
                                DesignText(
                                  finalCat.finalCatastrophe(lang)!,
                                  style: DesignTextStyle.label,
                                  color: tokens.textLow,
                                  linkify: false,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(height: tokens.spaceMd),
                const DesignDivider(),
                SizedBox(height: tokens.spaceMd),
                for (final (idx, p) in players.indexed) ...[
                  if (idx > 0) SizedBox(height: tokens.spaceMd),
                  Builder(
                    builder: (_) {
                      final name =
                          p['displayName'] as String? ??
                          p['guestName'] as String? ??
                          'Spieler';
                      final cards = (p['cards'] as List<dynamic>? ?? const [])
                          .map((e) => e.toString())
                          .toList();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              DesignBadge(
                                label: '#${p['placement'] ?? idx + 1}',
                                color: p['isWinner'] == true
                                    ? tokens.warning
                                    : tokens.surfaceVariant,
                              ),
                              SizedBox(width: tokens.spaceSm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    DesignText(
                                      name,
                                      style: DesignTextStyle.subtitle,
                                      linkify: false,
                                    ),
                                    DesignText(
                                      "Basis ${p['faceValueScore'] ?? 0} · Bonus ${p['bonusScore'] ?? 0} · World's End ${p['catastropheScore'] ?? 0} · Genpool ${p['genePool'] ?? 5}",
                                      style: DesignTextStyle.label,
                                      color: tokens.textLow,
                                      linkify: false,
                                    ),
                                  ],
                                ),
                              ),
                              DesignBadge(
                                label: '${p['totalScore'] ?? 0} Pkt.',
                                color: p['isWinner'] == true
                                    ? tokens.success
                                    : tokens.primary,
                              ),
                            ],
                          ),
                          if (cards.isNotEmpty) ...[
                            SizedBox(height: tokens.spaceSm),
                            DoomlingsColorTraitPiles(
                              traitKeys: cards,
                              byKey: byKey,
                              cache: dl.cardCache,
                              cardWidth: 96,
                              overlapStep: 40,
                              padding: EdgeInsets.zero,
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final scope = AppScope.of(context);
      final uid = scope.auth.userId;
      final dl = scope.doomlings;

      final results = await Future.wait([
        if (uid != null) dl.userStats(uid, source: _source) else Future.value(),
        dl.leaderboard(source: _source, sort: _sort),
        dl.listTabletopMatches(limit: 30),
      ]);
      if (!mounted) return;
      setState(() {
        _myStats = uid != null ? results[0] as DoomlingsUserStats : null;
        _leaderboard = results[1] as List<DoomlingsLeaderboardEntry>;
        _tabletop = results[2] as List<Map<String, dynamic>>;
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

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            title: 'Doomlings – Karriere',
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Zurück',
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/karriere');
                }
              },
            ),
            actions: [
              DesignButton(
                label: 'Spielen',
                icon: Icons.style_rounded,
                onPressed: () => context.push('/arcade/doomlings'),
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Column(
              children: [
                DesignTabBar(
                  items: const [
                    DesignTabBarItem(label: 'Übersicht'),
                    DesignTabBarItem(label: 'Rangliste'),
                    DesignTabBarItem(label: 'Tischrunden'),
                  ],
                  index: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
                SizedBox(height: tokens.spaceSm),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: Row(
                    children: [
                      for (final src in const [
                        ('all', 'Alle Partien'),
                        ('online', 'Nur Online'),
                        ('tabletop', 'Nur Tischrunden'),
                      ]) ...[
                        DesignChip(
                          label: src.$2,
                          selected: _source == src.$1,
                          onTap: () {
                            setState(() => _source = src.$1);
                            unawaited(_load());
                          },
                        ),
                        SizedBox(width: tokens.spaceXs),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          Expanded(
            child: DesignRefreshIndicator(
              onRefresh: _load,
              child: _loading
                  ? const Center(child: DesignSpinner())
                  : _error != null
                  ? ListView(
                      padding: EdgeInsets.only(bottom: tokens.spaceXl),
                      children: [
                        DesignCard(
                          child: DesignText(
                            _error!,
                            style: DesignTextStyle.body,
                            color: tokens.danger,
                            linkify: false,
                          ),
                        ),
                      ],
                    )
                  : switch (_tab) {
                      0 => _buildOverview(tokens),
                      1 => _buildLeaderboard(tokens),
                      _ => _buildTabletopList(tokens),
                    },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverview(dynamic tokens) {
    final s = _myStats;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: tokens.spaceXl),
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Row(
            children: [
              Expanded(
                child: DesignStatTile(
                  label: 'Partien',
                  value: '${s?.matchesPlayed ?? 0}',
                  icon: Icons.style_rounded,
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: DesignStatTile(
                  label: 'Siege',
                  value: '${s?.wins ?? 0}',
                  icon: Icons.emoji_events_rounded,
                  emphasis: true,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: tokens.spaceMd),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Row(
            children: [
              Expanded(
                child: DesignStatTile(
                  label: 'Ø Punkte',
                  value: (s?.avgScore ?? 0).toStringAsFixed(1),
                  icon: Icons.trending_up_rounded,
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: DesignStatTile(
                  label: 'Rekord',
                  value: '${s?.bestScore ?? 0}',
                  icon: Icons.star_rounded,
                  emphasis: true,
                ),
              ),
            ],
          ),
        ),
        if (s != null && s.favoriteColor != null) ...[
          SizedBox(height: tokens.spaceMd),
          DesignCard(
            child: Row(
              children: [
                Expanded(
                  child: DesignText(
                    'Lieblingsfarbe: ${doomlingsColorLabelDe(s.favoriteColor!)}',
                    style: DesignTextStyle.subtitle,
                    linkify: false,
                  ),
                ),
                DesignBadge(
                  label:
                      '${s.onlineMatches} Online · ${s.tabletopMatches} Tisch',
                ),
              ],
            ),
          ),
        ],
        SizedBox(height: tokens.spaceLg),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: const DesignText(
            'Letzte Partien',
            style: DesignTextStyle.subtitle,
            linkify: false,
          ),
        ),
        SizedBox(height: tokens.spaceSm),
        if (s == null || s.history.isEmpty)
          DesignCard(
            child: DesignText(
              'Noch keine abgeschlossenen Doomlings-Partien.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
              linkify: false,
            ),
          )
        else
          for (final (idx, h) in s.history.take(20).indexed) ...[
            if (idx > 0) SizedBox(height: tokens.spaceMd),
            DesignCard(
              onTap: () => unawaited(_openHistoryMatch(h)),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DesignText(
                          h['title'] as String? ?? 'Doomlings',
                          style: DesignTextStyle.subtitle,
                          linkify: false,
                        ),
                        SizedBox(height: tokens.spaceXs),
                        DesignText(
                          '${h['source'] == 'online' ? 'Online · Endzustand & Log' : 'Tischrunde · Details'} · Platz ${h['placement']}',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                          linkify: false,
                        ),
                      ],
                    ),
                  ),
                  DesignBadge(
                    label: '${h['totalScore']} Pkt.',
                    color: h['isWinner'] == true
                        ? tokens.success
                        : tokens.surfaceVariant,
                  ),
                  SizedBox(width: tokens.spaceXs),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: tokens.textLow,
                  ),
                ],
              ),
            ),
          ],
      ],
    );
  }

  Widget _buildLeaderboard(dynamic tokens) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: tokens.spaceXl),
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: DesignTabBar(
            size: DesignTabBarSize.compact,
            scrollable: true,
            items: const [
              DesignTabBarItem(label: 'Siege'),
              DesignTabBarItem(label: 'Ø Punkte'),
              DesignTabBarItem(label: 'Rekord'),
              DesignTabBarItem(label: 'Winrate'),
            ],
            index: switch (_sort) {
              'avg' => 1,
              'best' => 2,
              'win_rate' => 3,
              _ => 0,
            },
            onChanged: (i) {
              setState(() {
                _sort = switch (i) {
                  1 => 'avg',
                  2 => 'best',
                  3 => 'win_rate',
                  _ => 'wins',
                };
              });
              unawaited(_load());
            },
          ),
        ),
        SizedBox(height: tokens.spaceMd),
        if (_leaderboard.isEmpty)
          DesignCard(
            child: DesignText(
              'Noch keine Einträge in der Rangliste.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
              linkify: false,
            ),
          )
        else
          for (final (idx, e) in _leaderboard.indexed) ...[
            if (idx > 0) SizedBox(height: tokens.spaceMd),
            DesignCard(
              child: Row(
                children: [
                  DesignBadge(
                    label: '#${idx + 1}',
                    color: idx == 0 ? tokens.warning : tokens.surfaceVariant,
                  ),
                  SizedBox(width: tokens.spaceMd),
                  DesignAvatar(
                    imageUrl: e.avatarUrl,
                    name: e.displayName,
                    size: 40,
                  ),
                  SizedBox(width: tokens.spaceMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DesignText(
                          e.displayName,
                          style: DesignTextStyle.subtitle,
                          linkify: false,
                        ),
                        DesignText(
                          '${e.wins} Siege · ${e.matchesPlayed} Partien · Ø ${e.avgScore.toStringAsFixed(1)} · Best ${e.bestScore}',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                          linkify: false,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
      ],
    );
  }

  Widget _buildTabletopList(dynamic tokens) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: tokens.spaceXl),
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: DesignButton(
            label: 'Neue Tischrunde im Score-Rechner eintragen',
            icon: Icons.calculate_rounded,
            fullWidth: true,
            onPressed: () => context.push('/arcade/doomlings?tab=2'),
          ),
        ),
        SizedBox(height: tokens.spaceMd),
        if (_tabletop.isEmpty)
          DesignCard(
            child: DesignText(
              'Noch keine Tischrunden gespeichert.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
              linkify: false,
            ),
          )
        else
          for (final (idx, m) in _tabletop.indexed) ...[
            if (idx > 0) SizedBox(height: tokens.spaceMd),
            DesignCard(
              onTap: () => unawaited(
                _openTabletopMatchDetail(
                  m['id'] as String? ?? '',
                  initialData: m,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DesignText(
                          m['title'] as String? ?? 'Tischrunde',
                          style: DesignTextStyle.subtitle,
                          linkify: false,
                        ),
                      ),
                      DesignText(
                        m['playedDate'] as String? ?? '',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                        linkify: false,
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spaceSm),
                  for (final p in (m['players'] as List<dynamic>? ?? const []))
                    Padding(
                      padding: EdgeInsets.only(bottom: tokens.spaceXs),
                      child: Row(
                        children: [
                          Expanded(
                            child: DesignText(
                              (p as Map)['displayName'] as String? ??
                                  p['guestName'] as String? ??
                                  'Spieler',
                              style: DesignTextStyle.body,
                              linkify: false,
                            ),
                          ),
                          DesignBadge(
                            label: '${p['totalScore']} Pkt.',
                            color: p['isWinner'] == true
                                ? tokens.success
                                : tokens.surfaceVariant,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
      ],
    );
  }
}
