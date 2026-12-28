import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import '../design_variant.dart';
import 'app_design.dart';
import '../tokens/design_tokens.dart';

export '../tokens/design_tokens.dart';

/// Optional callback supplied by the host app so catalog widgets (e.g.
/// [DesignAvatar]) can upgrade preview images to full quality without
/// importing feature/DI code into `lib/design/`.
typedef DesignMediaLoader = Future<Uint8List?> Function(String hash);

/// Optional callback supplied by the host app so [DesignAvatar] can read a
/// user's active On Fire level (`0..10`) without importing feature/DI code.
typedef DesignOnFireLevelLookup = int Function(String userId);

/// Provides the active [DesignVariant], resolved [DesignTokens], grain overlay
/// intensity, theme mode and custom accent color to the widget catalog.
/// Changing any notifier rebuilds every catalog widget that depends on it.
///
/// The scope is mounted once, near the app root (see [SinclearApp]), so the
/// selections survive navigation within a session. It intentionally does not
/// touch the rest of the app, which keeps using Material 3.
class DesignScope extends StatefulWidget {
  const DesignScope({
    required this.variant,
    this.grain,
    this.themeMode,
    this.customAccent,
    this.mediaLoader,
    this.onFireLevelLookup,
    this.onFireListenable,
    required this.child,
    super.key,
  });

  /// In-memory notifier holding the currently selected design variant.
  final ValueNotifier<DesignVariant> variant;

  /// In-memory notifier holding the grain intensity as a fraction (0..1).
  /// The actual overlay opacity is `value * tokens.grainOpacity`.
  /// Defaults to a fixed `0.0` (off) when omitted.
  final ValueNotifier<double>? grain;

  /// In-memory notifier holding the chosen [ThemeMode].
  /// Defaults to [ThemeMode.system] when omitted.
  final ValueNotifier<ThemeMode>? themeMode;

  /// In-memory notifier holding the user's custom accent color.
  /// Only used when [variant] is [DesignVariant.custom].
  final ValueNotifier<Color>? customAccent;

  /// Optional host callback to fetch full-quality media bytes by hash.
  final DesignMediaLoader? mediaLoader;

  /// Optional host callback returning a user's active On Fire level (`0..10`).
  final DesignOnFireLevelLookup? onFireLevelLookup;

  /// Optional listenable notified whenever cached On Fire levels change.
  final Listenable? onFireListenable;

  /// The widget tree that should consume the active design.
  final Widget child;

  /// Returns the optional host media loader, or `null` when none was wired.
  static DesignMediaLoader? mediaLoaderOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>()
        ?.mediaLoader;
  }

  /// Returns the optional On Fire level lookup callback.
  static DesignOnFireLevelLookup? onFireLevelLookupOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>()
        ?.onFireLevelLookup;
  }

  /// Returns the optional On Fire listenable.
  static Listenable? onFireListenableOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>()
        ?.onFireListenable;
  }

  /// The active variant (call inside build / from descendants).
  static DesignVariant variantOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>()!
        .variant;
  }

  /// The grain intensity fraction (0..1). Multiply by
  /// `tokens.grainOpacity` for the real overlay alpha.
  static double grainOpacityOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>()!
        .grainOpacity;
  }

  /// The underlying grain notifier, so controls (e.g. the settings slider)
  /// can update the intensity.
  static ValueNotifier<double> grainNotifierOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>()!
        .grain;
  }

  /// The active theme mode (system / light / dark).
  static ThemeMode themeModeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>()!
        .themeMode;
  }

  /// The underlying theme mode notifier, so controls (e.g. the segmented
  /// switch in settings) can change the mode.
  static ValueNotifier<ThemeMode> themeModeNotifierOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>()!
        .themeModeNotifier;
  }

  /// The current custom accent color (only meaningful when variant is
  /// [DesignVariant.custom]).
  static Color customAccentOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>()!
        .customAccent;
  }

  /// The underlying custom accent notifier, so controls (e.g. the color
  /// picker in settings) can update the color.
  static ValueNotifier<Color> customAccentNotifierOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>()!
        .customAccentNotifier;
  }

  /// The resolved tokens for the active variant and current brightness.
  ///
  /// Resolves brightness from [themeMode] and [MediaQuery.platformBrightnessOf]
  /// without touching Material's `Theme.of(context)`.
  static DesignTokens of(BuildContext context) {
    final tokens = maybeOf(context);
    assert(tokens != null, 'No DesignScope found in widget tree.');
    return tokens!;
  }

  /// Like [of], but returns `null` when no [DesignScope] ancestor exists.
  static DesignTokens? maybeOf(BuildContext context) {
    final inherited = context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>();
    if (inherited == null) return null;
    final brightness = switch (inherited.themeMode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
    };
    return AppDesign.resolve(
      inherited.variant,
      brightness,
      customAccent: inherited.customAccent,
    );
  }

  /// The underlying notifier, so controls (e.g. the design switcher) can
  /// change the active design.
  static ValueNotifier<DesignVariant> notifierOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_DesignInherited>()!
        .notifier;
  }

  @override
  State<DesignScope> createState() => _DesignScopeState();
}

