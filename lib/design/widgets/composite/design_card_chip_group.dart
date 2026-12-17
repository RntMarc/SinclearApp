import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/press_scale.dart';

/// An item displayed in a [DesignCardChipGroup].
class DesignCardChipItem {
  const DesignCardChipItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
}

/// Horizontal scrollable group of compact card-style chips.
///
/// Uses an intrinsic-height horizontal [SingleChildScrollView] so large system
/// text scales never overflow vertically. When [initialScrollIndex] is set,
/// scrolls smoothly into view on initial layout.
class DesignCardChipGroup extends StatefulWidget {
  const DesignCardChipGroup({
    required this.items,
    this.initialScrollIndex,
    super.key,
  });

  final List<DesignCardChipItem> items;
  final int? initialScrollIndex;

  @override
  State<DesignCardChipGroup> createState() => _DesignCardChipGroupState();
}

class _DesignCardChipGroupState extends State<DesignCardChipGroup> {
  final _scrollController = ScrollController();
  final _itemKeys = <int, GlobalKey>{};
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    _scheduleScrollIfNeeded();
  }

  @override
  void didUpdateWidget(DesignCardChipGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialScrollIndex != oldWidget.initialScrollIndex) {
      _scrolled = false;
      _itemKeys.clear();
      _scheduleScrollIfNeeded();
    }
  }

  void _scheduleScrollIfNeeded() {
    if (widget.initialScrollIndex == null || _scrolled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToIndex());
  }

  void _scrollToIndex() {
    if (_scrolled || !mounted) return;
    final index = widget.initialScrollIndex!;
    if (index >= widget.items.length) return;
    _scrolled = true;
    final key = _itemKeys[index];
    final ctx = key?.currentContext;
    if (ctx == null || ctx.findRenderObject() == null) return;
    final tokens = DesignTheme.of(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : tokens.durationNormal;
    Scrollable.ensureVisible(ctx, alignment: 0.1, duration: duration);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return SingleChildScrollView(
      controller: _scrollController,
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceSm,
        tokens.spaceLg,
        tokens.spaceXs,
      ),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < widget.items.length; i++) ...<Widget>[
            if (i > 0) SizedBox(width: tokens.spaceSm),
            _CardChip(
              key: _itemKeys.putIfAbsent(i, () => GlobalKey()),
              item: widget.items[i],
            ),
          ],
        ],
      ),
    );
  }
}

class _CardChip extends StatelessWidget {
  const _CardChip({super.key, required this.item});

  final DesignCardChipItem item;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final bg = item.selected ? tokens.primary : tokens.surface;
    final fg = item.selected ? tokens.onPrimary : tokens.textHigh;
    final radius = BorderRadius.circular(tokens.radiusLg);

    return PressScale(
      onTap: item.onTap,
      borderRadius: radius,
      semanticLabel: item.label,
      semanticButton: true,
      semanticSelected: item.selected,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spaceMd,
          vertical: tokens.spaceSm,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: item.selected
              ? null
              : Border.all(color: tokens.border.withValues(alpha: 0.5)),
          boxShadow: item.selected ? tokens.glowShadow : tokens.surfaceShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            DesignText(
              item.icon,
              style: DesignTextStyle.body,
              color: fg,
              linkify: false,
            ),
            SizedBox(width: tokens.spaceXs),
            DesignText(item.label, style: DesignTextStyle.label, color: fg),
          ],
        ),
      ),
    );
  }
}
