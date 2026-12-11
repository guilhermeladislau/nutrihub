import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/features/voice_logging/data/voice_memory_repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../helpers/schema_downgrade.dart';

void main() {
  test(
    'migracao v4 -> v5 cria a memoria de voz preservando o diario',
    () async {
      final dir = Directory.systemTemp.createTempSync('nutrihub_migration_v5_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File(p.join(dir.path, 'nutrihub.sqlite'));

      final current = AppDatabase.forTesting(NativeDatabase(file));
      await current.customStatement(
        'INSERT INTO meal_slots (id, user_id, slot_key, name, sort_order, '
        "is_enabled, created_at, updated_at) VALUES ('s1', 'user-1', 'lunch', "
        "'Almoço', 1, 1, 0, 0)",
      );
      await current.close();

      final raw = sqlite3.open(file.path);
      dropModule6Tables(raw);
      dropModule5Tables(raw);
      dropModule4Tables(raw);
      raw.execute('PRAGMA user_version = 4;');
      raw.close();

      final upgraded = AppDatabase.forTesting(NativeDatabase(file));
      addTearDown(upgraded.close);

      final version = await upgraded
          .customSelect('PRAGMA user_version;')
          .getSingle();
      expect(version.data.values.first, upgraded.schemaVersion);
      final slots = await upgraded.select(upgraded.mealSlots).get();
      expect(slots.single.name, 'Almoço');

      final memory = VoiceMemoryRepository(db: upgraded);
      await memory.remember('user-1', [
        (foodQuery: 'Frango', foodId: 'taco-410', portionUnitKey: 'grama'),
      ]);
      final alias = await memory.find('user-1', 'frango');
      expect(alias?.foodId, 'taco-410');
    },
  );
}
