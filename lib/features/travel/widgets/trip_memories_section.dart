import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/image_provider_helper.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/trip_memory_models.dart';
import '../services/memory_downloader.dart';
import '../travel_error_messages.dart';
import 'trip_memory_viewer.dart';

/// Galerie-Tab für Reise-Erinnerungen (analog `PhotosScreen`), gruppiert nach
/// Reisetagen inkl. Schnell-Download (Gesamt-ZIP) und Mehrfachauswahl (Teil-ZIP).
class TripMemoriesSection extends StatefulWidget {
  final String tripId;
  final VoidCallback? onChanged;

  const TripMemoriesSection({super.key, required this.tripId, this.onChanged});

  @override
  State<TripMemoriesSection> createState() => _TripMemoriesSectionState();
}

class _TripMemoriesSectionState extends State<TripMemoriesSection> {
  bool _loading = true;
  bool _hasLoaded = false;
  bool _downloading = false;
  String? _error;

  String _timezone = 'UTC';
  List<TripMemory> _memories = const [];
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await AppScope.of(
        context,
      ).travel.getTripMemories(widget.tripId);
      if (!mounted) return;
      setState(() {
        _timezone = response.timezone;
        _memories = response.data;
        _selectedIds.removeWhere((id) => !_memories.any((m) => m.id == id));
        if (_selectedIds.isEmpty) _selectionMode = false;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = travelErrorMessage(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Erinnerungen konnten nicht geladen werden.';
      });
    }
  }

  Future<void> _downloadZip({List<String>? storyIds}) async {
    if (_downloading || _memories.isEmpty) return;
    setState(() => _downloading = true);
    try {
      final archive = await AppScope.of(
        context,
      ).travel.downloadTripMemoriesZip(widget.tripId, storyIds: storyIds);
      await saveMemoryZipToDevice(
        bytes: archive.bytes,
        filename: archive.filename,
      );
      if (!mounted) return;
      showDesignToast(
        context,
        storyIds == null
            ? 'Alle Erinnerungen als ZIP bereit.'
            : '${storyIds.length} Erinnerungen als ZIP bereit.',
      );
      if (storyIds != null) {
        setState(() {
          _selectionMode = false;
          _selectedIds.clear();
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      showDesignToast(context, travelErrorMessage(e));
    } catch (_) {
      if (!mounted) return;
      showDesignToast(context, 'ZIP-Download fehlgeschlagen.');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (_selectedIds.isEmpty) _selectionMode = false;
      } else {
        _selectionMode = true;
        _selectedIds.add(id);
      }
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selectedIds.length == _memories.length) {
        _selectedIds.clear();
      } else {
        _selectionMode = true;
        _selectedIds
          ..clear()
          ..addAll(_memories.map((m) => m.id));
      }
    });
  }

  Future<void> _openViewer(TripMemory memory) async {
    final index = _memories.indexWhere((m) => m.id == memory.id);
    if (index < 0) return;
    final detached = await Navigator.of(context, rootNavigator: true)
        .push<bool>(
          MaterialPageRoute(
            builder: (_) => TripMemoryViewer(
              memories: _memories,
              initialIndex: index,
              timezone: _timezone,
              onDetached: widget.onChanged,
            ),
          ),
        );
    if (detached == true && mounted) {
      unawaited(_load());
    }
  }

  static int _columnsFor(double width) {
    if (width < 600) return 2;
    if (width < 1000) return 3;
    return 4;
  }

  static String _formatDayHeading(String isoDate) {
    final parsed = DateTime.tryParse(isoDate);
    if (parsed == null) return isoDate;
    return DateFormat('EEEE, d. MMM yyyy', 'de_DE').format(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    if (_loading) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DesignText(
                _error!,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                textAlign: TextAlign.center,
                linkify: false,
              ),
              SizedBox(height: tokens.spaceMd),
              DesignButton(
                variant: DesignButtonVariant.outlined,
                label: 'Erneut versuchen',
                onPressed: _load,
              ),
            ],
          ),
        ),
      );
    }

    if (_memories.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: DesignText(
            'Für diese Reise wurden noch keine Erinnerungen gespeichert.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
            textAlign: TextAlign.center,
            linkify: false,
          ),
        ),
      );
    }

    final groups = groupMemoriesByDay(_memories);

    return DesignRefreshIndicator(
      onRefresh: _load,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = _columnsFor(constraints.maxWidth);
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  tokens.spaceLg,
                  tokens.spaceSm,
                  tokens.spaceLg,
                  tokens.spaceXl,
                ),
                children: [
                  _ActionBar(
                    totalCount: _memories.length,
                    selectionMode: _selectionMode,
                    selectedCount: _selectedIds.length,
                    downloading: _downloading,
                    onDownloadAll: () => unawaited(_downloadZip()),
                    onStartSelection: () =>
                        setState(() => _selectionMode = true),
                    onCancelSelection: () => setState(() {
                      _selectionMode = false;
                      _selectedIds.clear();
                    }),
                    onToggleAll: _toggleSelectAll,
                    onDownloadSelected: _selectedIds.isEmpty
                        ? null
                        : () => unawaited(
                            _downloadZip(storyIds: _selectedIds.toList()),
                          ),
                  ),
                  SizedBox(height: tokens.spaceMd),
                  for (final group in groups) ...[
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                      child: Row(
                        children: [
                          Expanded(
                            child: DesignText(
                              _formatDayHeading(group.day),
                              style: DesignTextStyle.subtitle,
                              color: tokens.textHigh,
                            ),
                          ),
                          DesignText(
                            '${group.items.length}',
                            style: DesignTextStyle.label,
                            color: tokens.textLow,
                          ),
                        ],
                      ),
                    ),
                    GridView.builder(
                      shrinkWrap: true,
                      clipBehavior: Clip.none,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: group.items.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: tokens.spaceSm,
                        mainAxisSpacing: tokens.spaceSm,
                        childAspectRatio: 3 / 4,
                      ),
                      itemBuilder: (context, idx) {
                        final memory = group.items[idx];
                        return _MemoryTile(
                          memory: memory,
                          selectionMode: _selectionMode,
                          selected: _selectedIds.contains(memory.id),
                          onTap: () => _selectionMode
                              ? _toggleSelection(memory.id)
                              : unawaited(_openViewer(memory)),
                          onLongPress: () => _toggleSelection(memory.id),
                        );
                      },
                    ),
                    SizedBox(height: tokens.spaceMd),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  final int totalCount;
  final bool selectionMode;
  final int selectedCount;
  final bool downloading;
  final VoidCallback onDownloadAll;
  final VoidCallback onStartSelection;
  final VoidCallback onCancelSelection;
  final VoidCallback onToggleAll;
  final VoidCallback? onDownloadSelected;

  const _ActionBar({
    required this.totalCount,
    required this.selectionMode,
    required this.selectedCount,
    required this.downloading,
    required this.onDownloadAll,
    required this.onStartSelection,
    required this.onCancelSelection,
    required this.onToggleAll,
    required this.onDownloadSelected,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (selectionMode) {
      return Wrap(
        spacing: tokens.spaceSm,
        runSpacing: tokens.spaceSm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          DesignButton(
            variant: DesignButtonVariant.text,
            label: selectedCount == totalCount ? 'Keine' : 'Alle',
            onPressed: downloading ? null : onToggleAll,
          ),
          DesignButton(
            variant: DesignButtonVariant.filled,
            icon: Icons.archive_rounded,
            label: 'ZIP ($selectedCount)',
            loading: downloading,
            onPressed: downloading ? null : onDownloadSelected,
          ),
          DesignButton(
            variant: DesignButtonVariant.outlined,
            label: 'Abbrechen',
            onPressed: downloading ? null : onCancelSelection,
          ),
        ],
      );
    }

    return Wrap(
      spacing: tokens.spaceSm,
      runSpacing: tokens.spaceSm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DesignButton(
          variant: DesignButtonVariant.filled,
          icon: Icons.archive_rounded,
          label: 'Alle als ZIP ($totalCount)',
          loading: downloading,
          onPressed: downloading ? null : onDownloadAll,
        ),
        DesignButton(
          variant: DesignButtonVariant.outlined,
          icon: Icons.checklist_rounded,
          label: 'Auswählen',
          onPressed: downloading ? null : onStartSelection,
        ),
      ],
    );
  }
}

