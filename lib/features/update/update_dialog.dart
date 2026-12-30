import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/app_update_info.dart';
import '../../design/theme/design_theme.dart';
import '../../design/widgets/composite/design_bottom_sheet.dart';
import '../../design/widgets/foundation/design_text.dart';
import '../../design/widgets/primitives/design_button.dart';
import '../../design/widgets/primitives/design_progress_bar.dart';

class _ChangelogBullets extends StatelessWidget {
  final List<String> entries;

  const _ChangelogBullets({required this.entries});

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: entries
          .map(
            (entry) => Padding(
              padding: EdgeInsets.only(bottom: tokens.spaceXs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DesignText(
                    '• ',
                    style: DesignTextStyle.body,
                    color: tokens.textHigh,
                  ),
                  Expanded(
                    child: DesignText(
                      entry,
                      style: DesignTextStyle.body,
                      color: tokens.textHigh,
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}

/// Bottom sheet displaying one or more release changelogs.
class ChangelogSheet extends StatelessWidget {
  final List<AppChangelogEntry> entries;
  final bool isWhatsNew;

  const ChangelogSheet({
    super.key,
    required this.entries,
    this.isWhatsNew = false,
  });

  /// Opens the changelog sheet via [showDesignSheet].
  static Future<void> show(
    BuildContext context, {
    required List<AppChangelogEntry> entries,
    bool isWhatsNew = false,
  }) {
    return showDesignSheet<void>(
      context: context,
      child: ChangelogSheet(entries: entries, isWhatsNew: isWhatsNew),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final dateFormat = DateFormat('dd.MM.yyyy');
    final maxListHeight = MediaQuery.sizeOf(context).height * 0.55;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesignText(
          isWhatsNew ? 'Was ist neu' : 'Changelog',
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
        SizedBox(height: tokens.spaceMd),
        if (entries.isEmpty)
          DesignText(
            'Noch keine Changelog-Einträge vorhanden.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          )
        else
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxListHeight),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < entries.length; i++) ...[
                    if (i > 0) SizedBox(height: tokens.spaceMd),
                    Row(
                      children: [
                        Expanded(
                          child: DesignText(
                            'Version ${entries[i].version}',
                            style: DesignTextStyle.body,
                            color: tokens.primary,
                          ),
                        ),
                        if (entries[i].releasedAt != null)
                          DesignText(
                            dateFormat.format(entries[i].releasedAt!),
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                          ),
                      ],
                    ),
                    SizedBox(height: tokens.spaceXs),
                    _ChangelogBullets(entries: entries[i].changelog),
                  ],
                ],
              ),
            ),
          ),
        SizedBox(height: tokens.spaceLg),
        DesignButton(
          variant: DesignButtonVariant.filled,
          label: isWhatsNew ? 'Verstanden' : 'Schließen',
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

class UpdateDialog extends StatefulWidget {
  final AppUpdateInfo updateInfo;
  final Future<void> Function(UpdateDialogState dialog) onDownload;

  const UpdateDialog({
    super.key,
    required this.updateInfo,
    required this.onDownload,
  });

  static Future<bool?> show(
    BuildContext context, {
    required AppUpdateInfo updateInfo,
    required Future<void> Function(UpdateDialogState dialog) onDownload,
  }) {
    return showDesignSheet<bool>(
      context: context,
      child: UpdateDialog(updateInfo: updateInfo, onDownload: onDownload),
    );
  }

  @override
  State<UpdateDialog> createState() => UpdateDialogState();
}

class UpdateDialogState extends State<UpdateDialog> {
  double? _progress;
  String? _error;
  bool _downloading = false;

  void setProgress(double value) {
    setState(() => _progress = value);
  }

  void setError(String message) {
    setState(() {
      _error = message;
      _downloading = false;
    });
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
            'Update verfügbar',
            style: DesignTextStyle.subtitle,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignText(
            'Version ${widget.updateInfo.version}',
            style: DesignTextStyle.body,
            color: tokens.primary,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignText(
            'Was ist neu:',
            style: DesignTextStyle.body,
            color: tokens.textHigh,
          ),
          SizedBox(height: tokens.spaceSm),
          _ChangelogBullets(entries: widget.updateInfo.changelog),
          if (_downloading) ...[
            SizedBox(height: tokens.spaceMd),
            if (_progress != null)
              Column(
                children: [
                  DesignProgressBar(
                    value: _progress,
                    semanticLabel: 'Download-Fortschritt',
                  ),
                  SizedBox(height: tokens.spaceSm),
                  DesignText(
                    '${(_progress! * 100).toInt()}%',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              )
            else
              const DesignProgressBar(semanticLabel: 'Download läuft'),
          ],
          if (_error != null) ...[
            SizedBox(height: tokens.spaceMd),
            DesignText(
              _error!,
              style: DesignTextStyle.body,
              color: tokens.danger,
            ),
          ],
          SizedBox(height: tokens.spaceLg),
          if (!_downloading)
            Row(
              children: [
                Expanded(
                  child: DesignButton(
                    variant: DesignButtonVariant.outlined,
                    label: 'Später',
                    onPressed: () => Navigator.pop(context, false),
                  ),
                ),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: DesignButton(
                    variant: DesignButtonVariant.filled,
                    label: 'Herunterladen',
                    onPressed: () async {
                      setState(() => _downloading = true);
                      await widget.onDownload(this);
                    },
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
