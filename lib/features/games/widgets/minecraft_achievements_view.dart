import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/primitives/design_spinner.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_metric_bar.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/minecraft_telemetry.dart';
import '../utils/minecraft_advancements.dart';
import 'minecraft_icon.dart';

enum _ProgressDisplayMode { rings, bars }

/// Erfolge-Ansicht: Fortschritts-Übersicht (Ringe/Balken), Suche, Kategorie-,
/// Status- & Typ-Filter, Baum-/Datums-/Alphabet-/Typ-Sortierung, Info-Legende
/// sowie externe Minecraft-Icons.
class MinecraftAchievementsView extends StatefulWidget {
  const MinecraftAchievementsView({
    required this.data,
    required this.translations,
    required this.timezone,
    this.isLoading = false,
    this.hideHidden = true,
    super.key,
  });

  final MinecraftPlayerAdvancements? data;
  final Map<String, String> translations;
  final String timezone;
  final bool isLoading;
  final bool hideHidden;

  @override
  State<MinecraftAchievementsView> createState() =>
      _MinecraftAchievementsViewState();
}

class _MinecraftAchievementsViewState extends State<MinecraftAchievementsView> {
  final TextEditingController _search = TextEditingController();
  String? _category;
  MinecraftAdvancementStatusFilter _status =
      MinecraftAdvancementStatusFilter.all;
  MinecraftAdvancementFrameFilter _frame = MinecraftAdvancementFrameFilter.all;
  MinecraftAdvancementSort _sort = MinecraftAdvancementSort.tree;
  _ProgressDisplayMode _progressMode = _ProgressDisplayMode.rings;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (widget.isLoading) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          0,
          tokens.spaceLg,
          tokens.spaceLg,
        ),
        child: Center(child: DesignSpinner(color: tokens.primary)),
      );
    }

    final data = widget.data;
    final advancements = data?.advancements ?? const <MinecraftAdvancement>[];
    if (advancements.isEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          0,
          tokens.spaceLg,
          tokens.spaceLg,
        ),
        child: DesignCard(
          margin: EdgeInsets.zero,
          child: DesignText(
            'Noch keine Erfolgsdaten. Der Server muss den Advancement-Katalog '
            'und die Fortschritte synchronisieren.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
        ),
      );
    }

    final summary = data?.summary ?? const MinecraftAdvancementSummary();
    final total = summary.total > 0 ? summary.total : advancements.length;
    final completed = summary.completed > 0
        ? summary.completed
        : advancements.where((item) => item.done).length;
    final progressByCategory = advancementProgressByCategory(advancements);
    final categories = progressByCategory.keys.toList()
      ..sort(
        (a, b) => minecraftAdvancementCategoryRank(
          a,
        ).compareTo(minecraftAdvancementCategoryRank(b)),
      );

    final nodes = filterAndSortAdvancements(
      advancements: advancements,
      translations: widget.translations,
      category: _category,
      status: _status,
      frame: _frame,
      sort: _sort,
      query: _query,
      hideHidden: widget.hideHidden,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            0,
            tokens.spaceLg,
            tokens.spaceMd,
          ),
          child: _progressCard(
            tokens: tokens,
            completed: completed,
            total: total,
            categories: categories,
            progressByCategory: progressByCategory,
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: DesignTextField(
            hint: 'Erfolg suchen',
            controller: _search,
            prefixIcon: Icons.search_rounded,
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        SizedBox(height: tokens.spaceSm),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Align(
            alignment: Alignment.centerLeft,
            child: DesignTabBar(
              size: DesignTabBarSize.compact,
              scrollable: true,
              index: _category == null
                  ? 0
                  : categories.indexOf(_category!) + 1,
              onChanged: (index) => setState(
                () => _category = index == 0 ? null : categories[index - 1],
              ),
              items: <DesignTabBarItem>[
                const DesignTabBarItem(label: 'Alle Kategorien'),
                for (final category in categories)
                  DesignTabBarItem(
                    label:
                        '${minecraftAdvancementCategoryLabel(category)} '
                        '${progressByCategory[category]!.completed}/'
                        '${progressByCategory[category]!.total}',
                  ),
              ],
            ),
          ),
        ),
        SizedBox(height: tokens.spaceSm),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: DesignTabBar(
                    size: DesignTabBarSize.compact,
                    scrollable: true,
                    index: MinecraftAdvancementStatusFilter.values.indexOf(
                      _status,
                    ),
                    onChanged: (index) => setState(
                      () => _status =
                          MinecraftAdvancementStatusFilter.values[index],
                    ),
                    items: <DesignTabBarItem>[
                      for (final status
                          in MinecraftAdvancementStatusFilter.values)
                        DesignTabBarItem(label: status.label),
                    ],
                  ),
                ),
              ),
              SizedBox(width: tokens.spaceXs),
              Tooltip(
                message: 'Legende zu Aufgaben, Zielen & Herausforderungen',
                child: DesignIconButton(
                  icon: Icons.info_outline_rounded,
                  onPressed: () => _showLegendSheet(context),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: tokens.spaceXs),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Align(
            alignment: Alignment.centerLeft,
            child: DesignTabBar(
              size: DesignTabBarSize.compact,
              scrollable: true,
              index: MinecraftAdvancementFrameFilter.values.indexOf(_frame),
              onChanged: (index) => setState(
                () => _frame = MinecraftAdvancementFrameFilter.values[index],
              ),
              items: <DesignTabBarItem>[
                for (final frame in MinecraftAdvancementFrameFilter.values)
                  DesignTabBarItem(label: frame.label),
              ],
            ),
          ),
        ),
        SizedBox(height: tokens.spaceSm),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DesignText(
                'Sortierung · ${nodes.length} von ${advancements.length}',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
              SizedBox(height: tokens.spaceXs),
              DesignTabBar(
                size: DesignTabBarSize.compact,
                scrollable: true,
                index: MinecraftAdvancementSort.values.indexOf(_sort),
                onChanged: (index) => setState(
                  () => _sort = MinecraftAdvancementSort.values[index],
                ),
                items: <DesignTabBarItem>[
                  for (final sort in MinecraftAdvancementSort.values)
                    DesignTabBarItem(label: sort.label),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: tokens.spaceSm),
        if (nodes.isEmpty)
          Padding(
            padding: EdgeInsets.all(tokens.spaceLg),
            child: DesignText(
              'Keine Erfolge für diesen Filter.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
            ),
          )
        else
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.spaceLg,
              vertical: tokens.spaceSm,
            ),
            child: DesignCard(
              margin: EdgeInsets.zero,
              child: Column(
                children: <Widget>[
                  for (
                    var index = 0;
                    index < nodes.length;
                    index++
                  ) ...<Widget>[
                    if (index > 0) const DesignDivider(),
                    _AdvancementTile(
                      node: nodes[index],
                      showTreeIndent: _sort == MinecraftAdvancementSort.tree,
                      translations: widget.translations,
                      timezone: widget.timezone,
                      hideHidden: widget.hideHidden,
                    ),
                  ],
                ],
              ),
            ),
          ),
        SizedBox(height: tokens.spaceXl),
      ],
    );
  }

  Widget _progressCard({
    required DesignTokens tokens,
    required int completed,
    required int total,
    required List<String> categories,
    required Map<String, MinecraftAdvancementProgress> progressByCategory,
  }) {
    final pct = total == 0 ? 0 : ((completed / total) * 100).round();
    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const DesignText(
                    'Fortschritt',
                    style: DesignTextStyle.subtitle,
                  ),
                  DesignText(
                    '$completed von $total erledigt ($pct %)',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              ),
              _ModeToggle(
                mode: _progressMode,
                onChanged: (mode) => setState(() => _progressMode = mode),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          DesignMetricBar(
            label: 'Gesamt',
            fraction: total == 0 ? 0 : completed / total,
            valueText: '$completed / $total',
          ),
          if (categories.length > 1) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            if (_progressMode == _ProgressDisplayMode.rings)
              Wrap(
                spacing: tokens.spaceMd,
                runSpacing: tokens.spaceMd,
                children: <Widget>[
                  for (final category in categories)
                    _CategoryRing(
                      label: minecraftAdvancementCategoryLabel(category),
                      progress: progressByCategory[category]!,
                      selected: _category == category,
                      onTap: () => setState(
                        () =>
                            _category = _category == category ? null : category,
                      ),
                    ),
                ],
              )
            else
              Column(
                children: <Widget>[
                  for (final category in categories)
                    Padding(
                      padding: EdgeInsets.only(bottom: tokens.spaceSm),
                      child: DesignMetricBar(
                        label: minecraftAdvancementCategoryLabel(category),
                        fraction: progressByCategory[category]!.total == 0
                            ? 0
                            : progressByCategory[category]!.completed /
                                  progressByCategory[category]!.total,
                        valueText:
                            '${progressByCategory[category]!.completed}/'
                            '${progressByCategory[category]!.total}',
                      ),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _showLegendSheet(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return showDesignSheet<void>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const DesignText('Erfolge-Legende', style: DesignTextStyle.subtitle),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Minecraft unterscheidet drei Rahmentypen für Advancements:',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          _LegendItem(
            icon: Icons.emoji_events_rounded,
            color: tokens.primary,
            title: 'Aufgabe (Advancement / Task)',
            description:
                'Reguläre Meilensteine im Spielverlauf (z. B. Steinzeit, '
                'Nether betreten).',
          ),
          SizedBox(height: tokens.spaceSm),
          _LegendItem(
            icon: Icons.flag_rounded,
            color: tokens.accentA,
            title: 'Ziel (Goal)',
            description:
                'Größere Zwischenziele oder alternative Spielpfade mit '
                'abgerundetem Rahmen im Spiel.',
          ),
          SizedBox(height: tokens.spaceSm),
          _LegendItem(
            icon: Icons.workspace_premium_rounded,
            color: tokens.warning,
            title: 'Herausforderung (Challenge)',
            description:
                'Besonders anspruchsvolle Spezialaufgaben (z. B. alle Biome '
                'besuchen) – oft mit Bonus-EP im Spiel.',
          ),
          SizedBox(height: tokens.spaceMd),
          const DesignDivider(),
          SizedBox(height: tokens.spaceSm),
          _LegendItem(
            icon: Icons.visibility_off_rounded,
            color: tokens.textLow,
            title: 'Verborgene Erfolge (Spoiler-Schutz)',
            description:
                'Geheime Advancements werden in Verzauberungsschrift angezeigt '
                'und lassen sich durch Antippen einzeln aufdecken.',
          ),
        ],
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode, required this.onChanged});

  final _ProgressDisplayMode mode;
  final ValueChanged<_ProgressDisplayMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return DesignTabBar(
      size: DesignTabBarSize.compact,
      expand: false,
      index: mode == _ProgressDisplayMode.rings ? 0 : 1,
      onChanged: (index) => onChanged(
        index == 0 ? _ProgressDisplayMode.rings : _ProgressDisplayMode.bars,
      ),
      items: const <DesignTabBarItem>[
        DesignTabBarItem(
          icon: Icons.data_usage_rounded,
          label: 'Fortschrittsringe',
          iconOnly: true,
        ),
        DesignTabBarItem(
          icon: Icons.bar_chart_rounded,
          label: 'Balkendiagramm',
          iconOnly: true,
        ),
      ],
    );
  }
}

