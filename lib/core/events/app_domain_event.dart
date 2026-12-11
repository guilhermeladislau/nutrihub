/// Dominios funcionais suportados pelo barramento de eventos do NutriHub.
///
/// Projetado desde o Modulo 0 para ser agnostico ao dominio e permitir que
/// Nutricao, Corpo e o futuro modulo de Treino (Liftoff) compartilhem o
/// mesmo motor de gamificacao e auditoria.
enum DomainCategory {
  system('system', 'Sistema'),
  nutrition('nutrition', 'Nutrição'),
  body('body', 'Corpo'),
  workout('workout', 'Treino');

  const DomainCategory(this.key, this.labelPtBr);

  final String key;
  final String labelPtBr;
}

/// Classe base imutavel para eventos publicados no [DomainEventBus].
abstract base class AppDomainEvent {
  const AppDomainEvent({
    required this.id,
    required this.userId,
    required this.domain,
    required this.eventType,
    required this.occurredAt,
    this.aggregateId,
    this.payload = const {},
  });

  final String id;
  final String userId;
  final DomainCategory domain;
  final String eventType;
  final String? aggregateId;
  final DateTime occurredAt;
  final Map<String, Object?> payload;
}

final class SessionAuthenticatedEvent extends AppDomainEvent {
  SessionAuthenticatedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
    required String email,
    required String authProvider,
  }) : super(
         domain: DomainCategory.system,
         eventType: 'session_authenticated',
         aggregateId: userId,
         payload: {
           'email': email,
           'auth_provider': authProvider,
         },
       );
}

final class PrivacyConsentGrantedEvent extends AppDomainEvent {
  PrivacyConsentGrantedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
    required String consentId,
    required String policyVersion,
    required bool aiEphemeralConsent,
  }) : super(
         domain: DomainCategory.system,
         eventType: 'privacy_consent_granted',
         aggregateId: consentId,
         payload: {
           'policy_version': policyVersion,
           'ai_ephemeral_consent': aiEphemeralConsent,
         },
       );
}

final class DiagnosticEntrySavedEvent extends AppDomainEvent {
  DiagnosticEntrySavedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
    required String entryId,
    required String title,
    super.domain = DomainCategory.nutrition,
  }) : super(
         eventType: 'diagnostic_entry_saved',
         aggregateId: entryId,
         payload: {
           'title': title,
         },
       );
}

final class OutboxSyncedEvent extends AppDomainEvent {
  OutboxSyncedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
    required String outboxId,
    required String entityTable,
    required String entityId,
    required String mode,
  }) : super(
         domain: DomainCategory.system,
         eventType: 'outbox_synced',
         aggregateId: outboxId,
         payload: {
           'entity_table': entityTable,
           'entity_id': entityId,
           'mode': mode,
         },
       );
}

final class UserDataExportedEvent extends AppDomainEvent {
  UserDataExportedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
    required String format,
    required int recordCount,
  }) : super(
         domain: DomainCategory.system,
         eventType: 'user_data_exported',
         aggregateId: userId,
         payload: {
           'format': format,
           'record_count': recordCount,
         },
       );
}

final class AccountDeletedEvent extends AppDomainEvent {
  const AccountDeletedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
  }) : super(
         domain: DomainCategory.system,
         eventType: 'account_deleted',
         aggregateId: userId,
         payload: const {'purged': true},
       );
}

/// Perfil fisiologico criado ou atualizado (Modulo 1).
///
/// Publicado no dominio `body` para que futuros consumidores (Modulo 5 e
/// Modulo 13 de forca relativa) reajam a mudancas de peso/altura.
final class BiometricProfileUpdatedEvent extends AppDomainEvent {
  BiometricProfileUpdatedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
    required String profileId,
    required double weightKg,
    required double heightCm,
    required String activityLevel,
    required String goal,
    required bool isInitial,
  }) : super(
         domain: DomainCategory.body,
         eventType: 'biometric_profile_updated',
         aggregateId: profileId,
         payload: {
           'weight_kg': weightKg,
           'height_cm': heightCm,
           'activity_level': activityLevel,
           'goal': goal,
           'is_initial': isInitial,
         },
       );
}

/// Nova vigencia de metas nutricionais registrada (Modulo 1).
final class NutritionTargetsChangedEvent extends AppDomainEvent {
  NutritionTargetsChangedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
    required String targetsId,
    required DateTime validFrom,
    required int kcal,
    required int proteinG,
    required int carbsG,
    required int fatG,
    required String source,
  }) : super(
         domain: DomainCategory.nutrition,
         eventType: 'nutrition_targets_changed',
         aggregateId: targetsId,
         payload: {
           'valid_from': validFrom.toUtc().toIso8601String(),
           'kcal': kcal,
           'protein_g': proteinG,
           'carbs_g': carbsG,
           'fat_g': fatG,
           'source': source,
         },
       );
}

/// Itens registrados no diario (Modulo 3). Base do XP de constancia (M6).
final class MealLoggedEvent extends AppDomainEvent {
  MealLoggedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
    required String localDate,
    required String slotKey,
    required int itemCount,
    required double kcal,
    required double proteinG,
    required double fiberG,
    required String source,
  }) : super(
         domain: DomainCategory.nutrition,
         eventType: 'meal_logged',
         aggregateId: '$localDate:$slotKey',
         payload: {
           'local_date': localDate,
           'slot_key': slotKey,
           'item_count': itemCount,
           'kcal': kcal.round(),
           'protein_g': proteinG.round(),
           'fiber_g': fiberG.round(),
           'source': source,
         },
       );
}

/// Pesagem registrada (Modulo 5). Alimenta o contexto corporal e o M6.
final class WeightLoggedEvent extends AppDomainEvent {
  WeightLoggedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
    required String localDate,
    required double weightKg,
    required double trendKg,
    double? bodyFatPercent,
  }) : super(
         domain: DomainCategory.body,
         eventType: 'weight_logged',
         aggregateId: localDate,
         payload: {
           'local_date': localDate,
           'weight_kg': double.parse(weightKg.toStringAsFixed(2)),
           'trend_kg': double.parse(trendKg.toStringAsFixed(2)),
           'body_fat_percent': ?bodyFatPercent,
         },
       );
}

/// Medidas corporais registradas (Modulo 5).
final class MeasurementsLoggedEvent extends AppDomainEvent {
  MeasurementsLoggedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
    required String localDate,
    required Map<String, double> valuesCm,
  }) : super(
         domain: DomainCategory.body,
         eventType: 'measurements_logged',
         aggregateId: localDate,
         payload: {'local_date': localDate, 'values_cm': valuesCm},
       );
}

/// Foto de progresso adicionada (Modulo 5). So metadados, nunca a imagem.
final class ProgressPhotoAddedEvent extends AppDomainEvent {
  ProgressPhotoAddedEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
    required String localDate,
    required String pose,
  }) : super(
         domain: DomainCategory.body,
         eventType: 'progress_photo_added',
         aggregateId: '$localDate:$pose',
         payload: {'local_date': localDate, 'pose': pose},
       );
}
