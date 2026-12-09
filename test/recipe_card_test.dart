import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/features/recipes/models/recipes_models.dart';
import 'package:sinclear_beyond/features/recipes/widgets/recipe_card.dart';

Widget wrap(Widget child) {
  return DesignScope(
    variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
    child: MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

RecipeListItem recipe({String? image}) {
  return RecipeListItem(
    id: 'r1',
    title: 'Kürbissuppe',
    category: 'suppen',
    image: image,
    servings: 4,
    avgRating: 4.5,
    ratingCount: 3,
    createdAt: '2026-01-01T00:00:00Z',
    updatedAt: '2026-01-01T00:00:00Z',
  );
}

void main() {
  testWidgets('RecipeCard zeigt Titel, Kategorie und Bewertung', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(RecipeCard(recipe: recipe())));

    expect(find.text('Kürbissuppe'), findsOneWidget);
    expect(find.text('Suppen'), findsOneWidget);
    expect(find.text('4.5'), findsOneWidget);
    expect(find.text('(3)'), findsOneWidget);
  });

  testWidgets('RecipeCard fällt ohne Bild auf das Kategorie-Symbol zurück', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(RecipeCard(recipe: recipe())));

    expect(find.text('🍲'), findsOneWidget);
  });
}
