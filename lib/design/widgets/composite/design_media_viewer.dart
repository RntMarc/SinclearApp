import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/press_scale.dart';

/// Unified dark-canvas fullscreen media viewer (photos, chat images, recipe
/// images, tickets).
///
/// Uses the dark media-viewer overlay palette from [DesignTokens]
/// (`mediaBackdrop`, `mediaScrim`, `mediaForeground`, `mediaForegroundMuted`)
/// so viewers never hardcode `Colors.black`/`Colors.white*`. Supports horizontal
/// swipe between pages, optional title or `1 / n` counter, custom trailing
/// actions, and an optional bottom footer builder (e.g. caption / attribution).
class DesignMediaViewer extends StatefulWidget {
  const DesignMediaViewer({
    required this.itemCount,
    required this.itemBuilder,
    this.initialIndex = 0,
    this.title,
    this.showCounter = true,
    this.actions,
    this.footerBuilder,
    this.onPageChanged,
    super.key,
  }) : assert(itemCount > 0);

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final int initialIndex;

  /// Optional fixed header title (e.g. ticket name). When omitted and
  /// [itemCount] > 1 with [showCounter] == true, shows `current / total`.
  final String? title;

  /// Shows `n / total` in the top bar when [itemCount] > 1.
  final bool showCounter;

  /// Optional trailing action buttons in the top overlay bar.
  final List<Widget>? actions;

  /// Optional bottom overlay builder for the currently visible page index.
  final Widget? Function(BuildContext context, int index)? footerBuilder;

  final ValueChanged<int>? onPageChanged;

  @override
  State<DesignMediaViewer> createState() => _DesignMediaViewerState();
}

class _DesignMediaViewerState extends State<DesignMediaViewer> {
  late final PageController _pageController;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.itemCount - 1);
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final footer = widget.footerBuilder?.call(context, _index);
    final headerText =
        widget.title ??
        (widget.showCounter && widget.itemCount > 1
            ? '${_index + 1} / ${widget.itemCount}'
            : null);

    return ColoredBox(
      color: tokens.mediaBackdrop,
      child: Stack(
        children: <Widget>[
          PageView.builder(
            controller: _pageController,
            itemCount: widget.itemCount,
            onPageChanged: (next) {
              setState(() => _index = next);
              widget.onPageChanged?.call(next);
            },
            itemBuilder: (context, index) => Center(
              child: widget.itemBuilder(context, index),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    tokens.mediaScrim,
                    tokens.mediaBackdrop.withValues(alpha: 0),
                  ],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.spaceLg,
                    vertical: tokens.spaceSm,
                  ),
                  child: Row(
                    children: <Widget>[
                      PressScale(
                        onTap: () => Navigator.of(context).maybePop(),
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                        semanticLabel: 'Schließen',
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: tokens.mediaScrim,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.close_rounded,
                            color: tokens.mediaForeground,
                            size: 22,
                          ),
                        ),
                      ),
                      if (headerText != null) ...<Widget>[
                        SizedBox(width: tokens.spaceMd),
                        Expanded(
                          child: DesignText(
                            headerText,
                            style: DesignTextStyle.subtitle,
                            color: tokens.mediaForeground,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ] else
                        const Spacer(),
                      if (widget.actions != null) ...widget.actions!,
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (footer != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: <Color>[
                      tokens.mediaScrim,
                      tokens.mediaBackdrop.withValues(alpha: 0),
                    ],
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: EdgeInsets.all(tokens.spaceLg),
                    child: footer,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
