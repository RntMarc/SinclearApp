import 'package:material_ui/material_ui.dart';

import '../../../../design/theme/design_theme.dart';
import '../../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../../design/widgets/composite/design_color_picker.dart';
import '../../../../design/widgets/foundation/design_text.dart';
import '../../../../design/widgets/primitives/design_button.dart';
import '../../../../design/widgets/primitives/design_chip.dart';
import '../../../../design/widgets/primitives/design_text_field.dart';
import '../../../../design/widgets/primitives/press_scale.dart';
import '../models/story_editor_models.dart';

/// Öffnet das Vollbild-Eingabe-Overlay zum Erstellen oder Bearbeiten einer
/// [StoryTextLayer] (inkl. Hintergrund-Stil, Snapchat-Balken, Ausrichtung und
/// Farbauswahl).
Future<StoryTextLayer?> showStoryTextEditorOverlay(
  BuildContext context, {
  StoryTextLayer? existing,
  String? newLayerId,
}) {
  return Navigator.of(context, rootNavigator: true).push<StoryTextLayer>(
    PageRouteBuilder<StoryTextLayer>(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: DesignTheme.of(context).durationFast,
      reverseTransitionDuration: DesignTheme.of(context).durationFast,
      pageBuilder: (ctx, animation, _) {
        final disableAnimations = MediaQuery.disableAnimationsOf(ctx);
        final child = _StoryTextEditorOverlay(
          existing: existing,
          newLayerId:
              newLayerId ?? 'text_${DateTime.now().microsecondsSinceEpoch}',
        );
        if (disableAnimations) return child;
        return FadeTransition(opacity: animation, child: child);
      },
    ),
  );
}

/// Wiederverwendbare horizontale Farbauswahl-Leiste (Schnellfarben +
/// vollständiger [DesignColorPicker] im Bottom Sheet).
class StoryColorPaletteBar extends StatelessWidget {
  const StoryColorPaletteBar({
    required this.selectedColor,
    required this.onColorSelected,
    super.key,
  });

  final Color selectedColor;
  final ValueChanged<Color> onColorSelected;

