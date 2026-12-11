import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/app.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/features/body_tracking/data/photo_source.dart';
import 'package:nutrihub/features/custom_foods/data/custom_food_ai_client.dart';
import 'package:nutrihub/features/custom_foods/domain/custom_food_draft.dart';
import 'package:nutrihub/features/custom_foods/presentation/controllers/custom_food_providers.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/voice_logging/data/voice_meal_parser.dart';
import 'package:nutrihub/features/voice_logging/domain/voice_meal.dart';

import '../../helpers/food_catalog_helpers.dart';
import '../../helpers/gamification_helpers.dart';
import '../../helpers/onboarding_helpers.dart';

final _now = DateTime(2026, 12, 10, 8, 10);

/// Foto da tabela nutricional (os bytes nao importam para a IA falsa).
final class _FakeLabelSource implements PhotoSource {
  var picks = 0;

  @override
  bool get supportsCamera => false;

  @override
  Future<Uint8List?> pick({required bool fromCamera}) async {
    picks++;
    return Uint8List.fromList(List.filled(2048, 7));
  }
}

/// Edge Function falsa: o JSON que o Gemini Vision devolve para um rotulo
/// ANVISA "Porcao de 50 g (1 fatia)" sem o nome do produto na foto.
final class _FakeAi implements CustomFoodAiClient {
  Uint8List? lastImage;

  @override
  bool get isAvailable => true;

  @override
  Future<CustomFoodDraft> parseLabel(
    Uint8List image, {
    String mime = 'image/jpeg',
  }) async {
    lastImage = image;
    return SupabaseCustomFoodAiClient.draftFromResponse({
      'food': {
        'found': true,
        'name': null,
        'serving_unit': 'fatia',
        'serving_grams': 50,
        'is_liquid': false,
        'kcal': 130,
        'carbs_g': 25,
        'protein_g': 4,
        'fat_g': 1,
        'saturated_fat_g': 0.3,
        'fiber_g': 1.5,
        'sodium_mg': 210,
      },
    });
  }

  @override
  Future<CustomFoodDraft> parseText(String text) =>
      throw const AppException('fora do ar', code: 'custom_food_ai_error');

  @override
  Future<CustomFoodDraft> parseAudio(Uint8List wav) =>
      throw const AppException('fora do ar', code: 'custom_food_ai_error');
}

/// Voz com servidor fora do ar: a frase digitada cai no parser local.
final class _OfflineVoice implements RemoteVoiceMealParser {
  @override
  bool get isAvailable => true;

  @override
  Future<VoiceMealDraft> parseAudio(Uint8List wav, VoiceParseContext context) =>
      throw const AppException('fora do ar', code: 'voice_unreachable');

  @override
  Future<VoiceMealDraft> parseText(String text, VoiceParseContext context) =>
      throw const AppException('fora do ar', code: 'voice_unreachable');
}

String _fieldText(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.byKey(Key(key))).controller!.text;

