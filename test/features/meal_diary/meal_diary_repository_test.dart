import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/meal_diary/data/meal_diary_repository.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:nutrihub/features/meal_diary/domain/nutrition_summary.dart';
import 'package:nutrihub/shared/time/local_day.dart';

import '../../helpers/food_catalog_helpers.dart';

const _userId = '0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b';

void main() {
  late AppDatabase db;
  late DomainEventBus eventBus;
  late MealDiaryRepository repository;
  late FoodCatalogRepository catalog;
  late List<MealSlot> slots;
  late DateTime now;
  final today = DateTime(2026, 12, 10);
  final yesterday = DateTime(2026, 12, 9);

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    eventBus = DomainEventBus(database: db);
    now = DateTime.utc(2026, 12, 10, 15);
    repository = MealDiaryRepository(
      db: db,
      eventBus: eventBus,
      clock: () => now,
    );
    catalog = FoodCatalogRepository(db: db);
    await diskCatalogSeeder(db).ensureSeeded();
    slots = await repository.ensureDefaultSlots(_userId);
  });

  tearDown(() async {
    await eventBus.dispose();
    await db.close();
  });

  MealSlot slot(String key) => slots.firstWhere((s) => s.key == key);

  Future<MealItem> item(
    String foodId, {
    String? unit,
    double quantity = 1,
  }) async {
    final food = (await catalog.getFood(foodId))!;
    final portion = unit == null
        ? food.suggestedPortion
        : food.portions.firstWhere((p) => p.unitKey == unit);
    return MealItem.fromServing(
      Serving(food: food, portion: portion, quantity: quantity),
    );
  }

  Future<int> outboxCount(String table, String operation) async {
    final rows =
        await (db.select(db.syncOutboxEntries)..where(
              (t) =>
                  t.entityTable.equals(table) & t.operation.equals(operation),
            ))
            .get();
    return rows.length;
  }

  test('cria 5 refeicoes padrao uma unica vez e sugere pela hora', () async {
    final again = await repository.ensureDefaultSlots(_userId);
    expect(again.map((s) => s.name), [
      'Café da manhã',
      'Almoço',
      'Lanche da tarde',
      'Jantar',
      'Ceia',
    ]);
    expect(await outboxCount('meal_slots', 'upsert'), 5);

    expect(
      DefaultMealSlots.suggestFor(DateTime(2026, 1, 1, 7, 40), slots)?.key,
      'breakfast',
    );
    expect(
      DefaultMealSlots.suggestFor(DateTime(2026, 1, 1, 12, 50), slots)?.key,
      'lunch',
    );
    expect(
      DefaultMealSlots.suggestFor(DateTime(2026, 1, 1, 20, 10), slots)?.key,
      'dinner',
    );
  });

  test('adicao multipla grava itens, outbox, frequencia e um evento', () async {
    final events = <AppDomainEvent>[];
    final sub = eventBus.stream.listen(events.add);
    addTearDown(sub.cancel);

    final lunch = [
      await item('taco-3', unit: 'colher_sopa', quantity: 4),
      await item('taco-561', unit: 'concha'),
      await item('taco-410'),
      await item('taco-157'),
    ];
    final saved = await repository.addItems(
      userId: _userId,
      day: today,
      slotId: slot('lunch').id,
      items: lunch,
      source: EntrySource.search,
    );
    await pumpEventQueue();

    expect(saved, hasLength(4));
    final entries = await repository.listEntriesForDay(_userId, today);
    expect(entries.map((e) => e.item.foodName), [
      'Arroz branco cozido',
      'Feijão carioca cozido',
      'Peito de frango grelhado',
      'Tomate com semente cru',
    ]);
    expect(entries.first.item.grams, 100);
    expect(entries.first.item.nutrients.kcal, closeTo(128, 0.001));
    expect(await outboxCount('meal_entries', 'upsert'), 4);

    final usage = await db.select(db.foodUsageStats).get();
    expect(usage, hasLength(4));

    final logged = events.whereType<MealLoggedEvent>().single;
    expect(logged.payload['item_count'], 4);
    expect(logged.payload['slot_key'], 'lunch');
    expect(logged.payload['local_date'], '2026-12-10');

    final totals = await repository.watchDayTotals(_userId, today).first;
    final expected = lunch.fold(
      NutrientAmounts.zero,
      (sum, i) => sum + i.nutrients,
    );
    expect(totals.entryCount, 4);
    expect(totals.nutrients.kcal, closeTo(expected.kcal, 0.001));
    expect(totals.nutrients.proteinG, closeTo(expected.proteinG, 0.001));
  });

  test('quantidade zero e bloqueada', () async {
    final rice = await item('taco-3', unit: 'grama', quantity: 0);
    expect(
      () => repository.addItems(
        userId: _userId,
        day: today,
        slotId: slot('lunch').id,
        items: [rice],
        source: EntrySource.search,
      ),
      throwsA(
        isA<AppException>().having((e) => e.code, 'code', 'invalid_quantity'),
      ),
    );
  });

  test('editar, mover e remover registro atualizam totais e outbox', () async {
    final rice = await item('taco-3', unit: 'colher_sopa', quantity: 2);
    final entry = (await repository.addItems(
      userId: _userId,
      day: today,
      slotId: slot('lunch').id,
      items: [rice],
      source: EntrySource.search,
    )).single;

    await repository.updateEntryItem(
      userId: _userId,
      entryId: entry.id,
      item: rice.rescaled(quantity: 6),
    );
    var stored = (await repository.listEntriesForDay(_userId, today)).single;
    expect(stored.item.grams, 150);
    expect(stored.item.nutrients.kcal, closeTo(192, 0.001));

    await repository.updateEntryItem(
      userId: _userId,
      entryId: entry.id,
      item: stored.item.rescaled(
        quantity: 100,
        portionUnitKey: 'grama',
        portionLabel: 'grama',
        portionGrams: 1,
      ),
    );
    stored = (await repository.listEntriesForDay(_userId, today)).single;
    expect(stored.item.quantityLabel, '100 g');
    expect(stored.item.nutrients.kcal, closeTo(128, 0.001));

    await repository.moveEntry(
      userId: _userId,
      entryId: entry.id,
      slotId: slot('dinner').id,
    );
    stored = (await repository.listEntriesForDay(_userId, today)).single;
    expect(stored.slotId, slot('dinner').id);

    await repository.deleteEntry(userId: _userId, entryId: entry.id);
    expect(await repository.listEntriesForDay(_userId, today), isEmpty);
    expect(await outboxCount('meal_entries', 'delete'), 1);
    final totals = await repository.watchDayTotals(_userId, today).first;
    expect(totals.hasEntries, isFalse);
  });

  test('copiar almoco de ontem e copiar o dia inteiro', () async {
    await repository.addItems(
      userId: _userId,
      day: yesterday,
      slotId: slot('lunch').id,
      items: [await item('taco-3'), await item('taco-561')],
      source: EntrySource.search,
    );
    await repository.addItems(
      userId: _userId,
      day: yesterday,
      slotId: slot('breakfast').id,
      items: [await item('taco-53'), await item('taco-488')],
      source: EntrySource.search,
    );

    final copied = await repository.copyMeal(
      userId: _userId,
      fromDay: yesterday,
      fromSlotId: slot('lunch').id,
      toDay: today,
      toSlotId: slot('lunch').id,
    );
    expect(copied, 2);
    var todayEntries = await repository.listEntriesForDay(_userId, today);
    expect(todayEntries.every((e) => e.slotId == slot('lunch').id), isTrue);
    expect(todayEntries.every((e) => e.source == EntrySource.copy), isTrue);

    final tomorrow = LocalDay.addDays(today, 1);
    final dayCopied = await repository.copyDay(
      userId: _userId,
      fromDay: yesterday,
      toDay: tomorrow,
    );
    expect(dayCopied, 4);
    final tomorrowEntries = await repository.listEntriesForDay(
      _userId,
      tomorrow,
    );
    expect(
      tomorrowEntries.where((e) => e.slotId == slot('breakfast').id),
      hasLength(2),
    );

    // Origem vazia nao cria nada.
    todayEntries = await repository.listEntriesForDay(_userId, today);
    expect(
      await repository.copyMeal(
        userId: _userId,
        fromDay: today,
        fromSlotId: slot('supper').id,
        toDay: tomorrow,
        toSlotId: slot('supper').id,
      ),
      0,
    );
  });

  test(
    'recentes inteligentes priorizam o que se come naquela refeicao',
    () async {
      for (final day in [yesterday, LocalDay.addDays(today, -2)]) {
        await repository.addItems(
          userId: _userId,
          day: day,
          slotId: slot('breakfast').id,
          items: [
            await item('taco-488', quantity: 2),
            await item('taco-53'),
            await item('taco-471', unit: 'xicara_cafe'),
          ],
          source: EntrySource.search,
        );
      }
      await repository.addItems(
        userId: _userId,
        day: yesterday,
        slotId: slot('lunch').id,
        items: [await item('taco-3'), await item('taco-561')],
        source: EntrySource.search,
      );

      final breakfast = await repository.recentItemsForSlot(
        userId: _userId,
        slotId: slot('breakfast').id,
        today: today,
      );
      expect(breakfast.map((i) => i.foodId).toSet(), {
        'taco-488',
        'taco-53',
        'taco-471',
      });
      final eggs = breakfast.firstWhere((i) => i.foodId == 'taco-488');
      expect(eggs.quantity, 2);

      final lunch = await repository.recentItemsForSlot(
        userId: _userId,
        slotId: slot('lunch').id,
        today: today,
      );
      expect(lunch.map((i) => i.foodId), containsAll(['taco-3', 'taco-561']));
      expect(lunch.map((i) => i.foodId), isNot(contains('taco-488')));

      // Ceia sem historico: cai para todas as refeicoes.
      final supper = await repository.recentItemsForSlot(
        userId: _userId,
        slotId: slot('supper').id,
        today: today,
      );
      expect(supper, isNotEmpty);
    },
  );

  test('favoritos e combos', () async {
    final coffee = await item('taco-471', unit: 'xicara_cafe');
    expect(await repository.toggleFavoriteFood(_userId, coffee), isTrue);
    expect(await repository.watchFavoriteFoodIds(_userId).first, {'taco-471'});
    expect(await repository.toggleFavoriteFood(_userId, coffee), isFalse);
    expect(await repository.watchFavoriteFoods(_userId).first, isEmpty);

    final combo = await repository.saveFavoriteMeal(
      userId: _userId,
      name: 'Café de sempre',
      items: [await item('taco-53'), await item('taco-488', quantity: 2)],
      defaultSlotKey: 'breakfast',
    );
    final stored = await repository.watchFavoriteMeals(_userId).first;
    expect(stored.single.name, 'Café de sempre');
    expect(stored.single.items, hasLength(2));
    expect(stored.single.totals.kcal, closeTo(combo.totals.kcal, 0.001));

    await repository.addItems(
      userId: _userId,
      day: today,
      slotId: slot('breakfast').id,
      items: stored.single.items,
      source: EntrySource.combo,
    );
    expect(await repository.listEntriesForDay(_userId, today), hasLength(2));

    await repository.deleteFavoriteMeal(_userId, combo.id);
    expect(await repository.watchFavoriteMeals(_userId).first, isEmpty);
  });

  test('resumo do periodo considera so dias com registro', () async {
    await repository.addItems(
      userId: _userId,
      day: today,
      slotId: slot('lunch').id,
      items: [await item('taco-3', unit: 'grama', quantity: 200)],
      source: EntrySource.search,
    );
    await repository.addItems(
      userId: _userId,
      day: LocalDay.addDays(today, -3),
      slotId: slot('lunch').id,
      items: [await item('taco-3', unit: 'grama', quantity: 100)],
      source: EntrySource.search,
    );

    final days = await repository
        .watchPeriodTotals(_userId, endDay: today, days: 7)
        .first;
    expect(days, hasLength(7));
    expect(days.last.localDate, '2026-12-10');
    final summary = PeriodSummary.fromDays(days);
    expect(summary.loggedDays, 2);
    expect(summary.averages.kcal, closeTo(192, 0.001));
    final share = summary.macroEnergyShare;
    expect(share.protein + share.carbs + share.fat, closeTo(1, 1e-9));
    expect(share.carbs, greaterThan(0.8));
  });

  test('saldo energetico tolera oscilacao de 10% sem alarme', () {
    EnergyBalanceStatus classify(double kcal) =>
        EnergyBalanceStatus.classify(consumedKcal: kcal, targetKcal: 2000);
    expect(classify(0), EnergyBalanceStatus.open);
    expect(classify(1500), EnergyBalanceStatus.underway);
    expect(classify(1850), EnergyBalanceStatus.balanced);
    expect(classify(2190), EnergyBalanceStatus.balanced);
    expect(classify(2300), EnergyBalanceStatus.above);
  });

  test('rotulos de quantidade e dia local', () async {
    expect(
      (await item('taco-53', quantity: 2)).quantityLabel,
      '2 × unidade (pão francês)',
    );
    expect(
      (await item('taco-3', unit: 'grama', quantity: 150)).quantityLabel,
      '150 g',
    );
    expect(LocalDay.key(DateTime(2026, 3, 5, 23, 59)), '2026-03-05');
    expect(LocalDay.relativeLabel(yesterday, today: today), 'Ontem');
    expect(
      LocalDay.relativeLabel(DateTime(2026, 12, 2), today: today),
      'qua, 2 dez',
    );
    expect(LocalDay.startOfWeek(today), DateTime(2026, 12, 7));
  });
}
