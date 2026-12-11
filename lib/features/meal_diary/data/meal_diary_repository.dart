import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:nutrihub/features/meal_diary/domain/nutrition_summary.dart';
import 'package:nutrihub/shared/time/local_day.dart';

/// Repositorio offline-first do diario alimentar.
///
/// Toda escrita vai ao SQLite + `sync_outbox` na mesma transacao; eventos de
/// dominio sao publicados apos o commit.
final class MealDiaryRepository {
  MealDiaryRepository({
    required this._db,
    required this._eventBus,
    this._clock,
  });

  /// Janela usada para "recentes inteligentes" por refeicao.
  static const int recentWindowDays = 90;

  final AppDatabase _db;
  final DomainEventBus _eventBus;
  final DateTime Function()? _clock;

  DateTime _now() => (_clock?.call() ?? DateTime.now()).toUtc();

  // ---------------------------------------------------------------------------
  // Refeicoes (slots)
  // ---------------------------------------------------------------------------

  /// Cria as 5 refeicoes padrao no primeiro uso (idempotente).
  Future<List<MealSlot>> ensureDefaultSlots(String userId) async {
    final existing = await listSlots(userId);
    if (existing.isNotEmpty) {
      return existing;
    }
    final now = _now();
    await _db.transaction(() async {
      final again = await listSlots(userId);
      if (again.isNotEmpty) {
        return;
      }
      for (var i = 0; i < DefaultMealSlots.templates.length; i++) {
        final (key, name, time) = DefaultMealSlots.templates[i];
        final id = _db.idGenerator.newUuidV7();
        final row = MealSlotsCompanion.insert(
          id: id,
          userId: userId,
          slotKey: key,
          name: name,
          sortOrder: i,
          defaultTime: Value(time),
          createdAt: now,
          updatedAt: now,
        );
        await _db.into(_db.mealSlots).insert(row);
        await _db.enqueueOutbox(
          userId: userId,
          entityTable: 'meal_slots',
          entityId: id,
          operation: 'upsert',
          payload: {
            'id': id,
            'user_id': userId,
            'slot_key': key,
            'name': name,
            'sort_order': i,
            'is_enabled': true,
            'default_time': time,
            'created_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          },
          now: now,
        );
      }
    });
    return listSlots(userId);
  }

  Future<List<MealSlot>> listSlots(String userId) async {
    final rows = await _slotsQuery(userId).get();
    return rows.map(_mapSlot).toList();
  }

  Stream<List<MealSlot>> watchSlots(String userId) {
    return _slotsQuery(userId)
        .watch()
        .map((rows) => rows.map(_mapSlot).toList());
  }

  SimpleSelectStatement<$MealSlotsTable, MealSlotRow> _slotsQuery(
    String userId,
  ) {
    return _db.select(_db.mealSlots)
      ..where((t) => t.userId.equals(userId))
      ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]);
  }

  /// Renomeia ou ativa/desativa uma refeicao.
  Future<void> updateSlot(MealSlot slot) async {
    final name = slot.name.trim();
    if (name.isEmpty) {
      throw const AppException(
        'Dê um nome para a refeição.',
        code: 'slot_name_empty',
      );
    }
    final now = _now();
    await _db.transaction(() async {
      final row =
          await (_db.select(_db.mealSlots)..where(
                (t) => t.id.equals(slot.id) & t.userId.equals(slot.userId),
              ))
              .getSingleOrNull();
      if (row == null) {
        throw const AppException(
          'Refeição não encontrada.',
          code: 'slot_not_found',
        );
      }
      await (_db.update(
        _db.mealSlots,
      )..where((t) => t.id.equals(slot.id))).write(
        MealSlotsCompanion(
          name: Value(name),
          isEnabled: Value(slot.isEnabled),
          updatedAt: Value(now),
        ),
      );
      await _db.enqueueOutbox(
        userId: slot.userId,
        entityTable: 'meal_slots',
        entityId: slot.id,
        operation: 'upsert',
        payload: {
          'id': slot.id,
          'user_id': slot.userId,
          'slot_key': row.slotKey,
          'name': name,
          'sort_order': row.sortOrder,
          'is_enabled': slot.isEnabled,
          'default_time': row.defaultTime,
          'created_at': row.createdAt.toUtc().toIso8601String(),
          'updated_at': now.toIso8601String(),
        },
        now: now,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Registros
  // ---------------------------------------------------------------------------

  Stream<List<MealEntry>> watchEntriesForDay(String userId, DateTime day) {
    return _dayQuery(
      userId,
      LocalDay.key(day),
    ).watch().map((rows) => rows.map(_mapEntry).toList());
  }

  Future<List<MealEntry>> listEntriesForDay(String userId, DateTime day) async {
    final rows = await _dayQuery(userId, LocalDay.key(day)).get();
    return rows.map(_mapEntry).toList();
  }

  SimpleSelectStatement<$MealEntriesTable, MealEntryRow> _dayQuery(
    String userId,
    String dayKey,
  ) {
    return _db.select(_db.mealEntries)
      ..where((t) => t.userId.equals(userId) & t.localDate.equals(dayKey))
      ..orderBy([
        (t) => OrderingTerm.asc(t.loggedAt),
        (t) => OrderingTerm.asc(t.id),
      ]);
  }

  /// Registra varios itens de uma vez numa refeicao (adicao multipla).
  Future<List<MealEntry>> addItems({
    required String userId,
    required DateTime day,
    required String slotId,
    required List<MealItem> items,
    required EntrySource source,
    bool isEstimated = false,
    Set<int> estimatedIndexes = const {},
  }) async {
    if (items.isEmpty) {
      return const [];
    }
    final invalid = items.where((i) => i.grams <= 0 || i.quantity <= 0);
    if (invalid.isNotEmpty) {
      throw const AppException(
        'Informe uma quantidade maior que zero.',
        code: 'invalid_quantity',
      );
    }

    final slot = await _requireSlot(userId, slotId);
    final now = _now();
    final dayKey = LocalDay.key(day);
    final entries = <MealEntry>[];

    await _db.transaction(() async {
      for (final (index, item) in items.indexed) {
        final entry = MealEntry(
          id: _db.idGenerator.newUuidV7(),
          userId: userId,
          localDate: dayKey,
          slotId: slotId,
          item: item,
          source: source,
          loggedAt: now,
          isEstimated: isEstimated || estimatedIndexes.contains(index),
        );
        await _insertEntry(entry, now);
        await _recordUsage(userId, item.foodId, now);
        entries.add(entry);
      }
    });

    final totals = items.fold(
      NutrientAmounts.zero,
      (sum, item) => sum + item.nutrients,
    );
    await _eventBus.publish(
      MealLoggedEvent(
        id: _db.idGenerator.newUuidV7(timestamp: now),
        userId: userId,
        occurredAt: now,
        localDate: dayKey,
        slotKey: slot.slotKey,
        itemCount: items.length,
        kcal: totals.kcal,
        proteinG: totals.proteinG,
        fiberG: totals.fiberG,
        source: source.key,
      ),
    );
    return entries;
  }

  /// Ajusta quantidade/medida de um registro (nutrientes escalam linearmente).
  Future<void> updateEntryItem({
    required String userId,
    required String entryId,
    required MealItem item,
  }) async {
    if (item.grams <= 0) {
      throw const AppException(
        'Informe uma quantidade maior que zero.',
        code: 'invalid_quantity',
      );
    }
    final now = _now();
    await _db.transaction(() async {
      final row = await _requireEntryRow(userId, entryId);
      final updated = MealEntry(
        id: row.id,
        userId: userId,
        localDate: row.localDate,
        slotId: row.slotId,
        item: item,
        source: EntrySource.fromKey(row.entrySource),
        loggedAt: row.loggedAt,
        isEstimated: false,
      );
      await (_db.update(_db.mealEntries)..where((t) => t.id.equals(entryId)))
          .write(_entryCompanion(updated, now));
      await _enqueueEntry(updated, createdAt: row.createdAt, now: now);
    });
  }

  /// Move um registro para outra refeicao.
  Future<void> moveEntry({
    required String userId,
    required String entryId,
    required String slotId,
  }) async {
    await _requireSlot(userId, slotId);
    final now = _now();
    await _db.transaction(() async {
      final row = await _requireEntryRow(userId, entryId);
      final moved = _mapEntry(row);
      final updated = MealEntry(
        id: moved.id,
        userId: userId,
        localDate: moved.localDate,
        slotId: slotId,
        item: moved.item,
        source: moved.source,
        loggedAt: moved.loggedAt,
        isEstimated: moved.isEstimated,
      );
      await (_db.update(_db.mealEntries)..where((t) => t.id.equals(entryId)))
          .write(_entryCompanion(updated, now));
      await _enqueueEntry(updated, createdAt: row.createdAt, now: now);
    });
  }

  Future<void> deleteEntry({
    required String userId,
    required String entryId,
  }) async {
    final now = _now();
    await _db.transaction(() async {
      await _requireEntryRow(userId, entryId);
      await (_db.delete(
        _db.mealEntries,
      )..where((t) => t.id.equals(entryId))).go();
      await _db.enqueueOutbox(
        userId: userId,
        entityTable: 'meal_entries',
        entityId: entryId,
        operation: 'delete',
        payload: {'id': entryId, 'user_id': userId},
        now: now,
      );
    });
  }

  /// Copia os itens de uma refeicao para outro dia/refeicao.
  Future<int> copyMeal({
    required String userId,
    required DateTime fromDay,
    required String fromSlotId,
    required DateTime toDay,
    required String toSlotId,
  }) async {
    final source = (await listEntriesForDay(
      userId,
      fromDay,
    )).where((e) => e.slotId == fromSlotId).map((e) => e.item).toList();
    if (source.isEmpty) {
      return 0;
    }
    await addItems(
      userId: userId,
      day: toDay,
      slotId: toSlotId,
      items: source,
      source: EntrySource.copy,
    );
    return source.length;
  }

  /// Copia todas as refeicoes de um dia para outro, mantendo cada refeicao.
  Future<int> copyDay({
    required String userId,
    required DateTime fromDay,
    required DateTime toDay,
  }) async {
    final entries = await listEntriesForDay(userId, fromDay);
    final bySlot = <String, List<MealItem>>{};
    for (final entry in entries) {
      bySlot.putIfAbsent(entry.slotId, () => []).add(entry.item);
    }
    var copied = 0;
    for (final MapEntry(key: slotId, value: items) in bySlot.entries) {
      await addItems(
        userId: userId,
        day: toDay,
        slotId: slotId,
        items: items,
        source: EntrySource.copy,
      );
      copied += items.length;
    }
    return copied;
  }

  /// "Recentes inteligentes": o que voce costuma comer nesta refeicao, com a
  /// ultima porcao usada. Sem historico na refeicao, usa todas as refeicoes.
  Future<List<MealItem>> recentItemsForSlot({
    required String userId,
    required String slotId,
    required DateTime today,
    int limit = 8,
  }) async {
    final since = LocalDay.key(LocalDay.addDays(today, -recentWindowDays));
    Future<List<MealEntryRow>> load({String? onlySlot}) {
      final query = _db.select(_db.mealEntries)
        ..where(
          (t) =>
              t.userId.equals(userId) &
              t.localDate.isBiggerOrEqualValue(since) &
              (onlySlot == null
                  ? const Constant(true)
                  : t.slotId.equals(onlySlot)),
        )
        ..orderBy([(t) => OrderingTerm.desc(t.loggedAt)])
        ..limit(400);
      return query.get();
    }

    var rows = await load(onlySlot: slotId);
    if (rows.isEmpty) {
      rows = await load();
    }

    final counts = <String, int>{};
    final latest = <String, MealEntryRow>{};
    for (final row in rows) {
      counts[row.foodId] = (counts[row.foodId] ?? 0) + 1;
      latest.putIfAbsent(row.foodId, () => row);
    }
    final ordered = latest.keys.toList()
      ..sort((a, b) {
        final byCount = counts[b]!.compareTo(counts[a]!);
        if (byCount != 0) {
          return byCount;
        }
        return latest[b]!.loggedAt.compareTo(latest[a]!.loggedAt);
      });
    return [for (final id in ordered.take(limit)) _mapEntry(latest[id]!).item];
  }

  // ---------------------------------------------------------------------------
  // Favoritos e combos
  // ---------------------------------------------------------------------------

  Stream<List<MealItem>> watchFavoriteFoods(String userId) {
    final query = _db.select(_db.favoriteFoods)
      ..where((t) => t.userId.equals(userId))
      ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          MealItem.fromJson(jsonDecode(row.itemJson) as Map<String, dynamic>),
      ],
    );
  }

  /// Marca/desmarca favorito; devolve `true` quando ficou favorito.
  Future<bool> toggleFavoriteFood(String userId, MealItem item) async {
    final now = _now();
    return _db.transaction(() async {
      final existing =
          await (_db.select(_db.favoriteFoods)..where(
                (t) => t.userId.equals(userId) & t.foodId.equals(item.foodId),
              ))
              .getSingleOrNull();
      if (existing != null) {
        await (_db.delete(
          _db.favoriteFoods,
        )..where((t) => t.id.equals(existing.id))).go();
        await _db.enqueueOutbox(
          userId: userId,
          entityTable: 'favorite_foods',
          entityId: existing.id,
          operation: 'delete',
          payload: {'id': existing.id, 'user_id': userId},
          now: now,
        );
        return false;
      }
      final id = _db.idGenerator.newUuidV7();
      final itemJson = jsonEncode(item.toJson());
      await _db
          .into(_db.favoriteFoods)
          .insert(
            FavoriteFoodsCompanion.insert(
              id: id,
              userId: userId,
              foodId: item.foodId,
              itemJson: itemJson,
              createdAt: now,
            ),
          );
      await _db.enqueueOutbox(
        userId: userId,
        entityTable: 'favorite_foods',
        entityId: id,
        operation: 'upsert',
        payload: {
          'id': id,
          'user_id': userId,
          'food_id': item.foodId,
          'item': item.toJson(),
          'created_at': now.toIso8601String(),
        },
        now: now,
      );
      return true;
    });
  }

  Stream<Set<String>> watchFavoriteFoodIds(String userId) {
    return watchFavoriteFoods(userId)
        .map((items) => items.map((i) => i.foodId).toSet());
  }

  Stream<List<FavoriteMeal>> watchFavoriteMeals(String userId) {
    final query = _db.select(_db.favoriteMeals)
      ..where((t) => t.userId.equals(userId))
      ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);
    return query.watch().map((rows) => rows.map(_mapFavoriteMeal).toList());
  }

  /// Salva os itens atuais de uma refeicao como combo favorito.
  Future<FavoriteMeal> saveFavoriteMeal({
    required String userId,
    required String name,
    required List<MealItem> items,
    String? defaultSlotKey,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || items.isEmpty) {
      throw const AppException(
        'O combo precisa de nome e de pelo menos um item.',
        code: 'invalid_favorite_meal',
      );
    }
    final now = _now();
    final id = _db.idGenerator.newUuidV7();
    final itemsJson = jsonEncode([for (final i in items) i.toJson()]);
    await _db.transaction(() async {
      await _db
          .into(_db.favoriteMeals)
          .insert(
            FavoriteMealsCompanion.insert(
              id: id,
              userId: userId,
              name: trimmed,
              itemsJson: itemsJson,
              defaultSlotKey: Value(defaultSlotKey),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await _db.enqueueOutbox(
        userId: userId,
        entityTable: 'favorite_meals',
        entityId: id,
        operation: 'upsert',
        payload: {
          'id': id,
          'user_id': userId,
          'name': trimmed,
          'items': [for (final i in items) i.toJson()],
          'default_slot_key': defaultSlotKey,
          'created_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        },
        now: now,
      );
    });
    return FavoriteMeal(
      id: id,
      name: trimmed,
      items: items,
      defaultSlotKey: defaultSlotKey,
    );
  }

  Future<void> deleteFavoriteMeal(String userId, String id) async {
    final now = _now();
    await _db.transaction(() async {
      await (_db.delete(
        _db.favoriteMeals,
      )..where((t) => t.id.equals(id) & t.userId.equals(userId))).go();
      await _db.enqueueOutbox(
        userId: userId,
        entityTable: 'favorite_meals',
        entityId: id,
        operation: 'delete',
        payload: {'id': id, 'user_id': userId},
        now: now,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Totais
  // ---------------------------------------------------------------------------

  Stream<DayTotals> watchDayTotals(String userId, DateTime day) {
    final key = LocalDay.key(day);
    return _totalsQuery(
      userId,
      key,
      key,
    ).watch().map((rows) => _totalsByDay(rows)[key] ?? _emptyDay(key));
  }

  /// Totais diarios de [days] dias terminando em [endDay] (inclusive).
  Stream<List<DayTotals>> watchPeriodTotals(
    String userId, {
    required DateTime endDay,
    required int days,
  }) {
    final start = LocalDay.addDays(endDay, -(days - 1));
    final startKey = LocalDay.key(start);
    final endKey = LocalDay.key(endDay);
    return _totalsQuery(userId, startKey, endKey).watch().map((rows) {
      final byDay = _totalsByDay(rows);
      return [
        for (var i = 0; i < days; i++)
          byDay[LocalDay.key(LocalDay.addDays(start, i))] ??
              _emptyDay(LocalDay.key(LocalDay.addDays(start, i))),
      ];
    });
  }

  Selectable<QueryRow> _totalsQuery(
    String userId,
    String fromKey,
    String toKey,
  ) {
    return _db.customSelect(
      '''
      SELECT local_date,
             COUNT(*) AS entry_count,
             SUM(kcal) AS kcal,
             SUM(protein_g) AS protein_g,
             SUM(carbs_g) AS carbs_g,
             SUM(fat_g) AS fat_g,
             SUM(fiber_g) AS fiber_g,
             SUM(sodium_mg) AS sodium_mg
      FROM meal_entries
      WHERE user_id = ?1 AND local_date BETWEEN ?2 AND ?3
      GROUP BY local_date
      ''',
      variables: [
        Variable.withString(userId),
        Variable.withString(fromKey),
        Variable.withString(toKey),
      ],
      readsFrom: {_db.mealEntries},
    );
  }

  Map<String, DayTotals> _totalsByDay(List<QueryRow> rows) {
    return {
      for (final row in rows)
        row.read<String>('local_date'): DayTotals(
          localDate: row.read<String>('local_date'),
          entryCount: row.read<int>('entry_count'),
          nutrients: NutrientAmounts(
            kcal: row.read<double>('kcal'),
            proteinG: row.read<double>('protein_g'),
            carbsG: row.read<double>('carbs_g'),
            fatG: row.read<double>('fat_g'),
            fiberG: row.read<double>('fiber_g'),
            sodiumMg: row.readNullable<double>('sodium_mg'),
          ),
        ),
    };
  }

  static DayTotals _emptyDay(String key) {
    return DayTotals(
      localDate: key,
      nutrients: NutrientAmounts.zero,
      entryCount: 0,
    );
  }

  // ---------------------------------------------------------------------------
  // Internos
  // ---------------------------------------------------------------------------

  Future<MealSlotRow> _requireSlot(String userId, String slotId) async {
    final slot =
        await (_db.select(_db.mealSlots)
              ..where((t) => t.id.equals(slotId) & t.userId.equals(userId)))
            .getSingleOrNull();
    if (slot == null) {
      throw const AppException(
        'Refeição não encontrada.',
        code: 'slot_not_found',
      );
    }
    return slot;
  }

  Future<MealEntryRow> _requireEntryRow(String userId, String entryId) async {
    final row =
        await (_db.select(_db.mealEntries)
              ..where((t) => t.id.equals(entryId) & t.userId.equals(userId)))
            .getSingleOrNull();
    if (row == null) {
      throw const AppException(
        'Registro não encontrado.',
        code: 'entry_not_found',
      );
    }
    return row;
  }

  Future<void> _insertEntry(MealEntry entry, DateTime now) async {
    await _db.into(_db.mealEntries).insert(_entryCompanion(entry, now));
    await _enqueueEntry(entry, createdAt: now, now: now);
  }

  MealEntriesCompanion _entryCompanion(MealEntry entry, DateTime now) {
    final item = entry.item;
    return MealEntriesCompanion(
      id: Value(entry.id),
      userId: Value(entry.userId),
      localDate: Value(entry.localDate),
      slotId: Value(entry.slotId),
      foodId: Value(item.foodId),
      foodName: Value(item.foodName),
      foodSource: Value(item.foodSource),
      portionUnitKey: Value(item.portionUnitKey),
      portionLabel: Value(item.portionLabel),
      portionGrams: Value(item.portionGrams),
      quantity: Value(item.quantity),
      grams: Value(item.grams),
      kcal: Value(item.nutrients.kcal),
      proteinG: Value(item.nutrients.proteinG),
      carbsG: Value(item.nutrients.carbsG),
      fatG: Value(item.nutrients.fatG),
      fiberG: Value(item.nutrients.fiberG),
      sodiumMg: Value(item.nutrients.sodiumMg),
      entrySource: Value(entry.source.key),
      isEstimated: Value(entry.isEstimated),
      loggedAt: Value(entry.loggedAt),
      createdAt: Value(now),
      updatedAt: Value(now),
    );
  }

  Future<void> _enqueueEntry(
    MealEntry entry, {
    required DateTime createdAt,
    required DateTime now,
  }) {
    final item = entry.item;
    return _db.enqueueOutbox(
      userId: entry.userId,
      entityTable: 'meal_entries',
      entityId: entry.id,
      operation: 'upsert',
      payload: {
        'id': entry.id,
        'user_id': entry.userId,
        'local_date': entry.localDate,
        'slot_id': entry.slotId,
        ...item.toJson(),
        'grams': item.grams,
        'entry_source': entry.source.key,
        'is_estimated': entry.isEstimated,
        'logged_at': entry.loggedAt.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': now.toIso8601String(),
      },
      now: now,
    );
  }

  Future<void> _recordUsage(String userId, String foodId, DateTime now) {
    return _db.customStatement(
      '''
      INSERT INTO food_usage (user_id, food_id, usage_count, last_used_at)
      VALUES (?1, ?2, 1, ?3)
      ON CONFLICT (user_id, food_id) DO UPDATE SET
        usage_count = usage_count + 1,
        last_used_at = excluded.last_used_at
      ''',
      [userId, foodId, now.millisecondsSinceEpoch ~/ 1000],
    );
  }

  static MealSlot _mapSlot(MealSlotRow row) {
    return MealSlot(
      id: row.id,
      userId: row.userId,
      key: row.slotKey,
      name: row.name,
      sortOrder: row.sortOrder,
      isEnabled: row.isEnabled,
      defaultTime: row.defaultTime,
    );
  }

  static MealEntry _mapEntry(MealEntryRow row) {
    return MealEntry(
      id: row.id,
      userId: row.userId,
      localDate: row.localDate,
      slotId: row.slotId,
      source: EntrySource.fromKey(row.entrySource),
      loggedAt: row.loggedAt,
      isEstimated: row.isEstimated,
      item: MealItem(
        foodId: row.foodId,
        foodName: row.foodName,
        foodSource: row.foodSource,
        portionUnitKey: row.portionUnitKey,
        portionLabel: row.portionLabel,
        portionGrams: row.portionGrams,
        quantity: row.quantity,
        nutrients: NutrientAmounts(
          kcal: row.kcal,
          proteinG: row.proteinG,
          carbsG: row.carbsG,
          fatG: row.fatG,
          fiberG: row.fiberG,
          sodiumMg: row.sodiumMg,
        ),
      ),
    );
  }

  static FavoriteMeal _mapFavoriteMeal(FavoriteMealRow row) {
    final decoded = jsonDecode(row.itemsJson);
    final items = decoded is List<dynamic>
        ? decoded.whereType<Map<String, dynamic>>().map(MealItem.fromJson)
        : const <MealItem>[];
    return FavoriteMeal(
      id: row.id,
      name: row.name,
      items: items.toList(),
      defaultSlotKey: row.defaultSlotKey,
    );
  }
}

final mealDiaryRepositoryProvider = Provider<MealDiaryRepository>((ref) {
  return MealDiaryRepository(
    db: ref.watch(appDatabaseProvider),
    eventBus: ref.watch(domainEventBusProvider),
  );
});
