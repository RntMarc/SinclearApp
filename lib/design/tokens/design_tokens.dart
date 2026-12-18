import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// Abstract design tokens for the custom (non-Material) design system.
///
/// Every visual decision in the widget catalog is driven by these values, so
/// nothing is hard-coded in widgets. Concrete variants ([MateriaPopTokens],
/// [AuroraGlassTokens], [LiquidPulseTokens], [SolsticeTokens], [CustomTokens])
/// supply light and dark instances.
///
/// The values are intentionally exposed as named getters (variables) so the
/// whole palette can be retuned from a single place.
abstract class DesignTokens {
  const DesignTokens(this.brightness);

  /// Default accent color used when [DesignVariant.custom] has no saved choice.
  static const Color defaultCustomAccent = Color(0xFF0064EA);

  /// Whether these tokens describe the dark or light appearance.
  final Brightness brightness;

  bool get isDark => brightness == Brightness.dark;

  // ---------------------------------------------------------------------------
  // Contrast utilities
  // ---------------------------------------------------------------------------

  /// Contrast ratio between [a] and [b] per WCAG 2.x (1.0 .. 21.0).
  static double contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final lighter = math.max(l1, l2);
    final darker = math.min(l1, l2);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Picks a high-contrast foreground color for an arbitrary [background],
  /// guaranteeing at least 4.5:1 WCAG AA contrast across the entire color space.
  static Color contrastForeground(Color background) {
    const dark = Color(0xFF1A1A2E);
    const pureBlack = Color(0xFF000000);
    const light = Color(0xFFFFFFFF);
    final darkRatio = contrastRatio(dark, background);
    final lightRatio = contrastRatio(light, background);
    if (darkRatio >= lightRatio) {
      return darkRatio >= 4.5 ? dark : pureBlack;
    }
    return lightRatio >= 4.5 ? light : pureBlack;
  }

  // ---------------------------------------------------------------------------
  // Color primitives (all referenced by variable, never hard-coded elsewhere)
  // ---------------------------------------------------------------------------

  /// Page background base color (gradient is preferred, see [backgroundGradient]).
  Color get background;

  /// Multi-stop background gradient painted by [DesignSurface].
  Gradient get backgroundGradient;

  /// Raised surface color for cards and sheets.
  Color get surface;

  /// Secondary surface tint used for insets and chips.
  Color get surfaceVariant;

  /// Primary brand color (buttons, active states).
  Color get primary;

  /// Foreground color (text & icons) that sits on top of [primary].
  Color get onPrimary;

  /// Secondary brand color.
  Color get secondary;

  /// Foreground color (text & icons) that sits on top of [secondary].
  Color get onSecondary;

  /// First accent color (gradients, decorative patterns).
  Color get accentA;

  /// Second accent color.
  Color get accentB;

  /// High-emphasis text color.
  Color get textHigh;

  /// Low-emphasis / hint text color.
  Color get textLow;

  /// Hairline border color.
  Color get border;

  /// Subtle divider color.
  Color get divider;

  /// Glow color used for shadows on accent elements.
  Color get glow;

  /// Focus outline ring color for keyboard navigation.
  Color get focusRing => primary;

