import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../helpers/schema_downgrade.dart';

void main() {
  test(
    'migracao v1 -> atual cria tabelas do Modulo 1 preservando dados antigos',
    () async {
      final dir = Directory.systemTemp.createTempSync('nutrihub_migration_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File(p.join(dir.path, 'nutrihub.sqlite'));

      // 1. Cria o banco atual e grava um registro do Modulo 0.
      final current = AppDatabase.forTesting(NativeDatabase(file));
      await current.saveDiagnosticEntryOffline(
        userId: 'user-1',
        title: 'Pão de queijo',
        notes: 'registro antigo',
      );
      await current.close();

      // 2. Rebaixa o arquivo para o formato exato da v1 (sem tabelas do M1
      // e do M2).
      final raw = sqlite3.open(file.path);
      dropModule6Tables(raw);
      dropModule5Tables(raw);
      dropModule4Tables(raw);
      dropModule3Tables(raw);
      dropModule2Tables(raw);
      raw.execute('DROP TABLE nutrition_targets_history;');
      raw.execute('DROP TABLE user_profiles;');
      raw.execute('PRAGMA user_version = 1;');
      raw.close();

      // 3. Reabre com o schema v2: onUpgrade deve recriar as tabelas.
      final upgraded = AppDatabase.forTesting(NativeDatabase(file));
      addTearDown(upgraded.close);

      expect(await upgraded.select(upgraded.userProfiles).get(), isEmpty);
      expect(
        await upgraded.select(upgraded.nutritionTargetsHistory).get(),
        isEmpty,
      );
      final entries = await upgraded.listDiagnosticEntries('user-1');
      expect(entries.single.title, 'Pão de queijo');

      final version = await upgraded
          .customSelect('PRAGMA user_version;')
          .getSingle();
      expect(version.data.values.first, upgraded.schemaVersion);

      final index = await upgraded
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' "
            "AND name = 'idx_nutrition_targets_user_valid';",
          )
          .get();
      expect(index, hasLength(1));
    },
  );
}
