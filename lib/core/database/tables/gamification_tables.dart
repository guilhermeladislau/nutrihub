import 'package:drift/drift.dart';

/// Razao imutavel de XP (Modulo 6). Cada recompensa tem uma referencia unica
/// (`event_type` + `reference_id`), entao adicionar e apagar itens nao gera
/// XP infinito.
@DataClassName('XpLedgerRow')
class XpLedger extends Table {
  @override
  String get tableName => 'xp_ledger';

  /// UUID deterministico (v5) de `user|event_type|reference_id`: dois
  /// aparelhos que concedem a mesma recompensa geram o mesmo id.
  TextColumn get id => text()();

  TextColumn get userId => text()();

  /// `nutrition` | `body` | `workout`.
  TextColumn get sourceDomain => text()();

  TextColumn get eventType => text()();

  IntColumn get xpAmount => integer()();

  TextColumn get referenceId => text()();

  /// Dia (local) a que a recompensa pertence; base do teto diario.
  TextColumn get localDate => text()();

  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId, eventType, referenceId},
  ];
}

/// Ranks do usuario na escada unificada 1-1000. No Modulo 6 so existe o
/// Rank de Constancia Nutricional; o Modulo 13 reusa a tabela para forca.
@DataClassName('UserRankRow')
class UserRanks extends Table {
  @override
  String get tableName => 'user_ranks';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  /// `nutrition_consistency` (M6); grupos musculares no M13.
  TextColumn get rankKey => text()();

  IntColumn get score => integer()();

  /// Melhor pontuacao ja alcancada: comemoracoes so acima dela.
  IntColumn get bestScore => integer()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId, rankKey},
  ];
}
