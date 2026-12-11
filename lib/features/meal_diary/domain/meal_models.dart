import 'package:nutrihub/features/food_catalog/domain/food.dart';

/// Refeicao do dia (Cafe da manha, Almoco...).
final class MealSlot {
  const MealSlot({
    required this.id,
    required this.userId,
    required this.key,
    required this.name,
    required this.sortOrder,
    this.isEnabled = true,
    this.defaultTime,
  });

  final String id;
  final String userId;
  final String key;
  final String name;
  final int sortOrder;
  final bool isEnabled;

  /// `HH:MM`.
  final String? defaultTime;

  int? get defaultMinutes {
    final raw = defaultTime;
    if (raw == null) {
      return null;
    }
    final parts = raw.split(':');
    if (parts.length != 2) {
      return null;
    }
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    return h == null || m == null ? null : h * 60 + m;
  }

  MealSlot copyWith({String? name, bool? isEnabled, int? sortOrder}) {
    return MealSlot(
      id: id,
      userId: userId,
      key: key,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
      isEnabled: isEnabled ?? this.isEnabled,
      defaultTime: defaultTime,
    );
  }
}

/// Refeicoes padrao criadas no primeiro uso do diario.
abstract final class DefaultMealSlots {
  static const List<(String, String, String)> templates = [
    ('breakfast', 'Café da manhã', '07:00'),
    ('lunch', 'Almoço', '12:00'),
    ('afternoon_snack', 'Lanche da tarde', '16:00'),
    ('dinner', 'Jantar', '19:30'),
    ('supper', 'Ceia', '22:00'),
  ];

  /// Refeicao ativa mais proxima do horario [now] (sugestao padrao).
  static MealSlot? suggestFor(DateTime now, List<MealSlot> slots) {
    final enabled = slots.where((s) => s.isEnabled).toList();
    if (enabled.isEmpty) {
      return null;
    }
    final minutes = now.hour * 60 + now.minute;
    MealSlot? best;
    var bestDistance = 1 << 30;
    for (final slot in enabled) {
      final target = slot.defaultMinutes;
      if (target == null) {
        continue;
      }
      final distance = (minutes - target).abs();
      if (distance < bestDistance) {
        best = slot;
        bestDistance = distance;
      }
    }
    return best ?? enabled.first;
  }
}

/// Snapshot de um alimento numa porcao: o que vai para o diario, favoritos e
/// combos. Nutrientes ja calculados para a quantidade.
final class MealItem {
  const MealItem({
    required this.foodId,
    required this.foodName,
    required this.foodSource,
    required this.portionUnitKey,
    required this.portionLabel,
    required this.portionGrams,
    required this.quantity,
    required this.nutrients,
  });

  factory MealItem.fromServing(Serving serving) {
    return MealItem(
      foodId: serving.food.id,
      foodName: serving.food.displayName,
      foodSource: serving.food.source.key,
      portionUnitKey: serving.portion.unitKey,
      portionLabel: serving.portion.label,
      portionGrams: serving.portion.grams,
      quantity: serving.quantity,
      nutrients: serving.nutrients,
    );
  }

  factory MealItem.fromJson(Map<String, dynamic> json) {
    double number(String key) => (json[key] as num?)?.toDouble() ?? 0;
    return MealItem(
      foodId: json['food_id'] as String,
      foodName: json['food_name'] as String,
      foodSource: json['food_source'] as String? ?? 'custom',
      portionUnitKey: json['portion_unit_key'] as String,
      portionLabel: json['portion_label'] as String,
      portionGrams: number('portion_grams'),
      quantity: number('quantity'),
      nutrients: NutrientAmounts(
        kcal: number('kcal'),
        proteinG: number('protein_g'),
        carbsG: number('carbs_g'),
        fatG: number('fat_g'),
        fiberG: number('fiber_g'),
        sodiumMg: (json['sodium_mg'] as num?)?.toDouble(),
      ),
    );
  }

