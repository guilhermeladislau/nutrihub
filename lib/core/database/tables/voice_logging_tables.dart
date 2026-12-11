import 'package:drift/drift.dart';

/// Memoria pessoal do registro por voz (Modulo 4): o que o usuario chama de
/// "frango" e qual alimento ele confirmou para esse termo.
@DataClassName('VoiceFoodAliasRow')
class VoiceFoodAliases extends Table {
  @override
  String get tableName => 'voice_food_aliases';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  /// Termo falado normalizado (`SearchText.fold`), ex.: `frango`.
  TextColumn get aliasKey => text()();

  TextColumn get foodId => text()();

  /// Ultima medida confirmada para o termo (ex.: `concha`).
  TextColumn get portionUnitKey => text().nullable()();

  IntColumn get confirmCount => integer().withDefault(const Constant(1))();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId, aliasKey},
  ];
}
