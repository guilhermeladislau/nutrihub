import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_calculator.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';

/// Intensidade de um aviso educativo de meta.
///
/// Nenhum nivel usa vermelho ou linguagem punitiva: `blocked` apenas impede
/// salvar metas abaixo do piso de seguranca e explica o motivo.
enum GuardrailSeverity { info, caution, blocked }

/// Aviso educativo gerado pelos guardrails de saude.
final class GuardrailNotice {
  const GuardrailNotice({
    required this.code,
    required this.severity,
    required this.title,
    required this.message,
  });

  final String code;
  final GuardrailSeverity severity;
  final String title;
  final String message;

  bool get blocksSaving => severity == GuardrailSeverity.blocked;
}

/// Guardrails clinicos e de saude mental aplicados a qualquer meta (sugerida
/// ou personalizada) antes de salva-la.
abstract final class GoalGuardrails {
  /// Perda semanal acima desta fracao do peso corporal e considerada agressiva.
  static const double aggressiveWeeklyLossFraction = 0.01;
  static const double minProteinPerKg = 0.8;
  static const double highProteinPerKg = 3.0;
  static const double minFatPerKg = 0.5;
  static const int lowCarbGrams = 50;
  static const double highSurplusFraction = 0.20;

  static List<GuardrailNotice> evaluate({
    required MacroTargets targets,
    required BodyMetrics metrics,
    required TargetsSuggestion suggestion,
  }) {
    final notices = <GuardrailNotice>[];
    final kcal = targets.kcal;
    final tdee = suggestion.tdeeKcal;
    final bmr = suggestion.bmrKcal;
    final refWeight = suggestion.referenceWeightKg;
    final floor = NutritionCalculator.kcalFloorFor(
      sex: metrics.sex,
      tdeeKcal: tdee,
    );

    if (kcal < floor) {
      notices.add(
        GuardrailNotice(
          code: 'kcal_below_floor',
          severity: GuardrailSeverity.blocked,
          title: 'Abaixo do piso de segurança',
          message:
              'Metas abaixo de ${_fmtInt(floor)} kcal/dia não são salvas pelo '
              'NutriHub. Restrições assim pedem acompanhamento de um '
              'nutricionista ou médico.',
        ),
      );
    } else if (kcal < bmr.round()) {
      notices.add(
        GuardrailNotice(
          code: 'kcal_below_bmr',
          severity: GuardrailSeverity.caution,
          title: 'Abaixo do seu metabolismo basal',
          message:
              'Sua TMB estimada é ${_fmtInt(bmr.round())} kcal. Ficar abaixo '
              'dela por muito tempo tende a aumentar fome e cansaço.',
        ),
      );
    }

    final weeklyChange = NutritionCalculator.weeklyWeightChangeKg(
      kcal: kcal,
      tdeeKcal: tdee,
    );
    final aggressiveLimitKg = metrics.weightKg * aggressiveWeeklyLossFraction;
    if (kcal >= floor && -weeklyChange > aggressiveLimitKg) {
      notices.add(
        GuardrailNotice(
          code: 'aggressive_loss_rate',
          severity: GuardrailSeverity.caution,
          title: 'Ritmo de perda acelerado',
          message:
              'Estimativa de ${_fmtDecimal(-weeklyChange)} kg por semana, acima '
              'de 1% do seu peso. Um ritmo mais gradual preserva massa magra e '
              'é mais fácil de manter.',
        ),
      );
    }

    if (kcal - tdee > tdee * highSurplusFraction) {
      notices.add(
        GuardrailNotice(
          code: 'high_surplus',
          severity: GuardrailSeverity.info,
          title: 'Superávit amplo',
          message:
              'A meta está mais de 20% acima do seu gasto estimado. Superávits '
              'menores costumam gerar ganho de massa com menos gordura.',
        ),
      );
    }

    if (metrics.goal == GoalType.cut && kcal > tdee.round()) {
      notices.add(
        const GuardrailNotice(
          code: 'goal_mismatch_cut',
          severity: GuardrailSeverity.info,
          title: 'Meta acima do gasto estimado',
          message:
              'Seu objetivo é emagrecer, mas a meta supera o gasto diário '
              'estimado. Tudo bem se for intencional.',
        ),
      );
    } else if (metrics.goal == GoalType.bulk && kcal < tdee.round()) {
      notices.add(
        const GuardrailNotice(
          code: 'goal_mismatch_bulk',
          severity: GuardrailSeverity.info,
          title: 'Meta abaixo do gasto estimado',
          message:
              'Seu objetivo é ganhar massa, mas a meta fica abaixo do gasto '
              'diário estimado. Tudo bem se for intencional.',
        ),
      );
    }

    final proteinPerKg = targets.proteinG / refWeight;
    if (proteinPerKg < minProteinPerKg) {
      notices.add(
        GuardrailNotice(
          code: 'protein_low',
          severity: GuardrailSeverity.caution,
          title: 'Proteína abaixo do mínimo',
          message:
              '${_fmtDecimal(proteinPerKg)} g/kg está abaixo de 0,8 g/kg, a '
              'referência mínima diária para adultos.',
        ),
      );
    } else if (proteinPerKg > highProteinPerKg) {
      notices.add(
        GuardrailNotice(
          code: 'protein_high',
          severity: GuardrailSeverity.info,
          title: 'Proteína muito alta',
          message:
              '${_fmtDecimal(proteinPerKg)} g/kg supera 3 g/kg, faixa sem '
              'benefício adicional comprovado para a maioria das pessoas.',
        ),
      );
    }

    final fatPerKg = targets.fatG / refWeight;
    if (fatPerKg < minFatPerKg) {
      notices.add(
        GuardrailNotice(
          code: 'fat_low',
          severity: GuardrailSeverity.caution,
          title: 'Gordura muito baixa',
          message:
              '${_fmtDecimal(fatPerKg)} g/kg está abaixo de 0,5 g/kg. Gorduras '
              'são essenciais para hormônios e absorção de vitaminas.',
        ),
      );
    }

    if (targets.carbsG < lowCarbGrams) {
      notices.add(
        const GuardrailNotice(
          code: 'carbs_low',
          severity: GuardrailSeverity.info,
          title: 'Carboidrato muito baixo',
          message:
              'Menos de 50 g/dia caracteriza uma dieta cetogênica. Se for sua '
              'escolha, vale acompanhar com um profissional.',
        ),
      );
    }

    notices.sort((a, b) => b.severity.index.compareTo(a.severity.index));
    return notices;
  }

  static bool canSave(List<GuardrailNotice> notices) {
    return notices.every((notice) => !notice.blocksSaving);
  }

  static String _fmtInt(int value) => formatThousandsPtBr(value);

  static String _fmtDecimal(double value) => formatDecimalPtBr(value);
}
