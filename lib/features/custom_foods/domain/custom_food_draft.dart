import 'package:nutrihub/features/food_catalog/domain/food.dart';

/// Medidas oferecidas no cadastro (unitKey compativel com a voz).
enum ServingUnit {
  porcao('porcao', 'porção', 'porções'),
  fatia('fatia', 'fatia', 'fatias'),
  unidade('unidade', 'unidade', 'unidades'),
  pacote('pacote', 'pacote', 'pacotes'),
  pote('pote', 'pote', 'potes'),
  colherSopa('colher_sopa', 'colher de sopa', 'colheres de sopa'),
  copo('copo_americano', 'copo', 'copos'),
  lata('lata', 'lata', 'latas'),
  pedaco('pedaco', 'pedaço', 'pedaços');

  const ServingUnit(this.key, this.label, this.plural);

  final String key;
  final String label;
  final String plural;

  static ServingUnit fromKey(String? key) {
    return values.firstWhere((u) => u.key == key, orElse: () => porcao);
  }
}

/// Conferencia de energia: 4 kcal/g de carboidrato e proteina, 9 de gordura.
final class EnergyCheck {
  const EnergyCheck({required this.declaredKcal, required this.computedKcal});

  final double declaredKcal;
  final double computedKcal;

  double get difference => declaredKcal - computedKcal;

  /// Rotulos arredondam e fibras/alcool mudam a conta: tolera 20 kcal ou 20%.
  bool get isConsistent {
    final tolerance = (declaredKcal.abs() * 0.2).clamp(20, double.infinity);
    return difference.abs() <= tolerance;
  }
}

/// Rascunho do alimento personalizado, sempre POR PORCAO (como no rotulo).
final class CustomFoodDraft {
  const CustomFoodDraft({
    this.name = '',
    this.brand,
    this.barcode,
    this.servingUnit = ServingUnit.porcao,
    this.servingGrams,
    this.isLiquid = false,
    this.kcal,
    this.carbsG,
    this.proteinG,
    this.fatG,
    this.saturatedFatG,
    this.fiberG,
    this.sodiumMg,
  });

  /// Gemini (fala ou rotulo) -> rascunho. Campos ausentes ficam nulos.
  factory CustomFoodDraft.fromJson(Map<String, dynamic> json) {
    double? number(String key) {
      final value = json[key];
      return value is num && value >= 0 ? value.toDouble() : null;
    }

    String? text(String key) {
      final value = json[key];
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }

    return CustomFoodDraft(
      name: text('name') ?? '',
      brand: text('brand'),
      servingUnit: ServingUnit.fromKey(text('serving_unit')),
      servingGrams: number('serving_grams'),
      isLiquid: json['is_liquid'] == true,
      kcal: number('kcal'),
      carbsG: number('carbs_g'),
      proteinG: number('protein_g'),
      fatG: number('fat_g'),
      saturatedFatG: number('saturated_fat_g'),
      fiberG: number('fiber_g'),
      sodiumMg: number('sodium_mg'),
    );
  }

  /// Alimento ja salvo -> rascunho (edicao).
  factory CustomFoodDraft.fromFood(Food food) {
    final portion = food.portions.firstWhere(
      (p) => p.isDefault && !p.isGram && !p.isMilliliter,
      orElse: () => food.portions.firstWhere(
        (p) => !p.isGram && !p.isMilliliter,
        orElse: () => const FoodPortion(
          unitKey: 'porcao',
          label: 'porção (100 g)',
          grams: 100,
        ),
      ),
    );
    final factor = portion.grams / 100;
    double scaled(double v) => _round(v * factor);
    return CustomFoodDraft(
      name: food.displayName,
      brand: food.brand,
      barcode: food.barcode,
      servingUnit: ServingUnit.fromKey(portion.unitKey),
      servingGrams: portion.grams,
      isLiquid: food.isLiquid,
      kcal: scaled(food.per100g.kcal),
      carbsG: scaled(food.per100g.carbsG),
      proteinG: scaled(food.per100g.proteinG),
      fatG: scaled(food.per100g.fatG),
      saturatedFatG: food.micronutrients['saturated_fat_g'] == null
          ? null
          : scaled(food.micronutrients['saturated_fat_g']!),
      fiberG: scaled(food.per100g.fiberG),
      sodiumMg: food.per100g.sodiumMg == null
          ? null
          : scaled(food.per100g.sodiumMg!),
    );
  }

  final String name;
  final String? brand;
  final String? barcode;
  final ServingUnit servingUnit;

  /// Tamanho da porcao em g (ou ml em liquidos).
  final double? servingGrams;
  final bool isLiquid;
  final double? kcal;
  final double? carbsG;
  final double? proteinG;
  final double? fatG;
  final double? saturatedFatG;
  final double? fiberG;
  final double? sodiumMg;

  static double _round(double v) => (v * 10).roundToDouble() / 10;

