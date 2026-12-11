import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';

/// Pontes entre snapshots do diario ([MealItem]) e o catalogo ([Food]).
abstract final class MealItemFood {
  /// Alimento para editar [item]: o do catalogo quando existir; senao um
  /// alimento sintetico com os nutrientes do proprio snapshot.
  static Food foodFor(MealItem item, {Food? catalogFood}) {
    if (catalogFood != null) {
      return catalogFood;
    }
    final grams = item.grams;
    final factor = grams <= 0 ? 0.0 : 100 / grams;
    final n = item.nutrients;
    final sodium = n.sodiumMg;
    return Food(
      id: item.foodId,
      source: FoodSource.fromKey(item.foodSource),
      name: item.foodName,
      displayName: item.foodName,
      category: '',
      per100g: NutrientAmounts(
        kcal: n.kcal * factor,
        proteinG: n.proteinG * factor,
        carbsG: n.carbsG * factor,
        fatG: n.fatG * factor,
        fiberG: n.fiberG * factor,
        sodiumMg: sodium == null ? null : sodium * factor,
      ),
      portions: [
        FoodPortion.gram,
        if (!item.isGramPortion)
          FoodPortion(
            unitKey: item.portionUnitKey,
            label: item.portionLabel,
            grams: item.portionGrams,
          ),
      ],
    );
  }

  /// Porcao/quantidade do snapshot aplicada a [food].
  static Serving servingFor(Food food, MealItem item) {
    final portion = food.portions.firstWhere(
      (p) => p.unitKey == item.portionUnitKey,
      orElse: () => FoodPortion(
        unitKey: item.portionUnitKey,
        label: item.portionLabel,
        grams: item.portionGrams,
      ),
    );
    return Serving(food: food, portion: portion, quantity: item.quantity);
  }
}
