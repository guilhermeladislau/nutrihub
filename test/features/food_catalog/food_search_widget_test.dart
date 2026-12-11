import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/data/open_food_facts_client.dart';
import 'package:nutrihub/features/food_catalog/presentation/screens/food_search_screen.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';

import '../../helpers/food_catalog_helpers.dart';

const _userId = '0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b';

String _text(WidgetTester tester, String key) {
  return tester.widget<Text>(find.byKey(Key(key))).data!;
}

String _fieldText(WidgetTester tester, String key) {
  return tester.widget<TextField>(find.byKey(Key(key))).controller!.text;
}

Future<void> _closeDatabase(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 5));
  await db.close();
}

void main() {
  testWidgets(
    'DoD Modulo 2: busca sem acento -> porcao caseira <-> gramas recalcula macros',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      var offCalls = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            sessionUserIdProvider.overrideWithValue(_userId),
            foodCatalogSeederProvider.overrideWithValue(
              syncDiskCatalogSeeder(db),
            ),
            connectivityControllerProvider.overrideWith(
              () => ConnectivityController(listenToPlatform: false),
            ),
            openFoodFactsClientProvider.overrideWithValue(
              OpenFoodFactsClient(
                httpClient: MockClient((_) async {
                  offCalls++;
                  return http.Response.bytes(
                    utf8.encode(
                      jsonEncode({
                        'status': 1,
                        'product': {
                          'product_name': 'Granola tradicional',
                          'brands': 'Marca Exemplo',
                          'serving_quantity': 40,
                          'nutriments': {
                            'energy-kcal_100g': 412,
                            'proteins_100g': 9.5,
                            'carbohydrates_100g': 68,
                            'fat_100g': 11.2,
                          },
                        },
                      }),
                    ),
                    200,
                  );
                }),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const FoodSearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Preparando catálogo offline...'), findsNothing);
      expect(find.byKey(const Key('food_suggestion_aipim')), findsOneWidget);

      // Busca sem acento.
      await tester.enterText(
        find.byKey(const Key('food_search_field')),
        'pao queijo',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('food_result_taco-140')), findsOneWidget);
      expect(find.text('Pão de queijo assado'), findsOneWidget);
      expect(_text(tester, 'food_search_status'), contains('busca em'));

      // Abre a porcao: unidade media (25 g) sugerida.
      await tester.tap(find.byKey(const Key('food_result_taco-140')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('food_portion_sheet')), findsOneWidget);
      expect(_text(tester, 'portion_grams_label'), '1 × unidade média = 25 g');
      expect(_text(tester, 'portion_kcal_value'), '91');

      // Troca para gramas preservando o peso.
      await tester.tap(find.byKey(const Key('portion_chip_grama')));
      await tester.pumpAndSettle();
      expect(_fieldText(tester, 'portion_quantity_field'), '25');
      expect(_text(tester, 'portion_kcal_value'), '91');

      // Digita 50 g: macros recalculam na hora.
      await tester.enterText(
        find.byKey(const Key('portion_quantity_field')),
        '50',
      );
      await tester.pump();
      expect(_text(tester, 'portion_kcal_value'), '182');
      expect(_text(tester, 'portion_protein_value'), '2,5 g');

      // Volta para a medida caseira: 50 g = 2 unidades medias.
      await tester.ensureVisible(
        find.byKey(const Key('portion_chip_unidade_m')),
      );
      await tester.tap(find.byKey(const Key('portion_chip_unidade_m')));
      await tester.pumpAndSettle();
      expect(_fieldText(tester, 'portion_quantity_field'), '2');
      expect(_text(tester, 'portion_grams_label'), '2 × unidade média = 50 g');

      await tester.ensureVisible(
        find.byKey(const Key('food_portion_close_button')),
      );
      await tester.tap(find.byKey(const Key('food_portion_close_button')));
      await tester.pumpAndSettle();

      // Regionalismo: macaxeira -> mandioca.
      await tester.enterText(
        find.byKey(const Key('food_search_field')),
        'macaxeira',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Mandioca'), findsWidgets);

      // Codigo de barras: consulta o Open Food Facts e guarda no cache.
      await tester.enterText(
        find.byKey(const Key('food_search_field')),
        '7891000100103',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('barcode_lookup_button')));
      await tester.pumpAndSettle();
      expect(find.text('Granola tradicional'), findsOneWidget);
      expect(offCalls, 1);

      final cached = await ProviderScope.containerOf(
        tester.element(find.byType(FoodSearchScreen)),
      ).read(foodCatalogRepositoryProvider).findByBarcode('7891000100103');
      expect(cached?.brand, 'Marca Exemplo');

      await _closeDatabase(tester, db);
    },
  );
}
