import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_progress_bar.dart';
import '../models/on_fire_models.dart';

/// Displays the signed-in user's own On Fire status (level 1–10), daily point
/// progress bar, expiry time, and an expandable list of active scoring rules.
class OnFireProgressCard extends StatefulWidget {
  const OnFireProgressCard({
    this.avatarUrl,
    this.displayName = '',
    this.margin,
    super.key,
  });

  final String? avatarUrl;
  final String displayName;
  final EdgeInsetsGeometry? margin;

  @override
  State<OnFireProgressCard> createState() => _OnFireProgressCardState();
}

class _OnFireProgressCardState extends State<OnFireProgressCard> {
  bool _loaded = false;
  bool _expanded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      unawaited(AppScope.of(context).onFire.fetchMe());
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final service = AppScope.of(context).onFire;
    final tz = AppScope.of(context).timeZones.effective;

    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final me = service.me;
        if (me == null) {
          return const SizedBox.shrink();
        }
        if (!me.enabled) {
          return const SizedBox.shrink();
        }

        final level = me.activeLevel;
        final nextLevel = me.nextLevel;
        final nextThreshold = me.nextThreshold;
        final expiresLabel = me.expiresAt != null
            ? formatDateTimeInZone(me.expiresAt!, tz)
            : null;
        final activeRules = me.rules.where((r) => r.enabled).toList();

        return DesignCard(
          margin:
              widget.margin ??
              EdgeInsets.symmetric(
                horizontal: tokens.spaceMd,
                vertical: tokens.spaceSm,
              ),
          padding: EdgeInsets.all(tokens.spaceMd),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  DesignAvatar(
                    imageUrl: widget.avatarUrl,
                    name: widget.displayName,
                    size: 44,
                    flameLevelOverride: level > 0 ? level : null,
                    showFlame: level > 0,
                  ),
                  SizedBox(width: tokens.spaceMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const DesignText(
                              'On Fire',
                              style: DesignTextStyle.label,
                            ),
                            SizedBox(width: tokens.spaceXs),
                            DesignBadge(
                              label: level > 0 ? 'Stufe $level' : 'Inaktiv',
                            ),
                          ],
                        ),
                        SizedBox(height: tokens.spaceXs),
                        DesignText(
                          nextLevel != null && nextThreshold != null
                              ? '${me.todayPoints} / $nextThreshold Punkte bis Stufe $nextLevel'
                              : '${me.todayPoints} Punkte · Maximale Stufe erreicht',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceSm),
              DesignProgressBar(value: me.progressToNext),
              if (expiresLabel != null && level > 0) ...[
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  'Flamme aktiv bis $expiresLabel',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
              SizedBox(height: tokens.spaceXs),
              GestureDetector(
                onTap: () => setState(() => _expanded = !_expanded),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
                  child: Row(
                    children: [
                      Expanded(
                        child: DesignText(
                          'Wie sammle ich Punkte?',
                          style: DesignTextStyle.label,
                          color: tokens.primary,
                        ),
                      ),
                      Icon(
                        _expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                        color: tokens.primary,
                      ),
                    ],
                  ),
                ),
              ),
              if (_expanded) ...[
                const DesignDivider(),
                SizedBox(height: tokens.spaceXs),
                for (final rule in activeRules) _RuleProgressRow(rule: rule),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _RuleProgressRow extends StatelessWidget {
  const _RuleProgressRow({required this.rule});

  final OnFireRule rule;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final scopeSuffix = switch (rule.scope) {
      'per_contact' => ' / Kontakt',
      'per_target' => ' / Ziel',
      _ => '',
    };
    final limitLabel = rule.dailyMaxCount > 0
        ? '${rule.todayCount}/${rule.dailyMaxCount}$scopeSuffix'
        : '${rule.todayCount}×';

    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DesignText(rule.label, style: DesignTextStyle.body),
                if (rule.description.isNotEmpty)
                  DesignText(
                    rule.description,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          DesignText(
            '+${rule.points} · $limitLabel',
            style: DesignTextStyle.label,
            color: rule.todayPoints > 0 ? tokens.accentA : tokens.textLow,
          ),
        ],
      ),
    );
  }
}
