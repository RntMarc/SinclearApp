import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../games/models/game_models.dart';
import '../../games/services/games_service.dart';
import '../../games/utils/game_format.dart';
import '../dashboard_widget.dart';
import '../dashboard_widget_spec.dart';

/// Anzeige-Datensatz des Deadlock-Dashboard-Widgets.
class DeadlockRow implements DashboardRow {
  const DeadlockRow({
    required this.rankLabel,
    this.rankIconUrl,
    this.winRate = 0,
    this.kda = 0,
    this.matches = 0,
    this.recentOutcomes = const <String>[],
    this.lastHeroName,
    this.lastKda,
    this.lastOutcome,
    this.lastStartTime,
  });

  final String rankLabel;
  final String? rankIconUrl;
  final double winRate;
  final double kda;
  final int matches;

  /// Kürzel der letzten Matches (`W`, `L`, `O`).
  final List<String> recentOutcomes;
  final String? lastHeroName;
  final String? lastKda;
  final String? lastOutcome;
  final String? lastStartTime;

  factory DeadlockRow.fromJson(Map<String, dynamic> json) {
    final rawOutcomes = json['recentOutcomes'];
    return DeadlockRow(
      rankLabel: json['rankLabel'] as String? ?? 'Unkalibriert',
      rankIconUrl: json['rankIconUrl'] as String?,
      winRate: (json['winRate'] as num?)?.toDouble() ?? 0,
      kda: (json['kda'] as num?)?.toDouble() ?? 0,
      matches: (json['matches'] as num?)?.toInt() ?? 0,
      recentOutcomes: rawOutcomes is List
          ? rawOutcomes.whereType<String>().toList()
          : const <String>[],
      lastHeroName: json['lastHeroName'] as String?,
      lastKda: json['lastKda'] as String?,
      lastOutcome: json['lastOutcome'] as String?,
      lastStartTime: json['lastStartTime'] as String?,
    );
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    'rankLabel': rankLabel,
    if (rankIconUrl != null) 'rankIconUrl': rankIconUrl,
    'winRate': winRate,
    'kda': kda,
    'matches': matches,
    'recentOutcomes': recentOutcomes,
    if (lastHeroName != null) 'lastHeroName': lastHeroName,
    if (lastKda != null) 'lastKda': lastKda,
    if (lastOutcome != null) 'lastOutcome': lastOutcome,
    if (lastStartTime != null) 'lastStartTime': lastStartTime,
  };
}

/// Home-Dashboard-Widget für Deadlock: zeigt aktuellen Rang, Gesamt-Winrate/KDA,
/// letzte Form (S/N-Pillen) und das letzte Match. Ein Tap öffnet `/karriere/deadlock`.
class DeadlockWidgetSpec extends DashboardWidgetSpec {
  DeadlockWidgetSpec(this._games);

  final GamesService _games;

  @override
  DashboardWidgetType get type => DashboardWidgetType.deadlockStats;

  @override
  String get listRoute => '/karriere/deadlock';

  @override
  Future<List<DashboardRow>> fetch(
    int count, {
    DashboardWidgetConfig? config,
  }) async {
    try {
      final response = await _games.ownStats('deadlock');
      final stats = response?.stats;
      if (stats == null) return const <DashboardRow>[];

      final summary = GameSummary.fromStats(stats);
      final latest = stats.matchHistory.isEmpty
          ? null
          : stats.matchHistory.first;
      final outcomes = stats.matchHistory
          .take(6)
          .map(_outcomeCode)
          .toList(growable: false);

      return <DashboardRow>[
        DeadlockRow(
          rankLabel: stats.rank?.label ?? 'Unkalibriert',
          rankIconUrl: stats.rank?.iconUrl,
          winRate: summary.winRate,
          kda: summary.kda,
          matches: summary.matches,
          recentOutcomes: outcomes,
          lastHeroName: latest?.displayName,
          lastKda: latest == null
              ? null
              : '${latest.kills}/${latest.deaths}/${latest.assists}',
          lastOutcome: latest == null ? null : _outcomeCode(latest),
          lastStartTime: latest?.startTime,
        ),
      ];
    } catch (_) {
      return const <DashboardRow>[];
    }
  }

  static String _outcomeCode(DeadlockMatch match) => switch (match.outcome) {
    MatchOutcome.win => 'W',
    MatchOutcome.loss => 'L',
    _ => 'O',
  };

  @override
  DashboardRow rowFromJson(Map<String, dynamic> json) =>
      DeadlockRow.fromJson(json);

  @override
  Widget rowBuilder(
    BuildContext context,
    DashboardRow row,
    VoidCallback? onTap,
  ) {
    final data = row as DeadlockRow;
    final tokens = DesignTheme.of(context);
    final lastParts = <String>[
      if (data.lastHeroName != null) data.lastHeroName!,
      if (data.lastKda != null) data.lastKda!,
      if (data.lastStartTime != null) formatRelativeDate(data.lastStartTime!),
    ];

    return PressScale(
      onTap: onTap,
      child: Row(
        children: <Widget>[
          if (data.rankIconUrl != null && data.rankIconUrl!.isNotEmpty)
            DesignAvatar(
              imageUrl: data.rankIconUrl,
              name: data.rankLabel,
              size: 42,
            )
          else
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: tokens.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(tokens.radiusMd),
              ),
              child: Icon(
                Icons.military_tech_rounded,
                size: 22,
                color: tokens.primary,
              ),
            ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: DesignText(
                        data.rankLabel,
                        style: DesignTextStyle.body,
                        color: tokens.textHigh,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (data.matches > 0) ...<Widget>[
                      SizedBox(width: tokens.spaceXs),
                      DesignBadge(
                        label: formatPercent(data.winRate),
                        color: data.winRate >= 0.5
                            ? tokens.success
                            : tokens.danger,
                      ),
                    ],
                  ],
                ),
                SizedBox(height: tokens.spaceXs),
                if (lastParts.isNotEmpty)
                  DesignText(
                    lastParts.join(' · '),
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                else
                  DesignText(
                    '${formatInt(data.matches)} Spiele · '
                    'KDA ${formatDecimal(data.kda, digits: 2)}',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (data.recentOutcomes.isNotEmpty) ...<Widget>[
                  SizedBox(height: tokens.spaceXs),
                  Row(
                    children: <Widget>[
                      for (var i = 0; i < data.recentOutcomes.length; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        _outcomePill(tokens, data.recentOutcomes[i]),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: tokens.textLow),
        ],
      ),
    );
  }

  Widget _outcomePill(DesignTokens tokens, String code) {
    final (label, color) = switch (code) {
      'W' => ('S', tokens.success),
      'L' => ('N', tokens.danger),
      _ => ('–', tokens.textLow),
    };
    return Container(
      width: 18,
      height: 18,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  @override
  void onRowTap(BuildContext context, DashboardRow row) {
    context.push('/karriere/deadlock');
  }
}
