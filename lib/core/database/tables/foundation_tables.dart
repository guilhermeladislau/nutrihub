import 'package:drift/drift.dart';

/// Contas locais e estado de sessao persistente offline.
///
/// Quando o Supabase Auth estiver conectado, `id` espelha `auth.uid()`.
class LocalUsers extends Table {
  @override
  String get tableName => 'local_users';

  TextColumn get id => text()();

  TextColumn get email => text().unique()();

  TextColumn get displayName => text()();

  TextColumn get passwordSalt => text().nullable()();

  TextColumn get passwordHash => text().nullable()();

  TextColumn get authProvider =>
      text().withDefault(const Constant('local_offline'))();

  BoolColumn get isActiveSession =>
      boolean().withDefault(const Constant(false))();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Consentimentos explicitos LGPD e ciencia clinica por usuario.
class PrivacyConsents extends Table {
  @override
  String get tableName => 'privacy_consents';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  TextColumn get policyVersion => text()();

  BoolColumn get healthDataConsent => boolean()();

  BoolColumn get clinicalDisclaimerAck => boolean()();

  BoolColumn get aiEphemeralProcessingConsent =>
      boolean().withDefault(const Constant(false))();

  DateTimeColumn get consentedAt => dateTime()();

  DateTimeColumn get revokedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Fila de sincronizacao offline-first seguindo o Outbox Pattern.
class SyncOutboxEntries extends Table {
  @override
  String get tableName => 'sync_outbox';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  TextColumn get entityTable => text()();

  TextColumn get entityId => text()();

  /// Operacao remota: `'upsert'` ou `'delete'`.
  TextColumn get operation => text()();

  TextColumn get payloadJson => text()();

  /// Status: `'pending'` | `'processing'` | `'synced'` | `'failed'`.
  TextColumn get status => text().withDefault(const Constant('pending'))();

  IntColumn get retryCount => integer().withDefault(const Constant(0))();

  TextColumn get lastError => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Registro local auditavel dos eventos disparados no DomainEventBus.
class DomainEventRecords extends Table {
  @override
  String get tableName => 'domain_event_log';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  /// Dominio: `'system'` | `'nutrition'` | `'body'` | `'workout'`.
  TextColumn get domain => text()();

  TextColumn get eventType => text()();

  TextColumn get aggregateId => text().nullable()();

  TextColumn get payloadJson => text()();

  DateTimeColumn get occurredAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Entradas de diagnostico do Modulo 0 para validar escrita offline,
/// fila outbox e busca FTS5 sem acentos antes dos modulos de catalogo/diario.
class DiagnosticEntries extends Table {
  @override
  String get tableName => 'diagnostic_entries';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  TextColumn get title => text()();

  TextColumn get notes => text()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
