import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../user/models/user_public_models.dart';
import '../models/color_hunt_models.dart';

/// Bottom-Sheet zum Erstellen einer neuen Color-Hunt-Runde.
Future<ColorHuntRound?> showColorHuntCreateSheet(
  BuildContext context, {
  required List<ColorHuntColor> palette,
}) {
  return showModalBottomSheet<ColorHuntRound>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ColorHuntCreateSheet(palette: palette),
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
      showDesignToast(context, 'Bitte gib einen Runden-Namen ein.');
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
      showDesignToast(context, 'Runde konnte nicht erstellt werden.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final showColorPicker = _mode == 'solo' || _colorMode == 'shared';

    return Container(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                DesignText(
                  'Neue Runde erstellen',
                  style: DesignTextStyle.title,
                  color: tokens.textHigh,
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: tokens.textLow),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DesignTextField(
              controller: _titleController,
              label: 'Runden-Name',
              hint: 'z. B. Samstag City-Tour',
              maxLength: 100,
            ),
            const SizedBox(height: 14),
            const _SectionLabel('Modus'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _ChoicePill(
                  label: 'Solo',
                  selected: _mode == 'solo',
                  onTap: () => setState(() => _mode = 'solo'),
                ),
                _ChoicePill(
                  label: 'Privat (Einladen)',
                  selected: _mode == 'private',
                  onTap: () => setState(() {
                    _mode = 'private';
                    _durationHours ??= 24;
                  }),
                ),
                _ChoicePill(
                  label: 'Offene Community',
                  selected: _mode == 'open',
                  onTap: () => setState(() {
                    _mode = 'open';
                    _durationHours ??= 24;
                  }),
                ),
              ],
            ),
            if (_mode != 'solo') ...<Widget>[
              const SizedBox(height: 14),
              const _SectionLabel('Farbmodus'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  _ChoicePill(
                    label: 'Jeder eigene Farbe',
                    selected: _colorMode == 'individual',
                    onTap: () => setState(() => _colorMode = 'individual'),
                  ),
                  _ChoicePill(
                    label: 'Alle dieselbe Farbe',
                    selected: _colorMode == 'shared',
                    onTap: () => setState(() => _colorMode = 'shared'),
                  ),
                ],
              ),
            ],
            if (showColorPicker && widget.palette.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              const _SectionLabel('Zielfarbe (optional – sonst Zufall)'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  _ChoicePill(
                    label: '🎲 Zufall',
                    selected: _sharedColorKey == null,
                    onTap: () => setState(() => _sharedColorKey = null),
                  ),
                  for (final c in widget.palette)
                    _ChoicePill(
                      label: c.name,
                      dotColor: c.color,
                      selected: _sharedColorKey == c.key,
                      onTap: () => setState(() => _sharedColorKey = c.key),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            const _SectionLabel('Rastergröße'),
            Wrap(
              spacing: 8,
              children: <Widget>[
                for (final size in const <int>[3, 4, 5])
                  _ChoicePill(
                    label: '$size×$size (${size * size})',
                    selected: _gridSize == size,
                    onTap: () => setState(() => _gridSize = size),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const _SectionLabel('Zeitlimit'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _ChoicePill(
                  label: '2 Std.',
                  selected: _durationHours == 2,
                  onTap: () => setState(() => _durationHours = 2),
                ),
                _ChoicePill(
                  label: '6 Std.',
                  selected: _durationHours == 6,
                  onTap: () => setState(() => _durationHours = 6),
                ),
                _ChoicePill(
                  label: '24 Std.',
                  selected: _durationHours == 24,
                  onTap: () => setState(() => _durationHours = 24),
                ),
                _ChoicePill(
                  label: '3 Tage',
                  selected: _durationHours == 72,
                  onTap: () => setState(() => _durationHours = 72),
                ),
                if (_mode == 'solo')
                  _ChoicePill(
                    label: 'Ohne Limit',
                    selected: _durationHours == null,
                    onTap: () => setState(() => _durationHours = null),
                  ),
              ],
            ),
            if (_mode != 'solo' && _allUsers.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              _SectionLabel(
                'Mitspieler einladen (${_selectedUserIds.length} ausgewählt)',
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _allUsers.take(24).map((u) {
                  final selected = _selectedUserIds.contains(u.id);
                  return _ChoicePill(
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
            const SizedBox(height: 20),
            DesignButton(
              label: 'Runde starten',
              fullWidth: true,
              loading: _submitting,
              onPressed: _submit,
            ),
          ],
        ),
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
      padding: const EdgeInsets.only(bottom: 6),
      child: DesignText(
        text,
        style: DesignTextStyle.label,
        color: tokens.textLow,
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.dotColor,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? tokens.accentA : tokens.surfaceVariant,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? tokens.accentA
                : tokens.textLow.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (dotColor != null) ...<Widget>[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            DesignText(
              label,
              style: DesignTextStyle.label,
              color: selected ? tokens.onPrimary : tokens.textHigh,
            ),
          ],
        ),
      ),
    );
  }
}
