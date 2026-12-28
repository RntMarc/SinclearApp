import 'dart:async';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart' as app_date;
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../admin_helpers.dart';
import '../models/admin_models.dart';
import '../widgets/admin_widgets.dart';

/// Vollständige, nur lesende Admin-Sicht auf einen Nutzer.
class AdminUserDetailScreen extends StatefulWidget {
  const AdminUserDetailScreen({required this.id, super.key});

  final String id;

  @override
  State<AdminUserDetailScreen> createState() => _AdminUserDetailScreenState();
}

class _AdminUserDetailScreenState extends State<AdminUserDetailScreen> {
  AdminUserDetail? _user;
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
      final user = await AppScope.of(context).admin.userDetail(widget.id);
      if (!mounted) return;
      setState(() {
        _user = user;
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

  @override
  Widget build(BuildContext context) {
    return AdminScaffold(
      title: 'Nutzer',
      fallbackRoute: '/admin/nutzer',
      child: _buildBody(),
    );
  }

  Widget _buildBody() {
    final tokens = DesignTheme.of(context);
    if (_loading) {
      return const Center(child: DesignSpinner());
    }
    final user = _user;
    if (user == null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, color: tokens.danger),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                _error ?? 'Nutzer konnte nicht geladen werden.',
                style: DesignTextStyle.body,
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
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: tokens.spaceXl),
        children: [
          _HeaderCard(user: user),
          _SectionCard(
            title: 'Profil-Einstellungen',
            icon: Icons.tune_rounded,
            child: _PreferencesSection(user: user),
          ),
          _SectionCard(
            title: 'Social',
            icon: Icons.link_rounded,
            child: _FieldMapSection(
              values: user.social,
              emptyText: 'Keine Social-Handles hinterlegt.',
            ),
          ),
          _SectionCard(
            title: 'Kontakt',
            icon: Icons.contact_phone_rounded,
            child: _FieldMapSection(
              values: user.contact,
              emptyText: 'Keine Kontaktdaten hinterlegt.',
            ),
          ),
          _SectionCard(
            title: 'Spielaccounts',
            icon: Icons.sports_esports_rounded,
            subtitle: '${user.gameAccounts.length}',
            child: _GameAccountsSection(accounts: user.gameAccounts),
          ),
          _SectionCard(
            title: 'Tokens & Push',
            icon: Icons.vpn_key_rounded,
            child: _TokensSection(tokens: user.tokens),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: DesignText(
              'Nur lesende Ansicht. Passwort-/Token-Hashes, Tokenwerte sowie '
              'Push-Endpunkte und -Schlüssel werden von der API bewusst nicht '
              'ausgeliefert.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.user});

  final AdminUserDetail user;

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DesignAvatar(
                imageUrl: user.image,
                name: user.displayName,
                userId: user.id,
                size: 48,
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      user.displayName.isEmpty ? 'Unbekannt' : user.displayName,
                      style: DesignTextStyle.subtitle,
                      color: tokens.textHigh,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      linkify: false,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      user.email,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      linkify: false,
                    ),
                  ],
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              AdminStatusBadge(
                label: user.isAdmin ? 'Admin' : 'Nutzer',
                color: user.isAdmin ? tokens.primary : tokens.textLow,
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          const DesignDivider(),
          SizedBox(height: tokens.spaceMd),
          AdminInfoRow(label: 'Geburtstag', value: user.birthday ?? '–'),
          AdminInfoRow(label: 'Registriert', value: _format(user.createdAt)),
          AdminInfoRow(
            label: 'Zuletzt aktiv',
            value: _format(user.activity?.lastActiveAt),
          ),
          AdminInfoRow(
            label: 'Letzter Aufruf',
            value: user.activity?.lastActiveEndpoint ?? '–',
          ),
          if (user.discordId != null)
            AdminInfoRow(label: 'Discord-ID', value: user.discordId!),
        ],
      ),
    );
  }

  static String _format(DateTime? value) {
    return value == null ? '–' : app_date.formatDateTime(value);
  }
}

/// Einklappbare Gruppe; startet zugeklappt, damit die Seite übersichtlich
/// bleibt (bis zu 50 Token-Einträge pro Typ).
class _SectionCard extends StatefulWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
    this.subtitle,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final String? subtitle;

  @override
  State<_SectionCard> createState() => _SectionCardState();
}

class _SectionCardState extends State<_SectionCard> {
  bool _open = false;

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
      onTap: () => setState(() => _open = !_open),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(widget.icon, size: 20, color: tokens.primary),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  widget.title,
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  linkify: false,
                ),
              ),
              if (widget.subtitle != null) ...[
                DesignText(
                  widget.subtitle!,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  linkify: false,
                ),
                SizedBox(width: tokens.spaceXs),
              ],
              Icon(
                _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                size: 22,
                color: tokens.textLow,
              ),
            ],
          ),
          if (_open) ...[
            SizedBox(height: tokens.spaceMd),
            const DesignDivider(),
            SizedBox(height: tokens.spaceMd),
            widget.child,
          ],
        ],
      ),
    );
  }
}

class _PreferencesSection extends StatelessWidget {
  const _PreferencesSection({required this.user});

