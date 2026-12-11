import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/features/body_tracking/data/body_tracking_repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../helpers/schema_downgrade.dart';

void main() {
  test('migracao v5 -> v6 cria peso/medidas/fotos preservando a voz', () async {
    final dir = Directory.systemTemp.createTempSync('nutrihub_migration_v6_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File(p.join(dir.path, 'nutrihub.sqlite'));

    final current = AppDatabase.forTesting(NativeDatabase(file));
    await current.customStatement(
      'INSERT INTO voice_food_aliases (id, user_id, alias_key, food_id, '
      "confirm_count, created_at, updated_at) VALUES ('a1', 'user-1', "
      "'frango', 'taco-410', 1, 0, 0)",
    );
    await current.close();

    final raw = sqlite3.open(file.path);
    dropModule6Tables(raw);
    dropModule5Tables(raw);
    raw.execute('PRAGMA user_version = 5;');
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
    final aliases = await upgraded.select(upgraded.voiceFoodAliases).get();
    expect(aliases.single.foodId, 'taco-410');

    final repository = BodyTrackingRepository(db: upgraded, eventBus: bus);
    await repository.logWeight(
      userId: 'user-1',
      day: DateTime(2026, 12, 10),
      weightKg: 81.3,
    );
    expect((await repository.listWeights('user-1')).single.weightKg, 81.3);
  });
}
