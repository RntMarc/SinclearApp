import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../user/models/user_public_models.dart';
import '../models/color_hunt_models.dart';

/// Bottom-Sheet zum Erstellen einer neuen Color-Hunt-Runde.
Future<ColorHuntRound?> showColorHuntCreateSheet(
  BuildContext context, {
  required List<ColorHuntColor> palette,
}) {
  return showDesignSheet<ColorHuntRound>(
    context: context,
    child: _ColorHuntCreateSheet(palette: palette),
  );
}

class _ColorHuntCreateSheet extends StatefulWidget {
  const _ColorHuntCreateSheet({required this.palette});

  final List<ColorHuntColor> palette;

  @override
  State<_ColorHuntCreateSheet> createState() => _ColorHuntCreateSheetState();
}

class _ColorHuntCreateSheetState extends State<_ColorHuntCreateSheet> {
  final TextEditingController _titleController = TextEditingController();
  String _mode = 'private';
  String _colorMode = 'individual';
  String? _sharedColorKey;
  int _gridSize = 4;
  int? _durationHours = 24;
  final Set<String> _selectedUserIds = <String>{};
  List<UserBasePublic> _allUsers = const <UserBasePublic>[];
  bool _submitting = false;

  static const List<String> _modes = <String>['solo', 'private', 'open'];
  static const List<String> _colorModes = <String>['individual', 'shared'];
  static const List<int> _gridSizes = <int>[3, 4, 5];

  List<int?> get _durations => <int?>[2, 6, 24, 72, if (_mode == 'solo') null];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_allUsers.isEmpty) {
      _loadUsers();
    }
  }

  Future<void> _loadUsers() async {
    try {
      final scope = AppScope.of(context);
      final meId = scope.auth.userId;
      final users = await scope.user.listAll();
      if (!mounted) return;
      setState(() {
        _allUsers = users.where((u) => u.id != meId).toList();
      });
    } catch (_) {
      // Optional, Nutzer können später auch noch eingeladen werden
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      showDesignToast(
        context,
        'Bitte gib einen Runden-Namen ein.',
        tone: DesignToastTone.warning,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final scope = AppScope.of(context);
      final created = await scope.colorHunt.createRound(
        title: title,
        mode: _mode,
        colorMode: _mode == 'solo' ? 'shared' : _colorMode,
        sharedColorKey: (_mode == 'solo' || _colorMode == 'shared')
            ? _sharedColorKey
            : null,
        gridSize: _gridSize,
        durationHours: _durationHours,
        timezone: scope.timeZones.effective,
        inviteUserIds: _mode == 'solo'
            ? const <String>[]
            : _selectedUserIds.toList(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showDesignToast(
        context,
        'Runde konnte nicht erstellt werden.',
        tone: DesignToastTone.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final showColorPicker = _mode == 'solo' || _colorMode == 'shared';
    final durations = _durations;
    final durationIndex = durations.indexOf(_durationHours).clamp(0, 4);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesignText(
            'Neue Runde erstellen',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Wähle Modus, Raster und Zeitlimit für deine Farbenjagd.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignTextField(
            controller: _titleController,
            label: 'Runden-Name',
            hint: 'z. B. Samstag City-Tour',
            maxLength: 100,
          ),
          SizedBox(height: tokens.spaceLg),
          const _SectionLabel('Modus'),
          DesignTabBar(
            size: DesignTabBarSize.compact,
            items: const <DesignTabBarItem>[
              DesignTabBarItem(label: 'Solo'),
              DesignTabBarItem(label: 'Privat'),
              DesignTabBarItem(label: 'Offen'),
            ],
            index: _modes.indexOf(_mode).clamp(0, _modes.length - 1),
            onChanged: (i) {
              final next = _modes[i];
              setState(() {
                _mode = next;
                if (next != 'solo') _durationHours ??= 24;
              });
            },
          ),
          if (_mode != 'solo') ...<Widget>[
            SizedBox(height: tokens.spaceLg),
            const _SectionLabel('Farbmodus'),
            DesignTabBar(
              size: DesignTabBarSize.compact,
              items: const <DesignTabBarItem>[
                DesignTabBarItem(label: 'Eigene Farbe'),
                DesignTabBarItem(label: 'Alle dieselbe'),
              ],
              index: _colorModes
                  .indexOf(_colorMode)
                  .clamp(0, _colorModes.length - 1),
              onChanged: (i) => setState(() => _colorMode = _colorModes[i]),
            ),
          ],
          if (showColorPicker && widget.palette.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceLg),
            const _SectionLabel('Zielfarbe (optional – sonst Zufall)'),
            Wrap(
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceXs,
              children: <Widget>[
                DesignChip(
                  icon: '🎲',
                  label: 'Zufall',
                  selected: _sharedColorKey == null,
                  onTap: () => setState(() => _sharedColorKey = null),
                ),
                for (final c in widget.palette)
                  DesignChip(
                    label: c.name,
                    dotColor: c.color,
                    selected: _sharedColorKey == c.key,
                    onTap: () => setState(() => _sharedColorKey = c.key),
                  ),
              ],
            ),
          ],
          SizedBox(height: tokens.spaceLg),
          const _SectionLabel('Rastergröße'),
          DesignTabBar(
            size: DesignTabBarSize.compact,
            items: <DesignTabBarItem>[
              for (final size in _gridSizes)
                DesignTabBarItem(label: '$size×$size (${size * size})'),
            ],
            index: _gridSizes
                .indexOf(_gridSize)
                .clamp(0, _gridSizes.length - 1),
            onChanged: (i) => setState(() => _gridSize = _gridSizes[i]),
          ),
          SizedBox(height: tokens.spaceLg),
          const _SectionLabel('Zeitlimit'),
          DesignTabBar(
            size: DesignTabBarSize.compact,
            scrollable: true,
            items: <DesignTabBarItem>[
              for (final hours in durations)
                DesignTabBarItem(
                  label: switch (hours) {
                    2 => '2 Std.',
                    6 => '6 Std.',
                    24 => '24 Std.',
                    72 => '3 Tage',
                    _ => 'Ohne Limit',
                  },
                ),
            ],
            index: durationIndex,
            onChanged: (i) => setState(() => _durationHours = durations[i]),
          ),
          if (_mode != 'solo' && _allUsers.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceLg),
            _SectionLabel(
              'Mitspieler einladen (${_selectedUserIds.length} ausgewählt)',
            ),
            Wrap(
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceXs,
              children: _allUsers.take(24).map((u) {
                final selected = _selectedUserIds.contains(u.id);
                return DesignChip(
                  label: u.displayName,
                  selected: selected,
                  onTap: () => setState(() {
                    if (selected) {
                      _selectedUserIds.remove(u.id);
                    } else {
                      _selectedUserIds.add(u.id);
                    }
                  }),
                );
              }).toList(),
            ),
          ],
          SizedBox(height: tokens.spaceXl),
          Row(
            children: <Widget>[
              Expanded(
                child: DesignButton(
                  label: 'Abbrechen',
                  variant: DesignButtonVariant.outlined,
                  onPressed: _submitting
                      ? null
                      : () => Navigator.of(context).pop(),
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignButton(
                  label: 'Runde starten',
                  loading: _submitting,
                  onPressed: _submit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spaceSm),
      child: DesignText(
        text,
        style: DesignTextStyle.label,
        color: tokens.textLow,
      ),
    );
  }
}
