import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/food_catalog/domain/search_text.dart';

const _fatia = FoodPortion(unitKey: 'fatia', label: 'fatia', grams: 25);
const _colher = FoodPortion(
  unitKey: 'colher_sopa',
  label: 'colher de sopa cheia',
  grams: 25,
);

const _paoDeForma = Food(
  id: 'taco-52',
  source: FoodSource.taco,
  name: 'Pão, trigo, forma, integral',
  displayName: 'Pão de forma integral',
  category: 'Cereais e derivados',
  per100g: NutrientAmounts(
    kcal: 253,
    proteinG: 9.4,
    carbsG: 49.9,
    fatG: 3.7,
    fiberG: 6.9,
    sodiumMg: 506,
  ),
  portions: [FoodPortion.gram, _fatia],
);

void main() {
  group('Serving', () {
    test('2 fatias -> 50 g com macros recalculados', () {
      const serving = Serving(food: _paoDeForma, portion: _fatia, quantity: 2);

      expect(serving.grams, 50);
      expect(serving.nutrients.kcal, closeTo(126.5, 0.001));
      expect(serving.nutrients.proteinG, closeTo(4.7, 0.001));
      expect(serving.nutrients.carbsG, closeTo(24.95, 0.001));
      expect(serving.nutrients.sodiumMg, closeTo(253, 0.001));
    });

    test('alternar fatias <-> gramas preserva o peso', () {
      const serving = Serving(food: _paoDeForma, portion: _fatia, quantity: 2);

      final inGrams = serving.convertTo(FoodPortion.gram);
      expect(inGrams.quantity, 50);
      expect(inGrams.nutrients, serving.nutrients);

      final back = inGrams.convertTo(_fatia);
      expect(back.quantity, 2);
    });

    test('medida caseira arredonda em meias unidades', () {
      const serving = Serving(
        food: _paoDeForma,
        portion: FoodPortion.gram,
        quantity: 90,
      );
      // 90 g / 25 g = 3,6 -> 3,5 colheres.
      expect(serving.convertTo(_colher).quantity, 3.5);

      const tiny = Serving(
        food: _paoDeForma,
        portion: FoodPortion.gram,
        quantity: 3,
      );
      expect(tiny.convertTo(_colher).quantity, 0.5);
    });

    test('rotulos do seletor de medida', () {
      expect(FoodPortion.gram.chipLabel, 'g');
      expect(_fatia.chipLabel, 'fatia (25 g)');
      expect(
        const FoodPortion(unitKey: 'x', label: 'unidade', grams: 7.5).chipLabel,
        'unidade (7,5 g)',
      );
      expect(_paoDeForma.suggestedPortion, _fatia);
    });

    test('soma de nutrientes trata sodio ausente', () {
      const a = NutrientAmounts(
        kcal: 10,
        proteinG: 1,
        carbsG: 1,
        fatG: 1,
        fiberG: 1,
      );
      const b = NutrientAmounts(
        kcal: 5,
        proteinG: 1,
        carbsG: 1,
        fatG: 1,
        fiberG: 1,
        sodiumMg: 40,
      );
      expect((a + a).sodiumMg, isNull);
      expect((a + b).sodiumMg, 40);
      expect((a + b).kcal, 15);
    });
  });

  group('SearchText', () {
    test('remove acentos, pontuacao e stopwords', () {
      expect(SearchText.fold('Pão de Açúcar'), 'pao de acucar');
      expect(SearchText.tokens('Pão de queijo'), ['pao', 'queijo']);
      expect(SearchText.tokens('de'), ['de']);
      expect(SearchText.ftsQuery('feijão, carioca'), '"feija"* "carioc"*');
      expect(SearchText.stem('cozidas'), 'cozid');
      expect(SearchText.stem('ovos'), 'ovo');
      expect(SearchText.stem('pao'), 'pao');
      expect(SearchText.ftsQuery(' ;; '), isNull);
    });

    test('detecta codigos de barras', () {
      expect(SearchText.looksLikeBarcode('7891000100103'), isTrue);
      expect(SearchText.looksLikeBarcode('12345'), isFalse);
      expect(SearchText.looksLikeBarcode('arroz'), isFalse);
    });
  });
}
