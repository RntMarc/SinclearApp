import 'dart:async';

import '../../../design/widgets/composite/design_refresh_indicator.dart';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_stat_tile.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../announcements/models/announcement.dart';
import '../admin_helpers.dart';
import '../models/admin_models.dart';
import '../services/admin_service.dart';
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
  int? _userTotal;
  int? _activeAnnouncements;
  int? _forumTotal;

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
    final admin = AppScope.of(context).admin;
    try {
      await admin.refreshWorkCounts();
    } catch (error) {
      if (mounted) setState(() => _error = adminErrorMessage(error));
    }
    await _loadModuleCounts(admin);
  }

  /// Zähler für die Module. Fehler bleiben stumm — die Kacheln funktionieren
  /// auch ohne Zahl.
  Future<void> _loadModuleCounts(AdminService admin) async {
    try {
      final results = await Future.wait([
        admin.users(limit: 1),
        admin.adminAnnouncements(),
        admin.forums(),
      ]);
      if (!mounted) return;
      final users = results[0] as AdminUserListResponse;
      final announcements = results[1] as List<Announcement>;
      final forums = results[2] as List<AdminForum>;
      setState(() {
        _userTotal = users.meta.total;
        _activeAnnouncements = announcements
            .where((a) => a.state == AnnouncementState.active)
            .length;
        _forumTotal = forums.length;
      });
    } catch (_) {
      // Ohne Zähler bleibt die Kachel nutzbar.
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final admin = AppScope.of(context).admin;

    return AdminScaffold(
      title: 'Admin',
      fallbackRoute: '/home',
      child: DesignRefreshIndicator(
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
                _AdminModuleCard(
                  icon: Icons.people_alt_rounded,
                  title: 'Nutzer',
                  subtitle: 'Nutzer anlegen, Profile und Token-Metadaten',
                  count: _userTotal,
                  countLabel: 'registriert',
                  onTap: () => context.push('/admin/nutzer'),
                ),
                _AdminModuleCard(
                  icon: Icons.forum_rounded,
                  title: 'Foren',
                  subtitle: 'Foren bearbeiten und Mitglieder verwalten',
                  count: _forumTotal,
                  countLabel: 'gesamt',
                  onTap: () => context.push('/admin/foren'),
                ),
                _AdminModuleCard(
                  icon: Icons.campaign_rounded,
                  title: 'Ankündigungen',
                  subtitle: 'Meldungen für das Dashboard verwalten',
                  count: _activeAnnouncements,
                  countLabel: 'aktiv',
                  onTap: () => context.push('/admin/ankuendigungen'),
                ),
                _AdminModuleCard(
                  icon: Icons.local_fire_department_rounded,
                  title: 'On Fire',
                  subtitle: 'Regeln, Punkte und Stufen (1–10) konfigurieren',
                  onTap: () => context.push('/admin/on-fire'),
                ),
                _AdminModuleCard(
                  icon: Icons.style_rounded,
                  title: 'Doomlings-Karten',
                  subtitle:
                      'Kartenpaket (ZIP) exportieren & Client-Caches leeren',
                  onTap: () => context.push('/admin/doomlings'),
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
    this.count,
    this.countLabel,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final int? count;
  final String? countLabel;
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
          if (count != null) ...[
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                DesignText(
                  '$count',
                  style: DesignTextStyle.subtitle,
                  color: count! > 0 ? tokens.warning : tokens.textLow,
                  linkify: false,
                ),
                if (countLabel != null)
                  DesignText(
                    countLabel!,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    linkify: false,
                  ),
              ],
            ),
            SizedBox(width: tokens.spaceSm),
          ],
          Icon(Icons.chevron_right_rounded, size: 20, color: tokens.textLow),
        ],
      ),
    );
  }
}
