import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../models/explore_models.dart';
import '../widgets/place_card.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  List<ExplorePlace> _bookmarks = [];
  List<ExplorePlace> _myPlaces = [];
  bool _loadingBookmarks = true;
  int _tabIndex = 0;
  bool _loadingMyPlaces = true;
  String? _bookmarksError;
  String? _myPlacesError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadingBookmarks) _loadBookmarks();
    if (_loadingMyPlaces) _loadMyPlaces();
  }

  Future<void> _loadBookmarks() async {
    setState(() {
      _loadingBookmarks = true;
      _bookmarksError = null;
    });
    try {
      final explore = AppScope.of(context).explore;
      final response = await explore.getBookmarks(limit: 50);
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

  Future<void> _loadMyPlaces() async {
    setState(() {
      _loadingMyPlaces = true;
      _myPlacesError = null;
    });
    try {
      final explore = AppScope.of(context).explore;
      final response = await explore.list(mine: true, limit: 50);
      if (!mounted) return;
      setState(() {
        _myPlaces = response.data;
        _loadingMyPlaces = false;
      });
    } catch (e, st) {
      developer.log('Failed to load my places', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _loadingMyPlaces = false;
        _myPlacesError = 'Eigene Orte konnten nicht geladen werden.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              semanticLabel: 'Zurück',
              onPressed: () => context.pop(),
            ),
            title: 'Sammlung',
          ),
          DesignTabBar(
            index: _tabIndex,
            onChanged: (i) => setState(() => _tabIndex = i),
            items: const <DesignTabBarItem>[
              DesignTabBarItem(
                icon: Icons.bookmark_rounded,
                label: 'Lesezeichen',
              ),
              DesignTabBarItem(
                icon: Icons.place_rounded,
                label: 'Meine Orte',
              ),
            ],
          ),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: <Widget>[
                _buildBookmarksTab(tokens),
                _buildMyPlacesTab(tokens),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookmarksTab(DesignTokens tokens) {
    if (_loadingBookmarks) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }
    if (_bookmarksError != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: tokens.danger),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                _bookmarksError!,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                textAlign: TextAlign.center,
              ),
              SizedBox(height: tokens.spaceLg),
              DesignButton(
                variant: DesignButtonVariant.filled,
                label: 'Erneut versuchen',
                onPressed: _loadBookmarks,
              ),
            ],
          ),
        ),
      );
    }
    if (_bookmarks.isEmpty) {
      return Center(
        child: DesignText(
          'Keine Lesezeichen vorhanden.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
      );
    }
    return DesignRefreshIndicator(
      onRefresh: _loadBookmarks,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceSm,
          tokens.spaceLg,
          tokens.spaceXl,
        ),
        itemCount: _bookmarks.length,
        separatorBuilder: (_, _) => SizedBox(height: tokens.spaceMd),
        itemBuilder: (context, index) => PlaceCard(place: _bookmarks[index]),
      ),
    );
  }

  Widget _buildMyPlacesTab(DesignTokens tokens) {
    if (_loadingMyPlaces) {
      return Center(child: DesignSpinner(color: tokens.primary));
    }
    if (_myPlacesError != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: tokens.danger),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                _myPlacesError!,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                textAlign: TextAlign.center,
              ),
              SizedBox(height: tokens.spaceLg),
              DesignButton(
                variant: DesignButtonVariant.filled,
                label: 'Erneut versuchen',
                onPressed: _loadMyPlaces,
              ),
            ],
          ),
        ),
      );
    }
    if (_myPlaces.isEmpty) {
      return Center(
        child: DesignText(
          'Du hast noch keine Orte hinzugefügt.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
      );
    }
    return DesignRefreshIndicator(
      onRefresh: _loadMyPlaces,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceSm,
          tokens.spaceLg,
          tokens.spaceXl,
        ),
        itemCount: _myPlaces.length,
        separatorBuilder: (_, _) => SizedBox(height: tokens.spaceMd),
        itemBuilder: (context, index) => PlaceCard(place: _myPlaces[index]),
      ),
    );
  }
}
