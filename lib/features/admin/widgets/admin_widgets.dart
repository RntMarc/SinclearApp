import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../moderation/models/moderation_models.dart';
import '../admin_helpers.dart';

/// Bereiche der Admin-Shell.
enum AdminSection { moderation, submissions }

/// Ein Statusfilter mit Zähler.
class AdminFilterOption {
  const AdminFilterOption({
    required this.value,
    required this.label,
    required this.count,
  });

  /// API-Wert; leer bedeutet „Alle“.
  final String value;
  final String label;
  final int count;
}

/// Gemeinsames Gerüst des Admin-Bereichs: eigener Hintergrund, Kopfzeile und
/// optionaler Zurück-Weg. Liegt außerhalb der Haupt-Shell.
class AdminScaffold extends StatelessWidget {
  const AdminScaffold({
    required this.title,
    required this.child,
    this.fallbackRoute = '/admin',
    super.key,
  });

  final String title;
  final Widget child;
  final String fallbackRoute;

  @override
  Widget build(BuildContext context) {
    // Eigener Scaffold: Der Admin-Bereich liegt außerhalb der MainShell und
    // braucht dennoch einen Scaffold für SnackBars.
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: DesignSurface(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                children: [
                  DesignSubpageHeader(
                    title: title,
                    leading: DesignIconButton(
                      icon: Icons.arrow_back_rounded,
                      onPressed: () => _back(context),
                    ),
                  ),
                  Expanded(child: child),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(fallbackRoute);
    }
  }
}

/// Modul-Tab-Leiste innerhalb des Admin-Bereichs.
class AdminNavBar extends StatelessWidget {
  const AdminNavBar({required this.section, super.key});

  final AdminSection section;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignTabBar(
      items: const [
        DesignTabBarItem(icon: Icons.flag_rounded, label: 'Moderation'),
        DesignTabBarItem(
          icon: Icons.add_location_alt_rounded,
          label: 'Einreichungen',
        ),
      ],
      index: section.index,
      onChanged: (index) {
        if (index == section.index) return;
        context.go(
          index == AdminSection.moderation.index
              ? '/admin/meldungen'
              : '/admin/einreichungen',
        );
      },
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
    );
  }
}

/// Horizontal scrollbare Statusfilter.
class AdminFilterChips extends StatelessWidget {
  const AdminFilterChips({
    required this.options,
    required this.selected,
    required this.onChanged,
    this.showCount = true,
    super.key,
  });

  final List<AdminFilterOption> options;
  final String selected;
  final ValueChanged<String> onChanged;

  /// Zähler hinter dem Label ausblenden (z. B. wenn die API keine Counts
  /// liefert).
  final bool showCount;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
      child: Row(
        children: [
          for (final option in options)
            Padding(
              padding: EdgeInsets.only(right: tokens.spaceSm),
              child: DesignChip(
                label: showCount
                    ? '${option.label} (${option.count})'
                    : option.label,
                selected: option.value == selected,
                onTap: () => onChanged(option.value),
              ),
            ),
        ],
      ),
    );
  }
}

/// Status-Pille in der Akzentfarbe des jeweiligen Status.
class AdminStatusBadge extends StatelessWidget {
  const AdminStatusBadge({required this.label, required this.color, super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceSm, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(tokens.radiusPill),
      ),
      child: DesignText(
        label,
        style: DesignTextStyle.label,
        color: color,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        linkify: false,
      ),
    );
  }
}

/// Ein beschrifteter Wert in Detailansichten.
class AdminInfoRow extends StatelessWidget {
  const AdminInfoRow({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spaceXs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: DesignText(
              label,
              style: DesignTextStyle.label,
              color: tokens.textLow,
              linkify: false,
            ),
          ),
          Expanded(
            child: DesignText(
              value,
              style: DesignTextStyle.body,
              color: tokens.textHigh,
              linkify: false,
            ),
          ),
        ],
      ),
    );
  }
}

/// Akzentfarbe eines Moderations-Status.
Color adminModerationStatusColor(
  DesignTokens tokens,
  ModerationRequestStatus status,
) {
  return switch (status) {
    ModerationRequestStatus.unread => tokens.accentA,
    ModerationRequestStatus.read => tokens.textLow,
    ModerationRequestStatus.inWork => tokens.warning,
    ModerationRequestStatus.externalContact => tokens.primary,
    ModerationRequestStatus.publicDecision => tokens.primary,
    ModerationRequestStatus.accepted => tokens.success,
    ModerationRequestStatus.denied => tokens.danger,
    ModerationRequestStatus.postponed => tokens.textLow,
  };
}

