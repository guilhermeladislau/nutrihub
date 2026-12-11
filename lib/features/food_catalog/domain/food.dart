/// Origem de um alimento no catalogo local.
enum FoodSource {
  taco('taco', 'TACO 4ª ed. (NEPA/UNICAMP, 2011)'),
  nutrihub('nutrihub', 'Preparação NutriHub (derivada da TACO)'),
  usda('usda', 'USDA FoodData Central (SR Legacy)'),
  openFoodFacts('off', 'Open Food Facts (rótulo do produto)'),
  custom('custom', 'Alimento personalizado');

  const FoodSource(this.key, this.citationPtBr);

  final String key;
  final String citationPtBr;

  static FoodSource fromKey(String key) {
    return values.firstWhere(
      (value) => value.key == key,
      orElse: () => FoodSource.custom,
    );
  }
}

/// Energia, macros, fibras e sodio para uma quantidade qualquer.
final class NutrientAmounts {
  const NutrientAmounts({
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.fiberG,
    this.sodiumMg,
  });

  static const NutrientAmounts zero = NutrientAmounts(
    kcal: 0,
    proteinG: 0,
    carbsG: 0,
    fatG: 0,
    fiberG: 0,
    sodiumMg: 0,
  );

  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double fiberG;

  /// `null` quando a fonte nao informa sodio.
  final double? sodiumMg;

  /// Escala valores de referencia (por 100 g) para [grams].
  NutrientAmounts scaledTo(double grams) {
    final factor = grams / 100;
    final sodium = sodiumMg;
    return NutrientAmounts(
      kcal: kcal * factor,
      proteinG: proteinG * factor,
      carbsG: carbsG * factor,
      fatG: fatG * factor,
      fiberG: fiberG * factor,
      sodiumMg: sodium == null ? null : sodium * factor,
    );
  }

  NutrientAmounts operator +(NutrientAmounts other) {
    final a = sodiumMg;
    final b = other.sodiumMg;
    return NutrientAmounts(
      kcal: kcal + other.kcal,
      proteinG: proteinG + other.proteinG,
      carbsG: carbsG + other.carbsG,
      fatG: fatG + other.fatG,
      fiberG: fiberG + other.fiberG,
      sodiumMg: a == null && b == null ? null : (a ?? 0) + (b ?? 0),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is NutrientAmounts &&
        other.kcal == kcal &&
        other.proteinG == proteinG &&
        other.carbsG == carbsG &&
        other.fatG == fatG &&
        other.fiberG == fiberG &&
        other.sodiumMg == sodiumMg;
  }

  @override
  int get hashCode =>
      Object.hash(kcal, proteinG, carbsG, fatG, fiberG, sodiumMg);
}

/// Medida caseira de um alimento (ex.: `fatia` = 25 g).
final class FoodPortion {
  const FoodPortion({
    required this.unitKey,
    required this.label,
    required this.grams,
    this.isDefault = false,
  });

  static const FoodPortion gram = FoodPortion(
    unitKey: 'grama',
    label: 'grama',
    grams: 1,
    isDefault: true,
  );

  final String unitKey;
  final String label;
  final double grams;
  final bool isDefault;

  bool get isGram => unitKey == 'grama';

  bool get isMilliliter => unitKey == 'ml';

  /// Rotulo curto do seletor (`g`, `ml`, `fatia (25 g)`).
  String get chipLabel {
    if (isGram) {
      return 'g';
    }
    if (isMilliliter) {
      return 'ml';
    }
    return '$label (${_formatGrams(grams)} g)';
  }

  static String _formatGrams(double grams) {
    if (grams == grams.roundToDouble()) {
      return grams.toStringAsFixed(0);
    }
    return grams.toStringAsFixed(1).replaceAll('.', ',');
  }

  @override
  bool operator ==(Object other) {
    return other is FoodPortion &&
        other.unitKey == unitKey &&
        other.label == label &&
        other.grams == grams;
  }

  @override
  int get hashCode => Object.hash(unitKey, label, grams);
}

/// Alimento do catalogo com nutrientes por 100 g e medidas caseiras.
final class Food {
  const Food({
    required this.id,
    required this.source,
    required this.name,
    required this.displayName,
    required this.category,
    required this.per100g,
    this.portions = const [FoodPortion.gram],
    this.micronutrients = const {},
    this.keywords = '',
    this.isLiquid = false,
    this.popularity = 0,
    this.brand,
    this.barcode,
    this.userId,
  });

  final String id;
  final FoodSource source;
  final String name;
  final String displayName;
  final String category;
  final NutrientAmounts per100g;
  final List<FoodPortion> portions;
  final Map<String, double> micronutrients;
  final String keywords;
  final bool isLiquid;

  /// Prior de ranking (3 basicos ... -1 versao crua com preparada disponivel).
  final int popularity;
  final String? brand;
  final String? barcode;
  final String? userId;

  /// Medida padrao para registro rapido: a medida caseira "media" quando
  /// houver, senao a primeira medida caseira, senao gramas.
  FoodPortion get suggestedPortion {
    final household = portions
        .where((p) => !p.isGram && !p.isMilliliter)
        .toList();
    if (household.isEmpty) {
      return portions.isEmpty ? FoodPortion.gram : portions.first;
    }
    return household.firstWhere(
      (p) => p.label.contains('média') || p.label.contains('médio'),
      orElse: () => household.first,
    );
  }

  Food copyWith({List<FoodPortion>? portions}) {
    return Food(
      id: id,
      source: source,
      name: name,
      displayName: displayName,
      category: category,
      per100g: per100g,
      portions: portions ?? this.portions,
      micronutrients: micronutrients,
      keywords: keywords,
      isLiquid: isLiquid,
      popularity: popularity,
      brand: brand,
      barcode: barcode,
      userId: userId,
    );
  }
}

/// Quantidade escolhida de um alimento numa medida (ex.: 2 x fatia).
final class Serving {
  const Serving({
    required this.food,
    required this.portion,
    required this.quantity,
  });

  final Food food;
  final FoodPortion portion;
  final double quantity;

  double get grams => portion.grams * quantity;

  NutrientAmounts get nutrients => food.per100g.scaledTo(grams);

  Serving copyWith({FoodPortion? portion, double? quantity}) {
    return Serving(
      food: food,
      portion: portion ?? this.portion,
      quantity: quantity ?? this.quantity,
    );
  }

  /// Troca a medida preservando aproximadamente o peso atual
  /// (`2 fatias` -> `50 g`).
  Serving convertTo(FoodPortion target) {
    if (target.grams <= 0) {
      return copyWith(portion: target);
    }
    final convertedQuantity = grams / target.grams;
    return Serving(
      food: food,
      portion: target,
      quantity: _roundQuantity(convertedQuantity, target),
    );
  }

  static double _roundQuantity(double value, FoodPortion portion) {
    if (portion.isGram || portion.isMilliliter) {
      return value.roundToDouble();
    }
    // Medidas caseiras em passos de 1/2 unidade.
    final halfSteps = (value * 2).round() / 2;
    return halfSteps <= 0 ? 0.5 : halfSteps;
  }
}
