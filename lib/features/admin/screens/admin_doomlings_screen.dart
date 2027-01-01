import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_stat_tile.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../doomlings/models/doomlings_models.dart';
import '../widgets/admin_widgets.dart';

/// Admin-Screen für das Doomlings-Kartenpaket (`/admin/doomlings`):
/// Paketstatus, ZIP-Export, ZIP-Import-Hinweis und Remote-Cache-Invalidierung.
class AdminDoomlingsScreen extends StatefulWidget {
  const AdminDoomlingsScreen({super.key});

  @override
  State<AdminDoomlingsScreen> createState() => _AdminDoomlingsScreenState();
}

class _AdminDoomlingsScreenState extends State<AdminDoomlingsScreen> {
  DoomlingsAdminPackStatus? _status;
  bool _loading = true;
  bool _busy = false;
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
      final status = await AppScope.of(context).doomlings.getAdminPackStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  Future<void> _exportZip() async {
    setState(() => _busy = true);
    try {
      final bytes = await AppScope.of(context).doomlings.exportAdminPackZip();
      if (kIsWeb) {
        if (!mounted) return;
        showDesignToast(
          context,
          'ZIP-Download im Web über das Admin-Dashboard (/api/v2/admin/doomlings) verfügbar (${(bytes.length / 1024 / 1024).toStringAsFixed(1)} MB).',
        );
      } else {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/doomlings-pack-backup.zip');
        await file.writeAsBytes(bytes, flush: true);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path)],
            subject: 'Doomlings Kartenpaket (Backup)',
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      showDesignToast(
        context,
        describeApiError(e),
        tone: DesignToastTone.danger,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invalidateCaches() async {
    final scope = AppScope.of(context);
    final stepUp = scope.adminSession.token;
    if (stepUp == null || stepUp.isEmpty) {
      showDesignToast(
        context,
        'Bitte entsperre zuerst den Admin-Bereich (E-Mail-Bestätigung).',
        tone: DesignToastTone.warning,
      );
      return;
    }

    final confirmed = await showDesignDialog<bool>(
      context: context,
      title: '👑 Client-Caches leeren',
      message:
          'Alle Beyond-Apps werden beim nächsten Öffnen von Doomlings angewiesen, ihren lokalen Karten- und Bild-Cache zu löschen und frisch vom Server zu laden.',
      confirmLabel: '👑 Caches invalidieren',
      cancelLabel: 'Abbrechen',
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final meta = await scope.doomlings.invalidateRemoteCaches(
        adminStepUpToken: stepUp,
      );
      if (!mounted) return;
      showDesignToast(
        context,
        'Client-Caches invalidiert (neue Generation: v${meta.cacheGeneration}).',
        tone: DesignToastTone.success,
      );
      unawaited(_load());
    } catch (e) {
      if (!mounted) return;
      showDesignToast(
        context,
        describeApiError(e),
        tone: DesignToastTone.danger,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final s = _status;

    return AdminScaffold(
      title: 'Doomlings-Karten',
      child: DesignRefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: tokens.spaceXl),
          children: [
            const AdminLockBanner(),
            if (_loading)
              Padding(
                padding: EdgeInsets.all(tokens.spaceXl),
                child: const Center(child: DesignSpinner()),
              )
            else if (_error != null)
              DesignCard(
                child: DesignText(
                  _error!,
                  style: DesignTextStyle.body,
                  color: tokens.danger,
                  linkify: false,
                ),
              )
            else if (s != null) ...[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                child: Row(
                  children: [
                    Expanded(
                      child: DesignStatTile(
                        label: 'Karten',
                        value: '${s.totalCards}',
                        icon: Icons.style_rounded,
                      ),
                    ),
                    SizedBox(width: tokens.spaceMd),
                    Expanded(
                      child: DesignStatTile(
                        label: 'Cache-Gen',
                        value: 'v${s.meta.cacheGeneration}',
                        icon: Icons.cached_rounded,
                        emphasis: true,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: tokens.spaceMd),
              DesignCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const DesignText(
                      'Aktives Kartenpaket',
                      style: DesignTextStyle.subtitle,
                      linkify: false,
                    ),
                    SizedBox(height: tokens.spaceSm),
                    DesignText(
                      'Edition: ${s.meta.edition} (${s.meta.label})\n'
                      'Traits: ${s.traitCount} · Ages: ${s.ageCount} · Katastrophen: ${s.catastropheCount}\n'
                      'Größe: ${(s.totalImageBytes / 1024 / 1024).toStringAsFixed(2)} MB (${s.missingImagesCount} fehlend)\n'
                      'Pack-Hash: ${s.meta.packHash.isEmpty ? '-' : s.meta.packHash.substring(0, s.meta.packHash.length.clamp(0, 16))}',
                      style: DesignTextStyle.body,
                      color: tokens.textLow,
                      linkify: false,
                    ),
                    SizedBox(height: tokens.spaceLg),
                    DesignButton(
                      label: '👑 Alle Karten als ZIP exportieren',
                      icon: Icons.download_rounded,
                      fullWidth: true,
                      loading: _busy,
                      onPressed: _busy ? null : _exportZip,
                    ),
                    SizedBox(height: tokens.spaceMd),
                    DesignButton(
                      label: '👑 Client-Caches auf allen Geräten leeren',
                      icon: Icons.delete_sweep_rounded,
                      variant: DesignButtonVariant.outlined,
                      fullWidth: true,
                      loading: _busy,
                      onPressed: _busy ? null : _invalidateCaches,
                    ),
                    SizedBox(height: tokens.spaceMd),
                    DesignText(
                      'Tipp: Zum Hochladen einer neuen ZIP-Datei (z. B. Backup oder alternative Kartendesigns) steht im Web-Admin-Dashboard (/api/v2/admin/doomlings) der direkte ZIP-Uploader bereit. Jeder Import erhöht die Cache-Generation automatisch.',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      linkify: false,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
