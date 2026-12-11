import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_seeder.dart';
import 'package:nutrihub/features/food_catalog/data/food_row_mapper.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/food_catalog/domain/search_text.dart';

/// Item de resultado de busca com metadados de ranking.
final class FoodSearchHit {
  const FoodSearchHit({
    required this.food,
    required this.score,
    required this.usageCount,
  });

  final Food food;
  final double score;
  final int usageCount;
}

/// Repositorio local do catalogo de alimentos (offline, FTS5).
final class FoodCatalogRepository {
  FoodCatalogRepository({required this._db, this._clock});

  /// Quantos candidatos o FTS5 devolve antes do re-ranking em Dart.
  static const int _candidatePool = 80;

  final AppDatabase _db;
  final DateTime Function()? _clock;

  DateTime _now() => (_clock?.call() ?? DateTime.now()).toUtc();

  /// Busca sem acentos por nome amigavel, nome tecnico, sinonimos e marca.
  ///
  /// Ordena por relevancia BM25 (nome amigavel pesa mais), bonus quando o
  /// nome amigavel comeca pela consulta, popularidade do alimento no Brasil
  /// e frequencia de uso de [userId].
  Future<List<FoodSearchHit>> search(
    String query, {
    String? userId,
    int limit = 30,
  }) async {
    final fts = SearchText.ftsQuery(query);
    if (fts == null) {
      return const [];
    }
    var rows = await _candidates(fts, userId);
    if (rows.isEmpty && SearchText.tokens(query).length > 1) {
      // Nenhum alimento tem todos os termos: tenta qualquer um deles.
      rows = await _candidates(
        SearchText.ftsQuery(query, matchAll: false)!,
        userId,
      );
    }

    final folded = SearchText.tokens(query).join(' ');
    final hits = <FoodSearchHit>[];
    for (final row in rows) {
      final foodRow = _db.foods.map(row.data);
      final usage = row.read<int>('usage_count');
      // bm25 e negativo: quanto menor, mais relevante.
      var score = -row.read<double>('relevance');
      final display = SearchText.tokens(foodRow.displayName).join(' ');
      if (display.startsWith(folded)) {
        score += 4;
      }
      if (display == folded) {
        score += 4;
      }
      score += 1.5 * foodRow.popularity;
      score += 3 * math.log(1 + usage);
      hits.add(
        FoodSearchHit(
          food: FoodRowMapper.toFood(foodRow),
          score: score,
          usageCount: usage,
        ),
      );
    }

    hits.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) {
        return byScore;
      }
      return a.food.displayName.length.compareTo(b.food.displayName.length);
    });
    final top = hits.take(limit).toList();
    final portions = await _portionsFor(top.map((h) => h.food.id).toList());
    return [
      for (final hit in top)
        FoodSearchHit(
          food: hit.food.copyWith(
            portions: portions[hit.food.id] ?? const [FoodPortion.gram],
          ),
          score: hit.score,
          usageCount: hit.usageCount,
        ),
    ];
  }

  Future<List<QueryRow>> _candidates(String fts, String? userId) {
    return _db
        .customSelect(
          '''
          SELECT f.*,
                 bm25(foods_fts, 0.0, 10.0, 2.0, 6.0, 4.0) AS relevance,
                 COALESCE(u.usage_count, 0) AS usage_count
          FROM foods_fts
          JOIN foods f ON f.id = foods_fts.food_id
          LEFT JOIN food_usage u
            ON u.food_id = f.id AND u.user_id = ?2
          WHERE foods_fts MATCH ?1
            AND (f.user_id IS NULL OR f.user_id = ?2)
          ORDER BY relevance
          LIMIT $_candidatePool
          ''',
          variables: [Variable.withString(fts), Variable(userId)],
          readsFrom: {_db.foods, _db.foodUsageStats},
        )
        .get();
  }

  /// Alimentos mais usados pelo usuario (lista inicial da tela de busca).
  Future<List<Food>> frequentFoods(String userId, {int limit = 12}) async {
    final query =
        _db.select(_db.foods).join([
            innerJoin(
              _db.foodUsageStats,
              _db.foodUsageStats.foodId.equalsExp(_db.foods.id) &
                  _db.foodUsageStats.userId.equals(userId),
            ),
          ])
          ..orderBy([
            OrderingTerm.desc(_db.foodUsageStats.usageCount),
            OrderingTerm.desc(_db.foodUsageStats.lastUsedAt),
          ])
          ..limit(limit);
    final rows = await query.get();
    final foods = rows.map((r) => FoodRowMapper.toFood(r.readTable(_db.foods)));
    final portions = await _portionsFor(foods.map((f) => f.id).toList());
    return [
      for (final food in foods)
        food.copyWith(portions: portions[food.id] ?? const [FoodPortion.gram]),
    ];
  }

  Future<Food?> getFood(String id) async {
    final row = await (_db.select(
      _db.foods,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) {
      return null;
    }
    final portions = await _portionsFor([id]);
    return FoodRowMapper.toFood(row, portions: portions[id]);
  }

  Future<Food?> findByBarcode(String barcode) async {
    final row =
        await (_db.select(_db.foods)
              ..where((t) => t.barcode.equals(barcode.trim()))
              ..limit(1))
            .getSingleOrNull();
    if (row == null) {
      return null;
    }
    final portions = await _portionsFor([row.id]);
    return FoodRowMapper.toFood(row, portions: portions[row.id]);
  }

  /// Grava (ou atualiza) um produto externo, ex.: Open Food Facts.
  Future<void> upsertExternalFood(Food food) async {
    final now = _now();
    await _db.transaction(() async {
      await _db
          .into(_db.foods)
          .insertOnConflictUpdate(FoodRowMapper.toCompanion(food, now: now));
      await (_db.delete(
        _db.foodPortions,
      )..where((t) => t.foodId.equals(food.id))).go();
      await _db.batch((batch) {
        batch.insertAll(
          _db.foodPortions,
          FoodRowMapper.portionCompanions(food),
        );
      });
    });
  }

  /// Incrementa a frequencia pessoal (chamado ao registrar um alimento).
  Future<void> recordUsage(String userId, String foodId) async {
    await _db.customStatement(
      '''
      INSERT INTO food_usage (user_id, food_id, usage_count, last_used_at)
      VALUES (?1, ?2, 1, ?3)
      ON CONFLICT (user_id, food_id) DO UPDATE SET
        usage_count = usage_count + 1,
        last_used_at = excluded.last_used_at
      ''',
      [userId, foodId, _now().millisecondsSinceEpoch ~/ 1000],
    );
  }

  Future<int> countFoods() async {
    final count = _db.foods.id.count();
    final row = await (_db.selectOnly(
      _db.foods,
    )..addColumns([count])).getSingle();
    return row.read(count) ?? 0;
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
    final result = <String, List<FoodPortion>>{};
    for (final row in rows) {
      result
          .putIfAbsent(row.foodId, () => [])
          .add(FoodRowMapper.toPortion(row));
    }
    return result;
  }
}

final foodCatalogRepositoryProvider = Provider<FoodCatalogRepository>((ref) {
  return FoodCatalogRepository(db: ref.watch(appDatabaseProvider));
});

final foodCatalogSeederProvider = Provider<FoodCatalogSeeder>((ref) {
  return FoodCatalogSeeder(db: ref.watch(appDatabaseProvider));
});

/// Garante o catalogo importado antes da primeira busca.
final foodCatalogReadyProvider = FutureProvider<FoodCatalogSeedResult>((ref) {
  return ref.watch(foodCatalogSeederProvider).ensureSeeded();
});