class _DesignScopeState extends State<DesignScope> {
  late ValueNotifier<double> _grain;
  late ValueNotifier<ThemeMode> _themeMode;
  late ValueNotifier<Color> _customAccent;
  bool _ownsGrain = false;
  bool _ownsThemeMode = false;
  bool _ownsCustomAccent = false;

  @override
  void initState() {
    super.initState();
    _ownsGrain = widget.grain == null;
    _ownsThemeMode = widget.themeMode == null;
    _ownsCustomAccent = widget.customAccent == null;
    _grain = widget.grain ?? ValueNotifier<double>(0.0);
    _themeMode = widget.themeMode ?? ValueNotifier<ThemeMode>(ThemeMode.system);
    _customAccent =
        widget.customAccent ??
        ValueNotifier<Color>(DesignTokens.defaultCustomAccent);
    widget.variant.addListener(_onChanged);
    _grain.addListener(_onChanged);
    _themeMode.addListener(_onChanged);
    _customAccent.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant DesignScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.variant != widget.variant) {
      oldWidget.variant.removeListener(_onChanged);
      widget.variant.addListener(_onChanged);
    }
    if (oldWidget.grain != widget.grain) {
      _grain.removeListener(_onChanged);
      if (_ownsGrain) _grain.dispose();
      _ownsGrain = widget.grain == null;
      _grain = widget.grain ?? ValueNotifier<double>(0.0);
      _grain.addListener(_onChanged);
    }
    if (oldWidget.themeMode != widget.themeMode) {
      _themeMode.removeListener(_onChanged);
      if (_ownsThemeMode) _themeMode.dispose();
      _ownsThemeMode = widget.themeMode == null;
      _themeMode =
          widget.themeMode ?? ValueNotifier<ThemeMode>(ThemeMode.system);
      _themeMode.addListener(_onChanged);
    }
    if (oldWidget.customAccent != widget.customAccent) {
      _customAccent.removeListener(_onChanged);
      if (_ownsCustomAccent) _customAccent.dispose();
      _ownsCustomAccent = widget.customAccent == null;
      _customAccent =
          widget.customAccent ??
          ValueNotifier<Color>(DesignTokens.defaultCustomAccent);
      _customAccent.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    widget.variant.removeListener(_onChanged);
    _grain.removeListener(_onChanged);
    _themeMode.removeListener(_onChanged);
    _customAccent.removeListener(_onChanged);
    if (_ownsGrain) _grain.dispose();
    if (_ownsThemeMode) _themeMode.dispose();
    if (_ownsCustomAccent) _customAccent.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return _DesignInherited(
      variant: widget.variant.value,
      notifier: widget.variant,
      grainOpacity: _grain.value,
      grain: _grain,
      themeMode: _themeMode.value,
      themeModeNotifier: _themeMode,
      customAccent: _customAccent.value,
      customAccentNotifier: _customAccent,
      mediaLoader: widget.mediaLoader,
      onFireLevelLookup: widget.onFireLevelLookup,
      onFireListenable: widget.onFireListenable,
      child: widget.child,
    );
  }
}

class _DesignInherited extends InheritedWidget {
  const _DesignInherited({
    required this.variant,
    required this.notifier,
    required this.grainOpacity,
    required this.grain,
    required this.themeMode,
    required this.themeModeNotifier,
    required this.customAccent,
    required this.customAccentNotifier,
    required this.mediaLoader,
    required this.onFireLevelLookup,
    required this.onFireListenable,
    required super.child,
  });

  final DesignVariant variant;
  final ValueNotifier<DesignVariant> notifier;
  final double grainOpacity;
  final ValueNotifier<double> grain;
  final ThemeMode themeMode;
  final ValueNotifier<ThemeMode> themeModeNotifier;
  final Color customAccent;
  final ValueNotifier<Color> customAccentNotifier;
  final DesignMediaLoader? mediaLoader;
  final DesignOnFireLevelLookup? onFireLevelLookup;
  final Listenable? onFireListenable;

  @override
  bool updateShouldNotify(covariant _DesignInherited old) =>
      old.variant != variant ||
      old.grainOpacity != grainOpacity ||
      old.themeMode != themeMode ||
      old.customAccent != customAccent ||
      old.mediaLoader != mediaLoader ||
      old.onFireLevelLookup != onFireLevelLookup ||
      old.onFireListenable != onFireListenable;
}

/// Convenience alias. Catalog widgets read the active design via
/// `DesignTheme.of(context)`; the scope is mounted as [DesignScope].
typedef DesignTheme = DesignScope;