  final AdminUserDetail user;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final preferences = user.preferences;
    final visibility = preferences.visibility.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AdminInfoRow(label: 'Sprache', value: preferences.language ?? '–'),
        AdminInfoRow(label: 'Theme', value: preferences.theme ?? '–'),
        AdminInfoRow(
          label: 'Primärfarbe',
          value: preferences.primaryColor ?? '–',
        ),
        AdminInfoRow(label: 'Zeitzone', value: preferences.timezone ?? '–'),
        AdminInfoRow(
          label: 'Avatar-Sync',
          value: preferences.syncAvatarFromDiscord ? 'Discord' : 'Aus',
        ),
        AdminInfoRow(
          label: 'Onboarding',
          value: preferences.onboardingCompleted ? 'Abgeschlossen' : 'Offen',
        ),
        if (visibility.isNotEmpty) ...[
          SizedBox(height: tokens.spaceSm),
          DesignText(
            'Sichtbarkeit',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            linkify: false,
          ),
          SizedBox(height: tokens.spaceXs),
          for (final entry in visibility)
            AdminInfoRow(
              label: adminVisibilityFieldLabel(entry.key),
              value: adminVisibilityLabel(entry.value),
            ),
        ],
      ],
    );
  }
}

class _FieldMapSection extends StatelessWidget {
  const _FieldMapSection({required this.values, required this.emptyText});

  final Map<String, String?> values;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final filled = values.entries
        .where((entry) => (entry.value ?? '').trim().isNotEmpty)
        .toList();
    if (filled.isEmpty) {
      return DesignText(
        emptyText,
        style: DesignTextStyle.label,
        color: tokens.textLow,
        linkify: false,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in filled)
          AdminInfoRow(
            label: adminUserFieldLabel(entry.key),
            value: entry.value!,
          ),
      ],
    );
  }
}

class _GameAccountsSection extends StatelessWidget {
  const _GameAccountsSection({required this.accounts});

  final List<AdminGameAccount> accounts;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (accounts.isEmpty) {
      return DesignText(
        'Keine verknüpften Spielaccounts.',
        style: DesignTextStyle.label,
        color: tokens.textLow,
        linkify: false,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final account in accounts)
          Padding(
            padding: EdgeInsets.only(bottom: tokens.spaceSm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AdminInfoRow(
                  label: account.game,
                  value: account.displayName ?? account.accountId,
                ),
                if (account.lastSyncedAt != null)
                  AdminInfoRow(
                    label: 'Sync',
                    value: app_date.formatDateTime(account.lastSyncedAt!),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TokensSection extends StatelessWidget {
  const _TokensSection({required this.tokens});

  final Map<String, AdminTokenList> tokens;

  @override
  Widget build(BuildContext context) {
    final tokensTheme = DesignTheme.of(context);
    if (tokens.isEmpty) {
      return DesignText(
        'Keine Token-Metadaten vorhanden.',
        style: DesignTextStyle.label,
        color: tokensTheme.textLow,
        linkify: false,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in tokens.entries)
          Padding(
            padding: EdgeInsets.only(bottom: tokensTheme.spaceMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DesignText(
                  '${adminTokenGroupLabel(entry.key)} '
                  '(${entry.value.count})',
                  style: DesignTextStyle.label,
                  color: tokensTheme.textLow,
                  linkify: false,
                ),
                SizedBox(height: tokensTheme.spaceXs),
                if (entry.value.items.isEmpty)
                  DesignText(
                    'Keine Einträge.',
                    style: DesignTextStyle.label,
                    color: tokensTheme.textLow,
                    linkify: false,
                  )
                else
                  for (final item in entry.value.items)
                    AdminInfoRow(
                      label: _itemKind(item),
                      value: _itemDescription(item),
                    ),
              ],
            ),
          ),
      ],
    );
  }

  /// Kurze Art des Token-Eintrags (z. B. `web`, `android`, `family`).
  static String _itemKind(Map<String, dynamic> item) {
    for (final key in const ['type', 'label', 'familyId', 'id']) {
      final value = item[key];
      if (value is String && value.trim().isNotEmpty) return value;
    }
    return 'Token';
  }

  /// Zeitliche Metadaten eines Token-Eintrags.
  static String _itemDescription(Map<String, dynamic> item) {
    final parts = <String>[];
    for (final key in const [
      'createdAt',
      'lastSeenAt',
      'lastSuccessAt',
      'lastUsedAt',
      'expiresAt',
      'revokedAt',
    ]) {
      final raw = item[key];
      if (raw is! String || raw.trim().isEmpty) continue;
      try {
        parts.add(
          '${_dateLabel(key)} '
          '${app_date.formatDateTime(app_date.parseApiInstant(raw))}',
        );
      } catch (_) {
        continue;
      }
    }
    final failures = item['consecutiveFailures'];
    if (failures is num && failures > 0) {
      parts.add('$failures Fehlversuche');
    }
    final userAgent = item['userAgent'];
    if (userAgent is String && userAgent.trim().isNotEmpty) {
      parts.add(userAgent);
    }
    return parts.isEmpty ? '–' : parts.join(' · ');
  }

  static String _dateLabel(String key) {
    return switch (key) {
      'createdAt' => 'erstellt',
      'lastSeenAt' => 'gesehen',
      'lastSuccessAt' => 'erfolgreich',
      'lastUsedAt' => 'genutzt',
      'expiresAt' => 'läuft ab',
      'revokedAt' => 'widerrufen',
      _ => key,
    };
  }
}
