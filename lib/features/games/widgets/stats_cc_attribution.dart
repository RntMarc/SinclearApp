import 'package:material_ui/material_ui.dart';

import '../../../core/utils/url_helper.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/press_scale.dart';

/// Pflicht-Attribution für Daten der stats.cc API (Sandbox, Free, Hobby, Pro).
///
/// Gemäß https://developers.stats.cc/attribution:
/// - Text „Powered by stats.cc“ (≥ 12 px, ohne Hover/Klick/Scrollen sichtbar)
/// - Verlinkt auf https://stats.cc bzw. bei Einzelspieler-Ansichten auf das
///   Profil des Spielers auf stats.cc.
class StatsCcAttribution extends StatelessWidget {
  const StatsCcAttribution({this.profileUrl, super.key});

  /// Optionale direkte Profil-URL auf stats.cc (nur bei Einzelspieler-Ansicht).
  final String? profileUrl;

  static const String _baseUrl = 'https://stats.cc';

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final target =
        (profileUrl != null && profileUrl!.startsWith('https://stats.cc/'))
        ? profileUrl!
        : _baseUrl;

    return PressScale(
      onTap: () => launchExternalUrl(target),
      borderRadius: BorderRadius.circular(tokens.radiusSm),
      semanticLabel: 'Powered by stats.cc',
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceXs, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.open_in_new_rounded, size: 13, color: tokens.primary),
            SizedBox(width: tokens.spaceXs),
            DesignText(
              'Powered by stats.cc',
              style: DesignTextStyle.label,
              color: tokens.primary,
            ),
          ],
        ),
      ),
    );
  }
}