  final String foodId;
  final String foodName;
  final String foodSource;
  final String portionUnitKey;
  final String portionLabel;
  final double portionGrams;
  final double quantity;
  final NutrientAmounts nutrients;

  double get grams => portionGrams * quantity;

  bool get isGramPortion => portionUnitKey == 'grama' || portionUnitKey == 'ml';

  /// Texto curto da quantidade (`2 × fatia`, `150 g`).
  String get quantityLabel {
    final q = _compact(quantity);
    if (portionUnitKey == 'grama') {
      return '$q g';
    }
    if (portionUnitKey == 'ml') {
      return '$q ml';
    }
    return '$q × $portionLabel';
  }

  /// Mesma comida em outra quantidade/porcao (escala linear dos nutrientes).
  MealItem rescaled({
    required double quantity,
    String? portionUnitKey,
    String? portionLabel,
    double? portionGrams,
  }) {
    final newPortionGrams = portionGrams ?? this.portionGrams;
    final newGrams = newPortionGrams * quantity;
    final base = grams;
    final scaled = base <= 0
        ? NutrientAmounts.zero
        : _scale(nutrients, newGrams / base);
    return MealItem(
      foodId: foodId,
      foodName: foodName,
      foodSource: foodSource,
      portionUnitKey: portionUnitKey ?? this.portionUnitKey,
      portionLabel: portionLabel ?? this.portionLabel,
      portionGrams: newPortionGrams,
      quantity: quantity,
      nutrients: scaled,
    );
  }

  static NutrientAmounts _scale(NutrientAmounts n, double factor) {
    final sodium = n.sodiumMg;
    return NutrientAmounts(
      kcal: n.kcal * factor,
      proteinG: n.proteinG * factor,
      carbsG: n.carbsG * factor,
      fatG: n.fatG * factor,
      fiberG: n.fiberG * factor,
      sodiumMg: sodium == null ? null : sodium * factor,
    );
  }

  static String _compact(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceAll('.', ',');
  }

  Map<String, Object?> toJson() {
    return {
      'food_id': foodId,
      'food_name': foodName,
      'food_source': foodSource,
      'portion_unit_key': portionUnitKey,
      'portion_label': portionLabel,
      'portion_grams': portionGrams,
      'quantity': quantity,
      'kcal': nutrients.kcal,
      'protein_g': nutrients.proteinG,
      'carbs_g': nutrients.carbsG,
      'fat_g': nutrients.fatG,
      'fiber_g': nutrients.fiberG,
      'sodium_mg': nutrients.sodiumMg,
    };
  }
}

/// Origem do registro no diario.
enum EntrySource {
  search('search'),
  recent('recent'),
  favorite('favorite'),
  combo('combo'),
  copy('copy'),
  barcode('barcode'),
  voice('voice');

  const EntrySource(this.key);

  final String key;

  static EntrySource fromKey(String key) {
    return values.firstWhere((v) => v.key == key, orElse: () => search);
  }
}

/// Item registrado no diario.
final class MealEntry {
  const MealEntry({
    required this.id,
    required this.userId,
    required this.localDate,
    required this.slotId,
    required this.item,
    required this.source,
    required this.loggedAt,
    this.isEstimated = false,
  });

  final String id;
  final String userId;

  /// `YYYY-MM-DD`.
  final String localDate;
  final String slotId;
  final MealItem item;
  final EntrySource source;
  final DateTime loggedAt;
  final bool isEstimated;
}

/// Combo favorito (varios itens em 1 toque).
final class FavoriteMeal {
  const FavoriteMeal({
    required this.id,
    required this.name,
    required this.items,
    this.defaultSlotKey,
  });

  final String id;
  final String name;
  final List<MealItem> items;
  final String? defaultSlotKey;

  NutrientAmounts get totals =>
      items.fold(NutrientAmounts.zero, (sum, item) => sum + item.nutrients);
}
