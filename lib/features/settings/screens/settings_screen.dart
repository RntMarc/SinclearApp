import 'dart:async';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../on_fire/widgets/on_fire_progress_card.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/models/app_update_info.dart';
import '../../../core/services/android_update_service.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/design_variant.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_color_picker.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_segmented_switch.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/primitives/design_slider.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_pulse_dot.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../update/update_dialog.dart';
import '../../user/models/user_models.dart';
import '../models/api_environment.dart';
import '../models/notification_preference.dart';
import '../models/map_app_preference.dart';
import '../models/media_quality_preference.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  UserMe? _user;
  bool _loading = true;
  String? _error;
  bool _hasLoaded = false;
  PackageInfo? _packageInfo;
  ApiEnvironment? _apiEnvironment;
  bool _checkingUpdate = false;
  bool _loadingChangelog = false;
  String? _updateError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final scope = AppScope.of(context);
      await scope.auth.getAccessToken();
      if (scope.auth.isAdmin) {
        unawaited(scope.admin.refreshWorkCountsSilently());
      }
      final user = await scope.user.getMe();
      scope.onFire.setCurrentUserId(user.base.id);
      const definedVer = String.fromEnvironment('APP_VERSION');
      const definedBuild = String.fromEnvironment('APP_BUILD_NUMBER');
      final packageInfo = definedVer.isNotEmpty && definedBuild.isNotEmpty
          ? PackageInfo(
              appName: 'sinclear_beyond',
              packageName: 'sinclear_beyond',
              version: definedVer,
              buildNumber: definedBuild,
            )
          : await PackageInfo.fromPlatform();
      final apiEnvironment = await ApiEnvironmentPreference.load();
      if (!mounted) return;
      setState(() {
        _user = user;
        _packageInfo = packageInfo;
        _apiEnvironment = apiEnvironment;
        _loading = false;
        _error = null;
      });
    } catch (e, st) {
      developer.log('Failed to load profile', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Profil konnte nicht geladen werden.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    if (_loading) {
      return DesignSurface(
        child: Center(child: DesignSpinner(color: tokens.primary)),
      );
    }

    if (_error != null || _user == null) {
      return DesignSurface(
        child: DesignRefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 48, color: tokens.danger),
                  const SizedBox(height: 8),
                  DesignText(_error ?? 'Unbekannter Fehler'),
                  const SizedBox(height: 16),
                  DesignButton(
                    label: 'Erneut versuchen',
                    variant: DesignButtonVariant.outlined,
                    onPressed: _load,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final user = _user!;

    return Scaffold(
      body: DesignSurface(
        child: DesignRefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(0, tokens.spaceSm, 0, tokens.spaceXl),
            child: Column(
              children: [
                // Profile header
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      DesignAvatar(
                        imageUrl: user.base.image,
                        name: user.base.displayName,
                        userId: user.base.id,
                        size: 64,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DesignText(
                              user.base.displayName,
                              style: DesignTextStyle.subtitle,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const DesignDivider(),

                OnFireProgressCard(
                  avatarUrl: user.base.image,
                  displayName: user.base.displayName,
                ),

                // Profile & account section
                const _SectionLabel('Profil & Konto'),
                DesignCard.list(
                  children: [
                    DesignListTile(
                      leading: const Icon(Icons.person_rounded),
                      title: 'Profil bearbeiten',
                      subtitle: 'Name, Profilbild, Geburtstag',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/einstellungen/profil'),
                    ),
                    const DesignDivider(),
                    DesignListTile(
                      leading: const Icon(Icons.alternate_email_rounded),
                      title: 'Social Media',
                      subtitle: _socialSummary(user.social),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/einstellungen/social'),
                    ),
                    DesignListTile(
                      leading: const Icon(Icons.chat_rounded),
                      title: 'Kontaktmöglichkeiten',
                      subtitle: _contactSummary(user.contact),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/einstellungen/kontakt'),
                    ),
                    const DesignDivider(),
                    DesignListTile(
                      leading: const Icon(Icons.email_rounded),
                      title: 'E-Mail ändern',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/einstellungen/email'),
                    ),
                  ],
                ),

                SizedBox(height: tokens.spaceSm),

                // Appearance section
                const _SectionLabel('Erscheinungsbild'),
                DesignCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const DesignText('Design', style: DesignTextStyle.title),
                      const SizedBox(height: 4),
                      DesignText(
                        'Wähle das Erscheinungsbild der App. Die Auswahl wird lokal '
                        'auf dem Gerät gespeichert und überlebt Ab- und Anmeldung.',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                      const SizedBox(height: 12),
                      const DesignSegmentedSwitch(),
                      if (DesignScope.variantOf(context) ==
                          DesignVariant.custom) ...<Widget>[
                        const SizedBox(height: 24),
                        const DesignText(
                          'Akzentfarbe',
                          style: DesignTextStyle.title,
                        ),
                        const SizedBox(height: 4),
                        DesignText(
                          'Wähle eine Akzentfarbe für dein Theme.',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                        const SizedBox(height: 12),
                        const _AccentColorPicker(),
                      ],
                      const SizedBox(height: 24),
                      const DesignText(
                        'Design-Modus',
                        style: DesignTextStyle.title,
                      ),
                      const SizedBox(height: 4),
                      DesignText(
                        'Dunkel, hell oder Geräteeinstellung folgen.',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                      const SizedBox(height: 12),
                      _ThemeModeSelector(),
                      const SizedBox(height: 24),
                      const DesignText(
                        'Grain-Effekt',
                        style: DesignTextStyle.title,
                      ),
                      const SizedBox(height: 4),
                      DesignText(
                        'Stärke der feinen Textur im Hintergrund.',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                      const SizedBox(height: 12),
                      _GrainSlider(),
                    ],
                  ),
                ),

                SizedBox(height: tokens.spaceSm),

                // Preferences section
                const _SectionLabel('Präferenzen'),
                DesignCard.list(
                  children: [
                    DesignListTile(
                      leading: const Icon(Icons.notifications_rounded),
                      title: 'Benachrichtigungen',
                      subtitle:
                          'Methode und Typen verwalten — Aktiv: '
                          '${AppScope.of(context).notificationMethod.value.label}',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () =>
                          context.push('/einstellungen/benachrichtigungen'),
                    ),
                    DesignListTile(
                      leading: const Icon(Icons.directions_car_rounded),
                      title: 'Kennzeichensammler',
                      subtitle:
                          'Anzeige, Benachrichtigungen, GPS & Standardansichten',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () =>
                          context.push('/einstellungen/kennzeichensammler'),
                    ),
                    ListenableBuilder(
                      listenable: AppScope.of(context).mapApp,
                      builder: (context, _) {
                        final current = AppScope.of(context).mapApp.value;
                        return DesignListTile(
                          leading: const Icon(Icons.map_rounded),
                          title: 'Karten-App',
                          subtitle: current.label,
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.push('/einstellungen/karte'),
                        );
                      },
                    ),
                    ListenableBuilder(
                      listenable: AppScope.of(context).mediaQuality,
                      builder: (context, _) {
                        final current = AppScope.of(context).mediaQuality.value;
                        return DesignListTile(
                          leading: const Icon(Icons.data_saver_on_rounded),
                          title: 'Bildqualität',
                          subtitle: current.label,
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.push('/einstellungen/daten'),
                        );
                      },
                    ),
                    DesignListTile(
                      leading: const Icon(Icons.public_rounded),
                      title: 'Zeitzone',
                      subtitle: AppScope.of(context).timeZones.effective,
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/einstellungen/zeitzone'),
                    ),
                    DesignListTile(
                      leading: const Icon(Icons.location_on_rounded),
                      title: 'Standort teilen',
                      subtitle: 'Sessions für Standort-Teilen verwalten',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/einstellungen/standort'),
                    ),
                  ],
                ),

                SizedBox(height: tokens.spaceSm),

                // Linked accounts section
                const _SectionLabel('Verknüpfte Konten'),
                DesignCard.list(
                  children: [
                    DesignListTile(
                      leading: const Icon(Icons.sports_esports_rounded),
                      title: 'Spiele',
                      subtitle: 'Spiele-Accounts und Minecraft-Einstellungen',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/einstellungen/spiele'),
                    ),
                    DesignListTile(
                      leading: const Icon(Icons.headset_mic_rounded),
                      title: 'Discord-Verknüpfung',
                      subtitle: user.base.discordId != null
                          ? 'Verbunden (${user.base.discordId})'
                          : 'Nicht verbunden',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/einstellungen/discord'),
                    ),
                  ],
                ),

                SizedBox(height: tokens.spaceSm),

                // Integrations & tokens section
                const _SectionLabel('Integrationen & Tokens'),
                DesignCard.list(
                  children: [
                    DesignListTile(
                      leading: const Icon(Icons.calendar_month_rounded),
                      title: 'Kalender-Anbindung',
                      subtitle: 'CalDAV- und CardDAV-Synchronisation',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/einstellungen/dav'),
                    ),
                    DesignListTile(
                      leading: const Icon(Icons.smart_toy_rounded),
                      title: 'Künstliche Dummheit (MCP)',
                      subtitle: 'Keys und Endpunkt für den MCP-Server',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/einstellungen/mcp'),
                    ),
                    DesignListTile(
                      leading: const Icon(Icons.access_time_rounded),
                      title: 'LaMetric Time',
                      subtitle: 'Ungelesene Benachrichtigungen auf der Uhr',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/einstellungen/lametric'),
                    ),
                  ],
                ),

                SizedBox(height: tokens.spaceSm),

                // Support section
                const _SectionLabel('Support'),
                DesignCard.list(
                  children: [
                    DesignListTile(
                      leading: const Icon(Icons.feedback_rounded),
                      title: 'Feedback',
                      subtitle: 'Ideen, Wünsche und Fehler melden',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/feedback'),
                    ),
                    DesignListTile(
                      leading: const Icon(Icons.flag_rounded),
                      title: 'Mod-Anfragen',
                      subtitle: 'Eigene Meldungen und deren Status',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/mod-anfragen'),
                    ),
                    if (AppScope.of(context).auth.isAdmin)
                      DesignListTile(
                        leading: const Icon(Icons.admin_panel_settings_rounded),
                        title: 'Admin',
                        subtitle: 'Moderation und Einreichungen',
                        trailing: ListenableBuilder(
                          listenable: AppScope.of(context).admin.workCounts,
                          builder: (context, _) {
                            final counts = AppScope.of(
                              context,
                            ).admin.workCounts.value;
                            final hasWork = counts?.hasOpenWork ?? false;
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (hasWork) ...[
                                  const DesignPulseDot(),
                                  SizedBox(width: tokens.spaceSm),
                                ],
                                const Icon(Icons.chevron_right_rounded),
                              ],
                            );
                          },
                        ),
                        onTap: () => context.push('/admin'),
                      ),
                  ],
                ),

                SizedBox(height: tokens.spaceSm),

                // App section
                const _SectionLabel('App'),
                DesignCard.list(
                  children: [
                    DesignListTile(
                      leading: const Icon(Icons.info_outline_rounded),
                      title: 'Version',
                      subtitle: _packageInfo != null
                          ? '${_packageInfo!.version} (${_packageInfo!.buildNumber})'
                          : 'Wird geladen...',
                      trailing: _loadingChangelog
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: DesignSpinner(
                                strokeWidth: 2,
                                color: tokens.primary,
                              ),
                            )
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: _loadingChangelog ? null : _showChangelogHistory,
                    ),
                    if (apiEnvironmentSwitchEnabled)
                      DesignListTile(
                        leading: const Icon(Icons.dns_rounded),
                        title: 'API-Instanz',
                        subtitle: _apiEnvironment?.label ?? 'Wird geladen...',
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _apiEnvironment == null
                            ? null
                            : _selectApiEnvironment,
                      ),
                    if (!kIsWeb && kReleaseMode)
                      DesignListTile(
                        leading: Icon(
                          Icons.system_update_rounded,
                          color: _checkingUpdate
                              ? tokens.textLow
                              : tokens.primary,
                        ),
                        title: 'Update prüfen',
                        subtitle: _updateError != null
                            ? _updateError!
                            : _checkingUpdate
                            ? 'Wird geprüft...'
                            : 'Auf neuere Version prüfen',
                        trailing: _checkingUpdate
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: DesignSpinner(
                                  strokeWidth: 2,
                                  color: tokens.primary,
                                ),
                              )
                            : const Icon(Icons.chevron_right_rounded),
                        onTap: _checkingUpdate ? null : _checkForUpdateManually,
                      ),
                  ],
                ),

                const SizedBox(height: 16),
                const DesignDivider(),

                // Logout
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: DesignButton(
                    label: 'Abmelden',
                    variant: DesignButtonVariant.outlined,
                    icon: Icons.logout_rounded,
                    fullWidth: true,
                    onPressed: _confirmLogout,
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _socialSummary(UserSocialInfo s) {
    final handles = [
      s.unsplashHandle,
      s.instagramHandle,
      s.mastodonUser != null ? 'Mastodon' : null,
      s.pixelfedUser != null ? 'Pixelfed' : null,
      s.blueskyHandle,
      s.youtubeHandle,
      s.twitchHandle,
    ].where((e) => e != null).toList();
    if (handles.isEmpty) return 'Keine Angaben';
    return '${handles.length} Plattform${handles.length == 1 ? '' : 'en'} hinterlegt';
  }

  String _contactSummary(UserContactInfo c) {
    final count = [
      c.discordHandle,
      c.fluxerHandle,
      c.signalNumber,
      c.whatsappNumber,
      c.matrixUser,
    ].where((e) => e != null).length;
    if (count == 0) return 'Keine Angaben';
    return '$count Kontakt${count == 1 ? '' : 'e'} hinterlegt';
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDesignSheet<bool>(
      context: context,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const DesignText('Abmelden', style: DesignTextStyle.title),
            const SizedBox(height: 8),
            const DesignText(
              'Möchtest du dich wirklich abmelden?',
              style: DesignTextStyle.body,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: DesignButton(
                    label: 'Abbrechen',
                    variant: DesignButtonVariant.text,
                    onPressed: () => Navigator.pop(context, false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DesignButton(
                    label: 'Abmelden',
                    onPressed: () => Navigator.pop(context, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      if (!mounted) return;
      final scope = AppScope.of(context);
      scope.notification.stopPolling();
      scope.notification.clear();
      try {
        await scope.foregroundPolling.reset();
      } catch (e) {
        developer.log(
          'Foreground polling reset failed: $e',
          name: 'settings.logout',
        );
      }
      try {
        await scope.davSync.disable();
      } catch (e) {
        developer.log(
          'Native DAV sync disable failed: $e',
          name: 'settings.logout',
        );
      }
      try {
        final token = await scope.auth.getAccessToken();
        if (kIsWeb) {
          await scope.webPush.unsubscribe(token: token);
        } else if (scope.notificationMethod.value ==
            NotificationMethod.unifiedPush) {
          await scope.unifiedPush.unregister(token: token);
        } else if (scope.notificationMethod.value == NotificationMethod.fcm) {
          await scope.fcmPush?.unregister(token: token);
        }
      } catch (e) {
        developer.log('Push unregister failed: $e', name: 'settings.logout');
      }
      await scope.auth.logout();
      if (!mounted) return;
      context.go('/');
    }
  }

  Future<void> _selectApiEnvironment() async {
    final current = _apiEnvironment ?? ApiEnvironment.release;
    final selected = await showDesignSheet<ApiEnvironment>(
      context: context,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const DesignText('API-Instanz', style: DesignTextStyle.title),
            const SizedBox(height: 8),
            const DesignText(
              'Wähle, welche API die App im Debug-Build anspricht. '
              'Die Änderung wird nach einem Neustart aktiv.',
              style: DesignTextStyle.body,
            ),
            const SizedBox(height: 16),
            for (final environment in ApiEnvironment.values)
              DesignListTile(
                leading: Icon(
                  current == environment
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                ),
                title: environment.label,
                subtitle: environment.description,
                onTap: () => Navigator.pop(context, environment),
              ),
          ],
        ),
      ),
    );
    if (selected == null || selected == current || !mounted) return;
    await ApiEnvironmentPreference.save(selected);
    if (!mounted) return;
    setState(() => _apiEnvironment = selected);
    showDesignToast(
      context,
      'API-Instanz geändert – bitte App neu starten, damit sie aktiv wird.',
    );
  }

  Future<void> _checkForUpdateManually() async {
    final androidUpdate = AppScope.of(context).androidUpdate;
    developer.log(
      'Settings: manual update check — isSupported=${androidUpdate.isSupported}',
    );
    if (!androidUpdate.isSupported) return;

    setState(() {
      _checkingUpdate = true;
      _updateError = null;
    });

    try {
      final updateInfo = await androidUpdate.checkForUpdate();
      developer.log('Settings: updateInfo=$updateInfo, mounted=$mounted');
      if (!mounted) return;

      if (updateInfo == null) {
        setState(() {
          _checkingUpdate = false;
          _updateError = 'Kein Update verfügbar.';
        });
        return;
      }

      setState(() => _checkingUpdate = false);
      await UpdateDialog.show(
        // ignore: use_build_context_synchronously
        context,
        updateInfo: updateInfo,
        onDownload: (dialog) =>
            _downloadAndInstall(dialog, androidUpdate, updateInfo),
      );
    } catch (e) {
      developer.log('Settings: update check error: $e');
      if (!mounted) return;
      final message = e.toString().contains('SocketException')
          ? 'Keine Internetverbindung.'
          : e.toString().contains('TimeoutException')
          ? 'Zeitüberschreitung – Server antwortet nicht.'
          : 'Update-Prüfung fehlgeschlagen: $e';
      setState(() {
        _checkingUpdate = false;
        _updateError = message;
      });
    }
  }

  Future<void> _showChangelogHistory() async {
    final changelog = AppScope.of(context).changelog;
    if (changelog == null) return;
    setState(() => _loadingChangelog = true);
    try {
      final entries = await changelog.fetchChangelogs();
      if (!mounted) return;
      setState(() => _loadingChangelog = false);
      await ChangelogSheet.show(context, entries: entries);
    } catch (e) {
      developer.log('Settings: changelog load failed: $e');
      if (!mounted) return;
      setState(() => _loadingChangelog = false);
      showDesignToast(
        context,
        'Changelog konnte nicht geladen werden.',
        tone: DesignToastTone.danger,
      );
    }
  }

  Future<void> _downloadAndInstall(
    UpdateDialogState dialog,
    AndroidUpdateService service,
    AppUpdateInfo info,
  ) async {
    developer.log('Settings: _downloadAndInstall started');
    try {
      final filePath = await service.downloadApk(
        info.downloadUrl,
        onProgress: (p) => dialog.setProgress(p),
      );
      developer.log('Settings: download done, filePath=$filePath');
      if (!mounted) {
        developer.log('Settings: unmounted before pop, aborting');
        return;
      }
      // ignore: use_build_context_synchronously
      Navigator.pop(context, true);
      await Future<void>.delayed(Duration.zero);
      developer.log('Settings: calling installApk…');
      await service.installApk(filePath);
      developer.log('Settings: installApk returned');
    } catch (e) {
      developer.log('Settings: install error: $e');
      dialog.setError('Download fehlgeschlagen: $e');
    }
  }
}

/// Section heading with consistent token spacing above the following card.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceMd,
        tokens.spaceLg,
        tokens.spaceXs,
      ),
      child: SizedBox(
        width: double.infinity,
        child: DesignText(
          title,
          style: DesignTextStyle.label,
          color: tokens.primary,
        ),
      ),
    );
  }
}

/// Three-way segmented selector for the theme mode (dark / light / sync).
class _ThemeModeSelector extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final active = DesignScope.themeModeOf(context);
    final notifier = DesignScope.themeModeNotifierOf(context);

    const modes = <(ThemeMode, String)>[
      (ThemeMode.dark, 'Dunkel'),
      (ThemeMode.light, 'Hell'),
      (ThemeMode.system, 'Sync'),
    ];
    final activeIndex = modes
        .indexWhere((e) => e.$1 == active)
        .clamp(0, modes.length - 1);

    return DesignTabBar(
      padding: EdgeInsets.zero,
      index: activeIndex,
      onChanged: (i) => notifier.value = modes[i].$1,
      items: modes.map((e) => DesignTabBarItem(label: e.$2)).toList(),
    );
  }
}

/// Slider controlling the grain overlay intensity (0 = off, 1 = max).
class _GrainSlider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final notifier = DesignScope.grainNotifierOf(context);
    final grainOpacity = DesignScope.grainOpacityOf(context);

    return DesignSlider(
      label: 'Körnung (Grain)',
      value: grainOpacity,
      min: 0,
      max: 1,
      valueText: grainOpacity > 0 ? '${(grainOpacity * 100).round()}%' : 'Aus',
      onChanged: (v) => notifier.value = v,
    );
  }
}

/// Grid of preset accent colors for the custom theme.
class _AccentColorPicker extends StatelessWidget {
  const _AccentColorPicker();

  static const _presetColors = <Color>[
    DesignTokens.defaultCustomAccent, // Blue
    Color(0xFFE53935), // Red
    Color(0xFF43A047), // Green
    Color(0xFF8E24AA), // Purple
    Color(0xFFF57C00), // Orange
    Color(0xFFD81B60), // Pink
    Color(0xFF00897B), // Teal
    Color(0xFF3949AB), // Indigo
    Color(0xFFFFB300), // Amber
    Color(0xFF00ACC1), // Cyan
    Color(0xFF7CB342), // Light Green
    Color(0xFF5C6BC0), // Indigo (lighter)
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final notifier = DesignScope.customAccentNotifierOf(context);
    final current = DesignScope.customAccentOf(context);

    return Wrap(
      spacing: tokens.spaceSm,
      runSpacing: tokens.spaceSm,
      children: <Widget>[
        ..._presetColors.map((color) {
          final isSelected = color.toARGB32() == current.toARGB32();
          final checkColor = DesignTokens.contrastForeground(color);
          return PressScale(
            onTap: () => notifier.value = color,
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            semanticLabel: 'Akzentfarbe auswählen',
            semanticSelected: isSelected,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: isSelected
                        ? Border.all(color: tokens.textHigh, width: 2.5)
                        : null,
                    boxShadow: isSelected
                        ? <BoxShadow>[
                            BoxShadow(
                              color: color.withValues(alpha: 0.5),
                              blurRadius: 8,
                            ),
                          ]
                        : null,
                  ),
                  child: isSelected
                      ? Icon(Icons.check, color: checkColor, size: 18)
                      : null,
                ),
              ),
            ),
          );
        }),
        const _CustomPickerTile(),
      ],
    );
  }
}

