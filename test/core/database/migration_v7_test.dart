import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/features/gamification/data/gamification_repository.dart';
import 'package:nutrihub/features/gamification/domain/gamification_models.dart';
import 'package:nutrihub/features/profile_goals/data/profile_goals_repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../helpers/schema_downgrade.dart';

void main() {
  test('migracao v6 -> v7 cria XP e ranks preservando as pesagens', () async {
    final dir = Directory.systemTemp.createTempSync('nutrihub_migration_v7_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File(p.join(dir.path, 'nutrihub.sqlite'));

    final current = AppDatabase.forTesting(NativeDatabase(file));
    await current.customStatement(
      'INSERT INTO weight_entries (id, user_id, local_date, weight_kg, '
      "created_at, updated_at) VALUES ('w1', 'user-1', '2026-12-10', 80.5, "
      '0, 0)',
    );
    await current.close();

    final raw = sqlite3.open(file.path);
    dropModule6Tables(raw);
    raw.execute('PRAGMA user_version = 6;');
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
    final weights = await upgraded.select(upgraded.weightEntries).get();
    expect(weights.single.weightKg, 80.5);

    final repository = GamificationRepository(
      db: upgraded,
      profiles: ProfileGoalsRepository(db: upgraded, eventBus: bus),
    );
    final granted = await repository.grant('user-1', const [
      XpAward(
        eventType: 'weigh_in',
        referenceId: '2026-12-10',
        xp: 10,
        domain: 'body',
        localDate: '2026-12-10',
        label: 'Pesagem',
      ),
    ]);
    expect(granted.single.xp, 10);
    expect(await repository.totalXp('user-1'), 10);
  });
}
