import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/license_plate_models.dart';

/// Öffnet ein Such-Sheet zur Auswahl eines Spielers aus der Rangliste.
Future<LicensePlateLeaderboardEntry?> showLicensePlatePlayerPicker(
  BuildContext context, {
  required List<LicensePlateLeaderboardEntry> players,
  String title = 'Spieler auswählen',
  Set<String> excludedUserIds = const <String>{},
  String? selectedUserId,
}) {
  final available = players
      .where((p) => !excludedUserIds.contains(p.userId))
      .toList();
  return showDesignSheet<LicensePlateLeaderboardEntry>(
    context: context,
    child: _LicensePlatePlayerPickerSheet(
      title: title,
      players: available,
      selectedUserId: selectedUserId,
    ),
  );
}

class _LicensePlatePlayerPickerSheet extends StatefulWidget {
  const _LicensePlatePlayerPickerSheet({
    required this.title,
    required this.players,
    this.selectedUserId,
  });

  final String title;
  final List<LicensePlateLeaderboardEntry> players;
  final String? selectedUserId;

  @override
  State<_LicensePlatePlayerPickerSheet> createState() =>
      _LicensePlatePlayerPickerSheetState();
}

class _LicensePlatePlayerPickerSheetState
    extends State<_LicensePlatePlayerPickerSheet> {
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final q = _query.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.players
        : widget.players
              .where((p) => p.name.toLowerCase().contains(q))
              .toList();

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.58,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DesignText(widget.title, style: DesignTextStyle.subtitle),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            controller: _query,
            hint: 'Spieler suchen…',
            prefixIcon: Icons.search_rounded,
            onChanged: (_) => setState(() {}),
          ),
          SizedBox(height: tokens.spaceMd),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: DesignText(
                      'Keine passenden Spieler gefunden.',
                      style: DesignTextStyle.body,
                      color: tokens.textLow,
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const DesignDivider(),
                    itemBuilder: (ctx, idx) {
                      final entry = filtered[idx];
                      final isSelected = entry.userId == widget.selectedUserId;
                      return DesignListTile(
                        padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                        selected: isSelected,
                        leading: DesignAvatar(
                          imageUrl: entry.image,
                          name: entry.name,
                          size: 36,
                        ),
                        title: entry.name,
                        subtitle: 'Platz ${entry.rank}',
                        trailing: DesignBadge(
                          label: '${entry.score}',
                          color: isSelected
                              ? tokens.primary
                              : tokens.surfaceVariant,
                        ),
                        onTap: () => Navigator.of(ctx).pop(entry),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
