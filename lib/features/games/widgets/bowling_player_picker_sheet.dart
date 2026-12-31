import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../user/models/user_models.dart';

/// Ergebnis der Spielerwahl: entweder ein Beyond-Nutzer oder ein Gastname.
class BowlingPickedPlayer {
  const BowlingPickedPlayer.user({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
  }) : guestName = null;

  const BowlingPickedPlayer.guest(this.guestName)
    : userId = null,
      displayName = null,
      avatarUrl = null;

  final String? userId;
  final String? displayName;
  final String? avatarUrl;
  final String? guestName;

  bool get isGuest => userId == null;
}

Future<BowlingPickedPlayer?> showBowlingPlayerPicker(
  BuildContext context, {
  Set<String> excludedUserIds = const <String>{},
  bool allowGuest = true,
  String title = 'Spieler hinzufügen',
}) {
  return showDesignSheet<BowlingPickedPlayer>(
    context: context,
    child: _BowlingPlayerPickerSheet(
      excludedUserIds: excludedUserIds,
      allowGuest: allowGuest,
      title: title,
    ),
  );
}

class _BowlingPlayerPickerSheet extends StatefulWidget {
  const _BowlingPlayerPickerSheet({
    required this.excludedUserIds,
    required this.allowGuest,
    required this.title,
  });

  final Set<String> excludedUserIds;
  final bool allowGuest;
  final String title;

  @override
  State<_BowlingPlayerPickerSheet> createState() =>
      _BowlingPlayerPickerSheetState();
}

class _BowlingPlayerPickerSheetState extends State<_BowlingPlayerPickerSheet> {
  final TextEditingController _search = TextEditingController();
  final TextEditingController _guestName = TextEditingController();
  int _tab = 0;
  List<UserBasePublic> _users = const <UserBasePublic>[];
  bool _loading = true;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _guestName.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await AppScope.of(context).user.listAll();
      final filtered =
          list.where((u) => !widget.excludedUserIds.contains(u.id)).toList()
            ..sort(
              (a, b) => a.displayName.toLowerCase().compareTo(
                b.displayName.toLowerCase(),
              ),
            );
      if (!mounted) return;
      setState(() {
        _users = filtered;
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
    final query = _search.text.trim().toLowerCase();
    final visible = query.isEmpty
        ? _users
        : _users
              .where((u) => u.displayName.toLowerCase().contains(query))
              .toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesignText(widget.title, style: DesignTextStyle.subtitle),
          SizedBox(height: tokens.spaceMd),
          if (widget.allowGuest) ...<Widget>[
            DesignTabBar(
              size: DesignTabBarSize.compact,
              index: _tab,
              onChanged: (i) => setState(() => _tab = i),
              items: const <DesignTabBarItem>[
                DesignTabBarItem(label: 'Spieler', icon: Icons.person_rounded),
                DesignTabBarItem(
                  label: 'Gast',
                  icon: Icons.person_outline_rounded,
                ),
              ],
            ),
            SizedBox(height: tokens.spaceMd),
          ],
          if (_tab == 0) ...<Widget>[
            DesignTextField(
              hint: 'Namen suchen',
              controller: _search,
              prefixIcon: Icons.search_rounded,
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: tokens.spaceSm),
            if (_loading)
              Padding(
                padding: EdgeInsets.symmetric(vertical: tokens.spaceXl),
                child: Center(child: DesignSpinner(color: tokens.primary)),
              )
            else if (visible.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
                child: DesignText(
                  'Keine passenden Nutzer gefunden.',
                  style: DesignTextStyle.body,
                  color: tokens.textLow,
                  textAlign: TextAlign.center,
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final user = visible[index];
                    return DesignListTile(
                      leading: DesignAvatar(
                        imageUrl: user.image,
                        name: user.displayName,
                        size: 36,
                      ),
                      title: user.displayName,
                      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                      onTap: () => Navigator.of(context).pop(
                        BowlingPickedPlayer.user(
                          userId: user.id,
                          displayName: user.displayName,
                          avatarUrl: user.image,
                        ),
                      ),
                    );
                  },
                ),
              ),
          ] else ...<Widget>[
            DesignTextField(
              label: 'Gastname',
              hint: 'z. B. Tim',
              controller: _guestName,
              maxLength: 80,
              onSubmitted: (_) => _submitGuest(),
            ),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              'Gäste erscheinen im Scoreboard, zählen aber nicht in Rangliste '
              'oder Erfolge.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceLg),
            DesignButton(
              label: 'Gast hinzufügen',
              icon: Icons.person_add_rounded,
              fullWidth: true,
              onPressed: _submitGuest,
            ),
          ],
        ],
      ),
    );
  }

  void _submitGuest() {
    final name = _guestName.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(BowlingPickedPlayer.guest(name));
  }
}
