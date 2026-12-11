import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';

/// Formula usada para estimar a Taxa Metabolica Basal (TMB).
enum BmrFormula {
  mifflinStJeor('mifflin_st_jeor', 'Mifflin-St Jeor'),
  katchMcArdle('katch_mcardle', 'Katch-McArdle');

  const BmrFormula(this.key, this.labelPtBr);

  final String key;
  final String labelPtBr;

  static BmrFormula fromKey(String key) {
    return values.firstWhere(
      (value) => value.key == key,
      orElse: () => BmrFormula.mifflinStJeor,
    );
  }
}

/// Origem de uma vigencia de metas.
enum TargetsSource {
  suggested('suggested', 'Sugerida'),
  manual('manual', 'Personalizada');

  const TargetsSource(this.key, this.labelPtBr);

  final String key;
  final String labelPtBr;

  static TargetsSource fromKey(String key) {
    return values.firstWhere(
      (value) => value.key == key,
      orElse: () => TargetsSource.manual,
    );
  }
}

/// Metas diarias de energia, macros, fibras e agua.
///
/// As calorias sao sempre derivadas dos macros (`4/4/9 kcal/g`), garantindo
/// que editar qualquer macro recalcule a energia automaticamente.
final class MacroTargets {
  const MacroTargets({
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.fiberG,
    required this.waterMl,
  });

  static const int kcalPerGramProtein = 4;
  static const int kcalPerGramCarbs = 4;
  static const int kcalPerGramFat = 9;

  final int proteinG;
  final int carbsG;
  final int fatG;
  final int fiberG;
  final int waterMl;

  static int kcalFromMacros({
    required int proteinG,
    required int carbsG,
    required int fatG,
  }) {
    return proteinG * kcalPerGramProtein +
        carbsG * kcalPerGramCarbs +
        fatG * kcalPerGramFat;
  }

  int get kcal =>
      kcalFromMacros(proteinG: proteinG, carbsG: carbsG, fatG: fatG);

  /// Percentual de energia vindo de cada macro (0–100).
  double get proteinEnergyPercent =>
      _energyShare(proteinG * kcalPerGramProtein);
  double get carbsEnergyPercent => _energyShare(carbsG * kcalPerGramCarbs);
  double get fatEnergyPercent => _energyShare(fatG * kcalPerGramFat);

  double _energyShare(int macroKcal) {
    final total = kcal;
    if (total <= 0) {
      return 0;
    }
    return macroKcal / total * 100;
  }

  MacroTargets copyWith({
    int? proteinG,
    int? carbsG,
    int? fatG,
    int? fiberG,
    int? waterMl,
  }) {
    return MacroTargets(
      proteinG: proteinG ?? this.proteinG,
      carbsG: carbsG ?? this.carbsG,
      fatG: fatG ?? this.fatG,
      fiberG: fiberG ?? this.fiberG,
      waterMl: waterMl ?? this.waterMl,
    );
  }

  /// Ajusta a energia total mantendo proteina e gordura e deixando os
  /// carboidratos completarem as calorias (nunca abaixo de zero).
  MacroTargets withKcal(int targetKcal) {
    final fixedKcal = proteinG * kcalPerGramProtein + fatG * kcalPerGramFat;
    final remaining = targetKcal - fixedKcal;
    final carbs = remaining <= 0 ? 0 : (remaining / kcalPerGramCarbs).round();
    return copyWith(carbsG: carbs);
  }

  @override
  bool operator ==(Object other) {
    return other is MacroTargets &&
        other.proteinG == proteinG &&
        other.carbsG == carbsG &&
        other.fatG == fatG &&
        other.fiberG == fiberG &&
        other.waterMl == waterMl;
  }

  @override
  int get hashCode => Object.hash(proteinG, carbsG, fatG, fiberG, waterMl);

  @override
  String toString() {
    return 'MacroTargets($kcal kcal, P $proteinG g, C $carbsG g, '
        'G $fatG g, fibras $fiberG g, agua $waterMl ml)';
  }
}

/// Resultado do motor de calculo para um perfil fisiologico.
final class TargetsSuggestion {
  const TargetsSuggestion({
    required this.formula,
    required this.bmrKcal,
    required this.tdeeKcal,
    required this.energyAdjustmentKcal,
    required this.referenceWeightKg,
    required this.targets,
  });

  final BmrFormula formula;
  final double bmrKcal;
  final double tdeeKcal;

  /// Deficit (negativo) ou superavit (positivo) aplicado ao GET.
  final int energyAdjustmentKcal;

  /// Peso usado para `g/kg` (ajustado quando IMC > 30).
  final double referenceWeightKg;
  final MacroTargets targets;
}

/// Vigencia persistida em `nutrition_targets_history`.
///
/// Cada alteracao cria uma nova linha com `validFrom`, preservando as metas
/// usadas nos graficos de semanas passadas.
final class NutritionTargetsRecord {
  const NutritionTargetsRecord({
    required this.id,
    required this.userId,
    required this.validFrom,
    required this.targets,
    required this.source,
    required this.formula,
    required this.bmrKcal,
    required this.tdeeKcal,
    required this.goal,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final DateTime validFrom;
  final MacroTargets targets;
  final TargetsSource source;
  final BmrFormula formula;
  final int bmrKcal;
  final int tdeeKcal;
  final GoalType goal;
  final DateTime createdAt;
}
