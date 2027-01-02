import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../models/doomlings_models.dart';
import '../services/doomlings_card_cache_service.dart';
import 'doomlings_card_widget.dart';

/// Strukturierter Eintrag für das chronologische Doomlings-Zuglogbuch.
class DoomlingsLogEntry {
  const DoomlingsLogEntry({
    required this.seq,
    required this.eventType,
    required this.summary,
    required this.icon,
    required this.tone,
    this.cardKeys = const <String>[],
    this.isSectionHeader = false,
  });

  final int seq;
  final String eventType;
  final String summary;
  final IconData icon;
  final DoomlingsLogTone tone;
  final List<String> cardKeys;
  final bool isSectionHeader;
}

enum DoomlingsLogTone { neutral, primary, danger, warning, success }

/// Formatiert die rohen Match-Events chronologisch in lesbare Logbuch-Einträge.
List<DoomlingsLogEntry> formatDoomlingsEventLog({
  required List<Map<String, dynamic>> events,
  required List<DoomlingsMatchPlayer> players,
  required Map<String, DoomlingsCard> byKey,
  required DoomlingsCardLanguage lang,
}) {
  final nameByUserId = <String, String>{
    for (final p in players)
      if (p.userId != null && p.userId!.isNotEmpty) p.userId!: p.displayName,
  };
  final nameBySeat = <int, String>{
    for (final p in players) p.seatIndex: p.displayName,
  };

  String actorName(Map<String, dynamic> ev) {
    final uid = ev['actorUserId'] as String?;
    if (uid != null && nameByUserId.containsKey(uid)) {
      return nameByUserId[uid]!;
    }
    return 'Spieler';
  }

  String seatName(Object? seat) {
    final idx = (seat as num?)?.toInt();
    if (idx != null && nameBySeat.containsKey(idx)) {
      return nameBySeat[idx]!;
    }
    return idx != null ? 'Spieler ${idx + 1}' : 'Gegner';
  }

  String cardName(String? key) {
    if (key == null || key.isEmpty) return 'Karte';
    return byKey[key]?.name(lang) ?? key;
  }

  final sorted = List<Map<String, dynamic>>.from(events)
    ..sort(
      (a, b) => ((a['seq'] as num?)?.toInt() ?? 0).compareTo(
        (b['seq'] as num?)?.toInt() ?? 0,
      ),
    );

  final out = <DoomlingsLogEntry>[];
  for (final ev in sorted) {
    final seq = (ev['seq'] as num?)?.toInt() ?? 0;
    final type = ev['eventType'] as String? ?? '';
    final payload = ev['payload'] is Map
        ? Map<String, dynamic>.from(ev['payload'] as Map)
        : const <String, dynamic>{};
    final actor = actorName(ev);

    switch (type) {
      case 'match_started':
        final ageKey = payload['ageKey'] as String?;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                'Partie gestartet · Start-Ära: ${cardName(ageKey ?? 'age-the-birth-of-life')}',
            icon: Icons.play_arrow_rounded,
            tone: DoomlingsLogTone.primary,
            cardKeys: [if (ageKey != null && ageKey.isNotEmpty) ageKey],
            isSectionHeader: true,
          ),
        );
      case 'turn_started':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: 'Zug von $actor',
            icon: Icons.person_rounded,
            tone: DoomlingsLogTone.neutral,
            isSectionHeader: true,
          ),
        );
      case 'trait_played':
        final ck = payload['cardKey'] as String?;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor spielt ${cardName(ck)} in den Trait Pile.',
            icon: Icons.style_rounded,
            tone: DoomlingsLogTone.primary,
            cardKeys: [if (ck != null && ck.isNotEmpty) ck],
          ),
        );
      case 'age_revealed':
        final ck = payload['cardKey'] as String?;
        final era = (payload['era'] as num?)?.toInt();
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                'Neue Ära${era != null ? ' (Ära $era/3)' : ''}: ${cardName(ck)}',
            icon: Icons.public_rounded,
            tone: DoomlingsLogTone.primary,
            cardKeys: [if (ck != null && ck.isNotEmpty) ck],
            isSectionHeader: true,
          ),
        );
      case 'catastrophe_revealed':
        final ck = payload['cardKey'] as String?;
        final numCat = (payload['catastropheNumber'] as num?)?.toInt() ?? 1;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: numCat >= 3
                ? 'WELTENDE! 3. Katastrophe aufgedeckt: ${cardName(ck)}'
                : 'Katastrophe $numCat/3 aufgedeckt: ${cardName(ck)}',
            icon: Icons.local_fire_department_rounded,
            tone: numCat >= 3
                ? DoomlingsLogTone.warning
                : DoomlingsLogTone.danger,
            cardKeys: [if (ck != null && ck.isNotEmpty) ck],
            isSectionHeader: true,
          ),
        );
      case 'stabilized':
        final target = (payload['target'] as num?)?.toInt() ?? 0;
        final drew = (payload['drew'] as num?)?.toInt() ?? 0;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: drew > 0
                ? '$actor stabilisiert auf Genpool $target (+$drew gezogen).'
                : '$actor stabilisiert auf Genpool $target.',
            icon: Icons.balance_rounded,
            tone: DoomlingsLogTone.neutral,
          ),
        );
      case 'cards_discarded':
        final count = (payload['count'] as num?)?.toInt() ?? 1;
        final keys = (payload['cardKeys'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList();
        final detail = keys.isNotEmpty
            ? ' (${keys.map(cardName).join(', ')})'
            : '';
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor wirft $count Handkarte(n) ab$detail.',
            icon: Icons.delete_sweep_rounded,
            tone: DoomlingsLogTone.neutral,
            cardKeys: keys,
          ),
        );
      case 'hand_discarded':
        final count = (payload['count'] as num?)?.toInt() ?? 0;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor wirft die gesamte Hand ($count Karten) ab.',
            icon: Icons.delete_sweep_rounded,
            tone: DoomlingsLogTone.neutral,
          ),
        );
      case 'random_cards_discarded':
        final count = (payload['count'] as num?)?.toInt() ?? 1;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor wirft $count zufällige Handkarte(n) ab.',
            icon: Icons.casino_rounded,
            tone: DoomlingsLogTone.neutral,
          ),
        );
      case 'hand_cards_stolen':
        final count = (payload['count'] as num?)?.toInt() ?? 1;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                '$actor stiehlt $count Handkarte(n) von ${seatName(payload['fromSeat'])}.',
            icon: Icons.front_hand_rounded,
            tone: DoomlingsLogTone.warning,
          ),
        );
      case 'hands_swapped':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                '$actor tauscht die Hand mit ${seatName(payload['targetSeat'])}.',
            icon: Icons.swap_horiz_rounded,
            tone: DoomlingsLogTone.warning,
          ),
        );
      case 'trait_discarded':
        final ck = payload['cardKey'] as String?;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor wirft ${cardName(ck)} aus dem Trait Pile ab.',
            icon: Icons.remove_circle_outline_rounded,
            tone: DoomlingsLogTone.danger,
            cardKeys: [if (ck != null && ck.isNotEmpty) ck],
          ),
        );
      case 'trait_moved':
        final ck = payload['cardKey'] as String?;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                '${cardName(ck)} wechselt vom Trait Pile von $actor zu ${seatName(payload['toSeat'])}.',
            icon: Icons.compare_arrows_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: [if (ck != null && ck.isNotEmpty) ck],
          ),
        );
      case 'trait_returned_to_hand':
        final ck = payload['cardKey'] as String?;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '${cardName(ck)} kehrt auf die Hand von $actor zurück.',
            icon: Icons.undo_rounded,
            tone: DoomlingsLogTone.neutral,
            cardKeys: [if (ck != null && ck.isNotEmpty) ck],
          ),
        );
      case 'discard_cards_taken':
        final keys = (payload['cardKeys'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList();
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                '$actor nimmt ${keys.map(cardName).join(', ')} aus dem Ablagestapel.',
            icon: Icons.move_to_inbox_rounded,
            tone: DoomlingsLogTone.primary,
            cardKeys: keys,
          ),
        );
      case 'play_when_chromatophores':
        final ck = payload['cancelledCardKey'] as String?;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                '$actor spielt Chromatophores und annulliert die Aktion von ${cardName(ck)}.',
            icon: Icons.flash_on_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: [
              'trait-chromatophores',
              if (ck != null && ck.isNotEmpty) ck,
            ],
          ),
        );
      case 'play_when_parasitic':
        final ck = payload['stolenCardKey'] as String?;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                '$actor spielt Parasitic und stiehlt ${cardName(ck)} von ${seatName(payload['fromSeat'])}.',
            icon: Icons.flash_on_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: ['trait-parasitic', if (ck != null && ck.isNotEmpty) ck],
          ),
        );
      case 'play_when_self_awareness':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                '$actor spielt Self-Awareness in den Trait Pile von ${seatName(payload['targetSeat'])}.',
            icon: Icons.flash_on_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: const ['trait-self-awareness'],
          ),
        );
      case 'echolocation_draw':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor zieht 1 Karte durch Echolocation.',
            icon: Icons.radar_rounded,
            tone: DoomlingsLogTone.primary,
            cardKeys: const ['trait-echolocation'],
          ),
        );
      case 'endurance_returned':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: 'Endurance bleibt im Trait Pile von $actor.',
            icon: Icons.shield_rounded,
            tone: DoomlingsLogTone.success,
            cardKeys: const ['trait-endurance'],
          ),
        );
      case 'regenerative_tissue_played':
        final ck = payload['cardKey'] as String?;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                'Regenerative Tissue spielt ${cardName(ck)} in den Trait Pile von $actor.',
            icon: Icons.healing_rounded,
            tone: DoomlingsLogTone.success,
            cardKeys: [if (ck != null && ck.isNotEmpty) ck],
          ),
        );
      case 'denial_blocked_catastrophe':
        final ck = payload['cardKey'] as String?;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor blockiert ${cardName(ck)} mit Denial.',
            icon: Icons.shield_rounded,
            tone: DoomlingsLogTone.success,
            cardKeys: ['trait-denial', if (ck != null && ck.isNotEmpty) ck],
          ),
        );
      case 'birth_of_a_hero_triggered':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor spielt Heroic sofort durch Birth of a Hero.',
            icon: Icons.star_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: const ['trait-heroic'],
          ),
        );
      case 'optimistic_nihilism_jump':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                '$actor springt mit Optimistic Nihilism direkt zur nächsten Katastrophe!',
            icon: Icons.fast_forward_rounded,
            tone: DoomlingsLogTone.danger,
            cardKeys: const ['trait-optimistic-nihilism'],
          ),
        );
      case 'persuasive_resolved':
        final col = payload['color'] as String? ?? '';
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                '$actor wählt ${doomlingsColorLabelDe(col)} (Persuasive) – alle werfen diese Farbe ab.',
            icon: Icons.palette_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: const ['trait-persuasive'],
          ),
        );
      case 'prepper_chose_catastrophe':
        final ck = payload['catastropheKey'] as String?;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                "World's End (Prepper): $actor wählt ${cardName(ck)} als End-Katastrophe.",
            icon: Icons.auto_awesome_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: ['trait-prepper', if (ck != null && ck.isNotEmpty) ck],
          ),
        );
      case 'we_eloquence_played':
        final ck = payload['cardKey'] as String?;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                "World's End (Eloquence): $actor spielt ${cardName(ck)} in den Trait Pile.",
            icon: Icons.auto_awesome_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: [if (ck != null && ck.isNotEmpty) ck],
          ),
        );
      case 'we_sneaky_played':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: "World's End (Sneaky): $actor spielt Sneaky aus der Hand.",
            icon: Icons.auto_awesome_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: const ['trait-sneaky'],
          ),
        );
      case 'we_faith_swapped':
        final from = payload['from'] as String? ?? '';
        final to = payload['to'] as String? ?? '';
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                "World's End (Faith): $actor ändert ${doomlingsColorLabelDe(from)} → ${doomlingsColorLabelDe(to)}.",
            icon: Icons.auto_awesome_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: const ['trait-faith'],
          ),
        );
      case 'we_sentience_chosen':
        final col = payload['color'] as String? ?? '';
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                "World's End (Sentience): $actor wählt ${doomlingsColorLabelDe(col)}.",
            icon: Icons.auto_awesome_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: const ['trait-sentience'],
          ),
        );
      case 'we_viral_chosen':
        final col = payload['color'] as String? ?? '';
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                "World's End (Viral): $actor wählt ${doomlingsColorLabelDe(col)} gegen Gegner.",
            icon: Icons.auto_awesome_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: const ['trait-viral'],
          ),
        );
      case 'we_hyper_intelligence_chosen':
        final col = payload['color'] as String? ?? '';
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                "World's End (Hyper-Intelligence): $actor wählt ${doomlingsColorLabelDe(col)}.",
            icon: Icons.auto_awesome_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: const ['trait-hyper-intelligence'],
          ),
        );
      case 'deus_ex_machina_drawn':
        final ck = payload['cardKey'] as String?;
        final pts = (payload['points'] as num?)?.toInt() ?? 0;
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary:
                "World's End (Deus Ex Machina): $actor zieht ${cardName(ck)} (${pts >= 0 ? '+$pts' : '$pts'} Pkt.).",
            icon: Icons.auto_awesome_rounded,
            tone: DoomlingsLogTone.warning,
            cardKeys: [if (ck != null && ck.isNotEmpty) ck],
          ),
        );
      case 'deck_reshuffled':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: 'Ablagestapel wurde als neues Nachziehdeck gemischt.',
            icon: Icons.shuffle_rounded,
            tone: DoomlingsLogTone.neutral,
          ),
        );
      case 'empty_hand_draw_5':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor hatte 0 Handkarten, zieht 5 und überspringt.',
            icon: Icons.layers_rounded,
            tone: DoomlingsLogTone.neutral,
          ),
        );
      case 'unplayable_discard_draw_3':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor wirft unspielbare Hand ab und zieht 3 Karten.',
            icon: Icons.layers_rounded,
            tone: DoomlingsLogTone.neutral,
          ),
        );
      case 'turn_skipped_unplayable':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor überspringt den Zug (keine spielbare Karte).',
            icon: Icons.skip_next_rounded,
            tone: DoomlingsLogTone.neutral,
          ),
        );
      case 'age_peeked':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor wirft einen Blick auf die nächste Ära.',
            icon: Icons.visibility_rounded,
            tone: DoomlingsLogTone.primary,
          ),
        );
      case 'match_finished':
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: 'Partie beendet – Endwertung berechnet!',
            icon: Icons.emoji_events_rounded,
            tone: DoomlingsLogTone.success,
            isSectionHeader: true,
          ),
        );
      default:
        out.add(
          DoomlingsLogEntry(
            seq: seq,
            eventType: type,
            summary: '$actor: $type',
            icon: Icons.circle_outlined,
            tone: DoomlingsLogTone.neutral,
          ),
        );
    }
  }

  return out;
}

