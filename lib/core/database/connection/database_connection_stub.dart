import 'package:drift/drift.dart';

/// Fallback para plataformas não suportadas.
QueryExecutor openAppDatabaseConnection({String fileName = 'nutrihub.sqlite'}) {
  throw UnsupportedError(
    'Nenhuma implementação de banco SQLite disponível para esta plataforma.',
  );
}
