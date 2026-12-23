import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';
import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_slider.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../models/explore_models.dart';

/// Opens the explore search controls inside the standard design bottom sheet.
Future<ExploreListResponse?> showExploreSearchSheet(
  BuildContext context, {
  String? initialCategory,
  bool lockCategory = false,
}) {
  return showDesignSheet<ExploreListResponse>(
    context: context,
    child: ExploreSearchOverlay(
      initialCategory: initialCategory,
      lockCategory: lockCategory,
    ),
  );
}

class ExploreSearchOverlay extends StatefulWidget {
  final String? initialCategory;

  /// When true, the search is locked to [initialCategory] and category chips
  /// are hidden so the caller's tab separation remains strict.
  final bool lockCategory;

  const ExploreSearchOverlay({
    super.key,
    this.initialCategory,
    this.lockCategory = false,
  });

  @override
  State<ExploreSearchOverlay> createState() => _ExploreSearchOverlayState();
}

class _ExploreSearchOverlayState extends State<ExploreSearchOverlay> {
  final _queryController = TextEditingController();
  final _focusNode = FocusNode();
  String _searchMode = 'name';
  String? _selectedCategory;
  double _radius = 5000;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _queryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _queryController.text.trim();
    if (query.isEmpty || _searching) return;

    setState(() => _searching = true);

    try {
      final explore = AppScope.of(context).explore;
      final ExploreListResponse response;

      if (_searchMode == 'name') {
        response = await explore.search(q: query, category: _selectedCategory);
      } else {
        response = await explore.search(
          location: query,
          radius: _radius.round(),
          category: _selectedCategory,
        );
      }

      if (!mounted) return;
      Navigator.pop(context, response);
    } catch (e, st) {
      developer.log('Search failed', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() => _searching = false);
      showDesignToast(
        context,
        'Suche fehlgeschlagen.',
        tone: DesignToastTone.danger,
      );
    }
  }

  String _categoryLabel(String? category) => switch (category) {
    'gastronomy' => 'Gastronomie',
    'leisure' => 'Freizeit',
    _ => 'Alle',
  };

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final isLocked = widget.lockCategory && widget.initialCategory != null;
    final sheetTitle = isLocked
        ? '${_categoryLabel(widget.initialCategory)} durchsuchen'
        : 'Suchen';
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DesignText(
                  sheetTitle,
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                ),
              ),
              DesignIconButton(
                icon: Icons.close_rounded,
                semanticLabel: 'Schließen',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceLg),
          DesignTextField(
            controller: _queryController,
            focusNode: _focusNode,
            label: _searchMode == 'name' ? 'Suchbegriff' : 'Ort oder Region',
            hint: _searchMode == 'name'
                ? 'Orte, Kategorien…'
                : 'Stadt, Stadtteil…',
            prefixIcon: Icons.search_rounded,
            onSubmitted: (_) => _search(),
          ),
          SizedBox(height: tokens.spaceLg),
          Row(
            children: [
              Expanded(
                child: DesignButton(
                  variant: _searchMode == 'name'
                      ? DesignButtonVariant.filled
                      : DesignButtonVariant.outlined,
                  label: 'Name',
                  icon: Icons.search_rounded,
                  onPressed: () {
                    setState(() => _searchMode = 'name');
                    _focusNode.requestFocus();
                  },
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignButton(
                  variant: _searchMode == 'location'
                      ? DesignButtonVariant.filled
                      : DesignButtonVariant.outlined,
                  label: 'Ort/Region',
                  icon: Icons.location_on_rounded,
                  onPressed: () {
                    setState(() => _searchMode = 'location');
                    _focusNode.requestFocus();
                  },
                ),
              ),
            ],
          ),
          if (!isLocked) ...[
            SizedBox(height: tokens.spaceLg),
            DesignText(
              'Kategorie',
              style: DesignTextStyle.subtitle,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceSm),
            Wrap(
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceXs,
              children: [
                DesignChip(
                  label: 'Alle',
                  selected: _selectedCategory == null,
                  onTap: () => setState(() => _selectedCategory = null),
                ),
                DesignChip(
                  label: 'Gastronomie',
                  selected: _selectedCategory == 'gastronomy',
                  onTap: () => setState(() => _selectedCategory = 'gastronomy'),
                ),
                DesignChip(
                  label: 'Freizeit',
                  selected: _selectedCategory == 'leisure',
                  onTap: () => setState(() => _selectedCategory = 'leisure'),
                ),
              ],
            ),
          ],
          if (_searchMode == 'location') ...[
            SizedBox(height: tokens.spaceLg),
            DesignSlider(
              label: 'Umkreis',
              value: _radius,
              min: 1000,
              max: 50000,
              divisions: 49,
              valueText: '${(_radius / 1000).round()} km',
              onChanged: (v) => setState(() => _radius = v),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                DesignText(
                  '1 km',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                DesignText(
                  '50 km',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ],
          SizedBox(height: tokens.spaceXl),
          DesignButton(
            variant: DesignButtonVariant.filled,
            icon: Icons.search_rounded,
            label: _searching ? 'Suche läuft…' : 'Suchen',
            fullWidth: true,
            loading: _searching,
            onPressed: _searching ? null : _search,
          ),
        ],
      ),
    );
  }
}