/// Öffnet das vollständige chronologische Zuglogbuch als Bottom-Sheet.
Future<void> showDoomlingsEventLogSheet(
  BuildContext context, {
  required List<Map<String, dynamic>> events,
  required List<DoomlingsMatchPlayer> players,
  required Map<String, DoomlingsCard> byKey,
  required DoomlingsCardCacheService cache,
}) {
  return showDesignSheet<void>(
    context: context,
    child: Builder(
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.78,
        child: _DoomlingsEventLogSheetBody(
          events: events,
          players: players,
          byKey: byKey,
          cache: cache,
        ),
      ),
    ),
  );
}

class _DoomlingsEventLogSheetBody extends StatefulWidget {
  const _DoomlingsEventLogSheetBody({
    required this.events,
    required this.players,
    required this.byKey,
    required this.cache,
  });

  final List<Map<String, dynamic>> events;
  final List<DoomlingsMatchPlayer> players;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardCacheService cache;

  @override
  State<_DoomlingsEventLogSheetBody> createState() =>
      _DoomlingsEventLogSheetBodyState();
}

class _DoomlingsEventLogSheetBodyState
    extends State<_DoomlingsEventLogSheetBody> {
  bool _newestFirst = false;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final entries = formatDoomlingsEventLog(
      events: widget.events,
      players: widget.players,
      byKey: widget.byKey,
      lang: widget.cache.language,
    );
    final visible = _newestFirst ? entries.reversed.toList() : entries;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: DesignText(
                'Zuglogbuch',
                style: DesignTextStyle.subtitle,
                linkify: false,
              ),
            ),
            DesignBadge(
              label: '${entries.length} Einträge',
              color: tokens.primary,
            ),
          ],
        ),
        SizedBox(height: tokens.spaceSm),
        Row(
          children: [
            DesignChip(
              label: 'Chronologisch',
              selected: !_newestFirst,
              onTap: () => setState(() => _newestFirst = false),
            ),
            SizedBox(width: tokens.spaceXs),
            DesignChip(
              label: 'Neueste zuerst',
              selected: _newestFirst,
              onTap: () => setState(() => _newestFirst = true),
            ),
          ],
        ),
        SizedBox(height: tokens.spaceSm),
        const DesignDivider(),
        SizedBox(height: tokens.spaceSm),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: DesignText(
                    'Noch keine Züge aufgezeichnet.',
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                    linkify: false,
                  ),
                )
              : ListView.separated(
                  padding: EdgeInsets.only(bottom: tokens.spaceXl),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => SizedBox(height: tokens.spaceXs),
                  itemBuilder: (ctx, idx) => DoomlingsLogEntryRow(
                    entry: visible[idx],
                    byKey: widget.byKey,
                    cache: widget.cache,
                  ),
                ),
        ),
      ],
    );
  }
}

