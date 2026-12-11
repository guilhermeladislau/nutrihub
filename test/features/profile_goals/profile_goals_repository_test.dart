import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/features/auth_privacy/data/lgpd_data_exporter.dart';
import 'package:nutrihub/features/profile_goals/data/profile_goals_repository.dart';
import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_calculator.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';
import 'package:nutrihub/features/profile_goals/domain/profile_validation.dart';

const _userId = '0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b';

ProfileDraft _draft({double weightKg = 80, GoalType goal = GoalType.maintain}) {
  return ProfileDraft(
    birthDate: DateTime(1990, 3, 15),
    sex: BiologicalSex.male,
    heightCm: 180,
    weightKg: weightKg,
    activityLevel: ActivityLevel.moderate,
    goal: goal,
  );
}

MacroTargets _suggestedFor(ProfileDraft draft, DateTime now) {
  final metrics = draft.toBodyMetrics(
    today: DateTime(now.year, now.month, now.day),
  )!;
  return NutritionCalculator.suggest(metrics).targets;
}

void main() {
  late AppDatabase db;
  late DomainEventBus eventBus;
  late DateTime now;
  late ProfileGoalsRepository repository;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    eventBus = DomainEventBus(database: db);
    now = DateTime.utc(2026, 12, 1, 12);
    repository = ProfileGoalsRepository(
      db: db,
      eventBus: eventBus,
      clock: () => now,
    );
    await db
        .into(db.localUsers)
        .insert(
          LocalUsersCompanion.insert(
            id: _userId,
            email: 'gui@nutrihub.dev',
            displayName: 'Gui',
            createdAt: now,
            updatedAt: now,
          ),
        );
  });

  tearDown(() async {
    await eventBus.dispose();
    await db.close();
  });

  test(
    'onboarding grava perfil + primeira vigencia, outbox e eventos',
    () async {
      final statuses = <bool>[];
      final sub = repository
          .watchOnboardingComplete(_userId)
          .listen(statuses.add);
      await pumpEventQueue();
      expect(statuses.last, isFalse);

      final draft = _draft();
      final targets = _suggestedFor(draft, now);
      final result = await repository.saveProfileAndTargets(
        userId: _userId,
        draft: draft,
        targets: targets,
        source: TargetsSource.suggested,
      );

      expect(result.createdNewTargetsVersion, isTrue);
      expect(result.activeTargets.targets, targets);
      expect(result.activeTargets.formula, BmrFormula.mifflinStJeor);

      final profile = await repository.getProfile(_userId);
      expect(profile, isNotNull);
      expect(profile!.birthDate, DateTime(1990, 3, 15));
      expect(profile.weightKg, 80);
      expect(profile.activityLevel, ActivityLevel.moderate);

      final active = await repository.getTargetsValidAt(_userId);
      expect(active!.targets.kcal, targets.kcal);
      expect(active.source, TargetsSource.suggested);

      final outbox = await db.getPendingOutboxEntries(userId: _userId);
      expect(outbox.map((e) => e.entityTable), [
        'user_profiles',
        'nutrition_targets_history',
      ]);
      final profilePayload =
          jsonDecode(outbox.first.payloadJson) as Map<String, dynamic>;
      expect(profilePayload['birth_date'], '1990-03-15');

      final events = await db.select(db.domainEventRecords).get();
      expect(events.map((e) => '${e.domain}:${e.eventType}').toSet(), {
        'body:biometric_profile_updated',
        'nutrition:nutrition_targets_changed',
      });

      await pumpEventQueue();
      expect(statuses.last, isTrue);
      await sub.cancel();
    },
  );

  test('cada mudanca abre nova vigencia e preserva metas passadas', () async {
    final draft = _draft();
    final first = _suggestedFor(draft, now);
    await repository.saveProfileAndTargets(
      userId: _userId,
      draft: draft,
      targets: first,
      source: TargetsSource.suggested,
    );
    final firstSaveAt = now;

    // Salvar de novo sem mudancas nao cria vigencia duplicada.
    now = now.add(const Duration(hours: 1));
    final unchanged = await repository.saveProfileAndTargets(
      userId: _userId,
      draft: draft,
      targets: first,
      source: TargetsSource.suggested,
    );
    expect(unchanged.createdNewTargetsVersion, isFalse);
    expect(await repository.listTargetsHistory(_userId), hasLength(1));

    // Uma semana depois, edicao manual de proteina.
    now = now.add(const Duration(days: 7));
    final manual = first.copyWith(proteinG: 160);
    final edited = await repository.saveProfileAndTargets(
      userId: _userId,
      draft: draft,
      targets: manual,
      source: TargetsSource.manual,
    );
    expect(edited.createdNewTargetsVersion, isTrue);

    final history = await repository.listTargetsHistory(_userId);
    expect(history, hasLength(2));
    expect(history.first.targets.proteinG, 160);
    expect(history.first.source, TargetsSource.manual);

    final midWeek = firstSaveAt.add(const Duration(days: 3));
    final pastTargets = await repository.getTargetsValidAt(
      _userId,
      at: midWeek,
    );
    expect(pastTargets!.targets, first);

    final current = await repository.getTargetsValidAt(_userId);
    expect(current!.targets, manual);
    expect(current.targets.kcal, first.kcal + (160 - first.proteinG) * 4);

    final before = await repository.getTargetsValidAt(
      _userId,
      at: firstSaveAt.subtract(const Duration(days: 1)),
    );
    expect(before, isNull);
  });

  test('guardrails bloqueiam metas abaixo do piso sem gravar nada', () async {
    final draft = _draft();
    final targets = _suggestedFor(draft, now).withKcal(900);

    await expectLater(
      repository.saveProfileAndTargets(
        userId: _userId,
        draft: draft,
        targets: targets,
        source: TargetsSource.manual,
      ),
      throwsA(
        isA<AppException>().having((e) => e.code, 'code', 'kcal_below_floor'),
      ),
    );

    expect(await repository.getProfile(_userId), isNull);
    expect(await repository.listTargetsHistory(_userId), isEmpty);
    expect(await db.getPendingOutboxEntries(userId: _userId), isEmpty);
  });

  test('perfil invalido (menor de 18 anos) e recusado', () async {
    final draft = ProfileDraft(
      birthDate: DateTime(2012, 1, 1),
      sex: BiologicalSex.female,
      heightCm: 160,
      weightKg: 50,
      activityLevel: ActivityLevel.light,
      goal: GoalType.maintain,
    );
    await expectLater(
      repository.saveProfileAndTargets(
        userId: _userId,
        draft: draft,
        targets: const MacroTargets(
          proteinG: 80,
          carbsG: 250,
          fatG: 50,
          fiberG: 25,
          waterMl: 1750,
        ),
        source: TargetsSource.manual,
      ),
      throwsA(
        isA<AppException>().having((e) => e.code, 'code', 'invalid_profile'),
      ),
    );
  });

  test(
    'exportacao LGPD inclui perfil e historico; exclusao apaga tudo',
    () async {
      final draft = _draft();
      await repository.saveProfileAndTargets(
        userId: _userId,
        draft: draft,
        targets: _suggestedFor(draft, now),
        source: TargetsSource.suggested,
      );

      final tempDir = Directory.systemTemp.createTempSync(
        'nutrihub_m1_export_',
      );
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final exporter = LgpdDataExporter(
        db: db,
        eventBus: eventBus,
        directoryResolver: () async => tempDir,
      );

      final json = await exporter.exportAllUserData(
        userId: _userId,
        format: ExportFormat.json,
      );
      final decoded = jsonDecode(json.content) as Map<String, dynamic>;
      expect(decoded['schema_version'], '1.3.0');
      final exportedProfile = decoded['user_profile'] as Map<String, dynamic>;
      expect(exportedProfile['birth_date'], '1990-03-15');
      expect(
        decoded['nutrition_targets_history'] as List<dynamic>,
        hasLength(1),
      );

      final csv = await exporter.exportAllUserData(
        userId: _userId,
        format: ExportFormat.csv,
      );
      expect(csv.content, contains('user_profile,'));
      expect(csv.content, contains('nutrition_targets,'));

      await db.purgeAllUserData(_userId);
      expect(await repository.getProfile(_userId), isNull);
      expect(await repository.listTargetsHistory(_userId), isEmpty);
    },
  );
}
