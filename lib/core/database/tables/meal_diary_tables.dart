import 'package:drift/drift.dart';

/// Refeicoes do dia configuraveis por usuario (Modulo 3).
@DataClassName('MealSlotRow')
class MealSlots extends Table {
  @override
  String get tableName => 'meal_slots';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  /// `breakfast` | `lunch` | `afternoon_snack` | `dinner` | `supper` |
  /// `custom_*`.
  TextColumn get slotKey => text()();

  TextColumn get name => text()();

  IntColumn get sortOrder => integer()();

  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();

  /// Horario tipico `HH:MM` (sugere a refeicao pelo relogio).
  TextColumn get defaultTime => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Item registrado no diario com snapshot nutricional do momento do registro
/// (mudancas futuras no catalogo nao reescrevem o historico).
@DataClassName('MealEntryRow')
class MealEntries extends Table {
  @override
  String get tableName => 'meal_entries';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  /// Dia local `YYYY-MM-DD` em que a refeicao conta.
  TextColumn get localDate => text()();

  TextColumn get slotId => text()();

  TextColumn get foodId => text()();

  TextColumn get foodName => text()();

  TextColumn get foodSource => text()();

  TextColumn get portionUnitKey => text()();

  TextColumn get portionLabel => text()();

  RealColumn get portionGrams => real()();

  RealColumn get quantity => real()();

  RealColumn get grams => real()();

  RealColumn get kcal => real()();

  RealColumn get proteinG => real()();

  RealColumn get carbsG => real()();

  RealColumn get fatG => real()();

  RealColumn get fiberG => real()();

  RealColumn get sodiumMg => real().nullable()();

  /// `search` | `recent` | `favorite` | `combo` | `copy` | `barcode` | `voice`.
  TextColumn get entrySource => text()();

  /// Quantidade estimada (ex.: voz sem quantidade explicita, Modulo 4).
  BoolColumn get isEstimated => boolean().withDefault(const Constant(false))();

  DateTimeColumn get loggedAt => dateTime()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Alimento favorito com a porcao preferida.
@DataClassName('FavoriteFoodRow')
class FavoriteFoods extends Table {
  @override
  String get tableName => 'favorite_foods';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  TextColumn get foodId => text()();

  /// Snapshot do item (porcao + nutrientes) em JSON.
  TextColumn get itemJson => text()();

  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId, foodId},
  ];
}

/// Combo/refeicao favorita (varios itens adicionados em 1 toque).
@DataClassName('FavoriteMealRow')
class FavoriteMeals extends Table {
  @override
  String get tableName => 'favorite_meals';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  TextColumn get name => text()();

  /// Lista JSON de snapshots de itens.
  TextColumn get itemsJson => text()();

  TextColumn get defaultSlotKey => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