/// Tile that opens the configurable HSL color picker.
class _CustomPickerTile extends StatelessWidget {
  const _CustomPickerTile();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final notifier = DesignScope.customAccentNotifierOf(context);

    return PressScale(
      onTap: () => showDesignSheet<void>(
        context: context,
        child: _CustomColorSheet(notifier: notifier),
      ),
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      semanticLabel: 'Eigene Farbe wählen',
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: DesignColorPicker.hueGradient,
              border: Border.all(
                color: tokens.textLow.withValues(alpha: 0.4),
                width: 1.5,
              ),
            ),
            child: Icon(
              Icons.add_rounded,
              color: tokens.mediaForeground,
              size: 20,
              shadows: <Shadow>[
                Shadow(color: tokens.mediaScrim, blurRadius: 3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom-sheet content hosting the HSL color picker.
class _CustomColorSheet extends StatelessWidget {
  const _CustomColorSheet({required this.notifier});

  final ValueNotifier<Color> notifier;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const DesignText('Eigene Farbe', style: DesignTextStyle.subtitle),
        SizedBox(height: tokens.spaceXs),
        DesignText(
          'Stelle den Farbton, die Sättigung und die Helligkeit ein.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceLg),
        DesignColorPicker(
          initialColor: notifier.value,
          onChanged: (color) => notifier.value = color,
        ),
      ],
    );
  }
}
