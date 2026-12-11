import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/app.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/data/open_food_facts_client.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';

import '../../helpers/food_catalog_helpers.dart';
import '../../helpers/gamification_helpers.dart';
import '../../helpers/onboarding_helpers.dart';

final _now = DateTime(2026, 12, 10, 12, 30);

OpenFoodFactsClient _fakeOff() {
  return OpenFoodFactsClient(
    httpClient: MockClient((_) async {
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'status': 1,
            'product': {
              'product_name': 'Barra de cereal',
              'brands': 'Marca Exemplo',
              'serving_quantity': 25,
              'nutriments': {
                'energy-kcal_100g': 380,
                'proteins_100g': 6,
                'carbohydrates_100g': 70,
                'fat_100g': 8,
                'fiber_100g': 4,
              },
            },
          }),
        ),
        200,
      );
    }),
  );
}

String _text(WidgetTester tester, String key) {
  return tester.widget<Text>(find.byKey(Key(key))).data!;
}

Future<void> _searchAndAdd(
  WidgetTester tester,
  String query,
  String foodId, {
  int increments = 0,
}) async {
  await tester.enterText(find.byKey(const Key('add_food_search_field')), query);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('food_result_$foodId')));
  await tester.pumpAndSettle();
  for (var i = 0; i < increments; i++) {
    await tester.tap(find.byKey(const Key('portion_increment_button')));
    await tester.pump();
  }
  await tester.ensureVisible(
    find.byKey(const Key('food_portion_confirm_button')),
  );
  await tester.tap(find.byKey(const Key('food_portion_confirm_button')));
  await tester.pumpAndSettle();
}

Future<void> _saveTray(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('diary_tray_save_button')));
  await tester.pumpAndSettle();
  await dismissCelebrations(tester);
}

void main() {
  testWidgets(
    'DoD Modulo 3: dia inteiro com busca multipla, combo, codigo de barras '
    'e copia de refeicao',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            connectivityControllerProvider.overrideWith(
              () => ConnectivityController(listenToPlatform: false),
            ),
            foodCatalogSeederProvider.overrideWithValue(
              syncDiskCatalogSeeder(db),
            ),
            openFoodFactsClientProvider.overrideWithValue(_fakeOff()),
            diaryClockProvider.overrideWithValue(() => _now),
          ],
          child: const NutriHubApp(),
        ),
      );
      await tester.pumpAndSettle();
      await signUpAndConsent(tester);
      await completeOnboardingWithSuggestion(tester);

      await tester.tap(find.byIcon(Icons.restaurant_menu_outlined));
      await tester.pumpAndSettle();
      expect(_text(tester, 'diary_day_label'), 'Hoje');
      expect(find.byKey(const Key('diary_slot_breakfast')), findsOneWidget);

      // Cafe da manha: 3 itens de uma vez pela busca (adicao multipla).
      await tester.tap(find.byKey(const Key('slot_add_breakfast')));
      await tester.pumpAndSettle();
      await _searchAndAdd(tester, 'pao frances', 'taco-53');
      await _searchAndAdd(tester, 'ovo cozido', 'taco-488', increments: 2);
      await _searchAndAdd(tester, 'cafe', 'taco-471');
      expect(_text(tester, 'diary_tray_summary'), startsWith('3 itens'));
      await _saveTray(tester);
      expect(
        _text(tester, 'diary_slot_summary_breakfast'),
        startsWith('3 itens'),
      );

      // Almoco pela busca e salvo como combo.
      await tester.tap(find.byKey(const Key('slot_add_lunch')));
      await tester.pumpAndSettle();
      await _searchAndAdd(tester, 'arroz', 'taco-3');
      await _searchAndAdd(tester, 'feijao', 'taco-561');
      await _searchAndAdd(tester, 'frango grelhado', 'taco-410');
      await _saveTray(tester);
      expect(_text(tester, 'diary_slot_summary_lunch'), startsWith('3 itens'));

      await tester.tap(find.byKey(const Key('slot_menu_lunch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('slot_save_combo_lunch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('combo_save_button')));
      await tester.pumpAndSettle();

      // Lanche: codigo de barras (Open Food Facts falso).
      await tester.ensureVisible(
        find.byKey(const Key('slot_add_afternoon_snack')),
      );
      await tester.tap(find.byKey(const Key('slot_add_afternoon_snack')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('add_food_search_field')),
        '7891000100103',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('barcode_lookup_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Barra de cereal'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('food_portion_confirm_button')));
      await tester.pumpAndSettle();
      await _saveTray(tester);
      expect(
        _text(tester, 'diary_slot_summary_afternoon_snack'),
        '1 item · 95 kcal',
      );

      // Jantar: combo favorito em 1 toque.
      await tester.ensureVisible(find.byKey(const Key('slot_add_dinner')));
      await tester.tap(find.byKey(const Key('slot_add_dinner')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Favoritos'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('combo_add_'),
        ),
      );
      await tester.pumpAndSettle();
      await _saveTray(tester);
      await tester.ensureVisible(
        find.byKey(const Key('diary_slot_summary_dinner')),
      );
      expect(_text(tester, 'diary_slot_summary_dinner'), startsWith('3 itens'));

      final todayKcal = _text(tester, 'diary_day_kcal');

      // Amanha: copiar o almoco do dia anterior em 2 toques.
      await tester.tap(find.byKey(const Key('diary_day_2026-12-11')));
      await tester.pumpAndSettle();
      expect(_text(tester, 'diary_day_label'), 'Amanhã');
      await tester.tap(find.byKey(const Key('slot_menu_lunch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('slot_copy_yesterday_lunch')));
      await tester.pumpAndSettle();
      expect(_text(tester, 'diary_slot_summary_lunch'), startsWith('3 itens'));

      // Voltar para hoje mantem o total do dia.
      await tester.tap(find.byKey(const Key('diary_today_button')));
      await tester.pumpAndSettle();
      expect(_text(tester, 'diary_day_kcal'), todayKcal);

      // Recentes do cafe da manha sugerem o que se come nessa refeicao.
      await tester.tap(find.byKey(const Key('slot_add_breakfast')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quick_add_taco-488')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_taco-410')), findsNothing);
      await tester.tap(find.byKey(const Key('quick_add_taco-488')));
      await tester.pumpAndSettle();
      expect(_text(tester, 'diary_tray_summary'), startsWith('1 item'));

      // Home: anel e medias leem o mesmo diario.
      // App em pt-BR: a dica do botao e 'Voltar', nao 'Back'.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.grid_view_outlined));
      await tester.pumpAndSettle();
      expect(_text(tester, 'ring_consumed_value'), todayKcal.split(' ').first);
      await tester.ensureVisible(find.byKey(const Key('period_avg_kcal')));
      await tester.pumpAndSettle();
      // Periodo termina hoje: a copia feita para amanha nao entra na media.
      expect(_text(tester, 'period_logged_days'), startsWith('1 de 7 dias'));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      await db.close();
    },
  );
}
