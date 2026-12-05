import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Abre a conexao SQLite persistente no diretorio de suporte da aplicacao,
/// executando em background isolate para nunca travar a thread de UI.
QueryExecutor openAppDatabaseConnection({String fileName = 'nutrihub.sqlite'}) {
  return LazyDatabase(() async {
    final supportDir = await getApplicationSupportDirectory();
    if (!await supportDir.exists()) {
      await supportDir.create(recursive: true);
    }
    final dbFile = File(p.join(supportDir.path, fileName));
    return NativeDatabase.createInBackground(dbFile);
  });
}
