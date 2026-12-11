import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';

/// Faixas aceitas no perfil fisiologico.
///
/// O piso de 18 anos e um guardrail: as formulas de gasto energetico e os
/// deficits sugeridos sao validados para adultos; adolescentes precisam de
/// acompanhamento profissional para metas caloricas.
abstract final class ProfileLimits {
  static const int minAgeYears = 18;
  static const int maxAgeYears = 100;
  static const double minHeightCm = 120;
  static const double maxHeightCm = 230;
  static const double minWeightKg = 30;
  static const double maxWeightKg = 300;
  static const double minBodyFatPercent = 3;
  static const double maxBodyFatPercent = 60;
}

/// Campos do formulario de perfil validados individualmente.
enum ProfileField { birthDate, heightCm, weightKg, bodyFatPercent }

/// Rascunho editavel do perfil (valores possivelmente invalidos).
final class ProfileDraft {
  const ProfileDraft({
    this.birthDate,
    this.sex,
    this.heightCm,
    this.weightKg,
    this.bodyFatPercent,
    this.activityLevel,
    this.goal,
  });

  factory ProfileDraft.fromProfile(BiometricProfile profile) {
    return ProfileDraft(
      birthDate: profile.birthDate,
      sex: profile.sex,
      heightCm: profile.heightCm,
      weightKg: profile.weightKg,
      bodyFatPercent: profile.bodyFatPercent,
      activityLevel: profile.activityLevel,
      goal: profile.goal,
    );
  }

  final DateTime? birthDate;
  final BiologicalSex? sex;
  final double? heightCm;
  final double? weightKg;
  final double? bodyFatPercent;
  final ActivityLevel? activityLevel;
  final GoalType? goal;

  /// Erros por campo em pt-BR (vazio quando o rascunho e valido).
  Map<ProfileField, String> validate({required DateTime today}) {
    final errors = <ProfileField, String>{};

    final birth = birthDate;
    if (birth == null) {
      errors[ProfileField.birthDate] = 'Informe a data no formato DD/MM/AAAA.';
    } else {
      final age = ageInYears(birthDate: birth, on: today);
      if (birth.isAfter(today) || age > ProfileLimits.maxAgeYears) {
        errors[ProfileField.birthDate] = 'Confira a data de nascimento.';
      } else if (age < ProfileLimits.minAgeYears) {
        errors[ProfileField.birthDate] =
            'Metas calóricas para menores de 18 anos precisam de '
            'acompanhamento profissional.';
      }
    }

    final height = heightCm;
    if (height == null ||
        height < ProfileLimits.minHeightCm ||
        height > ProfileLimits.maxHeightCm) {
      errors[ProfileField.heightCm] = 'Altura entre 120 e 230 cm.';
    }

    final weight = weightKg;
    if (weight == null ||
        weight < ProfileLimits.minWeightKg ||
        weight > ProfileLimits.maxWeightKg) {
      errors[ProfileField.weightKg] = 'Peso entre 30 e 300 kg.';
    }

    final fat = bodyFatPercent;
    if (fat != null &&
        (fat < ProfileLimits.minBodyFatPercent ||
            fat > ProfileLimits.maxBodyFatPercent)) {
      errors[ProfileField.bodyFatPercent] = 'Gordura corporal entre 3% e 60%.';
    }

    return errors;
  }

  bool get hasAllRequiredChoices =>
      sex != null && activityLevel != null && goal != null;

  /// Converte em metricas de calculo quando o rascunho e valido.
  BodyMetrics? toBodyMetrics({required DateTime today}) {
    if (!hasAllRequiredChoices || validate(today: today).isNotEmpty) {
      return null;
    }
    return BodyMetrics(
      sex: sex!,
      ageYears: ageInYears(birthDate: birthDate!, on: today),
      heightCm: heightCm!,
      weightKg: weightKg!,
      bodyFatPercent: bodyFatPercent,
      activityLevel: activityLevel!,
      goal: goal!,
    );
  }
}

/// Converte `DD/MM/AAAA` em data local (sem horario), ou `null`.
DateTime? parseBrazilianDate(String raw) {
  final match = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(raw.trim());
  if (match == null) {
    return null;
  }
  final day = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final year = int.parse(match.group(3)!);
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    return null;
  }
  return date;
}

String formatBrazilianDate(DateTime date) {
  final dd = date.day.toString().padLeft(2, '0');
  final mm = date.month.toString().padLeft(2, '0');
  return '$dd/$mm/${date.year}';
}
