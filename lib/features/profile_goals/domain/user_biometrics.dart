import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';

/// Contexto corporal atual exposto a outros modulos.
///
/// Ponte para o futuro modulo de treino (Liftoff): o calculo de forca relativa
/// (DOTS/Alometrico) do Modulo 13 consome `sex`, `currentWeightKg` e
/// `heightCm` daqui, sem depender da UI de perfil.
final class UserBiometrics {
  const UserBiometrics({
    required this.userId,
    required this.sex,
    required this.currentWeightKg,
    required this.heightCm,
    required this.ageYears,
    this.bodyFatPercent,
  });

  factory UserBiometrics.fromProfile(
    BiometricProfile profile, {
    required DateTime on,
  }) {
    return UserBiometrics(
      userId: profile.userId,
      sex: profile.sex,
      currentWeightKg: profile.weightKg,
      heightCm: profile.heightCm,
      ageYears: profile.ageOn(on),
      bodyFatPercent: profile.bodyFatPercent,
    );
  }

  final String userId;
  final BiologicalSex sex;
  final double currentWeightKg;
  final double heightCm;
  final int ageYears;
  final double? bodyFatPercent;

  double? get leanMassKg {
    final fat = bodyFatPercent;
    return fat == null ? null : currentWeightKg * (1 - fat / 100);
  }
}
