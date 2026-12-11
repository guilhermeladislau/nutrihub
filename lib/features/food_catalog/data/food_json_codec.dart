import 'package:nutrihub/features/food_catalog/domain/food.dart';

/// Formato JSON de alimentos usado pelo catalogo empacotado
/// (`tool/food_data`) e pelo cache compartilhado de produtos (Supabase).
abstract final class FoodJsonCodec {
  /// Converte um item do JSON gerado por `tool/food_data`.
  static Food fromCatalogJson(Map<String, dynamic> json) {
    double number(String key) => (json[key] as num?)?.toDouble() ?? 0;
    final micros = json['micronutrients'];
    final portionsJson = json['portions'];
    return Food(
      id: json['id'] as String,
      source: FoodSource.fromKey(json['source'] as String),
      name: json['name'] as String,
      displayName: json['display_name'] as String,
      category: json['category'] as String,
      per100g: NutrientAmounts(
        kcal: number('kcal'),
        proteinG: number('protein_g'),
        carbsG: number('carbs_g'),
        fatG: number('fat_g'),
        fiberG: number('fiber_g'),
        sodiumMg: (json['sodium_mg'] as num?)?.toDouble(),
      ),
      micronutrients: micros is Map<String, dynamic>
          ? {
              for (final entry in micros.entries)
                if (entry.value is num)
                  entry.key: (entry.value as num).toDouble(),
            }
          : const {},
      keywords: json['keywords'] as String? ?? '',
      isLiquid: json['is_liquid'] as bool? ?? false,
      brand: json['brand'] as String?,
      barcode: json['barcode'] as String?,
      popularity: (json['popularity'] as num?)?.toInt() ?? 0,
      portions: portionsJson is List<dynamic>
          ? [
              for (final p in portionsJson.whereType<Map<String, dynamic>>())
                FoodPortion(
                  unitKey: p['key'] as String,
                  label: p['label'] as String,
                  grams: (p['grams'] as num).toDouble(),
                  isDefault: p['default'] as bool? ?? false,
                ),
            ]
          : const [FoodPortion.gram],
    );
  }

  static Map<String, Object?> toCatalogJson(Food food) {
    return {
      'id': food.id,
      'source': food.source.key,
      'name': food.name,
      'display_name': food.displayName,
      'category': food.category,
      'brand': food.brand,
      'barcode': food.barcode,
      'kcal': food.per100g.kcal,
      'protein_g': food.per100g.proteinG,
      'carbs_g': food.per100g.carbsG,
      'fat_g': food.per100g.fatG,
      'fiber_g': food.per100g.fiberG,
      'sodium_mg': food.per100g.sodiumMg,
      'micronutrients': food.micronutrients,
      'keywords': food.keywords,
      'is_liquid': food.isLiquid,
      'popularity': food.popularity,
      'portions': [
        for (final p in food.portions)
          {
            'key': p.unitKey,
            'label': p.label,
            'grams': p.grams,
            'default': p.isDefault,
          },
      ],
    };
  }
}