void main() {
  testWidgets(
    'DoD Modulo 7: foto do rotulo preenche o cadastro, salva e o alimento '
    'ja e registrado falando "comi 2 fatias do pão artesanal da padaria"',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final ai = _FakeAi();
      final photos = _FakeLabelSource();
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
            diaryClockProvider.overrideWithValue(() => _now),
            customFoodAiClientProvider.overrideWithValue(ai),
            labelPhotoSourceProvider.overrideWithValue(photos),
            remoteVoiceMealParserProvider.overrideWithValue(_OfflineVoice()),
          ],
          child: const NutriHubApp(),
        ),
      );
      await tester.pumpAndSettle();
      await signUpAndConsent(tester);
      await completeOnboardingWithSuggestion(tester);

      await tester.tap(find.byIcon(Icons.restaurant_menu_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('slot_add_breakfast')));
      await tester.pumpAndSettle();

      // A busca so acha outros paes -> oferece cadastrar com o nome digitado.
      await tester.enterText(
        find.byKey(const Key('add_food_search_field')),
        'pão artesanal da padaria',
      );
      await tester.pumpAndSettle();
      // O atalho fica no fim da lista de resultados.
      await tester.scrollUntilVisible(
        find.byKey(const Key('add_food_create_custom')),
        400,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add_food_create_custom')));
      await tester.pumpAndSettle();
      expect(
        _fieldText(tester, 'custom_food_name_field'),
        'Pão artesanal da padaria',
      );

      // Primeira foto: falta o consentimento de IA efemera.
      await tester.tap(find.byKey(const Key('custom_food_label_button')));
      await tester.pumpAndSettle();
      expect(photos.picks, 0);
      expect(find.byKey(const Key('custom_food_ai_error')), findsOneWidget);
      await tester.tap(find.byKey(const Key('custom_food_ai_consent_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('custom_food_label_button')));
      await tester.pumpAndSettle();
      expect(ai.lastImage, isNotNull);
      expect(find.byKey(const Key('custom_food_ai_notice')), findsOneWidget);
      // O nome digitado continua; a porcao e os valores vieram do rotulo.
      expect(
        _fieldText(tester, 'custom_food_name_field'),
        'Pão artesanal da padaria',
      );
      expect(_fieldText(tester, 'custom_food_serving_field'), '50');
      expect(_fieldText(tester, 'custom_food_kcal_field'), '130');
      expect(_fieldText(tester, 'custom_food_carbs_field'), '25');
      expect(_fieldText(tester, 'custom_food_saturated_field'), '0,3');
      expect(_fieldText(tester, 'custom_food_sodium_field'), '210');

      // 4*25 + 4*4 + 9*1 = 125 kcal: bate com 130 (arredondamento).
      await tester.ensureVisible(
        find.byKey(const Key('custom_food_energy_check')),
      );
      expect(find.byKey(const Key('custom_food_energy_ok')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('custom_food_energy_ok')))
            .data,
        contains('125 kcal'),
      );

      // Digitar kJ por engano acende o alerta e sugere a conta.
      await tester.enterText(
        find.byKey(const Key('custom_food_kcal_field')),
        '544',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom_food_energy_warn')), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('custom_food_use_computed_kcal')),
      );
      await tester.tap(find.byKey(const Key('custom_food_use_computed_kcal')));
      await tester.pumpAndSettle();
      expect(_fieldText(tester, 'custom_food_kcal_field'), '125');
      await tester.enterText(
        find.byKey(const Key('custom_food_kcal_field')),
        '130',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Por 100 g: 260 kcal · C 50 · P 8 · G 2'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('custom_food_save_button')));
      await tester.pumpAndSettle();

      // Volta ao registro ja com a porcao do alimento novo aberta.
      expect(find.byKey(const Key('food_portion_sheet')), findsOneWidget);
      expect(find.textContaining('fatia (50 g)'), findsWidgets);
      await tester.ensureVisible(
        find.byKey(const Key('food_portion_confirm_button')),
      );
      await tester.tap(find.byKey(const Key('food_portion_confirm_button')));
      await tester.pumpAndSettle();
      final customId = (await (db.select(
        db.foods,
      )..where((t) => t.source.equals('custom'))).getSingle()).id;
      // A busca ja encontra o alimento novo (indexado na hora).
      await tester.scrollUntilVisible(
        find.byKey(Key('food_result_$customId')),
        -400,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.byKey(Key('food_result_$customId')), findsOneWidget);
      await tester.tap(find.byKey(const Key('diary_tray_save_button')));
      await tester.pumpAndSettle();
      await dismissCelebrations(tester);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Registro por voz/texto offline usando o alimento recem-criado.
      await tester.tap(find.byKey(const Key('diary_voice_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('voice_text_field')),
        'comi 2 fatias do pão artesanal da padaria',
      );
      await tester.tap(find.byKey(const Key('voice_text_submit')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('voice_item_name_0'))).data,
        'Pão artesanal da padaria',
      );
      expect(find.byKey(const Key('voice_item_estimated_0')), findsNothing);
      await tester.tap(find.byKey(const Key('voice_confirm_button')));
      await tester.pumpAndSettle();
      await dismissCelebrations(tester);

      final entries = await (db.select(
        db.mealEntries,
      )..where((t) => t.foodId.equals(customId))).get();
      expect(
        {for (final e in entries) e.entrySource: (e.grams, e.kcal)},
        {'search': (50.0, 130.0), 'voice': (100.0, 260.0)},
      );

      final outbox = await (db.select(
        db.syncOutboxEntries,
      )..where((t) => t.entityTable.equals('custom_foods'))).get();
      expect(outbox.single.entityId, customId);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      await db.close();
    },
  );
}
