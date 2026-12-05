import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_stat_tile.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../admin_helpers.dart';
import '../models/admin_models.dart';
import '../widgets/admin_widgets.dart';

/// Startseite des Admin-Bereichs: Arbeitszahlen, Entsperr-Status und die
/// beiden Modulkarten.
class AdminHubScreen extends StatefulWidget {
  const AdminHubScreen({super.key});

  @override
  State<AdminHubScreen> createState() => _AdminHubScreenState();
}

class _AdminHubScreenState extends State<AdminHubScreen> {
  bool _hasLoaded = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      await AppScope.of(context).admin.refreshWorkCounts();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = adminErrorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final admin = AppScope.of(context).admin;

    return AdminScaffold(
      title: 'Admin',
      fallbackRoute: '/home',
      child: RefreshIndicator(
        onRefresh: _load,
        child: ValueListenableBuilder<AdminWorkCounts?>(
          valueListenable: admin.workCounts,
          builder: (context, counts, _) {
            final work = counts ?? AdminWorkCounts.empty;
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: tokens.spaceXl),
              children: [
                const AdminLockBanner(),
                if (_error != null) ...[
                  DesignCard(
                    margin: EdgeInsets.fromLTRB(
                      tokens.spaceLg,
                      0,
                      tokens.spaceLg,
                      tokens.spaceMd,
                    ),
                    padding: EdgeInsets.all(tokens.spaceMd),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DesignText(
                          _error!,
                          style: DesignTextStyle.label,
                          color: tokens.danger,
                          linkify: false,
                        ),
                        SizedBox(height: tokens.spaceSm),
                        DesignButton(
                          variant: DesignButtonVariant.text,
                          label: 'Erneut versuchen',
                          onPressed: _load,
                        ),
                      ],
                    ),
                  ),
                ],
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.spaceLg,
                    0,
                    tokens.spaceLg,
                    tokens.spaceMd,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: DesignStatTile(
                          label: 'Offene Moderation',
                          value: '${work.openModeration}',
                          icon: Icons.flag_rounded,
                          emphasis: work.openModeration > 0,
                        ),
                      ),
                      SizedBox(width: tokens.spaceMd),
                      Expanded(
                        child: DesignStatTile(
                          label: 'Einreichungen offen',
                          value: '${work.pendingSubmissions}',
                          icon: Icons.add_location_alt_rounded,
                          emphasis: work.pendingSubmissions > 0,
                        ),
                      ),
                    ],
                  ),
                ),
                _AdminModuleCard(
                  icon: Icons.flag_rounded,
                  title: 'Moderation',
                  subtitle: 'Meldungen und Bearbeitungswünsche',
                  count: work.openModeration,
                  countLabel: 'offen',
                  onTap: () => context.push('/admin/meldungen'),
                ),
                _AdminModuleCard(
                  icon: Icons.add_location_alt_rounded,
                  title: 'Einreichungen',
                  subtitle: 'Vorgeschlagene Orte prüfen und übernehmen',
                  count: work.pendingSubmissions,
                  countLabel: 'in Prüfung',
                  onTap: () => context.push('/admin/einreichungen'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AdminModuleCard extends StatelessWidget {
  const _AdminModuleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.count,
    required this.countLabel,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final int count;
  final String countLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
      padding: EdgeInsets.all(tokens.spaceLg),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: tokens.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(tokens.radiusMd),
            ),
            child: Icon(icon, size: 22, color: tokens.primary),
          ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DesignText(
                  title,
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  subtitle,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              DesignText(
                '$count',
                style: DesignTextStyle.subtitle,
                color: count > 0 ? tokens.warning : tokens.textLow,
                linkify: false,
              ),
              DesignText(
                countLabel,
                style: DesignTextStyle.label,
                color: tokens.textLow,
                linkify: false,
              ),
            ],
          ),
          SizedBox(width: tokens.spaceSm),
          Icon(Icons.chevron_right_rounded, size: 20, color: tokens.textLow),
        ],
      ),
    );
  }
}
