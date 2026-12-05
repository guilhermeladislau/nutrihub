import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:sqlite3/wasm.dart';

/// Abre a conexao SQLite WASM no navegador usando IndexedDB (com fallback em memoria).
QueryExecutor openAppDatabaseConnection({String fileName = 'nutrihub.sqlite'}) {
  return LazyDatabase(() async {
    final sqlite3 = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
    try {
      final fileSystem = await IndexedDbFileSystem.open(dbName: 'nutrihub_db');
      sqlite3.registerVirtualFileSystem(fileSystem, makeDefault: true);
      return WasmDatabase(
        sqlite3: sqlite3,
        path: '/$fileName',
        fileSystem: fileSystem,
      );
    } catch (_) {
      sqlite3.registerVirtualFileSystem(
        InMemoryFileSystem(),
        makeDefault: true,
      );
      return WasmDatabase.inMemory(sqlite3);
    }
  });
}