  /// Subtle translucent tint shown on pointer hover.
  Color get hoverOverlay =>
      (isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000)).withValues(
        alpha: isDark ? 0.08 : 0.05,
      );

  /// Background tint for disabled filled controls.
  Color get disabledBackground => surfaceVariant;

  /// Foreground color for disabled controls (text & icons).
  Color get disabledForeground => textLow;

  /// Positive semantic color.
  Color get success;

  /// Warning semantic color.
  Color get warning;

  /// Danger semantic color.
  Color get danger;

  /// Perceptually distinct categorical palette for multi-series and donut
  /// charts. Chosen to avoid hue collisions across all themes (including
  /// monochrome [CustomTokens] or warm palettes like [SolsticeTokens]).
  List<Color> get chartPalette => isDark
      ? const <Color>[
          Color(0xFF60A5FA), // Blue
          Color(0xFFFBBF24), // Amber
          Color(0xFF34D399), // Emerald
          Color(0xFFF87171), // Red
          Color(0xFFA78BFA), // Violet
          Color(0xFF22D3EE), // Cyan
          Color(0xFFA3E635), // Lime
          Color(0xFFF472B6), // Pink
        ]
      : const <Color>[
          Color(0xFF2563EB), // Blue
          Color(0xFFCA8A04), // Amber / Gold
          Color(0xFF059669), // Emerald
          Color(0xFFDC2626), // Red
          Color(0xFF7C3AED), // Violet
          Color(0xFF0891B2), // Cyan
          Color(0xFF65A30D), // Lime
          Color(0xFFDB2777), // Pink
        ];

  // ---------------------------------------------------------------------------
  // Dark media-viewer overlay palette (photos, stories, chat images, tickets)
  // ---------------------------------------------------------------------------

  /// Solid dark backdrop behind fullscreen media.
  Color get mediaBackdrop => const Color(0xFF000000);

  /// Translucent dark scrim for chrome bars over fullscreen media.
  Color get mediaScrim => const Color(0xCC000000);

  /// High-contrast foreground (text/icons) over dark media backdrops.
  Color get mediaForeground => const Color(0xFFFFFFFF);

  /// Muted foreground (secondary metadata) over dark media backdrops.
  Color get mediaForegroundMuted => const Color(0xB3FFFFFF);

  /// Subtle foreground (progress tracks, hairlines) over dark media backdrops.
  Color get mediaForegroundSubtle => const Color(0x61FFFFFF);

  // ---------------------------------------------------------------------------
  // Radii (corner rounding)
  // ---------------------------------------------------------------------------

  double get radiusSm;
  double get radiusMd;
  double get radiusLg;
  double get radiusXl;

  /// Fully rounded pill radius.
  double get radiusPill;

  // ---------------------------------------------------------------------------
  // Spacing scale (8pt-ish grid)
  // ---------------------------------------------------------------------------

  double get spaceXs; // 4
  double get spaceSm; // 8
  double get spaceMd; // 12
  double get spaceLg; // 16
  double get spaceXl; // 24
  double get spaceXxl; // 32

  // ---------------------------------------------------------------------------
  // Motion / animation durations
  // ---------------------------------------------------------------------------

  /// Fast micro-interactions (press scale, hover transitions).
  Duration get durationFast => const Duration(milliseconds: 120);

  /// Standard state transitions (switches, tabs, floating headers).
  Duration get durationNormal => const Duration(milliseconds: 200);

  /// Larger surface transitions (dialogs, sheets).
  Duration get durationSlow => const Duration(milliseconds: 320);

  /// Ambient repeating pulse cycle (unread dots, pulse glow).
  Duration get durationPulse => const Duration(milliseconds: 1600);

  // ---------------------------------------------------------------------------
  // Effects
  // ---------------------------------------------------------------------------

  /// Opacity of the film-grain overlay (0..1). Applied punctually, never full screen.
  double get grainOpacity;

  /// Blur sigma used by frosted-glass surfaces.
  double get glassBlur;

  /// Fill opacity of glass surfaces (0..1). Higher = less background bleed-through.
  double get glassOpacity => 0.65;

  /// Blur radius used by neon glow shadows.
  double get glowBlur;

  /// Whether cards/sheets should default to a glass surface.
  bool get useGlass;

  // ---------------------------------------------------------------------------
  // Typography
  // ---------------------------------------------------------------------------

  String get fontFamily;

  TextStyle displayStyle(Color color) => _style(color, 30, FontWeight.w900);
  TextStyle titleStyle(Color color) => _style(color, 22, FontWeight.w700);
  TextStyle subtitleStyle(Color color) => _style(color, 18, FontWeight.w700);
  TextStyle bodyStyle(Color color) => _style(color, 15, FontWeight.w400);
  TextStyle labelStyle(Color color) => _style(color, 13, FontWeight.w600);

  TextStyle _style(Color color, double size, FontWeight weight) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      fontVariations: <FontVariation>[
        FontVariation('wght', weight.value.toDouble()),
      ],
      color: color,
      height: 1.35,
      decoration: TextDecoration.none,
    );
  }

  // ---------------------------------------------------------------------------
  // Elevation & shadows
  // ---------------------------------------------------------------------------

  /// Soft drop shadow for raised surfaces.
  List<BoxShadow> get surfaceShadow => <BoxShadow>[
    BoxShadow(
      color: const Color(0xFF000000).withValues(alpha: isDark ? 0.24 : 0.12),
      blurRadius: 18,
      offset: const Offset(0, 8),
    ),
  ];

  /// Colored glow shadow built around [glow].
  List<BoxShadow> get glowShadow => <BoxShadow>[
    BoxShadow(
      color: glow.withValues(alpha: 0.45),
      blurRadius: glowBlur,
      offset: const Offset(0, 6),
    ),
  ];
}
