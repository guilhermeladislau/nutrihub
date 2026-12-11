import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/app.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/features/body_tracking/data/photo_source.dart';
import 'package:nutrihub/features/body_tracking/domain/body_models.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/shared/widgets/split_flap_metric_board.dart';

import '../../helpers/food_catalog_helpers.dart';
import '../../helpers/gamification_helpers.dart';
import '../../helpers/onboarding_helpers.dart';

/// PNG 1x1 valido.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGD4DwABBAEAwS2OUAAAAABJRU5ErkJggg==',
);

final class _FakePhotoSource implements PhotoSource {
  int picks = 0;

  @override
  bool get supportsCamera => false;

  @override
  Future<Uint8List?> pick({required bool fromCamera}) async {
    picks++;
    return _png;
  }
}

String _cell(WidgetTester tester, String key) {
  return tester.widget<SplitFlapCell>(find.byKey(Key(key))).valueText;
}

String _text(WidgetTester tester, String key) {
  return tester.widget<Text>(find.byKey(Key(key))).data!;
}

Future<void> _tapVisible(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// O aviso de confirmacao fica 4 s sobre o FAB; espera sumir e fecha a
/// comemoracao de nivel (Modulo 6) se houver.
Future<void> _waitSnackBar(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
  await dismissCelebrations(tester);
}

Future<void> _logWeight(WidgetTester tester, int daysAgo, String kg) async {
  await _waitSnackBar(tester);
  await tester.tap(find.byKey(const Key('body_add_weight_fab')));
  await tester.pumpAndSettle();
  final chip = find.byKey(Key('body_day_chip_$daysAgo'));
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pump();
  await tester.enterText(find.byKey(const Key('weight_field')), kg);
  await tester.tap(find.byKey(const Key('weight_save_button')));
  await tester.pumpAndSettle();
}

Future<void> _logMeasurements(
  WidgetTester tester,
  Map<String, String> values,
) async {
  await tester.tap(find.byKey(const Key('body_add_measurements_button')));
  await tester.pumpAndSettle();
  for (final MapEntry(key: site, value: cm) in values.entries) {
    await tester.enterText(find.byKey(Key('measure_field_$site')), cm);
  }
  await tester.tap(find.byKey(const Key('measurements_save_button')));
  await tester.pumpAndSettle();
  await dismissCelebrations(tester);
}

Future<void> _addFrontPhoto(WidgetTester tester) async {
  await _tapVisible(tester, 'add_photo_button');
  expect(find.byKey(const Key('pose_guide_sheet')), findsOneWidget);
  expect(find.byKey(const Key('photo_from_camera')), findsNothing);
  expect(find.text('Hoje'), findsWidgets);
  expect(find.byKey(const Key('photo_date_change')), findsOneWidget);
  await tester.tap(find.byKey(const Key('pose_front')));
  await tester.pump();
  await tester.tap(find.byKey(const Key('photo_from_gallery')));
  await tester.pumpAndSettle();
  await dismissCelebrations(tester);
}

void main() {
  testWidgets(
    'DoD Modulo 5: semana de pesagens com agua, tendencia suavizada e '
    'comparacao de fotos e medidas entre datas',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var now = DateTime(2026, 11, 12, 8);
      final photos = _FakePhotoSource();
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
            diaryClockProvider.overrideWithValue(() => now),
            photoSourceProvider.overrideWithValue(photos),
          ],
          child: const NutriHubApp(),
        ),
      );
      await tester.pumpAndSettle();
      await signUpAndConsent(tester);
      await completeOnboardingWithSuggestion(tester);

      // Ranks sairam da barra e abrem pela Home.
      expect(find.text('9 Ranks'), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(Icons.monitor_weight_outlined),
        ),
      );
      await tester.pumpAndSettle();
      expect(_cell(tester, 'body_trend_value'), '—');

      // 12/11: foto de frente e medidas de partida.
      await _addFrontPhoto(tester);
      expect(photos.picks, 1);
      await _logMeasurements(tester, {'waist': '90', 'hip': '104'});
      expect(find.text('2 medidas salvas'), findsOneWidget);

      // 4 semanas depois: uma semana de pesagens oscilando com agua.
      now = DateTime(2026, 12, 10, 8);
      const week = ['80', '81,2', '79,6', '80,4', '79,1', '80,6', '79,4'];
      for (var i = 0; i < week.length; i++) {
        await _logWeight(tester, 6 - i, week[i]);
      }
      expect(find.textContaining('Pesagem salva'), findsOneWidget);
      expect(_cell(tester, 'body_scale_value'), '79,4');
      // Balanca variou 2,1 kg; a tendencia fica perto de 80 e estavel.
      expect(_cell(tester, 'body_trend_value'), '79,9');
      expect(_text(tester, 'body_rate_status'), contains('estável'));
      expect(find.byKey(const Key('weight_trend_chart')), findsOneWidget);
      await _waitSnackBar(tester);
      await _tapVisible(tester, 'trend_range_week');
      expect(
        tester
            .widget<SegmentedButton<TrendRange>>(
              find.byKey(const Key('trend_range_selector')),
            )
            .selected,
        {TrendRange.week},
      );
      expect(find.byKey(const Key('weight_trend_chart')), findsOneWidget);

      // A pesagem mais recente vira o peso atual do perfil.
      final profile = await db.select(db.userProfiles).getSingle();
      expect(profile.weightKg, closeTo(79.4, 0.001));

      // Medidas de hoje e comparacao com 12/11.
      await _logMeasurements(tester, {'waist': '88,5', 'hip': '103'});
      await tester.ensureVisible(find.byKey(const Key('measure_row_waist')));
      expect(_text(tester, 'measure_delta_waist'), '-1,5');
      expect(_text(tester, 'measure_delta_hip'), '-1,0');

      // Segunda foto e comparacao lado a lado.
      await _addFrontPhoto(tester);
      final rows = await db.select(db.progressPhotos).get();
      expect(rows, hasLength(2));
      await _tapVisible(tester, 'compare_photos_button');
      expect(find.byKey(const Key('photo_compare_screen')), findsOneWidget);
      final first = rows.firstWhere((r) => r.localDate == '2026-11-12');
      final second = rows.firstWhere((r) => r.localDate == '2026-12-10');
      expect(
        find.byKey(Key('compare_before_image_${first.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('compare_after_image_${second.id}')),
        findsOneWidget,
      );
      expect(_text(tester, 'compare_days_apart'), '28 dias entre as fotos');

      // Pesos e medidas sincronizam; fotos nunca entram na outbox.
      final outbox = await db.select(db.syncOutboxEntries).get();
      final tables = outbox.map((o) => o.entityTable).toSet();
      expect(tables, containsAll(['weight_entries', 'body_measurements']));
      expect(tables, isNot(contains('progress_photos')));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      await db.close();
    },
  );
}
