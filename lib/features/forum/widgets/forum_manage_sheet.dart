import 'dart:developer' as developer;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_adaptive_image.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_pulse_dot.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_switch.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/forum_models.dart';

/// Filter- und Sortiereinstellungen für den Forum-Feed (`GET /forums/feed`).
class ForumFeedFilter {
  final String sort;
  final int? interactionDays;
  final bool onlyWithInteractions;

  const ForumFeedFilter({
    this.sort = 'newest',
    this.interactionDays = 30,
    this.onlyWithInteractions = false,
  });

  bool get isDefault => sort == 'newest' && !onlyWithInteractions;

  String get chipLabel {
    if (sort == 'interactions') {
      final days = interactionDays != null ? ' · $interactionDays T.' : '';
      return 'Beliebt$days';
    }
    if (onlyWithInteractions) return 'Neueste · aktiv';
    return 'Neueste';
  }
}

/// Öffnet das Filter-/Sortier-Sheet für den Forum-Feed.
Future<ForumFeedFilter?> showForumFeedFilterSheet(
  BuildContext context, {
  required ForumFeedFilter current,
}) {
  return showDesignSheet<ForumFeedFilter>(
    context: context,
    child: _ForumFeedFilterSheet(initial: current),
  );
}

class _ForumFeedFilterSheet extends StatefulWidget {
  final ForumFeedFilter initial;

  const _ForumFeedFilterSheet({required this.initial});

  @override
  State<_ForumFeedFilterSheet> createState() => _ForumFeedFilterSheetState();
}

class _ForumFeedFilterSheetState extends State<_ForumFeedFilterSheet> {
  late String _sort = widget.initial.sort;
  late int? _days = widget.initial.interactionDays;
  late bool _onlyWithInteractions = widget.initial.onlyWithInteractions;

