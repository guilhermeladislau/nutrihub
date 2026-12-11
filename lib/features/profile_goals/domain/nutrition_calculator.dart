import 'dart:math' as math;

import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';

/// Motor puro de calculo nutricional do Modulo 1 (sem I/O).
///
/// - TMB: Mifflin-St Jeor (padrao) ou Katch-McArdle (quando ha `% de gordura`).
/// - GET/TDEE: TMB x fator de atividade.
/// - Objetivo: deficit/superavit moderado e limitado.
/// - Macros por `g/kg`: proteina e gordura fixas, carboidratos completam.
/// - Fibras `14 g / 1000 kcal`; agua `35 ml/kg`.
abstract final class NutritionCalculator {
  /// Deficit maximo sugerido no objetivo `cut` (fracao do GET e teto absoluto).
  static const double cutDeficitFraction = 0.20;
  static const int cutDeficitCapKcal = 500;

  /// Superavit maximo sugerido no objetivo `bulk`.
  static const double bulkSurplusFraction = 0.10;
  static const int bulkSurplusCapKcal = 300;

  static const double fiberGramsPer1000Kcal = 14;
  static const double waterMlPerKg = 35;

  /// Pisos caloricos de seguranca amplamente usados em orientacao clinica.
  static const int femaleKcalFloor = 1200;
  static const int maleKcalFloor = 1500;

  /// Proteina e gordura sugeridas por objetivo (`g/kg` de peso de referencia).
  static double proteinPerKgFor(GoalType goal) {
    return switch (goal) {
      GoalType.cut => 2.0,
      GoalType.maintain => 1.6,
      GoalType.bulk => 1.8,
    };
  }

  static double fatPerKgFor(GoalType goal) {
    return switch (goal) {
      GoalType.cut => 0.8,
      GoalType.maintain => 0.9,
      GoalType.bulk => 1.0,
    };
  }

  /// TMB por Mifflin-St Jeor: `10P + 6,25A - 5I + s` (s = +5 / -161).
  static double bmrMifflinStJeor({
    required BiologicalSex sex,
    required double weightKg,
    required double heightCm,
    required int ageYears,
  }) {
    final base = 10 * weightKg + 6.25 * heightCm - 5 * ageYears;
    return sex == BiologicalSex.male ? base + 5 : base - 161;
  }

  /// TMB por Katch-McArdle: `370 + 21,6 x massa magra (kg)`.
  static double bmrKatchMcArdle({required double leanMassKg}) {
    return 370 + 21.6 * leanMassKg;
  }

  static double tdee({
    required double bmrKcal,
    required ActivityLevel activityLevel,
  }) {
    return bmrKcal * activityLevel.multiplier;
  }

  /// Piso calorico absoluto: nunca bloqueia comer o proprio gasto estimado.
  static int kcalFloorFor({
    required BiologicalSex sex,
    required double tdeeKcal,
  }) {
    final sexFloor = sex == BiologicalSex.male
        ? maleKcalFloor
        : femaleKcalFloor;
    return math.min(sexFloor, tdeeKcal.round());
  }

  static double bmi({required double weightKg, required double heightCm}) {
    final heightM = heightCm / 100;
    return weightKg / (heightM * heightM);
  }

  /// Peso de referencia para `g/kg`.
  ///
  /// Com IMC acima de 30 usa o peso ajustado classico
  /// (`peso ideal (IMC 25) + 0,4 x excedente`), evitando metas de proteina e
  /// gordura que sozinhas ultrapassam a energia total.
  static double referenceWeightKg({
    required double weightKg,
    required double heightCm,
  }) {
    if (bmi(weightKg: weightKg, heightCm: heightCm) <= 30) {
      return weightKg;
    }
    final heightM = heightCm / 100;
    final idealWeight = 25 * heightM * heightM;
    return idealWeight + 0.4 * (weightKg - idealWeight);
  }