/// Akzentfarbe eines Einreichungs-Status.
Color adminSubmissionStatusColor(DesignTokens tokens, String status) {
  return switch (status) {
    'pending' => tokens.warning,
    'approved' => tokens.primary,
    'rejected' => tokens.danger,
    'transferred' => tokens.success,
    _ => tokens.textLow,
  };
}

/// Eine Spalte der Desktop-Tabelle.
class AdminTableColumn {
  const AdminTableColumn(this.label, {this.flex = 1});

  final String label;
  final int flex;
}

/// Kompakte Tabelle für breite Bildschirme. Auf dem Handy nutzen die Screens
/// stattdessen Karten.
class AdminTable extends StatelessWidget {
  const AdminTable({
    required this.columns,
    required this.rows,
    this.onRowTap,
    super.key,
  });

  final List<AdminTableColumn> columns;
  final List<List<Widget>> rows;
  final ValueChanged<int>? onRowTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        children: [
          Row(
            children: [
              for (final column in columns)
                Expanded(
                  flex: column.flex,
                  child: Padding(
                    padding: EdgeInsets.only(right: tokens.spaceSm),
                    child: DesignText(
                      column.label,
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      linkify: false,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          const DesignDivider(),
          for (var i = 0; i < rows.length; i++) ...[
            PressScale(
              onTap: onRowTap == null ? null : () => onRowTap!(i),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                child: Row(
                  children: [
                    for (var c = 0; c < columns.length; c++)
                      Expanded(
                        flex: columns[c].flex,
                        child: Padding(
                          padding: EdgeInsets.only(right: tokens.spaceSm),
                          child: c < rows[i].length
                              ? rows[i][c]
                              : const SizedBox.shrink(),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (i < rows.length - 1) const DesignDivider(),
          ],
        ],
      ),
    );
  }
}

/// Sperr-Banner im Hub: zeigt Zustand und bietet Entsperren/Sperren an.
class AdminLockBanner extends StatelessWidget {
  const AdminLockBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final session = AppScope.of(context).adminSession;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final unlocked = session.isUnlocked;
        final expiresAt = session.expiresAt;
        return DesignCard(
          margin: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            0,
            tokens.spaceLg,
            tokens.spaceMd,
          ),
          padding: EdgeInsets.all(tokens.spaceMd),
          child: Row(
            children: [
              Icon(
                unlocked ? Icons.lock_open_rounded : Icons.lock_rounded,
                size: 20,
                color: unlocked ? tokens.success : tokens.warning,
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DesignText(
                      unlocked
                          ? 'Admin-Modus entsperrt'
                          : 'Admin-Modus gesperrt',
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                      linkify: false,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      unlocked && expiresAt != null
                          ? 'Schreibaktionen bis '
                                '${DateFormat('HH:mm').format(expiresAt.toLocal())} '
                                'Uhr möglich.'
                          : 'Schreibaktionen erfordern einen E-Mail-Code.',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              if (unlocked)
                DesignButton(
                  variant: DesignButtonVariant.text,
                  label: 'Sperren',
                  onPressed: session.lock,
                )
              else
                DesignButton(
                  label: 'Entsperren',
                  icon: Icons.lock_open_rounded,
                  onPressed: () => showAdminUnlockSheet(context),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Öffnet das Entsperr-Sheet und liefert den Step-up-Token bei Erfolg.
Future<String?> showAdminUnlockSheet(BuildContext context) {
  return showDesignSheet<String>(
    context: context,
    child: const AdminUnlockSheet(),
  );
}

/// Führt eine Schreibaktion aus und entsperrt bei Bedarf per E-Mail-OTP.
///
/// Bei `admin_step_up_required` wird die Session verworfen, das Sheet erneut
/// geöffnet und die Aktion genau einmal wiederholt. Formularinhalte bleiben
/// erhalten, weil die Screens nur den Aufruf wiederholen.
Future<T?> runAdminWrite<T>(
  BuildContext context,
  Future<T> Function(String stepUpToken) action,
) async {
  final session = AppScope.of(context).adminSession;
  var token = session.token;
  if (token == null) {
    token = await showAdminUnlockSheet(context);
    if (token == null) return null;
  }
  try {
    return await action(token);
  } on ApiException catch (error) {
    if (error.errorCode != 'admin_step_up_required') rethrow;
    session.lock();
    if (!context.mounted) return null;
    final retryToken = await showAdminUnlockSheet(context);
    if (retryToken == null) return null;
    return action(retryToken);
  }
}

/// Öffnet die Löschbestätigung für das gemeldete Objekt einer
/// Moderations-Anfrage.
///
/// Rückgabe: optionaler Admin-Kommentar (leerer String erlaubt) oder `null`,
/// wenn abgebrochen wurde.
Future<String?> showAdminModerationDeleteSheet(
  BuildContext context, {
  required String label,
}) {
  return showDesignSheet<String>(
    context: context,
    child: _AdminModerationDeleteSheet(label: label),
  );
}

class _AdminModerationDeleteSheet extends StatefulWidget {
  const _AdminModerationDeleteSheet({required this.label});

  final String label;

  @override
  State<_AdminModerationDeleteSheet> createState() =>
      _AdminModerationDeleteSheetState();
}

class _AdminModerationDeleteSheetState
    extends State<_AdminModerationDeleteSheet> {
  final _commentController = TextEditingController();

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesignText(
            '${widget.label} löschen',
            style: DesignTextStyle.title,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceSm),
          DesignText(
            'Das Objekt wird endgültig gelöscht (protokolliert im Audit-Log) '
            'und die Anfrage anschließend auf „Akzeptiert" gesetzt.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignTextField(
            hint: 'Antwort an den Nutzer (optional)',
            controller: _commentController,
            maxLines: 3,
          ),
          SizedBox(height: tokens.spaceLg),
          Row(
            children: [
              Expanded(
                child: DesignButton(
                  variant: DesignButtonVariant.outlined,
                  label: 'Abbrechen',
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: DesignButton(
                  icon: Icons.delete_rounded,
                  label: 'Löschen',
                  onPressed: () =>
                      Navigator.pop(context, _commentController.text.trim()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Sheet für die erneute Admin-Bestätigung per E-Mail-Code.
class AdminUnlockSheet extends StatefulWidget {
  const AdminUnlockSheet({super.key});

  @override
  State<AdminUnlockSheet> createState() => _AdminUnlockSheetState();
}

class _AdminUnlockSheetState extends State<AdminUnlockSheet> {
  final _codeController = TextEditingController();
  Timer? _cooldownTimer;
  int _cooldown = 0;
  bool _codeRequested = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    final session = AppScope.of(context).adminSession;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await session.requestOtp();
      if (!mounted) return;
      setState(() {
        _codeRequested = true;
        _busy = false;
      });
      _startCooldown();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = adminErrorMessage(error);
      });
    }
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldown = 60);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _cooldown--;
        if (_cooldown <= 0) timer.cancel();
      });
    });
  }

  Future<void> _verify() async {
    final code = _codeController.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Bitte einen 6-stelligen Code eingeben.');
      return;
    }
    final session = AppScope.of(context).adminSession;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await session.verifyOtp(code);
      if (!mounted) return;
      Navigator.pop(context, session.token);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = adminErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final email = AppScope.of(context).adminSession.email;
    final hasEmail = email != null && email.trim().isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignText(
          'Admin-Modus entsperren',
          style: DesignTextStyle.title,
          color: tokens.textHigh,
        ),
        SizedBox(height: tokens.spaceSm),
        DesignText(
          hasEmail
              ? 'Für Schreibaktionen ist eine erneute Bestätigung nötig. '
                    'Der Code geht an $email.'
              : 'Für dieses Konto ist keine E-Mail-Adresse hinterlegt. '
                    'Schreibaktionen sind daher nicht möglich.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceLg),
        if (!_codeRequested)
          DesignButton(
            label: 'Code senden',
            icon: Icons.mail_rounded,
            loading: _busy,
            onPressed: !hasEmail || _busy ? null : _requestCode,
          )
        else ...[
          DesignTextField(
            hint: '6-stelliger Code',
            controller: _codeController,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 6,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignButton(
            label: 'Bestätigen',
            icon: Icons.lock_open_rounded,
            loading: _busy,
            onPressed: _busy ? null : _verify,
          ),
          SizedBox(height: tokens.spaceSm),
          DesignButton(
            variant: DesignButtonVariant.text,
            label: _cooldown > 0
                ? 'Neuen Code in ${_cooldown}s'
                : 'Neuen Code senden',
            onPressed: _cooldown > 0 || _busy ? null : _requestCode,
          ),
        ],
        if (_error != null) ...[
          SizedBox(height: tokens.spaceMd),
          Row(
            children: [
              Icon(Icons.error_outline_rounded, size: 18, color: tokens.danger),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  _error!,
                  style: DesignTextStyle.label,
                  color: tokens.danger,
                  linkify: false,
                ),
              ),
            ],
          ),
        ],
        SizedBox(height: tokens.spaceMd),
        DesignText(
          'Der Code ist 10 Minuten gültig. Der Admin-Modus bleibt danach '
          '20 Minuten entsperrt.',
          style: DesignTextStyle.label,
          color: tokens.textLow,
        ),
      ],
    );
  }
}
