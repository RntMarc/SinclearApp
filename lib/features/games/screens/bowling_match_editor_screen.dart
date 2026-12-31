import 'dart:async';
import 'dart:convert';

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_date_time_field.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../explore/models/explore_models.dart';
import '../models/bowling_models.dart';
import '../services/bowling_draft_store.dart';
import '../utils/bowling_score_engine.dart';
import '../utils/game_error_messages.dart';
import '../widgets/bowling_keypad.dart';
import '../widgets/bowling_player_picker_sheet.dart';
import '../widgets/bowling_scoreboard.dart';

/// Editor für neue Bowling-Matches (inkl. lokalem Live-Entwurf) sowie
/// Bearbeiten bestehender Matches.
class BowlingMatchEditorScreen extends StatefulWidget {
  const BowlingMatchEditorScreen({
    this.matchId,
    this.resumeDraft = false,
    super.key,
  });

  final String? matchId;
  final bool resumeDraft;

  bool get isEditing => matchId != null && matchId!.isNotEmpty;

  @override
  State<BowlingMatchEditorScreen> createState() =>
      _BowlingMatchEditorScreenState();
}

class _EditableRound {
  _EditableRound({required this.entries});

  final List<BowlingPlayerEntry> entries;
}

class _BowlingMatchEditorScreenState extends State<BowlingMatchEditorScreen> {
  final BowlingDraftStore _draftStore = BowlingDraftStore();
  final TextEditingController _locationCtrl = TextEditingController();
  final TextEditingController _startTimeCtrl = TextEditingController();
  final TextEditingController _endTimeCtrl = TextEditingController();

  DateTime _playedDate = DateTime.now();
  BowlingMode _mode = BowlingMode.standard;
  String? _placeId;
  String? _placeName;

  String? _photoBase64;
  String? _photoMime;
  bool _photoDirty = false;
  bool _hasExistingPhoto = false;

  List<_EditableRound> _rounds = <_EditableRound>[];
  int _activeRoundIndex = 0;
  int _selectedPlayerIndex = 0;
  int _selectedFrameIndex = 0;