  static const _dayOptions = <(int?, String)>[
    (7, '7 Tage'),
    (30, '30 Tage'),
    (90, '90 Tage'),
    (null, 'Alle'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignText(
          'Sortierung & Filter',
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
        SizedBox(height: tokens.spaceLg),
        DesignTabBar(
          size: DesignTabBarSize.compact,
          index: _sort == 'interactions' ? 1 : 0,
          onChanged: (i) =>
              setState(() => _sort = i == 1 ? 'interactions' : 'newest'),
          items: const [
            DesignTabBarItem(icon: Icons.schedule_rounded, label: 'Neueste'),
            DesignTabBarItem(
              icon: Icons.local_fire_department_rounded,
              label: 'Interaktionen',
            ),
          ],
        ),
        if (_sort == 'interactions') ...[
          SizedBox(height: tokens.spaceLg),
          DesignText(
            'Zeitraum für Interaktionen',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceSm,
            children: _dayOptions
                .map(
                  (opt) => DesignChip(
                    label: opt.$2,
                    selected: _days == opt.$1,
                    onTap: () => setState(() => _days = opt.$1),
                  ),
                )
                .toList(),
          ),
        ],
        SizedBox(height: tokens.spaceLg),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DesignText(
                    'Nur mit Interaktionen',
                    style: DesignTextStyle.body,
                    color: tokens.textHigh,
                  ),
                  DesignText(
                    'Blendet Beiträge ohne Votes oder Kommentare aus.',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            DesignSwitch(
              value: _onlyWithInteractions,
              onChanged: (v) => setState(() => _onlyWithInteractions = v),
              semanticLabel: 'Nur Beiträge mit Interaktionen anzeigen',
            ),
          ],
        ),
        SizedBox(height: tokens.spaceXl),
        Row(
          children: [
            Expanded(
              child: DesignButton(
                variant: DesignButtonVariant.outlined,
                label: 'Zurücksetzen',
                onPressed: () =>
                    Navigator.pop(context, const ForumFeedFilter()),
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: DesignButton(
                label: 'Anwenden',
                onPressed: () => Navigator.pop(
                  context,
                  ForumFeedFilter(
                    sort: _sort,
                    interactionDays: _sort == 'interactions' ? _days : null,
                    onlyWithInteractions: _onlyWithInteractions,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Öffnet das Bottom-Sheet zum Anzeigen und Verwalten aller verfügbaren Foren.
Future<void> showForumManageSheet(
  BuildContext context, {
  VoidCallback? onMembershipChanged,
}) {
  return showDesignSheet<void>(
    context: context,
    child: _ForumManageSheet(onMembershipChanged: onMembershipChanged),
  );
}

class _ForumManageSheet extends StatefulWidget {
  final VoidCallback? onMembershipChanged;

  const _ForumManageSheet({this.onMembershipChanged});

  @override
  State<_ForumManageSheet> createState() => _ForumManageSheetState();
}

class _ForumManageSheetState extends State<_ForumManageSheet> {
  final _searchController = TextEditingController();
  List<Forum> _forums = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  final Set<String> _busyIds = {};
  bool _loaded = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final forums = await AppScope.of(context).forum.listAll();
      if (!mounted) return;
      setState(() {
        _forums = forums;
        _loading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load forums in sheet', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Foren konnten nicht geladen werden.';
      });
    }
  }

  Future<void> _toggleMembership(Forum forum) async {
    if (_busyIds.contains(forum.id) || (forum.isMember && forum.isTripLinked)) {
      return;
    }
    setState(() => _busyIds.add(forum.id));
    try {
      final service = AppScope.of(context).forum;
      if (forum.isMember) {
        await service.leave(forum.id);
      } else {
        await service.join(forum.id);
      }
      if (!mounted) return;
      setState(() {
        _forums = _forums
            .map(
              (f) => f.id == forum.id
                  ? f.copyWith(
                      isMember: !f.isMember,
                      memberCount: f.isMember
                          ? (f.memberCount > 0 ? f.memberCount - 1 : 0)
                          : f.memberCount + 1,
                    )
                  : f,
            )
            .toList();
      });
      widget.onMembershipChanged?.call();
    } on ApiException catch (e) {
      if (!mounted) return;
      final message = e.errorCode == 'cannot_leave_trip_forum'
          ? 'Reise-Foren können nicht verlassen werden.'
          : 'Aktion fehlgeschlagen.';
      showDesignToast(context, message);
    } catch (e) {
      developer.log('Toggle forum membership failed', error: e);
      if (!mounted) return;
      showDesignToast(context, 'Aktion fehlgeschlagen.');
    } finally {
      if (mounted) setState(() => _busyIds.remove(forum.id));
    }
  }

  List<Forum> get _filteredForums {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _forums;
    return _forums.where((f) {
      final inName = f.name.toLowerCase().contains(q);
      final inDesc = f.description?.toLowerCase().contains(q) ?? false;
      return inName || inDesc;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final unreadForumIds = AppScope.of(context).notification.unreadForumIds;
    final visible = _filteredForums;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DesignText(
                'Foren verwalten',
                style: DesignTextStyle.subtitle,
                color: tokens.textHigh,
              ),
            ),
            if (!_loading && _error == null)
              DesignText(
                '${_forums.where((f) => f.isMember).length}/${_forums.length}',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
          ],
        ),
        SizedBox(height: tokens.spaceMd),
        if (_loading)
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceXl),
            child: Center(child: DesignSpinner(color: tokens.primary)),
          )
        else if (_error != null)
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
            child: Column(
              children: [
                DesignText(_error!, color: tokens.danger),
                SizedBox(height: tokens.spaceMd),
                DesignButton(label: 'Erneut versuchen', onPressed: _load),
              ],
            ),
          )
        else ...[
          if (_forums.length > 6) ...[
            DesignTextField(
              controller: _searchController,
              hint: 'Foren suchen…',
              onChanged: (v) => setState(() => _query = v),
            ),
            SizedBox(height: tokens.spaceMd),
          ],
          if (visible.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
              child: Center(
                child: DesignText(
                  _forums.isEmpty ? 'Keine Foren vorhanden.' : 'Keine Treffer.',
                  color: tokens.textLow,
                ),
              ),
            )
          else
            ...visible.map(
              (forum) => _ForumManageRow(
                key: ValueKey(forum.id),
                forum: forum,
                hasUnread: unreadForumIds.contains(forum.id),
                busy: _busyIds.contains(forum.id),
                onTap: () {
                  Navigator.pop(context);
                  context.go('/forum/${forum.id}');
                },
                onToggle: () => _toggleMembership(forum),
              ),
            ),
        ],
      ],
    );
  }
}

class _ForumManageRow extends StatelessWidget {
  final Forum forum;
  final bool hasUnread;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  const _ForumManageRow({
    super.key,
    required this.forum,
    required this.hasUnread,
    required this.busy,
    required this.onTap,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final isLockedTrip = forum.isMember && forum.isTripLinked;

    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spaceSm),
      child: DesignCard(
        onTap: onTap,
        margin: EdgeInsets.zero,
        padding: EdgeInsets.all(tokens.spaceMd),
        child: Row(
          children: [
            _ForumAvatar(image: forum.image, isTripLinked: forum.isTripLinked),
            SizedBox(width: tokens.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: DesignText(
                          forum.name,
                          style: DesignTextStyle.body,
                          color: tokens.textHigh,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (hasUnread) ...[
                        SizedBox(width: tokens.spaceXs),
                        const DesignPulseDot(size: 8),
                      ],
                    ],
                  ),
                  SizedBox(height: tokens.spaceXs / 2),
                  DesignText(
                    [
                      '${forum.memberCount} Mitglieder',
                      if (forum.isTripLinked) 'Reise-Forum',
                    ].join(' · '),
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            if (isLockedTrip)
              const DesignChip(label: 'Reise', selected: true)
            else
              DesignButton(
                variant: forum.isMember
                    ? DesignButtonVariant.outlined
                    : DesignButtonVariant.filled,
                label: forum.isMember ? 'Abo' : 'Folgen',
                loading: busy,
                onPressed: busy ? null : onToggle,
                semanticLabel: forum.isMember
                    ? '${forum.name} deabonnieren'
                    : '${forum.name} abonnieren',
              ),
          ],
        ),
      ),
    );
  }
}

/// Öffnet ein Forum-Auswahl-Sheet (nur abonnierte Foren) zum Erstellen eines
/// neuen Beitrags von der Hauptseite aus.
Future<void> showForumPickerSheet(
  BuildContext context, {
  VoidCallback? onManageTap,
}) {
  return showDesignSheet<void>(
    context: context,
    child: _ForumPickerSheet(onManageTap: onManageTap),
  );
}

class _ForumPickerSheet extends StatefulWidget {
  final VoidCallback? onManageTap;

  const _ForumPickerSheet({this.onManageTap});

  @override
  State<_ForumPickerSheet> createState() => _ForumPickerSheetState();
}

class _ForumPickerSheetState extends State<_ForumPickerSheet> {
  List<Forum> _myForums = [];
  bool _loading = true;
  String? _error;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final forums = await AppScope.of(context).forum.listAll();
      if (!mounted) return;
      setState(() {
        _myForums = forums.where((f) => f.isMember).toList(growable: false);
        _loading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load forums for picker',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Foren konnten nicht geladen werden.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignText(
          'Forum für Beitrag wählen',
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
        SizedBox(height: tokens.spaceMd),
        if (_loading)
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceXl),
            child: Center(child: DesignSpinner(color: tokens.primary)),
          )
        else if (_error != null)
          Column(
            children: [
              DesignText(_error!, color: tokens.danger),
              SizedBox(height: tokens.spaceMd),
              DesignButton(label: 'Erneut versuchen', onPressed: _load),
            ],
          )
        else if (_myForums.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceMd),
            child: Column(
              children: [
                DesignText(
                  'Abonniere zuerst ein Forum, um einen Beitrag zu erstellen.',
                  color: tokens.textLow,
                ),
                SizedBox(height: tokens.spaceLg),
                DesignButton(
                  label: 'Foren entdecken',
                  icon: Icons.tune_rounded,
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onManageTap?.call();
                  },
                ),
              ],
            ),
          )
        else
          ..._myForums.map(
            (forum) => Padding(
              padding: EdgeInsets.only(bottom: tokens.spaceSm),
              child: DesignCard(
                onTap: () {
                  Navigator.pop(context);
                  context.go('/forum/${forum.id}/erstellen');
                },
                margin: EdgeInsets.zero,
                padding: EdgeInsets.all(tokens.spaceMd),
                child: Row(
                  children: [
                    _ForumAvatar(
                      image: forum.image,
                      isTripLinked: forum.isTripLinked,
                    ),
                    SizedBox(width: tokens.spaceMd),
                    Expanded(
                      child: DesignText(
                        forum.name,
                        style: DesignTextStyle.body,
                        color: tokens.textHigh,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: tokens.textLow),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ForumAvatar extends StatelessWidget {
  final String? image;
  final bool isTripLinked;

  const _ForumAvatar({required this.image, required this.isTripLinked});

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignAdaptiveImage(
      source: image,
      width: 40,
      height: 40,
      fit: BoxFit.cover,
      enableHd: false,
      borderRadius: BorderRadius.circular(tokens.radiusSm),
      placeholder: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: tokens.primary.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(tokens.radiusSm),
        ),
        child: Icon(
          isTripLinked ? Icons.luggage_rounded : Icons.forum_rounded,
          size: 20,
          color: tokens.primary,
        ),
      ),
    );
  }
}
