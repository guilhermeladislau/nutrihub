/// Registro de consentimento LGPD e ciencia do aviso clinico.
final class PrivacyConsentModel {
  const PrivacyConsentModel({
    required this.id,
    required this.userId,
    required this.policyVersion,
    required this.healthDataConsent,
    required this.clinicalDisclaimerAck,
    required this.aiEphemeralProcessingConsent,
    required this.consentedAt,
    this.revokedAt,
  });

  final String id;
  final String userId;
  final String policyVersion;
  final bool healthDataConsent;
  final bool clinicalDisclaimerAck;
  final bool aiEphemeralProcessingConsent;
  final DateTime consentedAt;
  final DateTime? revokedAt;

  bool get isValid =>
      revokedAt == null && healthDataConsent && clinicalDisclaimerAck;
}
