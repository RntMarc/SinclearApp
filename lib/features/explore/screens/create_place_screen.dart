import 'dart:developer' as developer;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../models/explore_models.dart';

class CreatePlaceScreen extends StatefulWidget {
  const CreatePlaceScreen({super.key});

  @override
  State<CreatePlaceScreen> createState() => _CreatePlaceScreenState();
}

class _CreatePlaceScreenState extends State<CreatePlaceScreen> {
  final _searchController = TextEditingController();
  List<OsmSearchResult> _results = [];
  bool _searching = false;
  String? _error;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _searching = true;
      _error = null;
      _results = [];
    });

    try {
      final explore = AppScope.of(context).explore;
      final results = await explore.searchOsm(query);
      if (!mounted) return;
      setState(() {
        _results = results;
        _searching = false;
      });
    } catch (e, st) {
      developer.log('Failed to search OSM', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = 'Suche fehlgeschlagen. Bitte versuche es erneut.';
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
            title: 'Ort hinzufügen',
          ),
          Expanded(child: _buildBody(tokens)),
        ],
      ),
    );
  }

  Widget _buildBody(DesignTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            tokens.spaceLg,
            tokens.spaceLg,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DesignTextField(
                controller: _searchController,
                label: 'Suchbegriff',
                hint: 'Name oder Ort suchen…',
                prefixIcon: Icons.search_rounded,
                onSubmitted: (_) => _search(),
              ),
              SizedBox(height: tokens.spaceMd),
              DesignButton(
                variant: DesignButtonVariant.filled,
                icon: Icons.search_rounded,
                label: _searching ? 'Suche läuft…' : 'Suchen',
                fullWidth: true,
                loading: _searching,
                onPressed: _searching ? null : _search,
              ),
              if (_error != null) ...[
                SizedBox(height: tokens.spaceMd),
                DesignText(
                  _error!,
                  style: DesignTextStyle.body,
                  color: tokens.danger,
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: tokens.spaceLg),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              tokens.spaceLg,
              0,
              tokens.spaceLg,
              tokens.spaceXl,
            ),
            children: [
              if (_results.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: tokens.spaceXl),
                  child: DesignText(
                    'Gib einen Namen oder Ort ein, um nach Einträgen zu suchen.',
                    textAlign: TextAlign.center,
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                  ),
                ),
              DesignCard.list(
                margin: EdgeInsets.zero,
                spacing: 0,
                children: [
                  ..._results.map(
                    (result) => DesignListTile(
                      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                      leading: Icon(
                        result.osmType == 'N'
                            ? Icons.location_on_rounded
                            : result.osmType == 'W'
                            ? Icons.route_rounded
                            : Icons.layers_rounded,
                        color: tokens.primary,
                      ),
                      title: result.name,
                      subtitle: 'OSM-ID: ${result.osmId}',
                      trailing: Icon(
                        Icons.add_circle_outline,
                        color: tokens.primary,
                      ),
                      onTap: () => context.push(
                        '/entdecken/neu/bestaetigen',
                        extra: result,
                      ),
                    ),
                  ),
                  DesignListTile(
                    padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
                    leading: Icon(
                      Icons.add_location_alt_rounded,
                      color: tokens.primary,
                    ),
                    title: 'Ort nicht gefunden? Manuell einreichen',
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: tokens.primary,
                    ),
                    onTap: () => context.push('/entdecken/neu/melden'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
