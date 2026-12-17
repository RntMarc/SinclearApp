import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_fab.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/composite/design_card_chip_group.dart';
import '../models/recipes_models.dart';
import '../widgets/recipe_card.dart';

class RecipeListScreen extends StatefulWidget {
  const RecipeListScreen({super.key});

  @override
  State<RecipeListScreen> createState() => _RecipeListScreenState();
}

class _RecipeListScreenState extends State<RecipeListScreen> {
  List<RecipeListItem> _recentRecipes = [];
  List<RecipeListItem> _bookmarks = [];
  List<RecipeListItem> _drafts = [];
  bool _loadingRecent = true;
  bool _loadingBookmarks = true;
  bool _loadingDrafts = true;
  String? _recentError;
  String? _bookmarksError;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _loadRecent();
      _loadBookmarks();
      _loadDrafts();
    }
  }

  Future<void> _loadRecent() async {
    setState(() {
      _loadingRecent = true;
      _recentError = null;
    });
    try {
      final recipes = AppScope.of(context).recipes;
      final response = await recipes.list(sort: 'created_desc', limit: 10);
      if (!mounted) return;
      setState(() {
        _recentRecipes = response.data;
        _loadingRecent = false;
      });
    } catch (e, st) {
      developer.log('Failed to load recent recipes', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loadingRecent = false;
        _recentError = 'Rezepte konnten nicht geladen werden.';
      });
    }
  }

  Future<void> _refresh() async {
    await Future.wait([_loadRecent(), _loadBookmarks(), _loadDrafts()]);
  }

  Future<void> _loadBookmarks() async {
    if (!AppScope.of(context).auth.isLoggedIn) {
      setState(() {
        _loadingBookmarks = false;
        _bookmarksError = null;
      });
      return;
    }
    setState(() {
      _loadingBookmarks = true;
      _bookmarksError = null;
    });
    try {
      final recipes = AppScope.of(context).recipes;
      final response = await recipes.getBookmarks(limit: 10);
      if (!mounted) return;
      setState(() {
        _bookmarks = response.data;
        _loadingBookmarks = false;
      });
    } catch (e, st) {
      developer.log('Failed to load bookmarks', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loadingBookmarks = false;
        _bookmarksError = 'Lesezeichen konnten nicht geladen werden.';
      });
    }
  }

  Future<void> _loadDrafts() async {
    if (!AppScope.of(context).auth.isLoggedIn) {
      setState(() {
        _loadingDrafts = false;
      });
      return;
    }
    setState(() {
      _loadingDrafts = true;
    });
    try {
      final recipes = AppScope.of(context).recipes;
      final response = await recipes.getDrafts(limit: 20);
      if (!mounted) return;
      setState(() {
        _drafts = response.data.where((r) => r.isDraft).toList();
        _loadingDrafts = false;
      });
    } catch (e, st) {
      developer.log('Failed to load drafts', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loadingDrafts = false;
      });
    }
  }

  void _showDraftsSheet() {
    showDesignSheet(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DesignText('Entwürfe', style: DesignTextStyle.subtitle),
          SizedBox(height: DesignTheme.of(context).spaceLg),
          if (_loadingDrafts)
            Padding(
              padding: EdgeInsets.all(DesignTheme.of(context).spaceLg),
              child: Center(
                child: DesignSpinner(
                  color: DesignTheme.of(context).primary,
                ),
              ),
            )
          else if (_drafts.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(
                vertical: DesignTheme.of(context).spaceLg,
              ),
              child: Center(
                child: DesignText(
                  'Keine Entwürfe vorhanden.',
                  color: DesignTheme.of(context).textLow,
                ),
              ),
            )
          else
            ..._drafts.map(
              (draft) => RecipeCard(
                recipe: draft,
                onTap: () {
                  Navigator.pop(context);
                  context.go('/rezepte/${draft.id}/bearbeiten');
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _sectionError(
    String message,
    VoidCallback onRetry,
    DesignTokens tokens,
  ) {
    return DesignCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(tokens.spaceLg),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.error_outline, size: 24, color: tokens.danger),
              SizedBox(height: tokens.spaceMd),
              DesignText(message),
              SizedBox(height: tokens.spaceSm),
              DesignButton(
                label: 'Erneut versuchen',
                variant: DesignButtonVariant.outlined,
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final guest = !AppScope.of(context).auth.isLoggedIn;

    return DesignSurface(
      child: Stack(
        children: [
          DesignRefreshIndicator(
            onRefresh: _refresh,
            child: SingleChildScrollView(
              padding: EdgeInsets.only(bottom: tokens.spaceXxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DesignCardChipGroup(
                    items: [
                      for (final key in recipeCategories.keys)
                        DesignCardChipItem(
                          icon: recipeCategoryIcons[key] ?? '🍴',
                          label: recipeCategories[key]!,
                          onTap: () => context.go('/rezepte/kategorie/$key'),
                        ),
                    ],
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.spaceLg,
                      tokens.spaceXl,
                      tokens.spaceLg,
                      tokens.spaceSm,
                    ),
                    child: Row(
                      children: [
                        const DesignText(
                          'Neueste Rezepte',
                          style: DesignTextStyle.subtitle,
                        ),
                        const Spacer(),
                        if (_recentRecipes.isNotEmpty)
                          DesignButton(
                            label: 'Alle',
                            variant: DesignButtonVariant.text,
                            onPressed: () => context.go('/rezepte/alle'),
                          ),
                      ],
                    ),
                  ),
                  if (_loadingRecent)
                    Padding(
                      padding: EdgeInsets.all(tokens.spaceLg),
                      child: Center(
                        child: DesignSpinner(color: tokens.primary),
                      ),
                    )
                  else if (_recentError != null)
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                      child: _sectionError(_recentError!, _loadRecent, tokens),
                    )
                  else if (_recentRecipes.isEmpty)
                    Padding(
                      padding: EdgeInsets.all(tokens.spaceLg),
                      child: Center(
                        child: DesignText(
                          'Noch keine Rezepte vorhanden.',
                          color: tokens.textLow,
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                      child: Column(
                        children: [
                          for (final recipe in _recentRecipes)
                            RecipeCard(recipe: recipe),
                        ],
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.only(top: tokens.spaceLg),
                    child: Center(
                      child: DesignButton(
                        label: 'In allen Rezepten stöbern',
                        variant: DesignButtonVariant.text,
                        onPressed: () => context.go('/rezepte/alle'),
                      ),
                    ),
                  ),
                  if (!guest) ...[
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        tokens.spaceLg,
                        tokens.spaceXl,
                        tokens.spaceLg,
                        tokens.spaceSm,
                      ),
                      child: const DesignText(
                        'Lesezeichen',
                        style: DesignTextStyle.subtitle,
                      ),
                    ),
                    if (_loadingBookmarks)
                      Padding(
                        padding: EdgeInsets.all(tokens.spaceLg),
                        child: Center(
                          child: DesignSpinner(
                            color: tokens.primary,
                          ),
                        ),
                      )
                    else if (_bookmarksError != null)
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.spaceLg,
                        ),
                        child: _sectionError(
                          _bookmarksError!,
                          _loadBookmarks,
                          tokens,
                        ),
                      )
                    else if (_bookmarks.isEmpty)
                      Padding(
                        padding: EdgeInsets.all(tokens.spaceLg),
                        child: Center(
                          child: DesignText(
                            'Noch keine Lesezeichen vorhanden.',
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
                            for (final recipe in _bookmarks)
                              RecipeCard(recipe: recipe),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          if (!guest) ...[
            Positioned(
              bottom: tokens.spaceLg + 56 + tokens.spaceSm,
              right: tokens.spaceLg,
              child: DesignFab(
                size: DesignFabSize.small,
                icon: Icons.edit_note_rounded,
                onPressed: _showDraftsSheet,
                tooltip: 'Entwürfe',
              ),
            ),
            Positioned(
              bottom: tokens.spaceLg,
              right: tokens.spaceLg,
              child: DesignFab(
                icon: Icons.add_rounded,
                onPressed: () => context.go('/rezepte/neu'),
                tooltip: 'Neues Rezept',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
