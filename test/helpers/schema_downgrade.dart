import 'package:sqlite3/sqlite3.dart';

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