  bool _loading = true;
  bool _saving = false;
  bool _hasLoaded = false;
  Timer? _draftDebounce;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_init());
    }
  }

  @override
  void dispose() {
    _draftDebounce?.cancel();
    _locationCtrl.dispose();
    _startTimeCtrl.dispose();
    _endTimeCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    if (widget.isEditing) {
      try {
        final match = await AppScope.of(
          context,
        ).games.bowling.getMatch(widget.matchId!);
        if (!mounted) return;
        _applyMatch(match);
      } catch (e) {
        if (!mounted) return;
        showDesignToast(
          context,
          gameErrorMessage(e, game: 'bowling'),
          tone: DesignToastTone.danger,
        );
        context.pop();
        return;
      }
    } else if (widget.resumeDraft) {
      final draft = await _draftStore.load();
      if (!mounted) return;
      if (draft != null) {
        _applyDraft(draft);
      } else {
        _initDefaultRound();
      }
    } else {
      _initDefaultRound();
    }

    if (mounted) setState(() => _loading = false);
  }

  void _initDefaultRound() {
    final auth = AppScope.of(context).auth;
    final me = BowlingPlayerEntry(
      position: 0,
      userId: auth.userId,
      displayName: 'Ich',
      entryMode: BowlingEntryMode.frames,
      frames: BowlingScoreEngine.emptyFrames(),
      totalScore: 0,
    );
    _rounds = <_EditableRound>[
      _EditableRound(entries: <BowlingPlayerEntry>[me]),
    ];
    _activeRoundIndex = 0;
    _selectedPlayerIndex = 0;
    _selectedFrameIndex = 0;
    unawaited(_hydrateSelfName());
  }

  Future<void> _hydrateSelfName() async {
    try {
      final me = await AppScope.of(context).user.getMeBase();
      if (!mounted) return;
      setState(() {
        for (final round in _rounds) {
          for (var i = 0; i < round.entries.length; i++) {
            final e = round.entries[i];
            if (e.userId == me.id &&
                (e.displayName == null || e.displayName == 'Ich')) {
              round.entries[i] = BowlingPlayerEntry(
                position: e.position,
                userId: me.id,
                displayName: me.displayName,
                avatarUrl: me.image,
                entryMode: e.entryMode,
                frames: e.frames,
                totalScore: e.totalScore,
                handicap: e.handicap,
              );
            }
          }
        }
      });
    } catch (_) {}
  }

  void _applyMatch(BowlingMatch match) {
    final parts = match.playedDate.split('-');
    if (parts.length == 3) {
      _playedDate = DateTime(
        int.tryParse(parts[0]) ?? DateTime.now().year,
        int.tryParse(parts[1]) ?? DateTime.now().month,
        int.tryParse(parts[2]) ?? DateTime.now().day,
      );
    }
    _startTimeCtrl.text = match.startTime ?? '';
    _endTimeCtrl.text = match.endTime ?? '';
    _mode = match.mode;
    _placeId = match.placeId;
    _placeName = match.placeName;
    _locationCtrl.text = match.locationName ?? match.placeName ?? '';
    _hasExistingPhoto = match.hasPhoto;
    _rounds = match.rounds
        .map(
          (r) => _EditableRound(
            entries: r.entries
                .map(
                  (e) => BowlingPlayerEntry(
                    id: e.id,
                    position: e.position,
                    userId: e.userId,
                    displayName: e.displayName,
                    avatarUrl: e.avatarUrl,
                    guestName: e.guestName,
                    entryMode: e.entryMode,
                    frames: e.entryMode == BowlingEntryMode.frames
                        ? (e.frames ?? BowlingScoreEngine.emptyFrames())
                        : null,
                    totalScore: e.totalScore,
                    handicap: e.handicap,
                  ),
                )
                .toList(),
          ),
        )
        .toList();
    if (_rounds.isEmpty) _initDefaultRound();
  }

  void _applyDraft(Map<String, dynamic> draft) {
    final rawDate = draft['playedDate'] as String?;
    if (rawDate != null) {
      final parts = rawDate.split('-');
      if (parts.length == 3) {
        _playedDate = DateTime(
          int.tryParse(parts[0]) ?? DateTime.now().year,
          int.tryParse(parts[1]) ?? DateTime.now().month,
          int.tryParse(parts[2]) ?? DateTime.now().day,
        );
      }
    }
    _startTimeCtrl.text = draft['startTime'] as String? ?? '';
    _endTimeCtrl.text = draft['endTime'] as String? ?? '';
    _mode = BowlingMode.fromSlug(draft['mode'] as String?);
    _placeId = draft['placeId'] as String?;
    _placeName = draft['placeName'] as String?;
    _locationCtrl.text = draft['locationName'] as String? ?? _placeName ?? '';

    final rawRounds = draft['rounds'] as List<dynamic>? ?? const <dynamic>[];
    _rounds = rawRounds.whereType<Map<String, dynamic>>().map((rr) {
      final rawEntries = rr['entries'] as List<dynamic>? ?? const <dynamic>[];
      return _EditableRound(
        entries: rawEntries
            .whereType<Map<String, dynamic>>()
            .map(BowlingPlayerEntry.fromJson)
            .toList(),
      );
    }).toList();
    if (_rounds.isEmpty) _initDefaultRound();
  }

  void _scheduleDraftSave() {
    if (widget.isEditing) return;
    _draftDebounce?.cancel();
    _draftDebounce = Timer(const Duration(milliseconds: 500), () {
      unawaited(_draftStore.save(_buildDraftMap()));
    });
  }

  String _formatDateIso(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  Map<String, dynamic> _buildDraftMap() => <String, dynamic>{
    'playedDate': _formatDateIso(_playedDate),
    'startTime': _startTimeCtrl.text.trim(),
    'endTime': _endTimeCtrl.text.trim(),
    'mode': _mode.slug,
    if (_placeId != null) 'placeId': _placeId,
    if (_placeName != null) 'placeName': _placeName,
    if (_locationCtrl.text.trim().isNotEmpty)
      'locationName': _locationCtrl.text.trim(),
    'rounds': _rounds
        .map(
          (r) => <String, dynamic>{
            'entries': r.entries.map((e) => e.toDraftJson()).toList(),
          },
        )
        .toList(),
  };

  _EditableRound get _activeRound => _rounds[_activeRoundIndex];

  BowlingPlayerEntry? get _selectedEntry {
    if (_activeRound.entries.isEmpty) return null;
    final idx = _selectedPlayerIndex.clamp(0, _activeRound.entries.length - 1);
    return _activeRound.entries[idx];
  }

  void _addRound() {
    final template = _activeRound.entries;
    final cloned = template
        .asMap()
        .entries
        .map(
          (kv) => BowlingPlayerEntry(
            position: kv.key,
            userId: kv.value.userId,
            displayName: kv.value.displayName,
            avatarUrl: kv.value.avatarUrl,
            guestName: kv.value.guestName,
            entryMode: kv.value.entryMode,
            frames: kv.value.entryMode == BowlingEntryMode.frames
                ? BowlingScoreEngine.emptyFrames()
                : null,
            totalScore: 0,
            handicap: kv.value.handicap,
          ),
        )
        .toList();
    setState(() {
      _rounds.add(_EditableRound(entries: cloned));
      _activeRoundIndex = _rounds.length - 1;
      _selectedPlayerIndex = 0;
      _selectedFrameIndex = 0;
    });
    _scheduleDraftSave();
  }

  Future<void> _removeActiveRound() async {
    if (_rounds.length <= 1) return;
    final confirm = await showDesignSheet<bool>(
      context: context,
      child: _ConfirmSheet(
        title: 'Runde ${_activeRoundIndex + 1} entfernen?',
        message: 'Alle Eingaben dieser Runde gehen verloren.',
        confirmLabel: 'Entfernen',
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() {
      _rounds.removeAt(_activeRoundIndex);
      if (_activeRoundIndex >= _rounds.length) {
        _activeRoundIndex = _rounds.length - 1;
      }
      _selectedPlayerIndex = 0;
      _selectedFrameIndex = 0;
    });
    _scheduleDraftSave();
  }

  Future<void> _addPlayer() async {
    final excluded = _activeRound.entries
        .where((e) => e.userId != null)
        .map((e) => e.userId!)
        .toSet();
    final picked = await showBowlingPlayerPicker(
      context,
      excludedUserIds: excluded,
      allowGuest: true,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _activeRound.entries.add(
        BowlingPlayerEntry(
          position: _activeRound.entries.length,
          userId: picked.userId,
          displayName: picked.displayName,
          avatarUrl: picked.avatarUrl,
          guestName: picked.guestName,
          entryMode: BowlingEntryMode.frames,
          frames: BowlingScoreEngine.emptyFrames(),
          totalScore: 0,
        ),
      );
      _selectedPlayerIndex = _activeRound.entries.length - 1;
      _selectedFrameIndex = 0;
    });
    _scheduleDraftSave();
  }

  Future<void> _openPlayerOptions(int playerIndex) async {
    final entry = _activeRound.entries[playerIndex];
    final action = await showDesignSheet<String>(
      context: context,
      child: Builder(
        builder: (sheetCtx) {
          final tokens = DesignTheme.of(sheetCtx);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DesignText(entry.label, style: DesignTextStyle.subtitle),
              SizedBox(height: tokens.spaceMd),
              DesignListTile(
                leading: Icon(
                  entry.entryMode == BowlingEntryMode.frames
                      ? Icons.bolt_rounded
                      : Icons.grid_on_rounded,
                ),
                title: entry.entryMode == BowlingEntryMode.frames
                    ? 'Auf Schnell-Modus wechseln'
                    : 'Auf 10-Frame-Eingabe wechseln',
                subtitle: entry.entryMode == BowlingEntryMode.frames
                    ? 'Nur Endscore (0–300) eingeben'
                    : 'Alle 10 Frames einzeln erfassen',
                padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                onTap: () => Navigator.pop(sheetCtx, 'toggle_mode'),
              ),
              if (entry.entryMode == BowlingEntryMode.quick)
                DesignListTile(
                  leading: const Icon(Icons.edit_rounded),
                  title: 'Endscore ändern',
                  padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                  onTap: () => Navigator.pop(sheetCtx, 'edit_quick'),
                ),
              if (_mode == BowlingMode.handicap)
                DesignListTile(
                  leading: const Icon(Icons.balance_rounded),
                  title: 'Handicap ändern (${entry.handicap})',
                  padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                  onTap: () => Navigator.pop(sheetCtx, 'handicap'),
                ),
              if (playerIndex > 0)
                DesignListTile(
                  leading: const Icon(Icons.arrow_upward_rounded),
                  title: 'Nach oben verschieben',
                  padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                  onTap: () => Navigator.pop(sheetCtx, 'up'),
                ),
              if (playerIndex < _activeRound.entries.length - 1)
                DesignListTile(
                  leading: const Icon(Icons.arrow_downward_rounded),
                  title: 'Nach unten verschieben',
                  padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                  onTap: () => Navigator.pop(sheetCtx, 'down'),
                ),
              if (_activeRound.entries.length > 1) ...<Widget>[
                const DesignDivider(),
                DesignListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: tokens.danger,
                  ),
                  title: 'Aus dieser Runde entfernen',
                  padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                  onTap: () => Navigator.pop(sheetCtx, 'remove'),
                ),
              ],
            ],
          );
        },
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'toggle_mode') {
      setState(() {
        final nextMode = entry.entryMode == BowlingEntryMode.frames
            ? BowlingEntryMode.quick
            : BowlingEntryMode.frames;
        final total = entry.entryMode == BowlingEntryMode.frames
            ? BowlingScoreEngine.calculate(
                entry.frames ?? BowlingScoreEngine.emptyFrames(),
              ).totalScore
            : entry.totalScore;
        _activeRound.entries[playerIndex] = BowlingPlayerEntry(
          position: entry.position,
          userId: entry.userId,
          displayName: entry.displayName,
          avatarUrl: entry.avatarUrl,
          guestName: entry.guestName,
          entryMode: nextMode,
          frames: nextMode == BowlingEntryMode.frames
              ? BowlingScoreEngine.emptyFrames()
              : null,
          totalScore: total,
          handicap: entry.handicap,
        );
      });
      _scheduleDraftSave();
      if (_activeRound.entries[playerIndex].entryMode ==
          BowlingEntryMode.quick) {
        await _editQuickScore(playerIndex);
      }
    } else if (action == 'edit_quick') {
      await _editQuickScore(playerIndex);
    } else if (action == 'handicap') {
      await _editHandicap(playerIndex);
    } else if (action == 'up') {
      setState(() {
        final tmp = _activeRound.entries[playerIndex - 1];
        _activeRound.entries[playerIndex - 1] = entry;
        _activeRound.entries[playerIndex] = tmp;
        _selectedPlayerIndex = playerIndex - 1;
      });
      _scheduleDraftSave();
    } else if (action == 'down') {
      setState(() {
        final tmp = _activeRound.entries[playerIndex + 1];
        _activeRound.entries[playerIndex + 1] = entry;
        _activeRound.entries[playerIndex] = tmp;
        _selectedPlayerIndex = playerIndex + 1;
      });
      _scheduleDraftSave();
    } else if (action == 'remove') {
      setState(() {
        _activeRound.entries.removeAt(playerIndex);
        _selectedPlayerIndex = 0;
        _selectedFrameIndex = 0;
      });
      _scheduleDraftSave();
    }
  }

  Future<void> _editQuickScore(int playerIndex) async {
    final entry = _activeRound.entries[playerIndex];
    final value = await _promptNumber(
      title: 'Endscore · ${entry.label}',
      hint: '0–300',
      initial: entry.totalScore > 0 ? '${entry.totalScore}' : '',
      min: 0,
      max: 300,
    );
    if (value == null || !mounted) return;
    setState(() {
      _activeRound.entries[playerIndex] = BowlingPlayerEntry(
        position: entry.position,
        userId: entry.userId,
        displayName: entry.displayName,
        avatarUrl: entry.avatarUrl,
        guestName: entry.guestName,
        entryMode: BowlingEntryMode.quick,
        totalScore: value,
        handicap: entry.handicap,
      );
    });
    _scheduleDraftSave();
  }

  Future<void> _editHandicap(int playerIndex) async {
    final entry = _activeRound.entries[playerIndex];
    final value = await _promptNumber(
      title: 'Handicap · ${entry.label}',
      hint: '0–200',
      initial: '${entry.handicap}',
      min: 0,
      max: 200,
    );
    if (value == null || !mounted) return;
    setState(() {
      _activeRound.entries[playerIndex] = BowlingPlayerEntry(
        position: entry.position,
        userId: entry.userId,
        displayName: entry.displayName,
        avatarUrl: entry.avatarUrl,
        guestName: entry.guestName,
        entryMode: entry.entryMode,
        frames: entry.frames,
        totalScore: entry.totalScore,
        handicap: value,
      );
    });
    _scheduleDraftSave();
  }

  Future<int?> _promptNumber({
    required String title,
    required String hint,
    required String initial,
    required int min,
    required int max,
  }) async {
    final ctrl = TextEditingController(text: initial);
    final result = await showDesignSheet<int>(
      context: context,
      child: Builder(
        builder: (sheetCtx) {
          final tokens = DesignTheme.of(sheetCtx);
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetCtx).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                DesignText(title, style: DesignTextStyle.subtitle),
                SizedBox(height: tokens.spaceMd),
                DesignTextField(
                  controller: ctrl,
                  hint: hint,
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) {
                    final parsed = int.tryParse(ctrl.text.trim());
                    if (parsed != null && parsed >= min && parsed <= max) {
                      Navigator.pop(sheetCtx, parsed);
                    }
                  },
                ),
                SizedBox(height: tokens.spaceLg),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DesignButton(
                        label: 'Abbrechen',
                        variant: DesignButtonVariant.outlined,
                        onPressed: () => Navigator.pop(sheetCtx),
                      ),
                    ),
                    SizedBox(width: tokens.spaceSm),
                    Expanded(
                      child: DesignButton(
                        label: 'Übernehmen',
                        onPressed: () {
                          final parsed = int.tryParse(ctrl.text.trim());
                          if (parsed != null &&
                              parsed >= min &&
                              parsed <= max) {
                            Navigator.pop(sheetCtx, parsed);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
    ctrl.dispose();
    return result;
  }

  void _handleRoll(String symbol) {
    final entry = _selectedEntry;
    if (entry == null || entry.entryMode != BowlingEntryMode.frames) return;
    final frames = List<BowlingFrame>.from(
      entry.frames ?? BowlingScoreEngine.emptyFrames(),
    );
    final current = frames[_selectedFrameIndex];
    final allowed = BowlingScoreEngine.allowedNextSymbols(
      _selectedFrameIndex,
      current.rolls,
    );
    if (!allowed.contains(symbol)) return;

    final updatedRolls = <String>[...current.rolls, symbol];
    frames[_selectedFrameIndex] = current.copyWith(rolls: updatedRolls);

    final calc = BowlingScoreEngine.calculate(frames);
    setState(() {
      _activeRound.entries[_selectedPlayerIndex] = BowlingPlayerEntry(
        position: entry.position,
        userId: entry.userId,
        displayName: entry.displayName,
        avatarUrl: entry.avatarUrl,
        guestName: entry.guestName,
        entryMode: entry.entryMode,
        frames: calc.frames,
        totalScore: calc.totalScore,
        handicap: entry.handicap,
      );
      if (BowlingScoreEngine.isFrameComplete(
        _selectedFrameIndex,
        updatedRolls,
      )) {
        _advanceCursor();
      }
    });
    _scheduleDraftSave();
  }

  void _handleBackspace() {
    final entry = _selectedEntry;
    if (entry == null || entry.entryMode != BowlingEntryMode.frames) return;
    final frames = List<BowlingFrame>.from(
      entry.frames ?? BowlingScoreEngine.emptyFrames(),
    );
    final current = frames[_selectedFrameIndex];
    if (current.rolls.isEmpty) {
      if (_selectedFrameIndex > 0) {
        setState(() => _selectedFrameIndex--);
      }
      return;
    }

    final removedIdx = current.rolls.length - 1;
    final updatedRolls = current.rolls.sublist(0, removedIdx);
    final updatedSplits = current.splits.where((i) => i < removedIdx).toList();
    frames[_selectedFrameIndex] = BowlingFrame(
      rolls: updatedRolls,
      splits: updatedSplits,
    );
    final calc = BowlingScoreEngine.calculate(frames);
    setState(() {
      _activeRound.entries[_selectedPlayerIndex] = BowlingPlayerEntry(
        position: entry.position,
        userId: entry.userId,
        displayName: entry.displayName,
        avatarUrl: entry.avatarUrl,
        guestName: entry.guestName,
        entryMode: entry.entryMode,
        frames: calc.frames,
        totalScore: calc.totalScore,
        handicap: entry.handicap,
      );
    });
    _scheduleDraftSave();
  }

  void _handleToggleSplit() {
    final entry = _selectedEntry;
    if (entry == null || entry.entryMode != BowlingEntryMode.frames) return;
    final frames = List<BowlingFrame>.from(
      entry.frames ?? BowlingScoreEngine.emptyFrames(),
    );
    final current = frames[_selectedFrameIndex];
    if (!BowlingScoreEngine.canToggleSplitOnLastRoll(
      _selectedFrameIndex,
      current.rolls,
    )) {
      return;
    }
    final lastIdx = current.rolls.length - 1;
    final splits = List<int>.from(current.splits);
    if (splits.contains(lastIdx)) {
      splits.remove(lastIdx);
    } else {
      splits.add(lastIdx);
    }
    frames[_selectedFrameIndex] = current.copyWith(splits: splits);
    setState(() {
      _activeRound.entries[_selectedPlayerIndex] = BowlingPlayerEntry(
        position: entry.position,
        userId: entry.userId,
        displayName: entry.displayName,
        avatarUrl: entry.avatarUrl,
        guestName: entry.guestName,
        entryMode: entry.entryMode,
        frames: frames,
        totalScore: entry.totalScore,
        handicap: entry.handicap,
      );
    });
    _scheduleDraftSave();
  }

  void _advanceCursor() {
    final count = _activeRound.entries.length;
    if (count == 0) return;
    if (count > 1) {
      final nextPlayer = (_selectedPlayerIndex + 1) % count;
      if (nextPlayer > _selectedPlayerIndex) {
        _selectedPlayerIndex = nextPlayer;
      } else {
        _selectedPlayerIndex = 0;
        if (_selectedFrameIndex < 9) _selectedFrameIndex++;
      }
    } else if (_selectedFrameIndex < 9) {
      _selectedFrameIndex++;
    }
  }

  Future<void> _pickPlace() async {
    final selected = await showDesignSheet<ExplorePlace>(
      context: context,
      child: _PlaceSearchSheet(explore: AppScope.of(context).explore),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _placeId = selected.id;
      _placeName = selected.name;
      _locationCtrl.text = selected.name;
    });
    _scheduleDraftSave();
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 80,
    );
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    final ext = file.name.toLowerCase();
    final mime = ext.endsWith('.png')
        ? 'image/png'
        : ext.endsWith('.webp')
        ? 'image/webp'
        : 'image/jpeg';
    setState(() {
      _photoBase64 = base64Encode(bytes);
      _photoMime = mime;
      _photoDirty = true;
    });
  }

  Future<void> _saveDraftManually() async {
    await _draftStore.save(_buildDraftMap());
    if (!mounted) return;
    showDesignToast(
      context,
      'Live-Entwurf lokal gespeichert.',
      tone: DesignToastTone.success,
    );
  }

  Future<void> _submit() async {
    if (_saving) return;

    // Alle 10-Frame-Einträge auf Vollständigkeit prüfen
    for (var ri = 0; ri < _rounds.length; ri++) {
      final round = _rounds[ri];
      if (round.entries.isEmpty) {
        showDesignToast(
          context,
          'Runde ${ri + 1} braucht mindestens einen Spieler.',
          tone: DesignToastTone.warning,
        );
        return;
      }
      for (final entry in round.entries) {
        if (entry.entryMode == BowlingEntryMode.frames) {
          final calc = BowlingScoreEngine.calculate(
            entry.frames ?? BowlingScoreEngine.emptyFrames(),
          );
          if (!calc.isComplete) {
            setState(() {
              _activeRoundIndex = ri;
              _selectedPlayerIndex = round.entries.indexOf(entry);
            });
            showDesignToast(
              context,
              'Runde ${ri + 1} · ${entry.label}: Bitte alle 10 Frames vervollständigen '
              'oder auf Schnell-Modus wechseln.',
              tone: DesignToastTone.warning,
            );
            return;
          }
        }
      }
    }

    final startTime = _startTimeCtrl.text.trim();
    final endTime = _endTimeCtrl.text.trim();
    final timePattern = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
    if (startTime.isNotEmpty && !timePattern.hasMatch(startTime)) {
      showDesignToast(
        context,
        'Startzeit bitte als HH:MM angeben.',
        tone: DesignToastTone.warning,
      );
      return;
    }
    if (endTime.isNotEmpty && !timePattern.hasMatch(endTime)) {
      showDesignToast(
        context,
        'Endzeit bitte als HH:MM angeben.',
        tone: DesignToastTone.warning,
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final scope = AppScope.of(context);
      final locationText = _locationCtrl.text.trim();
      final payload = <String, dynamic>{
        'playedDate': _formatDateIso(_playedDate),
        'startTime': startTime.isEmpty ? null : startTime,
        'endTime': endTime.isEmpty ? null : endTime,
        'timezone': scope.timeZones.effective,
        'placeId': _placeId,
        'locationName': locationText.isEmpty ? null : locationText,
        'mode': _mode.slug,
        if (_photoDirty || !widget.isEditing) ...<String, dynamic>{
          'photoBase64': _photoBase64,
          if (_photoMime != null) 'photoMime': _photoMime,
        },
        'rounds': _rounds
            .map(
              (r) => <String, dynamic>{
                'entries': r.entries.map((e) => e.toInputJson()).toList(),
              },
            )
            .toList(),
      };

      final BowlingMatch saved = widget.isEditing
          ? await scope.games.bowling.updateMatch(widget.matchId!, payload)
          : await scope.games.bowling.createMatch(payload);

      if (!widget.isEditing) {
        await _draftStore.clear();
      }
      if (!mounted) return;
      showDesignToast(
        context,
        widget.isEditing ? 'Match aktualisiert.' : 'Bowling-Match gespeichert!',
        tone: DesignToastTone.success,
      );
      context.pushReplacement('/karriere/bowling/match/${saved.id}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showDesignToast(
        context,
        gameErrorMessage(e, game: 'bowling'),
        tone: DesignToastTone.danger,
      );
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

    final currentRoundModel = BowlingRound(
      roundNumber: _activeRoundIndex + 1,
      entries: _activeRound.entries,
    );
    final selectedEntry = _selectedEntry;
    final showKeypad =
        selectedEntry != null &&
        selectedEntry.entryMode == BowlingEntryMode.frames;
    final calc = showKeypad
        ? BowlingScoreEngine.calculate(
            selectedEntry.frames ?? BowlingScoreEngine.emptyFrames(),
          )
        : null;
    final activeFrame = calc?.frames[_selectedFrameIndex];

    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Zurück',
              onPressed: () => context.pop(),
            ),
            title: widget.isEditing
                ? 'Match bearbeiten'
                : 'Bowling-Match eintragen',
            actions: <Widget>[
              if (!widget.isEditing)
                DesignIconButton(
                  icon: Icons.save_outlined,
                  tooltip: 'Entwurf speichern',
                  onPressed: _saveDraftManually,
                ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(
                top: tokens.spaceSm,
                bottom: tokens.spaceXl,
              ),
              children: <Widget>[
                // Metadaten-Karte
                DesignCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      DesignDateTimeField(
                        label: 'Datum',
                        showTime: false,
                        value: _playedDate,
                        onChanged: (d) {
                          setState(() => _playedDate = d);
                          _scheduleDraftSave();
                        },
                      ),
                      SizedBox(height: tokens.spaceMd),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: DesignTextField(
                              label: 'Startzeit (optional)',
                              hint: '20:00',
                              controller: _startTimeCtrl,
                              prefixIcon: Icons.schedule_rounded,
                              onChanged: (_) => _scheduleDraftSave(),
                            ),
                          ),
                          SizedBox(width: tokens.spaceSm),
                          Expanded(
                            child: DesignTextField(
                              label: 'Endzeit (optional)',
                              hint: '22:15',
                              controller: _endTimeCtrl,
                              prefixIcon: Icons.schedule_rounded,
                              onChanged: (_) => _scheduleDraftSave(),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.spaceMd),
                      DesignText(
                        'Modus',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                      SizedBox(height: tokens.spaceXs),
                      Wrap(
                        spacing: tokens.spaceXs,
                        runSpacing: tokens.spaceXs,
                        children: <Widget>[
                          for (final mode in BowlingMode.values)
                            DesignChip(
                              label: mode.label,
                              selected: _mode == mode,
                              onTap: () {
                                setState(() => _mode = mode);
                                _scheduleDraftSave();
                              },
                            ),
                        ],
                      ),
                      SizedBox(height: tokens.spaceMd),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Expanded(
                            child: DesignTextField(
                              label: 'Bowlingbahn / Ort (optional)',
                              hint: 'z. B. Bowling Arena',
                              controller: _locationCtrl,
                              prefixIcon: Icons.location_on_outlined,
                              onChanged: (_) {
                                if (_placeName != null &&
                                    _locationCtrl.text.trim() != _placeName) {
                                  _placeId = null;
                                  _placeName = null;
                                }
                                _scheduleDraftSave();
                              },
                            ),
                          ),
                          SizedBox(width: tokens.spaceSm),
                          DesignIconButton(
                            icon: Icons.explore_rounded,
                            tinted: _placeId != null,
                            tooltip: 'Aus Entdecken wählen',
                            onPressed: _pickPlace,
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.spaceMd),
                      Wrap(
                        spacing: tokens.spaceSm,
                        runSpacing: tokens.spaceXs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          DesignButton(
                            label: _photoBase64 != null || _hasExistingPhoto
                                ? 'Belegfoto ersetzen'
                                : 'Scoreboard-Foto anhängen',
                            icon: Icons.photo_camera_outlined,
                            variant: DesignButtonVariant.outlined,
                            onPressed: _pickPhoto,
                          ),
                          if (_photoBase64 != null || _hasExistingPhoto)
                            DesignButton(
                              label: 'Entfernen',
                              variant: DesignButtonVariant.ghost,
                              onPressed: () {
                                setState(() {
                                  _photoBase64 = null;
                                  _photoMime = null;
                                  _hasExistingPhoto = false;
                                  _photoDirty = true;
                                });
                              },
                            ),
                        ],
                      ),
                      if (_photoBase64 != null) ...<Widget>[
                        SizedBox(height: tokens.spaceSm),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(tokens.radiusMd),
                          child: Image.memory(
                            base64Decode(_photoBase64!),
                            height: 120,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                SizedBox(height: tokens.spaceLg),

                // Runden-Leiste
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: DesignTabBar(
                          size: DesignTabBarSize.compact,
                          scrollable: true,
                          expand: false,
                          index: _activeRoundIndex,
                          onChanged: (idx) => setState(() {
                            _activeRoundIndex = idx;
                            _selectedPlayerIndex = 0;
                            _selectedFrameIndex = 0;
                          }),
                          items: <DesignTabBarItem>[
                            for (var i = 0; i < _rounds.length; i++)
                              DesignTabBarItem(label: 'Runde ${i + 1}'),
                          ],
                        ),
                      ),
                      SizedBox(width: tokens.spaceSm),
                      DesignIconButton(
                        icon: Icons.add_rounded,
                        tinted: true,
                        tooltip: 'Weitere Runde hinzufügen',
                        onPressed: _addRound,
                      ),
                      if (_rounds.length > 1) ...<Widget>[
                        SizedBox(width: tokens.spaceXs),
                        DesignIconButton(
                          icon: Icons.delete_outline_rounded,
                          tooltip: 'Aktive Runde entfernen',
                          onPressed: _removeActiveRound,
                        ),
                      ],
                    ],
                  ),
                ),

                SizedBox(height: tokens.spaceMd),

                // Live-Scoreboard (Variante A)
                BowlingScoreboard(
                  round: currentRoundModel,
                  headerDate:
                      '${_playedDate.day.toString().padLeft(2, '0')}.${_playedDate.month.toString().padLeft(2, '0')}.${_playedDate.year}',
                  locationLabel: _locationCtrl.text.trim(),
                  mode: _mode,
                  selectedPlayerIndex: showKeypad ? _selectedPlayerIndex : null,
                  selectedFrameIndex: showKeypad ? _selectedFrameIndex : null,
                  onTapFrame: (pi, fi) => setState(() {
                    _selectedPlayerIndex = pi;
                    _selectedFrameIndex = fi;
                  }),
                  onTapPlayer: _openPlayerOptions,
                  onTapQuickScore: _editQuickScore,
                ),

                SizedBox(height: tokens.spaceSm),

                Padding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: DesignButton(
                          label: 'Spieler / Gast hinzufügen',
                          icon: Icons.person_add_rounded,
                          variant: DesignButtonVariant.outlined,
                          onPressed: _addPlayer,
                        ),
                      ),
                    ],
                  ),
                ),

                if (showKeypad && activeFrame != null) ...<Widget>[
                  SizedBox(height: tokens.spaceMd),
                  BowlingKeypad(
                    playerLabel: selectedEntry.label,
                    frameIndex: _selectedFrameIndex,
                    allowedSymbols: BowlingScoreEngine.allowedNextSymbols(
                      _selectedFrameIndex,
                      activeFrame.rolls,
                    ),
                    canToggleSplit: BowlingScoreEngine.canToggleSplitOnLastRoll(
                      _selectedFrameIndex,
                      activeFrame.rolls,
                    ),
                    isSplitActive:
                        activeFrame.rolls.isNotEmpty &&
                        activeFrame.splits.contains(
                          activeFrame.rolls.length - 1,
                        ),
                    maxPossibleScore: calc!.maxPossibleScore,
                    onRoll: _handleRoll,
                    onBackspace: _handleBackspace,
                    onToggleSplit: _handleToggleSplit,
                    onNext: () => setState(_advanceCursor),
                  ),
                ],

                SizedBox(height: tokens.spaceLg),

                Padding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                  child: DesignButton(
                    label: widget.isEditing
                        ? 'Änderungen speichern'
                        : 'Match einreichen',
                    icon: Icons.check_rounded,
                    loading: _saving,
                    fullWidth: true,
                    onPressed: _saving ? null : _submit,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaceSearchSheet extends StatefulWidget {
  const _PlaceSearchSheet({required this.explore});

  final dynamic explore;

  @override
  State<_PlaceSearchSheet> createState() => _PlaceSearchSheetState();
}

class _PlaceSearchSheetState extends State<_PlaceSearchSheet> {
  final TextEditingController _ctrl = TextEditingController();
  List<ExplorePlace> _places = const <ExplorePlace>[];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _search('Bowling');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    setState(() => _loading = true);
    try {
      final res = await widget.explore.search(q: q.isEmpty ? 'Bowling' : q);
      if (!mounted) return;
      setState(() {
        _places = res.data as List<ExplorePlace>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const DesignText(
            'Ort aus Entdecken',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            hint: 'Bowlingbahn suchen...',
            controller: _ctrl,
            prefixIcon: Icons.search_rounded,
            onSubmitted: _search,
          ),
          SizedBox(height: tokens.spaceMd),
          if (_loading)
            Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
              child: Center(child: DesignSpinner(color: tokens.primary)),
            )
          else if (_places.isEmpty)
            DesignText(
              'Keine Orte gefunden.',
              style: DesignTextStyle.body,
              color: tokens.textLow,
              textAlign: TextAlign.center,
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _places.length,
                itemBuilder: (context, index) {
                  final place = _places[index];
                  return PressScale(
                    onTap: () => Navigator.pop(context, place),
                    child: DesignListTile(
                      leading: const Icon(Icons.location_on_outlined),
                      title: place.name,
                      subtitle: place.address,
                      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({
    required this.title,
    required this.message,
    required this.confirmLabel,
  });

  final String title;
  final String message;
  final String confirmLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DesignText(title, style: DesignTextStyle.subtitle),
        SizedBox(height: tokens.spaceXs),
        DesignText(message, style: DesignTextStyle.body, color: tokens.textLow),
        SizedBox(height: tokens.spaceLg),
        Row(
          children: <Widget>[
            Expanded(
              child: DesignButton(
                label: 'Abbrechen',
                variant: DesignButtonVariant.outlined,
                onPressed: () => Navigator.pop(context, false),
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: DesignButton(
                label: confirmLabel,
                onPressed: () => Navigator.pop(context, true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
