import 'dart:async';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart' as app_date;
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../announcements/models/announcement.dart';
import '../admin_helpers.dart';
import '../widgets/admin_announcement_form.dart';
import '../widgets/admin_widgets.dart';

/// Admin-Verwaltung der Ankündigungen (Liste + Formular-Sheet).
class AdminAnnouncementsScreen extends StatefulWidget {
  const AdminAnnouncementsScreen({super.key});

  @override
  State<AdminAnnouncementsScreen> createState() =>
      _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<AdminAnnouncementsScreen> {
  List<Announcement> _items = const [];
  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await AppScope.of(context).admin.adminAnnouncements();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = adminErrorMessage(error);
      });
    }
  }

  Future<void> _openForm({Announcement? announcement}) async {
    final changed = await showAdminAnnouncementForm(
      context,
      announcement: announcement,
    );
    if (changed == true && mounted) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminScaffold(
      title: 'Ankündigungen',
      fallbackRoute: '/admin',
      child: Stack(
        children: [
          _buildBody(),
          Positioned(
            right: DesignTheme.of(context).spaceLg,
            bottom: DesignTheme.of(context).spaceLg,
            child: DesignFab(
              icon: Icons.add_rounded,
              tooltip: 'Ankündigung anlegen',
              onPressed: () => _openForm(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final tokens = DesignTheme.of(context);
    if (_loading && _items.isEmpty) {
      return const Center(child: DesignSpinner());
    }
    if (_error != null && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, color: tokens.danger),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                _error!,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                textAlign: TextAlign.center,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceMd),
              DesignButton(label: 'Erneut versuchen', onPressed: _load),
            ],
          ),
        ),
      );
    }
    return DesignRefreshIndicator(
      onRefresh: _load,
      child: _items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(height: tokens.spaceXl),
                Center(
                  child: DesignText(
                    'Noch keine Ankündigungen.',
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                  ),
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                tokens.spaceLg,
                0,
                tokens.spaceLg,
                tokens.spaceXl * 2,
              ),
              itemCount: _items.length,
              itemBuilder: (context, index) {
                final announcement = _items[index];
                return _AnnouncementCard(
                  announcement: announcement,
                  onTap: () => _openForm(announcement: announcement),
                );
              },
            ),
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.announcement, required this.onTap});

  final Announcement announcement;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final (icon, color) = switch (announcement.severity) {
      AnnouncementSeverity.critical => (Icons.error_rounded, tokens.danger),
      AnnouncementSeverity.warning => (
        Icons.warning_amber_rounded,
        tokens.warning,
      ),
      AnnouncementSeverity.info => (Icons.campaign_rounded, tokens.primary),
    };

    return DesignCard(
      margin: EdgeInsets.only(bottom: tokens.spaceMd),
      padding: EdgeInsets.all(tokens.spaceLg),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: color),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  announcement.title,
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              AdminStatusBadge(
                label: announcement.state.label,
                color: adminAnnouncementStateColor(tokens, announcement.state),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            announcement.text,
            style: DesignTextStyle.label,
            color: tokens.textLow,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: tokens.spaceSm),
          Row(
            children: [
              Expanded(
                child: DesignText(
                  _validityText(announcement),
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              DesignText(
                announcement.notifiedAt == null
                    ? 'Benachrichtigung ausstehend'
                    : 'Zugestellt',
                style: DesignTextStyle.label,
                color: announcement.notifiedAt == null
                    ? tokens.warning
                    : tokens.success,
                linkify: false,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _validityText(Announcement announcement) {
    final parts = <String>[];
    if (announcement.validFrom != null) {
      parts.add('ab ${app_date.formatDateTime(announcement.validFrom!)}');
    }
    if (announcement.validUntil != null) {
      parts.add('bis ${app_date.formatDateTime(announcement.validUntil!)}');
    }
    return parts.isEmpty ? 'Unbegrenzt gültig' : parts.join(' · ');
  }
}
