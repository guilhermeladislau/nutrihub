import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../helpers/food_catalog_helpers.dart';
import '../../helpers/schema_downgrade.dart';

void main() {
  test(
    'migracao v2 -> atual cria o catalogo com FTS5 e preserva o Modulo 1',
    () async {
      final dir = Directory.systemTemp.createTempSync('nutrihub_migration_v3_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File(p.join(dir.path, 'nutrihub.sqlite'));

      final current = AppDatabase.forTesting(NativeDatabase(file));
      await current.saveDiagnosticEntryOffline(
        userId: 'user-1',
        title: 'Registro v2',
        notes: 'antes do catalogo',
      );
      await current.close();

      final raw = sqlite3.open(file.path);
      dropModule6Tables(raw);
      dropModule5Tables(raw);
      dropModule4Tables(raw);
      dropModule3Tables(raw);
      dropModule2Tables(raw);
      raw.execute('PRAGMA user_version = 2;');
      raw.close();

      final upgraded = AppDatabase.forTesting(NativeDatabase(file));
      addTearDown(upgraded.close);

      final version = await upgraded
          .customSelect('PRAGMA user_version;')
          .getSingle();
      expect(version.data.values.first, upgraded.schemaVersion);
      expect(
        (await upgraded.listDiagnosticEntries('user-1')).single.title,
        'Registro v2',
      );

      await diskCatalogSeeder(upgraded).ensureSeeded();
      final hits = await FoodCatalogRepository(db: upgraded)
          .search('pao de queijo');
      expect(hits.first.food.displayName, 'Pão de queijo assado');
    },
  );
}
