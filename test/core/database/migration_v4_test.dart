import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/features/meal_diary/data/meal_diary_repository.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../helpers/schema_downgrade.dart';

void main() {
  test('migracao v3 -> v4 cria o diario preservando o catalogo', () async {
    final dir = Directory.systemTemp.createTempSync('nutrihub_migration_v4_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File(p.join(dir.path, 'nutrihub.sqlite'));

    final current = AppDatabase.forTesting(NativeDatabase(file));
    await current.customStatement(
      'INSERT INTO app_metadata (key, value, updated_at) '
      "VALUES ('food_catalog_version', 'v-test', 0)",
    );
    await current.close();

    final raw = sqlite3.open(file.path);
    dropModule6Tables(raw);
    dropModule5Tables(raw);
    dropModule4Tables(raw);
    dropModule3Tables(raw);
    raw.execute('PRAGMA user_version = 3;');
    raw.close();

    final upgraded = AppDatabase.forTesting(NativeDatabase(file));
    final bus = DomainEventBus(database: upgraded);
    addTearDown(() async {
      await bus.dispose();
      await upgraded.close();
    });

    final version = await upgraded
        .customSelect('PRAGMA user_version;')
        .getSingle();
    expect(version.data.values.first, upgraded.schemaVersion);
    final meta = await upgraded.select(upgraded.appMetadataEntries).get();
    expect(meta.single.value, 'v-test');

    final repository = MealDiaryRepository(db: upgraded, eventBus: bus);
    final slots = await repository.ensureDefaultSlots('user-1');
    expect(slots.map((s) => s.key), [
      for (final t in DefaultMealSlots.templates) t.$1,
    ]);
  });
}