/// Einbettbares Zuglogbuch-Widget (z. B. für die Karriere-Nachbetrachtung).
class DoomlingsEventLogEmbedded extends StatelessWidget {
  const DoomlingsEventLogEmbedded({
    super.key,
    required this.events,
    required this.players,
    required this.byKey,
    required this.cache,
  });

  final List<Map<String, dynamic>> events;
  final List<DoomlingsMatchPlayer> players;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardCacheService cache;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final entries = formatDoomlingsEventLog(
      events: events,
      players: players,
      byKey: byKey,
      lang: cache.language,
    );
    if (entries.isEmpty) {
      return DesignText(
        'Keine Zug-Ereignisse gespeichert.',
        style: DesignTextStyle.body,
        color: tokens.textLow,
        linkify: false,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (idx, entry) in entries.indexed) ...[
          if (idx > 0) SizedBox(height: tokens.spaceXs),
          DoomlingsLogEntryRow(entry: entry, byKey: byKey, cache: cache),
        ],
      ],
    );
  }
}

/// Einzelzeile im Zuglogbuch mit Symbol, Sequenznummer und antippbaren Karten.
class DoomlingsLogEntryRow extends StatelessWidget {
  const DoomlingsLogEntryRow({
    super.key,
    required this.entry,
    required this.byKey,
    required this.cache,
  });

