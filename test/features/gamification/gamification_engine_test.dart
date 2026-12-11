import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/features/body_tracking/data/body_tracking_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/gamification/application/gamification_engine.dart';
import 'package:nutrihub/features/gamification/data/gamification_repository.dart';
import 'package:nutrihub/features/gamification/domain/gamification_models.dart';
import 'package:nutrihub/features/meal_diary/data/meal_diary_repository.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:nutrihub/features/profile_goals/data/profile_goals_repository.dart';
import 'package:nutrihub/shared/time/local_day.dart';

const _user = 'user-xp';
final _now = DateTime(2026, 12, 10, 21);

const _item = MealItem(
  foodId: 'taco-3',
  foodName: 'Arroz',
  foodSource: 'taco',
  portionUnitKey: 'g',
  portionLabel: '100 g',
  portionGrams: 1,
  quantity: 100,
  nutrients: NutrientAmounts(
    kcal: 128,
    proteinG: 2.5,
    carbsG: 28,
    fatG: 0.2,
    fiberG: 1.6,
  ),
);

void main() {
  late AppDatabase db;
  late DomainEventBus bus;
  late MealDiaryRepository diary;
  late GamificationRepository repository;
  late GamificationEngine engine;
  late List<GamificationUpdate> updates;
  late Map<String, String> slotIds;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    bus = DomainEventBus(database: db);
    diary = MealDiaryRepository(db: db, eventBus: bus, clock: () => _now);
    repository = GamificationRepository(
      db: db,
      profiles: ProfileGoalsRepository(db: db, eventBus: bus),
      clock: () => _now,
    );
    engine = GamificationEngine(
      repository: repository,
      bus: bus,
      clock: () => _now,
    );
    updates = [];
    engine.updates.listen(updates.add);
    final slots = await diary.ensureDefaultSlots(_user);
    slotIds = {for (final s in slots) s.key: s.id};
  });

  tearDown(() async {
    await engine.dispose();
    await bus.dispose();
    await db.close();
  });

  Future<void> log(String slot, {int daysAgo = 0}) async {
    await diary.addItems(
      userId: _user,
      day: LocalDay.addDays(_now, -daysAgo),
      slotId: slotIds[slot]!,
      items: const [_item],
      source: EntrySource.search,
    );
    await pumpEventQueue();
    await engine.idle;
  }

  Future<Set<String>> ledgerTypes() async {
    final rows = await db.select(db.xpLedger).get();
    return rows.map((r) => r.eventType).toSet();
  }

  test('ultima refeicao do dia: XP, desafio, sobe de nivel', () async {
    await log('breakfast');
    expect(updates.single.xpGained, greaterThanOrEqualTo(10));
    expect(updates.single.streak.current, 1);

    // Mesmo slot de novo: nada (referencia unica).
    await log('breakfast');
    expect(updates, hasLength(1));

    await log('lunch');
    await log('dinner');
    final types = await ledgerTypes();
    expect(
      types,
      containsAll(['meal_slot_logged', 'day_logged', 'quest_daily']),
    );
    expect(updates.any((u) => u.leveledUp), isTrue);
    expect(
      updates.expand((u) => u.questsCompleted).map((a) => a.referenceId),
      contains(endsWith(QuestCatalog.dailyFor(_now).first.key)),
    );
    expect(updates.last.levelAfter, 2);

    // Reavaliar nao duplica nada.
    final total = await repository.totalXp(_user);
    expect(await engine.evaluate(_user, _now), isNull);
    expect(await repository.totalXp(_user), total);

    final outbox = await db.select(db.syncOutboxEntries).get();
    expect(outbox.where((o) => o.entityTable == 'xp_ledger'), isNotEmpty);
    expect(outbox.where((o) => o.entityTable == 'user_ranks'), isNotEmpty);
  });

  test(
    'registro retroativo monta a sequencia e paga o marco de 3 dias',
    () async {
      await log('lunch', daysAgo: 2);
      await log('lunch', daysAgo: 1);
      await log('lunch');
      expect(updates.last.streak.current, 3);
      final rows = await db.select(db.xpLedger).get();
      final milestone = rows.singleWhere(
        (r) => r.eventType == 'streak_milestone',
      );
      expect(milestone.xpAmount, 25);
      expect(
        milestone.referenceId,
        '3:${LocalDay.key(LocalDay.addDays(_now, -2))}',
      );

      // Mais de 7 dias atras nao rende XP.
      final before = await repository.totalXp(_user);
      await log('lunch', daysAgo: 20);
      expect(await repository.totalXp(_user), before);
    },
  );

  test('pesagem rende XP de corpo e o desafio semanal', () async {
    final body = BodyTrackingRepository(
      db: db,
      eventBus: bus,
      clock: () => _now,
    );
    await body.logWeight(userId: _user, day: _now, weightKg: 80);
    await pumpEventQueue();
    await engine.idle;
    final rows = await db.select(db.xpLedger).get();
    expect(
      rows.map((r) => (r.eventType, r.sourceDomain)),
      containsAll([('weigh_in', 'body'), ('quest_weekly', 'body')]),
    );
  });

  test(
    'recuperacao ao abrir: registros anteriores ao motor rendem XP',
    () async {
      // Diario gravado por um barramento que o motor nao escuta.
      final otherBus = DomainEventBus(database: db);
      addTearDown(otherBus.dispose);
      final offline = MealDiaryRepository(
        db: db,
        eventBus: otherBus,
        clock: () => _now,
      );
      for (final slot in ['breakfast', 'lunch', 'dinner']) {
        await offline.addItems(
          userId: _user,
          day: _now,
          slotId: slotIds[slot]!,
          items: const [_item],
          source: EntrySource.search,
        );
      }
      await pumpEventQueue();
      expect(await repository.totalXp(_user), 0);

      engine.catchUp(_user);
      await engine.idle;
      expect(
        await ledgerTypes(),
        containsAll(['meal_slot_logged', 'day_logged']),
      );
      final total = await repository.totalXp(_user);

      // Idempotente.
      engine.catchUp(_user);
      await engine.idle;
      expect(await repository.totalXp(_user), total);
    },
  );

  test('teto diario anti-spam', () async {
    final day = LocalDay.key(_now);
    final awards = [
      for (var i = 0; i < 40; i++)
        XpAward(
          eventType: 'test',
          referenceId: '$i',
          xp: 10,
          domain: 'nutrition',
          localDate: day,
          label: 'x',
        ),
    ];
    final granted = await repository.grant(_user, awards);
    expect(granted.fold(0, (sum, a) => sum + a.xp), XpRules.dailyCap);
    expect(await repository.xpForDay(_user, day), XpRules.dailyCap);
  });
}
