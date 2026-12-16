import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_metric_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/minecraft_telemetry.dart';
import '../utils/minecraft_advancements.dart';

enum _AdvancementFilter { all, missing, done }

/// Erfolge-Unterseite: Fortschritt, Kategorie- und Statusfilter sowie
/// erledigte und fehlende Advancements.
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
  String? _category;
  _AdvancementFilter _filter = _AdvancementFilter.all;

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
        child: Center(child: CircularProgressIndicator(color: tokens.primary)),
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
      ..sort((a, b) => _categoryOrder(a).compareTo(_categoryOrder(b)));

    final filtered = advancements.where((item) {
      if (_category != null && item.categoryKey != _category) return false;
      return switch (_filter) {
        _AdvancementFilter.all => true,
        _AdvancementFilter.missing => !item.done,
        _AdvancementFilter.done => item.done,
      };
    }).toList();
    filtered.sort((a, b) {
      final byCategory = _categoryOrder(
        a.categoryKey,
      ).compareTo(_categoryOrder(b.categoryKey));
      if (byCategory != 0) return byCategory;
      final byDone = (a.done ? 1 : 0).compareTo(b.done ? 1 : 0);
      if (byDone != 0) return byDone;
      return a
          .displayTitle(widget.translations)
          .toLowerCase()
          .compareTo(b.displayTitle(widget.translations).toLowerCase());
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            0,
            tokens.spaceLg,
            tokens.spaceLg,
          ),
          child: DesignCard(
            margin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const DesignText('Erfolge', style: DesignTextStyle.subtitle),
                SizedBox(height: tokens.spaceSm),
                DesignMetricBar(
                  label: 'Fortschritt',
                  fraction: total == 0 ? 0 : completed / total,
                  valueText: '$completed / $total',
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Wrap(
            spacing: tokens.spaceXs,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              DesignChip(
                label: 'Alle Kategorien',
                selected: _category == null,
                onTap: () => setState(() => _category = null),
              ),
              for (final category in categories)
                DesignChip(
                  label:
                      '${minecraftAdvancementCategoryLabel(category)} '
                      '${progressByCategory[category]!.completed}/'
                      '${progressByCategory[category]!.total}',
                  selected: _category == category,
                  onTap: () => setState(() => _category = category),
                ),
            ],
          ),
        ),
        SizedBox(height: tokens.spaceSm),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          child: Wrap(
            spacing: tokens.spaceXs,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              DesignChip(
                label: 'Alle',
                selected: _filter == _AdvancementFilter.all,
                onTap: () => setState(() => _filter = _AdvancementFilter.all),
              ),
              DesignChip(
                label: 'Fehlend',
                selected: _filter == _AdvancementFilter.missing,
                onTap: () =>
                    setState(() => _filter = _AdvancementFilter.missing),
              ),
              DesignChip(
                label: 'Erledigt',
                selected: _filter == _AdvancementFilter.done,
                onTap: () => setState(() => _filter = _AdvancementFilter.done),
              ),
            ],
          ),
        ),
        SizedBox(height: tokens.spaceSm),
        if (filtered.isEmpty)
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
                    index < filtered.length;
                    index++
                  ) ...<Widget>[
                    if (index > 0) const DesignDivider(),
                    _AdvancementTile(
                      advancement: filtered[index],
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

  static int _categoryOrder(String category) {
    const order = <String>['story', 'nether', 'end', 'adventure', 'husbandry'];
    final index = order.indexOf(category);
    return index >= 0 ? index : order.length;
  }
}

class _AdvancementTile extends StatefulWidget {
  const _AdvancementTile({
    required this.advancement,
    required this.translations,
    required this.timezone,
    required this.hideHidden,
  });

  final MinecraftAdvancement advancement;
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
    final advancement = widget.advancement;
    final canToggle = advancement.hidden && widget.hideHidden;
    final spoiler = canToggle && !_revealed;
    final rawTitle = advancement.displayTitle(widget.translations);
    final description = advancement.displayDescription(widget.translations);
    final completedAt = advancement.completedAt;
    final trailing = advancement.done && completedAt != null
        ? 'Erledigt ${formatDateTimeInZone(parseApiInstant(completedAt), widget.timezone)}'
        : advancement.done
        ? 'Erledigt'
        : minecraftAdvancementFrameLabel(advancement.frame);
    final icon = switch (advancement.frame) {
      'challenge' => Icons.workspace_premium_rounded,
      'goal' => Icons.flag_rounded,
      _ => Icons.emoji_events_rounded,
    };

    final tile = Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.only(top: tokens.spaceXs / 2),
            child: Icon(
              advancement.done
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 20,
              color: advancement.done ? tokens.success : tokens.textLow,
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                DesignText(
                  spoiler ? minecraftEnchantmentText(rawTitle) : rawTitle,
                  style: DesignTextStyle.body,
                  color: advancement.done ? tokens.textHigh : tokens.textLow,
                  fontFamily: spoiler ? _enchantmentFont : null,
                ),
                if (description != null && description.isNotEmpty) ...<Widget>[
                  SizedBox(height: tokens.spaceXs),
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
                DesignText(
                  trailing,
                  style: DesignTextStyle.label,
                  color: advancement.done ? tokens.success : tokens.textLow,
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Icon(icon, size: 18, color: tokens.textLow),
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