  CustomFoodDraft copyWith({
    String? name,
    String? brand,
    String? barcode,
    ServingUnit? servingUnit,
    double? servingGrams,
    bool? isLiquid,
    double? kcal,
    double? carbsG,
    double? proteinG,
    double? fatG,
    double? saturatedFatG,
    double? fiberG,
    double? sodiumMg,
  }) {
    return CustomFoodDraft(
      name: name ?? this.name,
      brand: brand ?? this.brand,
      barcode: barcode ?? this.barcode,
      servingUnit: servingUnit ?? this.servingUnit,
      servingGrams: servingGrams ?? this.servingGrams,
      isLiquid: isLiquid ?? this.isLiquid,
      kcal: kcal ?? this.kcal,
      carbsG: carbsG ?? this.carbsG,
      proteinG: proteinG ?? this.proteinG,
      fatG: fatG ?? this.fatG,
      saturatedFatG: saturatedFatG ?? this.saturatedFatG,
      fiberG: fiberG ?? this.fiberG,
      sodiumMg: sodiumMg ?? this.sodiumMg,
    );
  }

  /// Junta um rascunho novo (voz/rotulo) sem apagar o que ja foi digitado.
  CustomFoodDraft mergeFrom(CustomFoodDraft other) {
    return CustomFoodDraft(
      name: other.name.isNotEmpty ? other.name : name,
      brand: other.brand ?? brand,
      barcode: barcode ?? other.barcode,
      servingUnit: other.servingUnit != ServingUnit.porcao
          ? other.servingUnit
          : servingUnit,
      servingGrams: other.servingGrams ?? servingGrams,
      isLiquid: other.isLiquid || isLiquid,
      kcal: other.kcal ?? kcal,
      carbsG: other.carbsG ?? carbsG,
      proteinG: other.proteinG ?? proteinG,
      fatG: other.fatG ?? fatG,
      saturatedFatG: other.saturatedFatG ?? saturatedFatG,
      fiberG: other.fiberG ?? fiberG,
      sodiumMg: other.sodiumMg ?? sodiumMg,
    );
  }

  EnergyCheck? get energyCheck {
    final declared = kcal;
    if (declared == null ||
        carbsG == null ||
        proteinG == null ||
        fatG == null) {
      return null;
    }
    return EnergyCheck(
      declaredKcal: declared,
      computedKcal: 4 * carbsG! + 4 * proteinG! + 9 * fatG!,
    );
  }

  /// Erros por campo (vazio = pode salvar). Mensagens em pt-BR.
  Map<String, String> validate() {
    final errors = <String, String>{};
    if (name.trim().length < 2) {
      errors['name'] = 'Dê um nome ao alimento.';
    }
    final grams = servingGrams;
    if (grams == null || grams <= 0 || grams > 2000) {
      errors['serving'] =
          'Informe a porção entre 1 e 2000 ${isLiquid ? 'ml' : 'g'}.';
    }
    if (kcal == null || kcal! > 3000) {
      errors['kcal'] = 'Informe as calorias da porção.';
    }
    for (final (key, value) in [
      ('carbs', carbsG),
      ('protein', proteinG),
      ('fat', fatG),
    ]) {
      if (value == null) {
        errors[key] = 'Obrigatório (use 0 se não tiver).';
      }
    }
    if (grams != null && grams > 0 && errors.isEmpty) {
      final macros = carbsG! + proteinG! + fatG! + (fiberG ?? 0);
      if (macros > grams * 1.05) {
        errors['serving'] =
            'Os macronutrientes somam ${macros.round()} g, mais que a porção.';
      }
    }
    return errors;
  }

  /// Converte para o catalogo (nutrientes por 100 g/ml).
  Food toFood({required String id, required String userId}) {
    final grams = servingGrams!;
    double per100(double? v) => v == null ? 0 : _round(v * 100 / grams);
    final cleanName = name.trim();
    return Food(
      id: id,
      userId: userId,
      source: FoodSource.custom,
      // Nome "tecnico" vira a origem na folha de porcao ("Meu alimento ·
      // Padaria do Ze") e deixa "meu alimento" achar todos na busca.
      name: 'Meu alimento',
      displayName: cleanName,
      category: 'Meus alimentos',
      brand: brand?.trim().isEmpty ?? true ? null : brand!.trim(),
      barcode: barcode?.trim().isEmpty ?? true ? null : barcode!.trim(),
      isLiquid: isLiquid,
      // Alimentos do proprio usuario sobem na busca.
      popularity: 3,
      per100g: NutrientAmounts(
        kcal: per100(kcal),
        proteinG: per100(proteinG),
        carbsG: per100(carbsG),
        fatG: per100(fatG),
        fiberG: per100(fiberG),
        sodiumMg: sodiumMg == null ? null : per100(sodiumMg),
      ),
      micronutrients: {
        if (saturatedFatG != null) 'saturated_fat_g': per100(saturatedFatG),
      },
      portions: [
        // O seletor ja mostra o peso: `fatia (50 g)`.
        FoodPortion(
          unitKey: servingUnit.key,
          label: servingUnit.label,
          grams: grams,
          isDefault: true,
        ),
        if (isLiquid)
          const FoodPortion(unitKey: 'ml', label: 'ml', grams: 1)
        else
          const FoodPortion(unitKey: 'grama', label: 'grama', grams: 1),
      ],
    );
  }
}
