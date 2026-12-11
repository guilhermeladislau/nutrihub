import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/app.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/voice_logging/data/voice_meal_parser.dart';
import 'package:nutrihub/features/voice_logging/data/voice_memory_repository.dart';
import 'package:nutrihub/features/voice_logging/data/voice_recorder.dart';
import 'package:nutrihub/features/voice_logging/domain/voice_meal.dart';
import 'package:nutrihub/features/voice_logging/domain/wav_encoder.dart';

import '../../helpers/food_catalog_helpers.dart';
import '../../helpers/onboarding_helpers.dart';

final _now = DateTime(2026, 12, 10, 12, 30);

/// Gravador falso: 1,5 s de silencio em memoria.
final class _FakeRecorder implements VoiceRecorder {
  var recordings = 0;

  @override
  Future<void> start() async => recordings++;

  @override
  Future<Uint8List> stop() async =>
      WavEncoder.wrapPcm16(Uint8List(16000 * 2 * 3 ~/ 2));

  @override
  Future<void> cancel() async {}

  @override
  Stream<double> levels() => const Stream.empty();

  @override
  Future<void> dispose() async {}
}

/// Edge Function falsa: devolve o JSON que o Gemini daria para a frase do
/// DoD; texto digitado simula servidor fora do ar (cai no parser local).
final class _FakeRemote implements RemoteVoiceMealParser {
  Uint8List? lastAudio;

  @override
  bool get isAvailable => true;

  @override
  Future<VoiceMealDraft> parseAudio(
    Uint8List wav,
    VoiceParseContext context,
  ) async {
    lastAudio = wav;
    expect(context.toJson()['now_local'], '2026-12-10T12:30:00');
    return VoiceMealDraft.fromJson({
      'transcript':
          'Hoje no almoço eu comi 100g de arroz, 100g de feijão, 120g de '
          'frango e 200g de legumes variados',
      'day_offset': 0,
      'slot_key': 'lunch',
      'items': [
        {
          'spoken_name': '100g de arroz',
          'food_query': 'arroz',
          'quantity': 100,
          'unit': 'g',
        },
        {
          'spoken_name': '100g de feijão',
          'food_query': 'feijão',
          'quantity': 100,
          'unit': 'g',
        },
        {
          'spoken_name': '120g de frango',
          'food_query': 'frango',
          'quantity': 120,
          'unit': 'g',
        },
        {
          'spoken_name': '200g de legumes variados',
          'food_query': 'legumes variados',
          'quantity': 200,
          'unit': 'g',
        },
      ],
      'ambiguities': <String>[],
    }, source: VoiceDraftSource.gemini);
  }

  @override
  Future<VoiceMealDraft> parseText(String text, VoiceParseContext context) {
    throw const AppException('fora do ar', code: 'voice_unreachable');
  }
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  testWidgets(
    'DoD Modulo 4: fala do almoco -> confirmacao -> troca o preparo do '
    'frango em 1 toque -> salva; na proxima fala lembra a escolha',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final recorder = _FakeRecorder();
      final remote = _FakeRemote();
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
            remoteVoiceMealParserProvider.overrideWithValue(remote),
            voiceRecorderFactoryProvider.overrideWithValue(() => recorder),
          ],
          child: const NutriHubApp(),
        ),
      );
      await tester.pumpAndSettle();
      await signUpAndConsent(tester);
      await completeOnboardingWithSuggestion(tester);

      await tester.tap(find.byIcon(Icons.restaurant_menu_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('diary_voice_button')));
      await tester.pumpAndSettle();

      // Sem consentimento de IA: explica e oferece autorizar.
      await tester.tap(find.byKey(const Key('voice_mic_button')));
      await tester.pumpAndSettle();
      expect(recorder.recordings, 0);
      expect(find.byKey(const Key('voice_grant_ai_consent')), findsOneWidget);
      await tester.tap(find.byKey(const Key('voice_grant_ai_consent')));
      await tester.pumpAndSettle();

      // Toca para gravar, toca para enviar.
      await tester.tap(find.byKey(const Key('voice_mic_button')));
      await tester.pump();
      expect(_text(tester, 'voice_mic_label'), 'Toque para enviar');
      await tester.tap(find.byKey(const Key('voice_mic_button')));
      await tester.pumpAndSettle();
      expect(remote.lastAudio, isNotNull);

      // Tela de confirmacao: 4 itens, almoco de hoje, frango grelhado.
      expect(find.byKey(const Key('voice_transcript')), findsOneWidget);
      expect(find.text('Hoje'), findsWidgets);
      expect(_text(tester, 'voice_item_name_2'), 'Peito de frango grelhado');
      expect(_text(tester, 'voice_item_portion_2'), '120 g');
      expect(_text(tester, 'voice_total_summary'), startsWith('4 itens'));
      final kcalBefore = _text(tester, 'voice_item_kcal_2');

      // Troca o preparo em 1 toque (mantem os 120 g ditos).
      await tester.ensureVisible(find.byKey(const Key('voice_alt_2_taco-408')));
      await tester.tap(find.byKey(const Key('voice_alt_2_taco-408')));
      await tester.pumpAndSettle();
      expect(_text(tester, 'voice_item_name_2'), 'Peito de frango cozido');
      expect(_text(tester, 'voice_item_portion_2'), '120 g');
      expect(_text(tester, 'voice_item_kcal_2'), isNot(kcalBefore));

      await tester.tap(find.byKey(const Key('voice_confirm_button')));
      await tester.pumpAndSettle();
      expect(find.text('4 itens salvos por voz'), findsOneWidget);
      expect(_text(tester, 'diary_slot_summary_lunch'), startsWith('4 itens'));

      final entries = await db.select(db.mealEntries).get();
      expect(entries.map((e) => e.entrySource).toSet(), {'voice'});
      expect(entries.where((e) => e.isEstimated), isEmpty);
      final alias = await VoiceMemoryRepository(db: db)
          .find(entries.first.userId, 'frango');
      expect(alias?.foodId, 'taco-408');

      // Proxima vez, por texto (servidor fora do ar -> parser local):
      // "frango" ja vem como o cozido escolhido antes.
      await tester.tap(find.byKey(const Key('diary_voice_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('voice_text_field')),
        'no jantar comi 150g de frango e arroz',
      );
      await tester.tap(find.byKey(const Key('voice_text_submit')));
      await tester.pumpAndSettle();
      expect(_text(tester, 'voice_item_name_0'), 'Peito de frango cozido');
      // Frango e arroz foram confirmados na primeira refeicao.
      expect(find.text('Como da última vez'), findsNWidgets(2));
      expect(find.byKey(const Key('voice_item_estimated_1')), findsOneWidget);
      expect(
        find.text('Interpretado no aparelho (servidor indisponível).'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('voice_confirm_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('diary_slot_summary_dinner')),
      );
      expect(_text(tester, 'diary_slot_summary_dinner'), startsWith('2 itens'));
      final dinner = await (db.select(
        db.mealEntries,
      )..where((t) => t.isEstimated.equals(true))).get();
      expect(dinner.single.foodName, startsWith('Arroz'));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      await db.close();
    },
  );
}