  Future<void> _openFullColorPicker(BuildContext context) async {
    var tempColor = selectedColor;
    final picked = await showDesignSheet<Color>(
      context: context,
      child: StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final tokens = DesignTheme.of(sheetCtx);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DesignText('Farbe wählen', style: DesignTextStyle.subtitle),
              SizedBox(height: tokens.spaceLg),
              DesignColorPicker(
                initialColor: tempColor,
                onChanged: (c) => setSheetState(() => tempColor = c),
              ),
              SizedBox(height: tokens.spaceLg),
              Row(
                children: [
                  Expanded(
                    child: DesignButton(
                      variant: DesignButtonVariant.outlined,
                      label: 'Abbrechen',
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: DesignButton(
                      variant: DesignButtonVariant.filled,
                      label: 'Übernehmen',
                      onPressed: () => Navigator.of(sheetCtx).pop(tempColor),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
    if (picked != null) {
      onColorSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final isQuickSelected = kStoryQuickColors.any(
      (c) => c.toARGB32() == selectedColor.toARGB32(),
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      child: Row(
        children: [
          for (var i = 0; i < kStoryQuickColors.length; i++) ...[
            if (i > 0) SizedBox(width: tokens.spaceXs),
            _ColorSwatchButton(
              color: kStoryQuickColors[i],
              selected:
                  kStoryQuickColors[i].toARGB32() == selectedColor.toARGB32(),
              semanticLabel: 'Farbe ${i + 1}',
              onTap: () => onColorSelected(kStoryQuickColors[i]),
            ),
          ],
          SizedBox(width: tokens.spaceSm),
          PressScale(
            onTap: () => _openFullColorPicker(context),
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            semanticLabel: 'Eigene Farbe wählen',
            semanticSelected: !isQuickSelected,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: DesignColorPicker.hueGradient,
                    border: Border.all(
                      color: !isQuickSelected
                          ? tokens.mediaForeground
                          : tokens.mediaForegroundSubtle,
                      width: !isQuickSelected ? 2.5 : 1.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.palette_rounded,
                    size: 16,
                    color: tokens.mediaForeground,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ColorSwatchButton extends StatelessWidget {
  const _ColorSwatchButton({
    required this.color,
    required this.selected,
    required this.semanticLabel,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final checkColor = DesignTokens.contrastForeground(color);
    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      semanticLabel: semanticLabel,
      semanticSelected: selected,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Container(
            width: selected ? 32 : 28,
            height: selected ? 32 : 28,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected
                    ? tokens.mediaForeground
                    : tokens.mediaForegroundSubtle,
                width: selected ? 2.5 : 1.5,
              ),
            ),
            alignment: Alignment.center,
            child: selected
                ? Icon(Icons.check_rounded, size: 16, color: checkColor)
                : null,
          ),
        ),
      ),
    );
  }
}

class _StoryTextEditorOverlay extends StatefulWidget {
  const _StoryTextEditorOverlay({
    required this.existing,
    required this.newLayerId,
  });

  final StoryTextLayer? existing;
  final String newLayerId;

  @override
  State<_StoryTextEditorOverlay> createState() =>
      _StoryTextEditorOverlayState();
}

class _StoryTextEditorOverlayState extends State<_StoryTextEditorOverlay> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  late StoryTextStyleMode _styleMode;
  late TextAlign _align;
  late Color _color;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _controller = TextEditingController(text: existing?.text ?? '');
    _focusNode = FocusNode();
    _styleMode = existing?.styleMode ?? StoryTextStyleMode.translucent;
    _align = existing?.align ?? TextAlign.center;
    _color = existing?.color ?? kStoryQuickColors.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _cycleAlign() {
    setState(() {
      _align = switch (_align) {
        TextAlign.left => TextAlign.center,
        TextAlign.center => TextAlign.right,
        _ => TextAlign.left,
      };
    });
  }

  IconData get _alignIcon => switch (_align) {
    TextAlign.left => Icons.format_align_left_rounded,
    TextAlign.right => Icons.format_align_right_rounded,
    _ => Icons.format_align_center_rounded,
  };

  String get _alignLabel => switch (_align) {
    TextAlign.left => 'Links',
    TextAlign.right => 'Rechts',
    _ => 'Zentriert',
  };

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final existing = widget.existing;
    final isBar = _styleMode == StoryTextStyleMode.snapchatBar;
    final result = StoryTextLayer(
      id: existing?.id ?? widget.newLayerId,
      x: isBar ? 0.5 : (existing?.x ?? 0.5),
      y: existing?.y ?? 0.5,
      scale: existing?.scale ?? 1.0,
      rotation: isBar ? 0.0 : (existing?.rotation ?? 0.0),
      text: trimmed,
      color: _color,
      styleMode: _styleMode,
      align: _align,
    );
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final previewText = _controller.text.trim().isEmpty
        ? 'Dein Text …'
        : _controller.text.trim();

    final isSolid = _styleMode == StoryTextStyleMode.solid;
    final isBar = _styleMode == StoryTextStyleMode.snapchatBar;
    final isTranslucent = _styleMode == StoryTextStyleMode.translucent;

    final previewBg = isSolid
        ? _color
        : isBar
        ? tokens.mediaScrim
        : isTranslucent
        ? (_color.computeLuminance() > 0.45
              ? tokens.mediaScrim
              : tokens.mediaForeground.withValues(alpha: 0.85))
        : null;
    final previewFg = isSolid
        ? DesignTokens.contrastForeground(_color)
        : _color;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: tokens.mediaBackdrop.withValues(alpha: 0.86),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.spaceLg,
                  vertical: tokens.spaceSm,
                ),
                child: Wrap(
                  spacing: tokens.spaceSm,
                  runSpacing: tokens.spaceXs,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DesignButton(
                      variant: DesignButtonVariant.ghost,
                      label: 'Abbrechen',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DesignChip(
                          label: _styleMode.label,
                          selected: true,
                          semanticLabel: 'Text-Stil: ${_styleMode.label}',
                          onTap: () =>
                              setState(() => _styleMode = _styleMode.next),
                        ),
                        SizedBox(width: tokens.spaceXs),
                        PressScale(
                          onTap: _cycleAlign,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                          semanticLabel: 'Ausrichtung: $_alignLabel',
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: tokens.mediaScrim,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: tokens.mediaForegroundSubtle,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              _alignIcon,
                              color: tokens.mediaForeground,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                    DesignButton(
                      variant: DesignButtonVariant.filled,
                      label: 'Fertig',
                      icon: Icons.check_rounded,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: isBar ? 0 : tokens.spaceLg,
                      vertical: tokens.spaceMd,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: isBar ? double.infinity : null,
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.spaceLg,
                            vertical: tokens.spaceSm,
                          ),
                          decoration: BoxDecoration(
                            color: previewBg,
                            borderRadius: isBar
                                ? null
                                : BorderRadius.circular(tokens.radiusSm),
                          ),
                          child: DesignText(
                            previewText,
                            style: DesignTextStyle.subtitle,
                            color: previewFg,
                            textAlign: _align,
                            linkify: false,
                          ),
                        ),
                        SizedBox(height: tokens.spaceLg),
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: isBar ? tokens.spaceLg : 0,
                          ),
                          child: DesignTextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            hint: 'Text eingeben …',
                            minLines: 1,
                            maxLines: 4,
                            maxLength: 240,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _submit(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(vertical: tokens.spaceMd),
                child: StoryColorPaletteBar(
                  selectedColor: _color,
                  onColorSelected: (c) => setState(() => _color = c),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
