import 'package:drift/drift.dart';

/// Catalogo de alimentos (Modulo 2): TACO, preparacoes NutriHub, referencias
/// USDA, produtos de marca (Open Food Facts) e futuros alimentos do usuario.
///
/// Nutrientes sempre por `100 g` (ou `100 ml` em liquidos, assumindo 1 g/ml).
@DataClassName('FoodRow')
class Foods extends Table {
  @override
  String get tableName => 'foods';

  TextColumn get id => text()();

  /// `null` para o catalogo global; preenchido em alimentos personalizados.
  TextColumn get userId => text().nullable()();

  /// `'taco'` | `'nutrihub'` | `'usda'` | `'off'` | `'custom'`.
  TextColumn get source => text()();

  TextColumn get barcode => text().nullable()();

  TextColumn get brand => text().nullable()();

  /// Nome tecnico da fonte (ex.: `Frango, peito, sem pele, grelhado`).
  TextColumn get name => text()();

  /// Nome amigavel de busca (ex.: `Peito de frango grelhado`).
  TextColumn get displayName => text()();

  TextColumn get category => text()();

  RealColumn get kcal => real()();

  RealColumn get proteinG => real()();

  RealColumn get carbsG => real()();

  RealColumn get fatG => real()();

  RealColumn get fiberG => real()();

  RealColumn get sodiumMg => real().nullable()();

  /// JSON com micronutrientes (`calcium_mg`, `iron_mg`, `vitamin_c_mg`...).
  TextColumn get micronutrientsJson =>
      text().withDefault(const Constant('{}'))();

  /// Sinonimos e regionalismos indexados no FTS5 (`aipim macaxeira`).
  TextColumn get keywords => text().withDefault(const Constant(''))();

  BoolColumn get isLiquid => boolean().withDefault(const Constant(false))();

  /// Prior de ranking da busca: 3 basicos, 2 comuns, 0 resto, -1 cru com
  /// versao preparada disponivel.
  IntColumn get popularity => integer().withDefault(const Constant(0))();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Medidas caseiras de cada alimento (`colher de sopa` -> 25 g).
@DataClassName('FoodPortionRow')
class FoodPortions extends Table {
  @override
  String get tableName => 'food_portions';

  /// `<food_id>:<unit_key>`.
  TextColumn get id => text()();

  TextColumn get foodId =>
      text().references(Foods, #id, onDelete: KeyAction.cascade)();

  TextColumn get unitKey => text()();

  TextColumn get label => text()();

  RealColumn get grams => real()();

  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Frequencia de uso pessoal por alimento (ranking da busca).
@DataClassName('FoodUsageRow')
class FoodUsageStats extends Table {
  @override
  String get tableName => 'food_usage';

  TextColumn get userId => text()();

  TextColumn get foodId => text()();

  IntColumn get usageCount => integer().withDefault(const Constant(0))();

  DateTimeColumn get lastUsedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {userId, foodId};
}

/// Chave-valor de metadados locais (ex.: versao do catalogo importado).
@DataClassName('AppMetadataRow')
class AppMetadataEntries extends Table {
  @override
  String get tableName => 'app_metadata';

  TextColumn get key => text()();

  TextColumn get value => text()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
