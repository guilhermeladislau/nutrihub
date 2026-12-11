import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/app.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/gamification/domain/gamification_models.dart';
import 'package:nutrihub/features/gamification/presentation/widgets/xp_celebration.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/shared/time/local_day.dart';
import 'package:nutrihub/shared/widgets/split_flap_metric_board.dart';

import '../../helpers/food_catalog_helpers.dart';
import '../../helpers/gamification_helpers.dart';
import '../../helpers/onboarding_helpers.dart';

/// Quinta-feira: ontem (quarta) esta na mesma semana do diario.
final _now = DateTime(2026, 12, 10, 20);

String _text(WidgetTester tester, String key) {
  return tester.widget<Text>(find.byKey(Key(key))).data!;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Registra um alimento numa refeicao do dia aberto no Diario.
Future<void> _logMeal(
  WidgetTester tester,
  String slot,
  String query,
  String foodId,
) async {
  await _tap(tester, find.byKey(Key('slot_add_$slot')));
  await tester.enterText(find.byKey(const Key('add_food_search_field')), query);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('food_result_$foodId')));
  await tester.pumpAndSettle();
  await _tap(tester, find.byKey(const Key('food_portion_confirm_button')));
  await tester.tap(find.byKey(const Key('diary_tray_save_button')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'DoD Modulo 6: ultima refeicao do dia anima o XP, aumenta a sequencia, '
    'conclui um desafio e sobe de nivel, tudo offline',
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
            diaryClockProvider.overrideWithValue(() => _now),
          ],
          child: const NutriHubApp(),
        ),
      );
      await tester.pumpAndSettle();
      await signUpAndConsent(tester);
      await completeOnboardingWithSuggestion(tester);

      // Ponto de partida na Home.
      expect(find.byKey(const Key('gamification_panel')), findsOneWidget);
      expect(_text(tester, 'level_value'), '1');
      expect(_text(tester, 'streak_value'), '0');
      expect(_text(tester, 'daily_quests_done'), '0/3');

      // Ontem: almoco registrado depois (retroativo vale ate 7 dias).
      await tester.tap(find.byIcon(Icons.restaurant_menu_outlined));
      await tester.pumpAndSettle();
      final yesterday = LocalDay.key(LocalDay.addDays(_now, -1));
      await _tap(tester, find.byKey(Key('diary_day_$yesterday')));
      await _logMeal(tester, 'lunch', 'arroz', 'taco-3');
      expect(find.byKey(const Key('xp_gain_banner')), findsOneWidget);
      expect(_text(tester, 'xp_gain_amount'), '+10 XP');
      expect(find.byKey(const Key('level_up_dialog')), findsNothing);

      // Hoje: cafe, almoco e jantar. O nivel sobe na ultima refeicao.
      await _tap(tester, find.byKey(const Key('diary_today_button')));
      await _logMeal(tester, 'breakfast', 'pao frances', 'taco-53');
      expect(find.byKey(const Key('level_up_dialog')), findsNothing);
      await _logMeal(tester, 'lunch', 'feijao', 'taco-561');
      expect(find.byKey(const Key('level_up_dialog')), findsNothing);
      await _logMeal(tester, 'dinner', 'frango grelhado', 'taco-410');

      expect(find.byKey(const Key('level_up_dialog')), findsOneWidget);
      expect(
        tester
            .widget<SplitFlapCell>(find.byKey(const Key('level_up_value')))
            .valueText,
        '2',
      );
      // A barra da faixa anima de 0 (nivel novo) ate o progresso atual.
      final bar = tester.widget<XpProgressBar>(
        find.byKey(const Key('xp_gain_bar')),
      );
      expect(bar.from, 0);
      expect(bar.to, greaterThan(0));
      expect(_text(tester, 'xp_gain_amount'), startsWith('+'));
      expect(await dismissCelebrations(tester), 1);

      // Home: nivel 2, sequencia de 2 dias e o desafio de registro feito.
      await tester.tap(find.byIcon(Icons.grid_view_outlined));
      await tester.pumpAndSettle();
      expect(_text(tester, 'level_value'), '2');
      expect(_text(tester, 'streak_value'), '2');
      final registration = QuestCatalog.dailyFor(_now).first;
      expect(
        find.byKey(Key('quest_status_${registration.key}_done')),
        findsOneWidget,
      );
      expect(_text(tester, 'daily_quests_done'), '1/3');

      // Pesagem: XP de corpo + desafio semanal.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(Icons.monitor_weight_outlined),
        ),
      );
      // O aviso "item salvo" do diario cobre o FAB por 4 s.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('body_add_weight_fab')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('weight_field')), '80');
      await tester.tap(find.byKey(const Key('weight_save_button')));
      await tester.pumpAndSettle();
      expect(_text(tester, 'xp_gain_amount'), '+70 XP');
      expect(
        _text(tester, 'xp_gain_label'),
        'Desafio: ${QuestKind.weighInWeek.title}',
      );
      await dismissCelebrations(tester);

      // Tela de Progresso pela faixa.
      await _tap(tester, find.byKey(const Key('xp_gain_banner')));
      expect(find.byKey(const Key('progress_level_panel')), findsOneWidget);
      expect(
        find.byKey(const Key('quest_status_weigh_in_week_done')),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const Key('progress_golden_rule')));
      expect(find.byKey(const Key('progress_golden_rule')), findsOneWidget);

      // Sem internet: tudo local, XP aguardando sync na outbox.
      final ledger = await db.select(db.xpLedger).get();
      expect(ledger.fold(0, (sum, r) => sum + r.xpAmount), greaterThan(100));
      final outbox = await db.select(db.syncOutboxEntries).get();
      expect(
        outbox.where((o) => o.entityTable == 'xp_ledger'),
        hasLength(ledger.length),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      await db.close();
    },
  );
}