class _CategoryRing extends StatelessWidget {
  const _CategoryRing({
    required this.label,
    required this.progress,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final MinecraftAdvancementProgress progress;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final fraction = progress.total == 0
        ? 0.0
        : (progress.completed / progress.total).clamp(0.0, 1.0);
    final complete = progress.total > 0 && progress.completed >= progress.total;
    final color = complete ? tokens.success : tokens.primary;

    return Semantics(
      button: true,
      selected: selected,
      label: '$label: ${progress.completed} von ${progress.total}',
      excludeSemantics: true,
      child: PressScale(
        onTap: onTap,
        child: Container(
          width: 84,
          padding: EdgeInsets.symmetric(
            horizontal: tokens.spaceXs,
            vertical: tokens.spaceSm,
          ),
          decoration: BoxDecoration(
            color: selected
                ? tokens.primary.withValues(alpha: 0.14)
                : tokens.surfaceVariant.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: selected ? Border.all(color: tokens.primary) : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: 44,
                height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    CustomPaint(
                      size: const Size.square(44),
                      painter: _RingPainter(
                        fraction: fraction,
                        color: color,
                        trackColor: tokens.surfaceVariant,
                      ),
                    ),
                    DesignText(
                      '${(fraction * 100).round()}%',
                      style: DesignTextStyle.label,
                      color: tokens.textHigh,
                    ),
                  ],
                ),
              ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                label,
                style: DesignTextStyle.label,
                color: tokens.textHigh,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
              DesignText(
                '${progress.completed}/${progress.total}',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.fraction,
    required this.color,
    required this.trackColor,
  });

  final double fraction;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 5.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = trackColor,
    );

    if (fraction > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        fraction * math.pi * 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.color != color;
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(tokens.radiusSm),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        SizedBox(width: tokens.spaceMd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DesignText(title, style: DesignTextStyle.body),
              SizedBox(height: tokens.spaceXs / 2),
              DesignText(
                description,
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AdvancementTile extends StatefulWidget {
  const _AdvancementTile({
    required this.node,
    required this.showTreeIndent,
    required this.translations,
    required this.timezone,
    required this.hideHidden,
  });

  final MinecraftAdvancementNode node;
  final bool showTreeIndent;
  final Map<String, String> translations;
  final String timezone;
  final bool hideHidden;

  @override
  State<_AdvancementTile> createState() => _AdvancementTileState();
}

class _AdvancementTileState extends State<_AdvancementTile> {
  static const String _enchantmentFont = 'Monocraft';

  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final advancement = widget.node.advancement;
    final canToggle = advancement.hidden && widget.hideHidden;
    final spoiler = canToggle && !_revealed;
    final rawTitle = advancement.displayTitle(widget.translations);
    final description = advancement.displayDescription(widget.translations);
    final completedAt = advancement.completedAt;
    final statusLine = advancement.done && completedAt != null
        ? 'Erledigt ${formatDateTimeInZone(parseApiInstant(completedAt), widget.timezone)}'
        : advancement.done
        ? 'Erledigt'
        : 'Noch offen';
    final frameIcon = switch (advancement.frame) {
      'challenge' => Icons.workspace_premium_rounded,
      'goal' => Icons.flag_rounded,
      _ => Icons.emoji_events_rounded,
    };
    final frameColor = switch (advancement.frame) {
      'challenge' => tokens.warning,
      'goal' => tokens.accentA,
      _ => tokens.primary,
    };
    final indentDepth = widget.showTreeIndent
        ? math.min(widget.node.depth, 5)
        : 0;

    final tile = Padding(
      padding: EdgeInsets.only(
        left: indentDepth * 14.0,
        top: tokens.spaceSm,
        bottom: tokens.spaceSm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (indentDepth > 0) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 10, right: 6),
              child: Container(
                width: 8,
                height: 2,
                color: tokens.border.withValues(alpha: 0.7),
              ),
            ),
          ],
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: (advancement.done ? tokens.success : tokens.surfaceVariant)
                  .withValues(alpha: advancement.done ? 0.16 : 0.7),
              borderRadius: BorderRadius.circular(
                advancement.frame == 'goal'
                    ? tokens.radiusPill
                    : tokens.radiusSm,
              ),
              border: Border.all(
                color: advancement.done
                    ? frameColor.withValues(alpha: 0.7)
                    : tokens.border.withValues(alpha: 0.5),
                width: advancement.frame == 'challenge' ? 1.8 : 1,
              ),
            ),
            alignment: Alignment.center,
            child: spoiler
                ? Icon(
                    Icons.visibility_off_rounded,
                    size: 18,
                    color: tokens.textLow,
                  )
                : MinecraftIcon(
                    minecraftId: advancement.icon,
                    fallbackIcon: frameIcon,
                    fallbackColor: advancement.done
                        ? frameColor
                        : tokens.textLow,
                    size: 22,
                  ),
          ),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DesignText(
                        spoiler ? minecraftEnchantmentText(rawTitle) : rawTitle,
                        style: DesignTextStyle.body,
                        color: advancement.done
                            ? tokens.textHigh
                            : tokens.textLow,
                        fontFamily: spoiler ? _enchantmentFont : null,
                      ),
                    ),
                    SizedBox(width: tokens.spaceXs),
                    Icon(
                      advancement.done
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 16,
                      color: advancement.done ? tokens.success : tokens.textLow,
                    ),
                  ],
                ),
                if (description != null && description.isNotEmpty) ...<Widget>[
                  SizedBox(height: tokens.spaceXs / 2),
                  DesignText(
                    spoiler
                        ? minecraftEnchantmentText(description)
                        : description,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    fontFamily: spoiler ? _enchantmentFont : null,
                  ),
                ],
                SizedBox(height: tokens.spaceXs),
                Wrap(
                  spacing: tokens.spaceXs,
                  runSpacing: tokens.spaceXs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    DesignBadge(
                      label: minecraftAdvancementFrameLabel(advancement.frame),
                      color: frameColor,
                    ),
                    DesignText(
                      statusLine,
                      style: DesignTextStyle.label,
                      color: advancement.done ? tokens.success : tokens.textLow,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (!canToggle) return tile;

    return Semantics(
      button: true,
      label: spoiler ? 'Geheimer Erfolg – zum Aufdecken tippen' : null,
      hint: spoiler ? null : 'Tippen zum Verdecken',
      excludeSemantics: spoiler,
      child: PressScale(
        onTap: () => setState(() => _revealed = !_revealed),
        child: tile,
      ),
    );
  }
}