  static int fiberTargetFor(int kcal) {
    return (kcal / 1000 * fiberGramsPer1000Kcal).round();
  }

  static int waterTargetFor(double referenceWeightKg) {
    final rawMl = referenceWeightKg * waterMlPerKg;
    return (rawMl / 50).round() * 50;
  }

  /// Calcula a sugestao completa de metas para [metrics].
  static TargetsSuggestion suggest(BodyMetrics metrics) {
    final leanMass = metrics.leanMassKg;
    final formula = leanMass != null
        ? BmrFormula.katchMcArdle
        : BmrFormula.mifflinStJeor;
    final bmr = leanMass != null
        ? bmrKatchMcArdle(leanMassKg: leanMass)
        : bmrMifflinStJeor(
            sex: metrics.sex,
            weightKg: metrics.weightKg,
            heightCm: metrics.heightCm,
            ageYears: metrics.ageYears,
          );
    final tdeeKcal = tdee(bmrKcal: bmr, activityLevel: metrics.activityLevel);
    final floor = kcalFloorFor(sex: metrics.sex, tdeeKcal: tdeeKcal);

    final rawAdjustment = switch (metrics.goal) {
      GoalType.cut => -math.min(
        tdeeKcal * cutDeficitFraction,
        cutDeficitCapKcal.toDouble(),
      ),
      GoalType.maintain => 0.0,
      GoalType.bulk => math.min(
        tdeeKcal * bulkSurplusFraction,
        bulkSurplusCapKcal.toDouble(),
      ),
    };

    var targetKcal = _roundTo(tdeeKcal + rawAdjustment, 10);
    if (targetKcal < floor) {
      targetKcal = floor;
    }

    final refWeight = referenceWeightKg(
      weightKg: metrics.weightKg,
      heightCm: metrics.heightCm,
    );

    var proteinG = (refWeight * proteinPerKgFor(metrics.goal)).round();
    var fatG = (refWeight * fatPerKgFor(metrics.goal)).round();

    // Se proteina + gordura nao cabem na energia, reduz gordura ate 0,6 g/kg
    // e proteina ate 1,4 g/kg antes de zerar carboidratos.
    int remainingFor(int p, int f) =>
        targetKcal -
        p * MacroTargets.kcalPerGramProtein -
        f * MacroTargets.kcalPerGramFat;

    if (remainingFor(proteinG, fatG) < 0) {
      fatG = math.max((refWeight * 0.6).round(), 0);
    }
    if (remainingFor(proteinG, fatG) < 0) {
      proteinG = math.max((refWeight * 1.4).round(), 0);
    }

    final remaining = remainingFor(proteinG, fatG);
    final carbsG = remaining <= 0
        ? 0
        : (remaining / MacroTargets.kcalPerGramCarbs).round();

    final macroKcal = MacroTargets.kcalFromMacros(
      proteinG: proteinG,
      carbsG: carbsG,
      fatG: fatG,
    );

    final targets = MacroTargets(
      proteinG: proteinG,
      carbsG: carbsG,
      fatG: fatG,
      fiberG: fiberTargetFor(macroKcal),
      waterMl: waterTargetFor(refWeight),
    );

    return TargetsSuggestion(
      formula: formula,
      bmrKcal: bmr,
      tdeeKcal: tdeeKcal,
      energyAdjustmentKcal: targetKcal - _roundTo(tdeeKcal, 10),
      referenceWeightKg: refWeight,
      targets: targets,
    );
  }

  /// Ritmo semanal estimado de variacao de peso (kg/semana) para [kcal]
  /// considerando `7.700 kcal ≈ 1 kg` de tecido.
  static double weeklyWeightChangeKg({
    required int kcal,
    required double tdeeKcal,
  }) {
    return (kcal - tdeeKcal) * 7 / 7700;
  }

  static int _roundTo(double value, int step) {
    return (value / step).round() * step;
  }
}
