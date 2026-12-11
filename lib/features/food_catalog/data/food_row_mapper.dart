import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';

/// Conversoes entre linhas Drift e o dominio do catalogo.
abstract final class FoodRowMapper {
  static Food toFood(FoodRow row, {List<FoodPortion>? portions}) {
    return Food(
      id: row.id,
      source: FoodSource.fromKey(row.source),
      name: row.name,
      displayName: row.displayName,
      category: row.category,
      per100g: NutrientAmounts(
        kcal: row.kcal,
        proteinG: row.proteinG,
        carbsG: row.carbsG,
        fatG: row.fatG,
        fiberG: row.fiberG,
        sodiumMg: row.sodiumMg,
      ),
      portions: portions ?? const [FoodPortion.gram],
      micronutrients: decodeMicronutrients(row.micronutrientsJson),
      keywords: row.keywords,
      isLiquid: row.isLiquid,
      popularity: row.popularity,
      brand: row.brand,
      barcode: row.barcode,
      userId: row.userId,
    );
  }

  static FoodPortion toPortion(FoodPortionRow row) {
    return FoodPortion(
      unitKey: row.unitKey,
      label: row.label,
      grams: row.grams,
      isDefault: row.isDefault,
    );
  }

  static FoodsCompanion toCompanion(Food food, {required DateTime now}) {
    return FoodsCompanion.insert(
      id: food.id,
      userId: Value(food.userId),
      source: food.source.key,
      barcode: Value(food.barcode),
      brand: Value(food.brand),
      name: food.name,
      displayName: food.displayName,
      category: food.category,
      kcal: food.per100g.kcal,
      proteinG: food.per100g.proteinG,
      carbsG: food.per100g.carbsG,
      fatG: food.per100g.fatG,
      fiberG: food.per100g.fiberG,
      sodiumMg: Value(food.per100g.sodiumMg),
      micronutrientsJson: Value(jsonEncode(food.micronutrients)),
      keywords: Value(food.keywords),
      isLiquid: Value(food.isLiquid),
      popularity: Value(food.popularity),
      createdAt: now,
      updatedAt: now,
    );
  }

  static List<FoodPortionsCompanion> portionCompanions(Food food) {
    return [
      for (var i = 0; i < food.portions.length; i++)
        FoodPortionsCompanion.insert(
          id: '${food.id}:${food.portions[i].unitKey}',
          foodId: food.id,
          unitKey: food.portions[i].unitKey,
          label: food.portions[i].label,
          grams: food.portions[i].grams,
          isDefault: Value(food.portions[i].isDefault),
          sortOrder: Value(i),
        ),
    ];
  }

  static Map<String, double> decodeMicronutrients(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const {};
      }
      return {
        for (final entry in decoded.entries)
          if (entry.value is num) entry.key: (entry.value as num).toDouble(),
      };
    } on FormatException {
      return const {};
    }
  }
}
