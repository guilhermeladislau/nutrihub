import 'package:sqlite3/sqlite3.dart';

/// Remove a razao de XP e os ranks do Modulo 6 (schema v7).
void dropModule6Tables(Database raw) {
  raw.execute('DROP TABLE IF EXISTS xp_ledger;');
  raw.execute('DROP TABLE IF EXISTS user_ranks;');
}

/// Remove peso, medidas e fotos do Modulo 5 (schema v6).
void dropModule5Tables(Database raw) {
  raw.execute('DROP TABLE IF EXISTS weight_entries;');
  raw.execute('DROP TABLE IF EXISTS body_measurements;');
  raw.execute('DROP TABLE IF EXISTS progress_photos;');
}

/// Remove a memoria de voz do Modulo 4 (schema v5).
void dropModule4Tables(Database raw) {
  raw.execute('DROP TABLE IF EXISTS voice_food_aliases;');
}

/// Remove as estruturas do Modulo 3 (diario alimentar) para simular um
/// arquivo SQLite criado antes do schema v4.
void dropModule3Tables(Database raw) {
  raw.execute('DROP TABLE IF EXISTS meal_entries;');
  raw.execute('DROP TABLE IF EXISTS meal_slots;');
  raw.execute('DROP TABLE IF EXISTS favorite_foods;');
  raw.execute('DROP TABLE IF EXISTS favorite_meals;');
}

/// Remove as estruturas do Modulo 2 (catalogo de alimentos) para simular um
/// arquivo SQLite criado antes do schema v3.
void dropModule2Tables(Database raw) {
  raw.execute('DROP TABLE IF EXISTS foods_fts;');
  raw.execute('DROP TABLE IF EXISTS food_portions;');
  raw.execute('DROP TABLE IF EXISTS food_usage;');
  raw.execute('DROP TABLE IF EXISTS app_metadata;');
  // Triggers de `foods` caem junto com a tabela.
  raw.execute('DROP TABLE IF EXISTS foods;');
}