  final DoomlingsLogEntry entry;
  final Map<String, DoomlingsCard> byKey;
  final DoomlingsCardCacheService cache;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final accent = switch (entry.tone) {
      DoomlingsLogTone.primary => tokens.primary,
      DoomlingsLogTone.danger => tokens.danger,
      DoomlingsLogTone.warning => tokens.warning,
      DoomlingsLogTone.success => tokens.success,
      DoomlingsLogTone.neutral => tokens.textLow,
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceSm,
        vertical: entry.isSectionHeader ? tokens.spaceSm : tokens.spaceXs,
      ),
      decoration: BoxDecoration(
        color: entry.isSectionHeader
            ? accent.withValues(alpha: 0.12)
            : tokens.surfaceVariant.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(tokens.radiusSm),
        border: entry.isSectionHeader
            ? Border.all(color: accent.withValues(alpha: 0.45))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(entry.icon, size: 16, color: accent),
          ),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DesignText(
                  entry.summary,
                  style: entry.isSectionHeader
                      ? DesignTextStyle.label
                      : DesignTextStyle.body,
                  color: entry.isSectionHeader ? accent : tokens.textHigh,
                  linkify: false,
                ),
                if (entry.cardKeys.isNotEmpty) ...[
                  SizedBox(height: tokens.spaceXs / 2),
                  Wrap(
                    spacing: tokens.spaceXs,
                    runSpacing: tokens.spaceXs,
                    children: [
                      for (final ck in entry.cardKeys)
                        if (byKey[ck] != null)
                          DesignChip(
                            label: byKey[ck]!.name(cache.language),
                            onTap: () => showDoomlingsCardDetailSheet(
                              context,
                              card: byKey[ck]!,
                              cache: cache,
                            ),
                          ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: tokens.spaceXs),
          DesignText(
            '#${entry.seq}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            linkify: false,
          ),
        ],
      ),
    );
  }
}