class _MemoryTile extends StatelessWidget {
  final TripMemory memory;
  final bool selectionMode;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _MemoryTile({
    required this.memory,
    required this.selectionMode,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final provider = resolveImageProvider(memory.image);
    return GestureDetector(
      onLongPress: onLongPress,
      child: PressScale(
        onTap: onTap,
        semanticLabel: memory.displayName.isNotEmpty
            ? 'Erinnerung von ${memory.displayName}'
            : 'Reise-Erinnerung',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (provider != null)
                Image(
                  image: provider,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ColoredBox(
                    color: tokens.surfaceVariant,
                    child: Icon(
                      Icons.broken_image_rounded,
                      color: tokens.textLow,
                    ),
                  ),
                )
              else
                ColoredBox(
                  color: tokens.surfaceVariant,
                  child: Icon(
                    Icons.broken_image_rounded,
                    color: tokens.textLow,
                  ),
                ),
              if (memory.displayName.isNotEmpty)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          tokens.mediaScrim,
                          tokens.mediaScrim.withValues(alpha: 0),
                        ],
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(tokens.spaceXs),
                      child: DesignText(
                        memory.displayName,
                        style: DesignTextStyle.label,
                        color: tokens.mediaForeground,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        linkify: false,
                      ),
                    ),
                  ),
                ),
              if (selectionMode)
                Positioned(
                  top: tokens.spaceXs,
                  right: tokens.spaceXs,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? tokens.primary : tokens.mediaScrim,
                      border: Border.all(
                        color: tokens.mediaForeground,
                        width: 1.5,
                      ),
                    ),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: selected
                          ? Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: tokens.onPrimary,
                            )
                          : null,
                    ),
                  ),
                ),
              if (selected)
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                    border: Border.all(color: tokens.primary, width: 3),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
