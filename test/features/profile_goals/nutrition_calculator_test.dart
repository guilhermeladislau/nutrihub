import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';
import 'package:nutrihub/features/profile_goals/domain/goal_guardrails.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_calculator.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';
import 'package:nutrihub/features/profile_goals/domain/profile_validation.dart';

const _maleMaintain = BodyMetrics(
  sex: BiologicalSex.male,
  ageYears: 30,
  heightCm: 180,
  weightKg: 80,
  activityLevel: ActivityLevel.moderate,
  goal: GoalType.maintain,
);

const _femaleCut = BodyMetrics(
  sex: BiologicalSex.female,
  ageYears: 25,
  heightCm: 165,
  weightKg: 60,
  activityLevel: ActivityLevel.sedentary,
  goal: GoalType.cut,
);

void main() {
  group('TMB e GET', () {
    test('Mifflin-St Jeor masculino e feminino', () {
      expect(
        NutritionCalculator.bmrMifflinStJeor(
          sex: BiologicalSex.male,
          weightKg: 80,
          heightCm: 180,
          ageYears: 30,
        ),
        closeTo(1780, 0.001),
      );
      expect(
        NutritionCalculator.bmrMifflinStJeor(
          sex: BiologicalSex.female,
          weightKg: 60,
          heightCm: 165,
          ageYears: 25,
        ),
        closeTo(1345.25, 0.001),
      );
    });

    test('Katch-McArdle e usado quando ha % de gordura', () {
      const metrics = BodyMetrics(
        sex: BiologicalSex.male,
        ageYears: 30,
        heightCm: 180,
        weightKg: 80,
        bodyFatPercent: 15,
        activityLevel: ActivityLevel.moderate,
        goal: GoalType.maintain,
      );
      expect(metrics.leanMassKg, closeTo(68, 0.001));

      final suggestion = NutritionCalculator.suggest(metrics);
      expect(suggestion.formula, BmrFormula.katchMcArdle);
      expect(suggestion.bmrKcal, closeTo(370 + 21.6 * 68, 0.001));
    });

    test('GET aplica o fator de atividade', () {
      expect(
        NutritionCalculator.tdee(
          bmrKcal: 1780,
          activityLevel: ActivityLevel.moderate,
        ),
        closeTo(2759, 0.001),
      );
    });
  });

  group('Sugestao de metas', () {
    test(
      'manutencao: macros por g/kg, carboidrato completa, fibras e agua',
      () {
        final suggestion = NutritionCalculator.suggest(_maleMaintain);
        final t = suggestion.targets;

        expect(suggestion.formula, BmrFormula.mifflinStJeor);
        expect(suggestion.energyAdjustmentKcal, 0);
        expect(t.proteinG, 128); // 1,6 g/kg
        expect(t.fatG, 72); // 0,9 g/kg
        expect(t.carbsG, 400); // (2760 - 512 - 648) / 4
        expect(t.kcal, 2760);
        expect(t.fiberG, 39); // 14 g / 1000 kcal
        expect(t.waterMl, 2800); // 35 ml/kg
      },
    );

    test('emagrecimento aplica deficit moderado limitado a 20%', () {
      final suggestion = NutritionCalculator.suggest(_femaleCut);
      expect(suggestion.tdeeKcal, closeTo(1614.3, 0.01));
      // 1614,3 - 20% = 1291,4 -> arredonda para 1290 kcal.
      expect(suggestion.energyAdjustmentKcal, -320);
      expect(suggestion.targets.proteinG, 120); // 2,0 g/kg
      expect(suggestion.targets.fatG, 48); // 0,8 g/kg
      expect(suggestion.targets.kcal, closeTo(1290, 4));
    });

    test('ganho de massa aplica superavit limitado a 300 kcal', () {
      const bulk = BodyMetrics(
        sex: BiologicalSex.male,
        ageYears: 30,
        heightCm: 180,
        weightKg: 80,
        activityLevel: ActivityLevel.moderate,
        goal: GoalType.bulk,
      );
      final suggestion = NutritionCalculator.suggest(bulk);
      expect(suggestion.energyAdjustmentKcal, 270);
      expect(suggestion.targets.proteinG, 144); // 1,8 g/kg
      expect(suggestion.targets.fatG, 80); // 1,0 g/kg
    });

    test('nunca sugere abaixo do piso de seguranca', () {
      const small = BodyMetrics(
        sex: BiologicalSex.female,
        ageYears: 60,
        heightCm: 150,
        weightKg: 45,
        activityLevel: ActivityLevel.sedentary,
        goal: GoalType.cut,
      );
      final suggestion = NutritionCalculator.suggest(small);
      final floor = NutritionCalculator.kcalFloorFor(
        sex: small.sex,
        tdeeKcal: suggestion.tdeeKcal,
      );
      expect(suggestion.targets.kcal, greaterThanOrEqualTo(floor - 4));
      final notices = GoalGuardrails.evaluate(
        targets: suggestion.targets,
        metrics: small,
        suggestion: suggestion,
      );
      expect(GoalGuardrails.canSave(notices), isTrue);
    });

    test('IMC acima de 30 usa peso ajustado para g/kg', () {
      final ref = NutritionCalculator.referenceWeightKg(
        weightKg: 120,
        heightCm: 165,
      );
      final ideal = 25 * 1.65 * 1.65;
      expect(ref, closeTo(ideal + 0.4 * (120 - ideal), 0.001));
      expect(
        NutritionCalculator.referenceWeightKg(weightKg: 80, heightCm: 180),
        80,
      );
    });
  });

  group('Edicao manual (4/4/9 kcal/g)', () {
    const base = MacroTargets(
      proteinG: 128,
      carbsG: 400,
      fatG: 72,
      fiberG: 39,
      waterMl: 2800,
    );

    test('editar um macro recalcula as calorias', () {
      expect(base.kcal, 2760);
      expect(base.copyWith(proteinG: 150).kcal, 150 * 4 + 400 * 4 + 72 * 9);
      expect(base.copyWith(fatG: 60).kcal, 128 * 4 + 400 * 4 + 60 * 9);
    });

    test('editar calorias ajusta os carboidratos mantendo P e G', () {
      final adjusted = base.withKcal(2000);
      expect(adjusted.proteinG, 128);
      expect(adjusted.fatG, 72);
      expect(adjusted.carbsG, 210);
      expect(adjusted.kcal, 2000);
      expect(base.withKcal(500).carbsG, 0);
    });

    test('distribuicao percentual soma 100%', () {
      final total =
          base.proteinEnergyPercent +
          base.carbsEnergyPercent +
          base.fatEnergyPercent;
      expect(total, closeTo(100, 0.001));
    });
  });

  group('Guardrails de saude', () {
    test('sugestao equilibrada nao gera avisos', () {
      final suggestion = NutritionCalculator.suggest(_maleMaintain);
      final notices = GoalGuardrails.evaluate(
        targets: suggestion.targets,
        metrics: _maleMaintain,
        suggestion: suggestion,
      );
      expect(notices, isEmpty);
    });

    test('abaixo do piso clinico bloqueia o salvamento', () {
      final suggestion = NutritionCalculator.suggest(_femaleCut);
      final notices = GoalGuardrails.evaluate(
        targets: suggestion.targets.withKcal(1000),
        metrics: _femaleCut,
        suggestion: suggestion,
      );
      expect(notices.first.code, 'kcal_below_floor');
      expect(notices.first.severity, GuardrailSeverity.blocked);
      expect(GoalGuardrails.canSave(notices), isFalse);
    });

    test('abaixo da TMB e ritmo agressivo geram alerta sem bloquear', () {
      final suggestion = NutritionCalculator.suggest(_maleMaintain);
      final notices = GoalGuardrails.evaluate(
        targets: suggestion.targets.withKcal(1700),
        metrics: _maleMaintain,
        suggestion: suggestion,
      );
      final codes = notices.map((n) => n.code).toSet();
      expect(codes, containsAll(['kcal_below_bmr', 'aggressive_loss_rate']));
      expect(GoalGuardrails.canSave(notices), isTrue);
    });

    test('proteina e gordura abaixo do minimo geram alerta', () {
      final suggestion = NutritionCalculator.suggest(_maleMaintain);
      final notices = GoalGuardrails.evaluate(
        targets: suggestion.targets.copyWith(proteinG: 50, fatG: 30),
        metrics: _maleMaintain,
        suggestion: suggestion,
      );
      final codes = notices.map((n) => n.code).toSet();
      expect(codes, containsAll(['protein_low', 'fat_low']));
    });

    test('nenhum aviso usa linguagem punitiva', () {
      final suggestion = NutritionCalculator.suggest(_femaleCut);
      final notices = GoalGuardrails.evaluate(
        targets: suggestion.targets.copyWith(proteinG: 10, fatG: 5, carbsG: 10),
        metrics: _femaleCut,
        suggestion: suggestion,
      );
      for (final notice in notices) {
        final text = '${notice.title} ${notice.message}'.toLowerCase();
        for (final word in ['erro', 'falha', 'proibido', 'culpa', 'errado']) {
          expect(text, isNot(contains(word)));
        }
      }
    });
  });

  group('Validacao do perfil', () {
    final today = DateTime(2026, 12, 11);

    test('aceita perfil adulto valido', () {
      final draft = ProfileDraft(
        birthDate: DateTime(1990, 3, 15),
        sex: BiologicalSex.male,
        heightCm: 180,
        weightKg: 80,
        activityLevel: ActivityLevel.moderate,
        goal: GoalType.maintain,
      );
      expect(draft.validate(today: today), isEmpty);
      expect(draft.toBodyMetrics(today: today)?.ageYears, 36);
    });

    test('menores de 18 anos e medidas fora da faixa sao recusados', () {
      final draft = ProfileDraft(
        birthDate: DateTime(2010, 1, 1),
        sex: BiologicalSex.female,
        heightCm: 90,
        weightKg: 400,
        bodyFatPercent: 80,
        activityLevel: ActivityLevel.light,
        goal: GoalType.cut,
      );
      final errors = draft.validate(today: today);
      expect(errors.keys, containsAll(ProfileField.values));
      expect(draft.toBodyMetrics(today: today), isNull);
    });

    test('datas brasileiras sao validadas', () {
      expect(parseBrazilianDate('15/03/1990'), DateTime(1990, 3, 15));
      expect(parseBrazilianDate('31/02/1990'), isNull);
      expect(parseBrazilianDate('1990-03-15'), isNull);
      expect(formatBrazilianDate(DateTime(1990, 3, 5)), '05/03/1990');
    });
  });
}
