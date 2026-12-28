import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_switch.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../on_fire/models/on_fire_models.dart';
import '../admin_helpers.dart';
import '../widgets/admin_widgets.dart';

/// Admin screen for managing global On Fire settings, level 1–10 thresholds
/// (with live preview), interaction rules, and currently active users.
class AdminOnFireScreen extends StatefulWidget {
  const AdminOnFireScreen({super.key});

  @override
  State<AdminOnFireScreen> createState() => _AdminOnFireScreenState();
}

class _AdminOnFireScreenState extends State<AdminOnFireScreen> {
  bool _loaded = false;
  bool _loading = true;
  bool _savingConfig = false;
  String? _error;

  bool _enabled = true;
  String _minActiveMode = 'end_of_next_day';
  int _previewLevel = 5;
  final _timezoneController = TextEditingController();
  final _retentionController = TextEditingController();
  final List<TextEditingController> _thresholdControllers = List.generate(
    10,
    (_) => TextEditingController(),
  );

  List<OnFireRule> _rules = const [];
  List<OnFireActiveUser> _activeUsers = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _timezoneController.dispose();
    _retentionController.dispose();
    for (final c in _thresholdControllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final overview = await AppScope.of(context).admin.onFireOverview();
      if (!mounted) return;
      _applyConfig(overview.config);
      setState(() {
        _rules = overview.rules;
        _activeUsers = overview.activeUsers;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = adminErrorMessage(error);
        _loading = false;
      });
    }
  }

  void _applyConfig(OnFireConfig config) {
    _enabled = config.enabled;
    _minActiveMode = config.minActiveMode;
    _timezoneController.text = config.defaultTimezone;
    _retentionController.text = '${config.eventRetentionDays}';
    for (var i = 0; i < 10; i++) {
      _thresholdControllers[i].text = i < config.levelThresholds.length
          ? '${config.levelThresholds[i]}'
          : '${(i + 1) * 10}';
    }
  }

  Future<void> _saveConfig() async {
    final thresholds = <int>[];
    for (final c in _thresholdControllers) {
      final parsed = int.tryParse(c.text.trim());
      if (parsed == null || parsed <= 0) {
        showDesignToast(
          context,
          'Alle 10 Stufenschwellen müssen positive Zahlen sein.',
          tone: DesignToastTone.danger,
        );
        return;
      }
      if (thresholds.isNotEmpty && parsed <= thresholds.last) {
        showDesignToast(
          context,
          'Stufenschwellen müssen streng aufsteigend sein.',
          tone: DesignToastTone.danger,
        );
        return;
      }
      thresholds.add(parsed);
    }

    final retention = int.tryParse(_retentionController.text.trim()) ?? 30;
    final config = OnFireConfig(
      enabled: _enabled,
      minActiveMode: _minActiveMode,
      defaultTimezone: _timezoneController.text.trim().isEmpty
          ? 'Europe/Berlin'
          : _timezoneController.text.trim(),
      eventRetentionDays: retention.clamp(1, 365),
      levelThresholds: thresholds,
    );

    setState(() => _savingConfig = true);
    try {
      final saved = await runAdminWrite<OnFireConfig>(
        context,
        (token) => AppScope.of(
          context,
        ).admin.updateOnFireConfig(config, stepUpToken: token),
      );
      if (!mounted || saved == null) return;
      _applyConfig(saved);
      showDesignToast(
        context,
        'On-Fire-Einstellungen gespeichert',
        tone: DesignToastTone.success,
      );
    } catch (error) {
      if (!mounted) return;
      showDesignToast(
        context,
        adminErrorMessage(error),
        tone: DesignToastTone.danger,
      );
    } finally {
      if (mounted) {
        setState(() => _savingConfig = false);
      }
    }
  }

  Future<void> _saveRule(OnFireRule updated) async {
    try {
      final saved = await runAdminWrite<OnFireRule>(
        context,
        (token) => AppScope.of(
          context,
        ).admin.updateOnFireRule(updated, stepUpToken: token),
      );
      if (!mounted || saved == null) return;
      setState(() {
        _rules = _rules
            .map((r) => r.actionKey == saved.actionKey ? saved : r)
            .toList();
      });
      showDesignToast(
        context,
        'Regel gespeichert: ${saved.label}',
        tone: DesignToastTone.success,
      );
    } catch (error) {
      if (!mounted) return;
      showDesignToast(
        context,
        adminErrorMessage(error),
        tone: DesignToastTone.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return AdminScaffold(
      title: 'On Fire',
      fallbackRoute: '/admin',
      child: _loading
          ? Center(child: DesignSpinner(color: tokens.primary))
          : DesignRefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: tokens.spaceXl),
                children: [
                  const AdminLockBanner(),
                  if (_error != null)
                    DesignCard(
                      margin: EdgeInsets.fromLTRB(
                        tokens.spaceLg,
                        0,
                        tokens.spaceLg,
                        tokens.spaceMd,
                      ),
                      padding: EdgeInsets.all(tokens.spaceMd),
                      child: DesignText(
                        _error!,
                        style: DesignTextStyle.label,
                        color: tokens.danger,
                      ),
                    ),
                  _buildPreviewCard(tokens),
                  _buildConfigCard(tokens),
                  if (_activeUsers.isNotEmpty) _buildActiveUsersCard(tokens),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.spaceLg,
                      tokens.spaceMd,
                      tokens.spaceLg,
                      tokens.spaceSm,
                    ),
                    child: const DesignText(
                      'Interaktions-Regeln',
                      style: DesignTextStyle.subtitle,
                    ),
                  ),
                  for (final rule in _rules)
                    _RuleEditorCard(rule: rule, onSave: _saveRule),
                ],
              ),
            ),
    );
  }

  Widget _buildPreviewCard(DesignTokens tokens) {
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
              const Expanded(
                child: DesignText(
                  'Flammen-Vorschau',
                  style: DesignTextStyle.subtitle,
                ),
              ),
              DesignBadge(label: 'Stufe $_previewLevel'),
            ],
          ),
          SizedBox(height: tokens.spaceLg),
          Center(
            child: DesignAvatar(
              name: 'OF',
              size: 64,
              flameLevelOverride: _previewLevel,
            ),
          ),
          SizedBox(height: tokens.spaceLg),
          Wrap(
            spacing: tokens.spaceXs,
            runSpacing: tokens.spaceXs,
            children: [
              for (var i = 1; i <= 10; i++)
                ChoiceChip(
                  label: Text('$i'),
                  selected: _previewLevel == i,
                  onSelected: (_) => setState(() => _previewLevel = i),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConfigCard(DesignTokens tokens) {
    return DesignCard(
      margin: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DesignText(
            'Globale Einstellungen',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceMd),
          Row(
            children: [
              const Expanded(
                child: DesignText(
                  'On Fire global aktiv',
                  style: DesignTextStyle.body,
                ),
              ),
              DesignSwitch(
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          DropdownButtonFormField<String>(
            initialValue: _minActiveMode,
            decoration: const InputDecoration(labelText: 'Aktivitätsfenster'),
            items: const [
              DropdownMenuItem(
                value: 'end_of_next_day',
                child: Text('Bis Ende des Folgetags (mind. 24 h)'),
              ),
              DropdownMenuItem(
                value: 'rolling_24h',
                child: Text('Rollierende 24 Stunden'),
              ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _minActiveMode = v);
            },
          ),
          SizedBox(height: tokens.spaceMd),
          Row(
            children: [
              Expanded(
                child: DesignTextField(
                  controller: _timezoneController,
                  label: 'Fallback-Zeitzone',
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              SizedBox(
                width: 120,
                child: DesignTextField(
                  controller: _retentionController,
                  label: 'Retention (Tage)',
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          DesignText(
            'Stufenschwellen (Stufe 1 bis 10)',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceSm,
            children: [
              for (var i = 0; i < 10; i++)
                SizedBox(
                  width: 82,
                  child: DesignTextField(
                    controller: _thresholdControllers[i],
                    label: 'S${i + 1}',
                    keyboardType: TextInputType.number,
                  ),
                ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          DesignButton(
            label: _savingConfig ? 'Speichere …' : 'Einstellungen speichern',
            onPressed: _savingConfig ? null : _saveConfig,
          ),
        ],
      ),
    );
  }

  Widget _buildActiveUsersCard(DesignTokens tokens) {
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
          const DesignText('Gerade On Fire', style: DesignTextStyle.subtitle),
          SizedBox(height: tokens.spaceSm),
          for (final entry in _activeUsers)
            Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
              child: Row(
                children: [
                  DesignAvatar(
                    imageUrl: entry.image,
                    name: entry.name,
                    size: 32,
                    flameLevelOverride: entry.activeLevel,
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: DesignText(entry.name, style: DesignTextStyle.body),
                  ),
                  DesignBadge(label: 'Stufe ${entry.activeLevel}'),
                  SizedBox(width: tokens.spaceSm),
                  DesignText(
                    '${entry.todayPoints} Pkt.',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RuleEditorCard extends StatefulWidget {
  const _RuleEditorCard({required this.rule, required this.onSave});

  final OnFireRule rule;
  final Future<void> Function(OnFireRule updated) onSave;

  @override
  State<_RuleEditorCard> createState() => _RuleEditorCardState();
}

class _RuleEditorCardState extends State<_RuleEditorCard> {
  late bool _enabled;
  late String _scope;
  late final TextEditingController _pointsCtrl;
  late final TextEditingController _maxCtrl;
  late final TextEditingController _cooldownCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _syncFromWidget(init: true);
  }

  @override
  void didUpdateWidget(covariant _RuleEditorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rule != widget.rule) {
      _syncFromWidget(init: false);
    }
  }

  void _syncFromWidget({required bool init}) {
    _enabled = widget.rule.enabled;
    _scope = widget.rule.scope;
    if (init) {
      _pointsCtrl = TextEditingController(text: '${widget.rule.points}');
      _maxCtrl = TextEditingController(text: '${widget.rule.dailyMaxCount}');
      _cooldownCtrl = TextEditingController(
        text: '${widget.rule.cooldownSeconds}',
      );
    } else {
      _pointsCtrl.text = '${widget.rule.points}';
      _maxCtrl.text = '${widget.rule.dailyMaxCount}';
      _cooldownCtrl.text = '${widget.rule.cooldownSeconds}';
    }
  }

  @override
  void dispose() {
    _pointsCtrl.dispose();
    _maxCtrl.dispose();
    _cooldownCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final updated = widget.rule.copyWith(
      enabled: _enabled,
      scope: _scope,
      points: (int.tryParse(_pointsCtrl.text.trim()) ?? widget.rule.points)
          .clamp(0, 1000),
      dailyMaxCount:
          (int.tryParse(_maxCtrl.text.trim()) ?? widget.rule.dailyMaxCount)
              .clamp(0, 10000),
      cooldownSeconds:
          (int.tryParse(_cooldownCtrl.text.trim()) ??
                  widget.rule.cooldownSeconds)
              .clamp(0, 604800),
    );
    setState(() => _saving = true);
    try {
      await widget.onSave(updated);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      margin: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceSm,
      ),
      padding: EdgeInsets.all(tokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: DesignText(
                            widget.rule.label,
                            style: DesignTextStyle.label,
                          ),
                        ),
                        SizedBox(width: tokens.spaceXs),
                        DesignBadge(label: widget.rule.category),
                      ],
                    ),
                    if (widget.rule.description.isNotEmpty)
                      DesignText(
                        widget.rule.description,
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                  ],
                ),
              ),
              DesignSwitch(
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceSm,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              SizedBox(
                width: 82,
                child: DesignTextField(
                  controller: _pointsCtrl,
                  label: 'Punkte',
                  keyboardType: TextInputType.number,
                ),
              ),
              SizedBox(
                width: 96,
                child: DesignTextField(
                  controller: _maxCtrl,
                  label: 'Max/Tag',
                  keyboardType: TextInputType.number,
                ),
              ),
              SizedBox(
                width: 112,
                child: DesignTextField(
                  controller: _cooldownCtrl,
                  label: 'Cooldown (s)',
                  keyboardType: TextInputType.number,
                ),
              ),
              SizedBox(
                width: 140,
                child: DropdownButtonFormField<String>(
                  initialValue: _scope,
                  decoration: const InputDecoration(labelText: 'Scope'),
                  items: const [
                    DropdownMenuItem(value: 'global', child: Text('global')),
                    DropdownMenuItem(
                      value: 'per_contact',
                      child: Text('pro Kontakt'),
                    ),
                    DropdownMenuItem(
                      value: 'per_target',
                      child: Text('pro Ziel'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _scope = v);
                  },
                ),
              ),
              DesignButton(
                variant: DesignButtonVariant.outlined,
                label: _saving ? '…' : 'Speichern',
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
