import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/composite/design_card_chip_group.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../models/recipes_models.dart';
import '../widgets/recipe_card.dart';

class RecipeCatalogScreen extends StatefulWidget {
  const RecipeCatalogScreen({super.key, this.initialCategory});

  final String? initialCategory;

  @override
  State<RecipeCatalogScreen> createState() => _RecipeCatalogScreenState();
}

class _RecipeCatalogScreenState extends State<RecipeCatalogScreen> {
  final List<RecipeListItem> _allRecipes = [];
  String? _selectedCategory;
  int _page = 1;
  bool _hasMore = true;
  bool _loading = false;
  String? _error;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _selectedCategory = widget.initialCategory;
      _loadRecipes();
    }
  }

  List<RecipeListItem> get _filtered => _selectedCategory == null
      ? _allRecipes
      : _allRecipes.where((r) => r.category == _selectedCategory).toList();

  Future<void> _loadRecipes() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final recipes = AppScope.of(context).recipes;
      final response = await recipes.list(
        sort: 'created_desc',
        page: _page,
        limit: 20,
      );
      if (!mounted) return;
      setState(() {
        _allRecipes.addAll(response.data);
        _hasMore = response.data.length >= 20;
        _page++;
        _loading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load recipe catalog', error: e, stackTrace: st);
      if (kDebugMode) {
        debugPrint('[recipe_catalog] _loadRecipes error: $e');
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Rezepte konnten nicht geladen werden.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final filtered = _filtered;
    final categoryKeys = recipeCategories.keys.toList();
    final initialScrollIndex = _selectedCategory != null
        ? categoryKeys.indexOf(_selectedCategory!)
        : null;
    final categoryHeading = _selectedCategory == null
        ? null
        : recipeCategories[_selectedCategory] ?? 'Rezepte';

    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              onPressed: () => context.pop(),
            ),
            title: 'Alle Rezepte',
          ),
          Expanded(
            child: DesignRefreshIndicator(
              onRefresh: _loadRecipes,
              child: SingleChildScrollView(
                padding: EdgeInsets.only(bottom: tokens.spaceXxl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: tokens.spaceSm),
                      child: DesignCardChipGroup(
                        initialScrollIndex: initialScrollIndex,
                        items: [
                          for (final key in recipeCategories.keys)
                            DesignCardChipItem(
                              icon: recipeCategoryIcons[key] ?? '🍴',
                              label: recipeCategories[key]!,
                              selected: _selectedCategory == key,
                              onTap: () => setState(() {
                                _selectedCategory = _selectedCategory == key
                                    ? null
                                    : key;
                              }),
                            ),
                        ],
                      ),
                    ),
                    if (categoryHeading != null)
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          tokens.spaceLg,
                          tokens.spaceXl,
                          tokens.spaceLg,
                          tokens.spaceSm,
                        ),
                        child: DesignText(
                          categoryHeading,
                          style: DesignTextStyle.subtitle,
                        ),
                      )
                    else
                      SizedBox(height: tokens.spaceLg),
                    if (_loading && _allRecipes.isEmpty)
                      Padding(
                        padding: EdgeInsets.all(tokens.spaceLg),
                        child: Center(
                          child: DesignSpinner(
                            color: tokens.primary,
                          ),
                        ),
                      )
                    else if (_error != null && _allRecipes.isEmpty)
                      Padding(
                        padding: EdgeInsets.all(tokens.spaceLg),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(
                                Icons.error_outline,
                                size: 24,
                                color: tokens.danger,
                              ),
                              SizedBox(height: tokens.spaceMd),
                              DesignText(_error!),
                              SizedBox(height: tokens.spaceSm),
                              DesignButton(
                                label: 'Erneut versuchen',
                                variant: DesignButtonVariant.outlined,
                                onPressed: _loadRecipes,
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (filtered.isEmpty)
                      Padding(
                        padding: EdgeInsets.all(tokens.spaceLg),
                        child: Center(
                          child: DesignText(
                            'Keine Rezepte in dieser Kategorie.',
                            color: tokens.textLow,
                          ),
                        ),
                      )
                    else
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.spaceLg,
                        ),
                        child: Column(
                          children: [
                            for (final recipe in filtered)
                              RecipeCard(recipe: recipe),
                            if (_loading)
                              Padding(
                                padding: EdgeInsets.all(tokens.spaceMd),
                                child: DesignSpinner(
                                  color: tokens.primary,
                                ),
                              )
                            else if (_hasMore)
                              Padding(
                                padding: EdgeInsets.only(top: tokens.spaceMd),
                                child: DesignButton(
                                  label: 'Mehr laden',
                                  variant: DesignButtonVariant.text,
                                  onPressed: _loadRecipes,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
