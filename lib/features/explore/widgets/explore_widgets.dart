import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/explore_models.dart';
import 'place_card.dart';

class ExploreSearchResults extends StatelessWidget {
  final List<ExplorePlace> results;
  final int crossAxisCount;
  final bool loadingMore;
  final ScrollController scrollController;
  final VoidCallback onClear;

  const ExploreSearchResults({
    super.key,
    required this.results,
    required this.crossAxisCount,
    required this.loadingMore,
    required this.scrollController,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return CustomScrollView(
      controller: scrollController,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                DesignText(
                  'Suchergebnisse',
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                ),
                const Spacer(),
                DesignButton(
                  variant: DesignButtonVariant.text,
                  icon: Icons.close_rounded,
                  label: 'Schließen',
                  onPressed: onClear,
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            tokens.spaceSm,
            tokens.spaceLg,
            tokens.spaceXl,
          ),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              mainAxisSpacing: tokens.spaceMd,
              crossAxisSpacing: tokens.spaceMd,
              childAspectRatio: crossAxisCount > 1 ? 2.0 : 3.5,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              if (index >= results.length) {
                return Center(
                  child: DesignSpinner(color: tokens.primary),
                );
              }
              return PlaceCard(place: results[index]);
            }, childCount: results.length + (loadingMore ? 1 : 0)),
          ),
        ),
      ],
    );
  }
}

class ExploreSearchEmpty extends StatelessWidget {
  final VoidCallback onBack;

  const ExploreSearchEmpty({super.key, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off_rounded, size: 48, color: tokens.textLow),
          SizedBox(height: tokens.spaceSm),
          DesignText(
            'Keine Ergebnisse gefunden.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignButton(
            variant: DesignButtonVariant.filled,
            label: 'Zurück',
            onPressed: onBack,
          ),
        ],
      ),
    );
  }
}

class ExploreSuggestionsList extends StatelessWidget {
  final bool loading;
  final List<ExplorePlace> suggestions;
  final int crossAxisCount;
  final String? error;

  final bool loadingNew;
  final List<ExplorePlace> newPlaces;
  final String? newPlacesError;
  final VoidCallback onRetryNew;

  /// Blendet den Lesezeichen-Bereich für Gäste aus.
  final bool showBookmarks;
  final bool loadingBookmarks;
  final bool bookmarksError;
  final List<ExplorePlace> bookmarks;
  final VoidCallback onRetry;
  final VoidCallback onRetryBookmarks;
  final Future<void> Function()? onRefresh;

  /// Optional catalog entry shown above the random suggestions.
  final String? catalogLabel;
  final VoidCallback? onOpenCatalog;

