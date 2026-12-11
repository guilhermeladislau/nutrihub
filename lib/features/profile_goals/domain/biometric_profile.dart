/// Sexo biologico usado exclusivamente nas formulas de gasto energetico.
enum BiologicalSex {
  male('male', 'Masculino'),
  female('female', 'Feminino');

  const BiologicalSex(this.key, this.labelPtBr);

  final String key;
  final String labelPtBr;

  static BiologicalSex fromKey(String key) {
    return values.firstWhere(
      (value) => value.key == key,
      orElse: () => BiologicalSex.female,
    );
  }
}

/// Nivel de atividade fisica com o fator multiplicador classico do GET.
enum ActivityLevel {
  sedentary(
    'sedentary',
    'Sedentário',
    'Pouco ou nenhum exercício, trabalho sentado.',
    1.2,
  ),
  light(
    'light',
    'Levemente ativo',
    'Exercício leve 1 a 3 dias por semana.',
    1.375,
  ),
  moderate(
    'moderate',
    'Moderadamente ativo',
    'Exercício moderado 3 a 5 dias por semana.',
    1.55,
  ),
  active(
    'active',
    'Muito ativo',
    'Treino intenso 6 a 7 dias por semana.',
    1.725,
  ),
  veryActive(
    'very_active',
    'Extremamente ativo',
    'Treino diário pesado ou trabalho físico.',
    1.9,
  );

  const ActivityLevel(
    this.key,
    this.labelPtBr,
    this.descriptionPtBr,
    this.multiplier,
  );

  final String key;
  final String labelPtBr;
  final String descriptionPtBr;
  final double multiplier;

  static ActivityLevel fromKey(String key) {
    return values.firstWhere(
      (value) => value.key == key,
      orElse: () => ActivityLevel.light,
    );
  }
}

/// Objetivo nutricional atual do usuario.
enum GoalType {
  cut('cut', 'Emagrecer', 'Déficit moderado'),
  maintain('maintain', 'Manter', 'Equilíbrio'),
  bulk('bulk', 'Ganhar massa', 'Superávit moderado');

  const GoalType(this.key, this.labelPtBr, this.shortHintPtBr);

  final String key;
  final String labelPtBr;
  final String shortHintPtBr;

  static GoalType fromKey(String key) {
    return values.firstWhere(
      (value) => value.key == key,
      orElse: () => GoalType.maintain,
    );
  }
}

/// Perfil fisiologico persistido do usuario (Modulo 1).
///
/// `weightKg` representa o peso atual; o Modulo 5 passara a atualiza-lo a
/// cada nova pesagem registrada.
final class BiometricProfile {
  const BiometricProfile({
    required this.id,
    required this.userId,
    required this.birthDate,
    required this.sex,
    required this.heightCm,
    required this.weightKg,
    required this.activityLevel,
    required this.goal,
    required this.createdAt,
    required this.updatedAt,
    this.bodyFatPercent,
  });

  final String id;
  final String userId;
  final DateTime birthDate;
  final BiologicalSex sex;
  final double heightCm;
  final double weightKg;
  final double? bodyFatPercent;
  final ActivityLevel activityLevel;
  final GoalType goal;
  final DateTime createdAt;
  final DateTime updatedAt;

  int ageOn(DateTime date) => ageInYears(birthDate: birthDate, on: date);

  BodyMetrics toBodyMetrics({required DateTime on}) {
    return BodyMetrics(
      sex: sex,
      ageYears: ageOn(on),
      heightCm: heightCm,
      weightKg: weightKg,
      bodyFatPercent: bodyFatPercent,
      activityLevel: activityLevel,
      goal: goal,
    );
  }
}

/// Entradas puras do motor de calculo (sem identidade de persistencia).
final class BodyMetrics {
  const BodyMetrics({
    required this.sex,
    required this.ageYears,
    required this.heightCm,
    required this.weightKg,
    required this.activityLevel,
    required this.goal,
    this.bodyFatPercent,
  });

  final BiologicalSex sex;
  final int ageYears;
  final double heightCm;
  final double weightKg;
  final double? bodyFatPercent;
  final ActivityLevel activityLevel;
  final GoalType goal;

  /// Massa magra em kg quando o `% de gordura` foi informado.
  double? get leanMassKg {
    final fat = bodyFatPercent;
    if (fat == null) {
      return null;
    }
    return weightKg * (1 - fat / 100);
  }
}

/// Idade completa em anos na data [on].
int ageInYears({required DateTime birthDate, required DateTime on}) {
  var age = on.year - birthDate.year;
  final hadBirthdayThisYear =
      on.month > birthDate.month ||
      (on.month == birthDate.month && on.day >= birthDate.day);
  if (!hadBirthdayThisYear) {
    age--;
  }
  return age;
}
