import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';

// Realistische EU-/Kfz-Kennzeichen-Farben (Domänen-Symbol analog Landesflagge).
const Color _euBlue = Color(0xFF003399);
const Color _plateSurface = Color(0xFFF7F8FA);
const Color _plateInk = Color(0xFF121418);
const Color _euInk = Color(0xFFFFFFFF);

/// Kompaktes Kennzeichen-Badge im EU-Stil für Listen, Picker, Pins und Suche.
class LicensePlateMiniBadge extends StatelessWidget {
  const LicensePlateMiniBadge({
    required this.code,
    this.countryCode = 'DE',
    this.caught = false,
    this.width = 72,
    this.height = 36,
    super.key,
  });

  final String code;
  final String countryCode;
  final bool caught;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final bandWidth = (width * 0.24).clamp(14.0, 20.0);
    final borderColor = caught ? tokens.success : _plateInk;
    final badgeCountry = countryCode == 'DE' ? 'D' : countryCode;

    return Semantics(
      label: 'Kennzeichen $code (${caught ? 'gesammelt' : 'offen'})',
      excludeSemantics: true,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: _plateSurface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: borderColor, width: caught ? 2.0 : 1.5),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4.5),
          child: Row(
            children: <Widget>[
              Container(
                width: bandWidth,
                height: double.infinity,
                color: _euBlue,
                alignment: Alignment.bottomCenter,
                padding: const EdgeInsets.only(bottom: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFFFCC00),
                            width: 1.2,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      badgeCountry,
                      style: const TextStyle(
                        color: _euInk,
                        fontWeight: FontWeight.w800,
                        fontSize: 8.5,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        code,
                        maxLines: 1,
                        style: const TextStyle(
                          color: _plateInk,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          letterSpacing: 0.6,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Großes Kennzeichen-Schild für die Detailansicht.
class LicensePlateLargeBadge extends StatelessWidget {
  const LicensePlateLargeBadge({
    required this.code,
    this.countryCode = 'DE',
    this.caught = false,
    super.key,
  });

  final String code;
  final String countryCode;
  final bool caught;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final badgeCountry = countryCode == 'DE' ? 'D' : countryCode;
    final borderColor = caught ? tokens.success : _plateInk;

    return Semantics(
      label: 'Kennzeichen $code',
      excludeSemantics: true,
      child: Container(
        height: 68,
        constraints: const BoxConstraints(minWidth: 186),
        decoration: BoxDecoration(
          color: _plateSurface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: 3),
          boxShadow: tokens.surfaceShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 34,
                height: double.infinity,
                color: _euBlue,
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Container(
                      width: 15,
                      height: 15,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFFFCC00),
                          width: 1.8,
                        ),
                      ),
                    ),
                    Text(
                      badgeCountry,
                      style: const TextStyle(
                        color: _euInk,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Text(
                  code,
                  style: const TextStyle(
                    color: _plateInk,
                    fontWeight: FontWeight.w900,
                    fontSize: 34,
                    letterSpacing: 1.8,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Einfaches Deutschland-/Länder-Emblem im runden Kreis (Theme-konform).
class LicensePlateCountryEmblem extends StatelessWidget {
  const LicensePlateCountryEmblem({
    required this.countryCode,
    this.size = 38,
    super.key,
  });

  final String countryCode;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (countryCode.toUpperCase() == 'DE') {
      return Semantics(
        label: 'Deutschland',
        excludeSemantics: true,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: tokens.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: const Column(
            children: <Widget>[
              Expanded(child: ColoredBox(color: Color(0xFF1A1A1A))),
              Expanded(child: ColoredBox(color: Color(0xFFDD0000))),
              Expanded(child: ColoredBox(color: Color(0xFFFFCE00))),
            ],
          ),
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: tokens.primary),
      alignment: Alignment.center,
      child: DesignText(
        countryCode.toUpperCase(),
        style: DesignTextStyle.label,
        color: DesignTokens.contrastForeground(tokens.primary),
        linkify: false,
      ),
    );
  }
}
