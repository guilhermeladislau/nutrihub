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
