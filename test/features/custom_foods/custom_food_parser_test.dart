import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/features/custom_foods/domain/custom_food_draft.dart';
import 'package:nutrihub/features/custom_foods/domain/custom_food_text_parser.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';

void main() {
  const parser = CustomFoodTextParser();

  test('frase do plano: nome, porcao e macros', () {
    final d = parser.parse(
      'Cadastrar pão artesanal da padaria, 50 gramas, 130 calorias, '
      '25 de carboidrato, 4 de proteína e 1 de gordura',
    );
    expect(d.name, 'Pão artesanal da padaria');
    expect(d.servingGrams, 50);
    expect(d.servingUnit, ServingUnit.porcao);
    expect(d.kcal, 130);
    expect(d.carbsG, 25);
    expect(d.proteinG, 4);
    expect(d.fatG, 1);
    expect(d.validate(), isEmpty);
    expect(d.energyCheck!.computedKcal, 125);
    expect(d.energyCheck!.isConsistent, isTrue);
  });

  test('medida falada, marca, saturada, fibra e sodio', () {
    final d = parser.parse(
      'novo alimento: iogurte grego marca Vigor, pote de 100 gramas, '
      '120 kcal, carboidratos 6, proteína 10, gordura 6, '
      'gordura saturada 4, fibra 0 e sódio 55 mg',
    );
    expect(d.name, 'Iogurte grego');
    expect(d.brand, 'Vigor');
    expect(d.servingUnit, ServingUnit.pote);
    expect(d.servingGrams, 100);
    expect(d.kcal, 120);
    expect((d.carbsG, d.proteinG, d.fatG), (6, 10, 6));
    expect(d.saturatedFatG, 4);
    expect(d.fiberG, 0);
    expect(d.sodiumMg, 55);
  });

  test('fatia, liquido e decimais com virgula', () {
    final fatia = parser.parse(
      'criar bolo de cenoura da vó, uma fatia de 60 g, 210 calorias, '
      '30,5 de carboidrato, 3 de proteína, 8,5 de gordura',
    );
    expect(fatia.name, 'Bolo de cenoura da vó');
    expect(fatia.servingUnit, ServingUnit.fatia);
    expect(fatia.servingGrams, 60);
    expect(fatia.carbsG, 30.5);
    expect(fatia.fatG, 8.5);

    final drink = parser.parse(
      'cadastrar kombucha, copo de 300 ml, 45 kcal, 11 de carboidrato, '
      '0 de proteína e 0 de gordura',
    );
    expect(drink.isLiquid, isTrue);
    expect(drink.servingUnit, ServingUnit.copo);
    expect(drink.servingGrams, 300);
  });

  test('rascunho vira alimento por 100 g com a medida falada', () {
    const draft = CustomFoodDraft(
      name: 'Pão artesanal',
      servingUnit: ServingUnit.fatia,
      servingGrams: 50,
      kcal: 130,
      carbsG: 25,
      proteinG: 4,
      fatG: 1,
      saturatedFatG: 0.4,
    );
    final food = draft.toFood(id: 'custom-1', userId: 'u');
    expect(food.source, FoodSource.custom);
    expect(food.per100g.kcal, 260);
    expect(food.per100g.carbsG, 50);
    expect(food.micronutrients['saturated_fat_g'], 0.8);
    expect(food.portions.first.unitKey, 'fatia');
    expect(food.portions.first.chipLabel, 'fatia (50 g)');
    expect(food.name, 'Meu alimento');
    expect(food.suggestedPortion.unitKey, 'fatia');

    final back = CustomFoodDraft.fromFood(food);
    expect(back.servingGrams, 50);
    expect(back.kcal, 130);
    expect(back.servingUnit, ServingUnit.fatia);
  });

  test('conferencia de energia e validacao', () {
    const wrong = CustomFoodDraft(
      name: 'X',
      servingGrams: 30,
      kcal: 300,
      carbsG: 10,
      proteinG: 2,
      fatG: 1,
    );
    expect(wrong.energyCheck!.isConsistent, isFalse);
    expect(wrong.validate().keys, contains('name'));
    const tooMuch = CustomFoodDraft(
      name: 'Castanha',
      servingGrams: 10,
      kcal: 60,
      carbsG: 5,
      proteinG: 5,
      fatG: 5,
    );
    expect(tooMuch.validate().keys, contains('serving'));
  });
}