  const ExploreSuggestionsList({
    super.key,
    required this.loading,
    required this.suggestions,
    required this.crossAxisCount,
    this.error,
    this.loadingNew = false,
    this.newPlaces = const [],
    this.newPlacesError,
    required this.onRetryNew,
    this.showBookmarks = true,
    required this.loadingBookmarks,
    required this.bookmarksError,
    required this.bookmarks,
    required this.onRetry,
    required this.onRetryBookmarks,
    this.onRefresh,
    this.catalogLabel,
    this.onOpenCatalog,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    if (loading) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }

    if (error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: tokens.danger),
            SizedBox(height: tokens.spaceSm),
            DesignText(
              error!,
              style: DesignTextStyle.body,
              color: tokens.textHigh,
            ),
            SizedBox(height: tokens.spaceLg),
            DesignButton(
              variant: DesignButtonVariant.filled,
              label: 'Erneut versuchen',
              onPressed: onRetry,
            ),
          ],
        ),
      );
    }

    final scrollView = CustomScrollView(
      slivers: [
        if (onOpenCatalog != null && catalogLabel != null)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              tokens.spaceSm,
              tokens.spaceLg,
              tokens.spaceLg,
            ),
            sliver: SliverToBoxAdapter(
              child: DesignButton(
                variant: DesignButtonVariant.outlined,
                icon: Icons.grid_view_rounded,
                label: catalogLabel!,
                fullWidth: true,
                onPressed: onOpenCatalog,
              ),
            ),
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            onOpenCatalog == null ? tokens.spaceSm : 0,
            tokens.spaceLg,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(bottom: tokens.spaceSm),
              child: DesignText(
                'Zufällige Auswahl',
                style: DesignTextStyle.subtitle,
                color: tokens.textHigh,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              mainAxisSpacing: tokens.spaceMd,
              crossAxisSpacing: tokens.spaceMd,
              childAspectRatio: crossAxisCount > 1 ? 2.0 : 3.5,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => PlaceCard(place: suggestions[index]),
              childCount: suggestions.length,
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            0,
            tokens.spaceXl,
            0,
            showBookmarks ? tokens.spaceSm : tokens.spaceXl,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                  child: DesignText(
                    'Neu hinzugefügte Orte',
                    style: DesignTextStyle.subtitle,
                    color: tokens.textHigh,
                  ),
                ),
                SizedBox(height: tokens.spaceSm),
                if (loadingNew)
                  Padding(
                    padding: EdgeInsets.all(tokens.spaceXl),
                    child: Center(
                      child: DesignSpinner(color: tokens.primary),
                    ),
                  )
                else if (newPlacesError != null)
                  DesignCard(
                    padding: EdgeInsets.all(tokens.spaceLg),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 24,
                            color: tokens.danger,
                          ),
                          SizedBox(height: tokens.spaceSm),
                          DesignText(
                            newPlacesError!,
                            style: DesignTextStyle.body,
                            color: tokens.danger,
                          ),
                          SizedBox(height: tokens.spaceSm),
                          DesignButton(
                            variant: DesignButtonVariant.text,
                            label: 'Erneut versuchen',
                            onPressed: onRetryNew,
                          ),
                        ],
                      ),
                    ),
                  )
                else if (newPlaces.isEmpty)
                  DesignCard(
                    padding: EdgeInsets.all(tokens.spaceXl),
                    child: Center(
                      child: DesignText(
                        'Noch keine Orte hinzugefügt.',
                        style: DesignTextStyle.body,
                        color: tokens.textLow,
                      ),
                    ),
                  )
                else
                  _HorizontalPlaceCarousel(places: newPlaces),
              ],
            ),
          ),
        ),
        if (showBookmarks)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              0,
              tokens.spaceXl,
              0,
              tokens.spaceXl,
            ),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
                    child: DesignText(
                      'Lesezeichen',
                      style: DesignTextStyle.subtitle,
                      color: tokens.textHigh,
                    ),
                  ),
                  SizedBox(height: tokens.spaceSm),
                  if (loadingBookmarks)
                    Padding(
                      padding: EdgeInsets.all(tokens.spaceXl),
                      child: Center(
                        child: DesignSpinner(color: tokens.primary),
                      ),
                    )
                  else if (bookmarksError)
                    DesignCard(
                      padding: EdgeInsets.all(tokens.spaceXl),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 24,
                              color: tokens.danger,
                            ),
                            SizedBox(height: tokens.spaceSm),
                            DesignText(
                              'Lesezeichen konnten nicht geladen werden.',
                              style: DesignTextStyle.body,
                              color: tokens.danger,
                            ),
                            SizedBox(height: tokens.spaceSm),
                            DesignButton(
                              variant: DesignButtonVariant.text,
                              label: 'Erneut versuchen',
                              onPressed: onRetryBookmarks,
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (bookmarks.isEmpty)
                    DesignCard(
                      padding: EdgeInsets.all(tokens.spaceXl),
                      child: Center(
                        child: DesignText(
                          'Keine Lesezeichen vorhanden.',
                          style: DesignTextStyle.body,
                          color: tokens.textLow,
                        ),
                      ),
                    )
                  else
                    _HorizontalPlaceCarousel(places: bookmarks),
                ],
              ),
            ),
          ),
      ],
    );
    if (onRefresh == null) return scrollView;
    return DesignRefreshIndicator(onRefresh: onRefresh!, child: scrollView);
  }
}

/// Horizontal scrolling place row that adapts height cleanly to text scaling.
class _HorizontalPlaceCarousel extends StatelessWidget {
  final List<ExplorePlace> places;

  const _HorizontalPlaceCarousel({required this.places});

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, place) in places.indexed) ...[
              if (index > 0) SizedBox(width: tokens.spaceMd),
              SizedBox(width: 260, child: PlaceCard(place: place)),
            ],
          ],
        ),
      ),
    );
  }
}
