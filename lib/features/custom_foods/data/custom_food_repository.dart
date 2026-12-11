import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/features/custom_foods/domain/custom_food_draft.dart';
import 'package:nutrihub/features/food_catalog/data/food_row_mapper.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';

/// Alimentos personalizados (Modulo 7). Ficam na mesma tabela `foods` do
/// catalogo, com `user_id`: os gatilhos do FTS5 indexam na hora e a busca
/// e a voz ja enxergam o alimento.
final class CustomFoodRepository {
  CustomFoodRepository({required this._db, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  DateTime _now() => _clock().toUtc();

  Stream<List<Food>> watchForUser(String userId) {
    final query = (_db.select(_db.foods)
      ..where((t) => t.userId.equals(userId) & t.source.equals('custom'))
      ..orderBy([(t) => OrderingTerm.asc(t.displayName)]));
    return query.watch().asyncMap((rows) async {
      final ids = rows.map((r) => r.id).toList();
      final portions = await _portionsFor(ids);
      return [
        for (final row in rows)
          FoodRowMapper.toFood(row, portions: portions[row.id]),
      ];
    });
  }

  Future<Food> create(String userId, CustomFoodDraft draft) {
    final now = _now();
    final id = 'custom-${_db.idGenerator.newUuidV7(timestamp: now)}';
    return _save(userId, id, draft, createdAt: now);
  }

  Future<Food> update(
    String userId,
    String foodId,
    CustomFoodDraft draft,
  ) async {
    final existing = await _requireOwned(userId, foodId);
    return _save(userId, foodId, draft, createdAt: existing.createdAt);
  }

  Future<void> delete(String userId, String foodId) async {
    await _requireOwned(userId, foodId);
    final now = _now();
    await _db.transaction(() async {
      await (_db.delete(
        _db.foodPortions,
      )..where((t) => t.foodId.equals(foodId))).go();
      await (_db.delete(
        _db.foodUsageStats,
      )..where((t) => t.userId.equals(userId) & t.foodId.equals(foodId))).go();
      await (_db.delete(_db.foods)..where((t) => t.id.equals(foodId))).go();
      await _db.enqueueOutbox(
        userId: userId,
        entityTable: 'custom_foods',
        entityId: foodId,
        operation: 'delete',
        payload: {'id': foodId},
        now: now,
      );
    });
  }

  Future<FoodRow> _requireOwned(String userId, String foodId) async {
    final row = await (_db.select(
      _db.foods,
    )..where((t) => t.id.equals(foodId))).getSingleOrNull();
    if (row == null || row.userId != userId) {
      throw const AppException(
        'Alimento personalizado não encontrado.',
        code: 'custom_food_not_found',
      );
    }
    return row;
  }

  Future<Food> _save(
    String userId,
    String id,
    CustomFoodDraft draft, {
    required DateTime createdAt,
  }) async {
    final errors = draft.validate();
    if (errors.isNotEmpty) {
      throw AppException(errors.values.first, code: 'invalid_custom_food');
    }
    final food = draft.toFood(id: id, userId: userId);
    final now = _now();
    await _db.transaction(() async {
      await _db
          .into(_db.foods)
          .insertOnConflictUpdate(
            FoodRowMapper.toCompanion(
              food,
              now: now,
            ).copyWith(createdAt: Value(createdAt)),
          );
      await (_db.delete(
        _db.foodPortions,
      )..where((t) => t.foodId.equals(id))).go();
      await _db.batch((batch) {
        batch.insertAll(
          _db.foodPortions,
          FoodRowMapper.portionCompanions(food),
        );
      });
      await _db.enqueueOutbox(
        userId: userId,
        entityTable: 'custom_foods',
        entityId: id,
        operation: 'upsert',
        payload: payloadFor(food, createdAt: createdAt, updatedAt: now),
        now: now,
      );
    });
    return food;
  }

  /// Colunas de `public.custom_foods` (Supabase).
  static Map<String, Object?> payloadFor(
    Food food, {
    required DateTime createdAt,
    required DateTime updatedAt,
  }) {
    return {
      'id': food.id,
      'user_id': food.userId,
      'name': food.displayName,
      'brand': food.brand,
      'barcode': food.barcode,
      'is_liquid': food.isLiquid,
      'kcal_100g': food.per100g.kcal,
      'protein_g_100g': food.per100g.proteinG,
      'carbs_g_100g': food.per100g.carbsG,
      'fat_g_100g': food.per100g.fatG,
      'fiber_g_100g': food.per100g.fiberG,
      'sodium_mg_100g': food.per100g.sodiumMg,
      'saturated_fat_g_100g': food.micronutrients['saturated_fat_g'],
      'portions': [
        for (final p in food.portions)
          {
            'unit_key': p.unitKey,
            'label': p.label,
            'grams': p.grams,
            'is_default': p.isDefault,
          },
      ],
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  Future<Map<String, List<FoodPortion>>> _portionsFor(List<String> ids) async {
    if (ids.isEmpty) {
      return const {};
    }
    final rows =
        await (_db.select(_db.foodPortions)
              ..where((t) => t.foodId.isIn(ids))
              ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
            .get();
    final byFood = <String, List<FoodPortion>>{};
    for (final row in rows) {
      byFood
          .putIfAbsent(row.foodId, () => [])
          .add(
            FoodPortion(
              unitKey: row.unitKey,
              label: row.label,
              grams: row.grams,
              isDefault: row.isDefault,
            ),
          );
    }
    return byFood;
  }
}

final customFoodRepositoryProvider = Provider<CustomFoodRepository>((ref) {
  return CustomFoodRepository(db: ref.watch(appDatabaseProvider));
});
