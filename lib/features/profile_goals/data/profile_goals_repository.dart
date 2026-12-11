import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';
import 'package:nutrihub/features/profile_goals/domain/goal_guardrails.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_calculator.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';
import 'package:nutrihub/features/profile_goals/domain/profile_validation.dart';

/// Resultado de um salvamento de perfil + metas.
final class ProfileGoalsSaveResult {
  const ProfileGoalsSaveResult({
    required this.profile,
    required this.activeTargets,
    required this.createdNewTargetsVersion,
  });

  final BiometricProfile profile;
  final NutritionTargetsRecord activeTargets;
  final bool createdNewTargetsVersion;
}

/// Repositorio offline-first do perfil fisiologico e do historico de metas.
///
/// Toda escrita vai primeiro ao SQLite e entra na `sync_outbox` na mesma
/// transacao; eventos de dominio sao publicados apos o commit.
final class ProfileGoalsRepository {
  ProfileGoalsRepository({
    required this._db,
    required this._eventBus,
    this._clock,
  });

  final AppDatabase _db;
  final DomainEventBus _eventBus;
  final DateTime Function()? _clock;

  DateTime _now() => (_clock?.call() ?? DateTime.now()).toUtc();

  Future<BiometricProfile?> getProfile(String userId) async {
    final row =
        await (_db.select(_db.userProfiles)
              ..where((t) => t.userId.equals(userId))
              ..limit(1))
            .getSingleOrNull();
    return row == null ? null : _mapProfile(row);
  }

  Stream<BiometricProfile?> watchProfile(String userId) {
    return (_db.select(_db.userProfiles)
          ..where((t) => t.userId.equals(userId))
          ..limit(1))
        .watchSingleOrNull()
        .map((row) => row == null ? null : _mapProfile(row));
  }

  /// Meta vigente em [at] (padrao: agora): maior `valid_from <= at`.
  Future<NutritionTargetsRecord?> getTargetsValidAt(
    String userId, {
    DateTime? at,
  }) async {
    final moment = (at ?? _now()).toUtc();
    final row =
        await (_db.select(_db.nutritionTargetsHistory)
              ..where(
                (t) =>
                    t.userId.equals(userId) &
                    t.validFrom.isSmallerOrEqualValue(moment),
              )
              ..orderBy([
                (t) => OrderingTerm.desc(t.validFrom),
                (t) => OrderingTerm.desc(t.id),
              ])
              ..limit(1))
            .getSingleOrNull();
    return row == null ? null : _mapTargets(row);
  }

  /// Observa a vigencia mais recente de metas do usuario.
  Stream<NutritionTargetsRecord?> watchActiveTargets(String userId) {
    return (_db.select(_db.nutritionTargetsHistory)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.validFrom),
            (t) => OrderingTerm.desc(t.id),
          ])
          ..limit(1))
        .watchSingleOrNull()
        .map((row) => row == null ? null : _mapTargets(row));
  }

  Stream<List<NutritionTargetsRecord>> watchTargetsHistory(
    String userId, {
    int limit = 20,
  }) {
    return (_db.select(_db.nutritionTargetsHistory)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.validFrom),
            (t) => OrderingTerm.desc(t.id),
          ])
          ..limit(limit))
        .watch()
        .map((rows) => rows.map(_mapTargets).toList());
  }

  Future<List<NutritionTargetsRecord>> listTargetsHistory(String userId) async {
    final rows =
        await (_db.select(_db.nutritionTargetsHistory)
              ..where((t) => t.userId.equals(userId))
              ..orderBy([
                (t) => OrderingTerm.desc(t.validFrom),
                (t) => OrderingTerm.desc(t.id),
              ]))
            .get();
    return rows.map(_mapTargets).toList();
  }

  /// `true` quando o usuario ja tem perfil e ao menos uma vigencia de metas.
  Stream<bool> watchOnboardingComplete(String userId) {
    return _db
        .customSelect(
          '''
          SELECT
            EXISTS(SELECT 1 FROM user_profiles WHERE user_id = ?1) AND
            EXISTS(SELECT 1 FROM nutrition_targets_history WHERE user_id = ?1)
            AS complete
          ''',
          variables: [Variable.withString(userId)],
          readsFrom: {_db.userProfiles, _db.nutritionTargetsHistory},
        )
        .watchSingle()
        .map((row) => row.read<bool>('complete'));
  }

  /// Valida, aplica guardrails e salva perfil + metas numa transacao atomica.
  ///
  /// Uma nova vigencia so e criada quando algo mudou em relacao a ativa.
  /// Contexto corporal atual (Modulo 5): a pesagem mais recente atualiza o
  /// peso (e o % de gordura, quando informado) do perfil. As metas vigentes
  /// nao mudam sozinhas; a pessoa recalcula na aba Metas quando quiser.
  Future<void> updateCurrentBody({
    required String userId,
    required double weightKg,
    double? bodyFatPercent,
  }) async {
    final existing = await getProfile(userId);
    if (existing == null) {
      return;
    }
    final now = _now();
    final profile = BiometricProfile(
      id: existing.id,
      userId: userId,
      birthDate: existing.birthDate,
      sex: existing.sex,
      heightCm: existing.heightCm,
      weightKg: weightKg,
      bodyFatPercent: bodyFatPercent ?? existing.bodyFatPercent,
      activityLevel: existing.activityLevel,
      goal: existing.goal,
      createdAt: existing.createdAt,
      updatedAt: now,
    );
    await _db.transaction(() async {
      await (_db.update(
        _db.userProfiles,
      )..where((t) => t.id.equals(profile.id))).write(
        UserProfilesCompanion(
          weightKg: Value(profile.weightKg),
          bodyFatPercent: Value(profile.bodyFatPercent),
          updatedAt: Value(now),
        ),
      );
      await _db.enqueueOutbox(
        userId: userId,
        entityTable: 'user_profiles',
        entityId: profile.id,
        operation: 'upsert',
        payload: _profilePayload(profile),
        now: now,
      );
    });
  }

  Future<ProfileGoalsSaveResult> saveProfileAndTargets({
    required String userId,
    required ProfileDraft draft,
    required MacroTargets targets,
    required TargetsSource source,
  }) async {
    final now = _now();
    final today = DateTime(
      now.toLocal().year,
      now.toLocal().month,
      now.toLocal().day,
    );

    final metrics = draft.toBodyMetrics(today: today);
    if (metrics == null) {
      final errors = draft.validate(today: today);
      throw AppException(
        errors.isEmpty
            ? 'Preencha sexo, nível de atividade e objetivo.'
            : errors.values.first,
        code: 'invalid_profile',
      );
    }

    final suggestion = NutritionCalculator.suggest(metrics);
    final notices = GoalGuardrails.evaluate(
      targets: targets,
      metrics: metrics,
      suggestion: suggestion,
    );
    final blocking = notices.where((n) => n.blocksSaving).toList();
    if (blocking.isNotEmpty) {
      throw AppException(blocking.first.message, code: blocking.first.code);
    }

    final existingProfile = await getProfile(userId);
    final activeTargets = await getTargetsValidAt(userId, at: now);

    final profile = BiometricProfile(
      id: existingProfile?.id ?? _db.idGenerator.newUuidV7(timestamp: now),
      userId: userId,
      birthDate: draft.birthDate!,
      sex: metrics.sex,
      heightCm: metrics.heightCm,
      weightKg: metrics.weightKg,
      bodyFatPercent: metrics.bodyFatPercent,
      activityLevel: metrics.activityLevel,
      goal: metrics.goal,
      createdAt: existingProfile?.createdAt ?? now,
      updatedAt: now,
    );

    final candidate = NutritionTargetsRecord(
      id: _db.idGenerator.newUuidV7(timestamp: now),
      userId: userId,
      validFrom: now,
      targets: targets,
      source: source,
      formula: suggestion.formula,
      bmrKcal: suggestion.bmrKcal.round(),
      tdeeKcal: suggestion.tdeeKcal.round(),
      goal: metrics.goal,
      createdAt: now,
    );

    final needsNewVersion =
        activeTargets == null || !_sameTargetsVersion(activeTargets, candidate);

    await _db.transaction(() async {
      await _db
          .into(_db.userProfiles)
          .insertOnConflictUpdate(
            UserProfilesCompanion.insert(
              id: profile.id,
              userId: userId,
              birthDate: _isoDate(profile.birthDate),
              sex: profile.sex.key,
              heightCm: profile.heightCm,
              weightKg: profile.weightKg,
              bodyFatPercent: Value(profile.bodyFatPercent),
              activityLevel: profile.activityLevel.key,
              goal: profile.goal.key,
              createdAt: profile.createdAt,
              updatedAt: profile.updatedAt,
            ),
          );
      await _db.enqueueOutbox(
        userId: userId,
        entityTable: 'user_profiles',
        entityId: profile.id,
        operation: 'upsert',
        payload: _profilePayload(profile),
        now: now,
      );

      if (needsNewVersion) {
        await _db
            .into(_db.nutritionTargetsHistory)
            .insert(
              NutritionTargetsHistoryCompanion.insert(
                id: candidate.id,
                userId: userId,
                validFrom: candidate.validFrom,
                kcal: candidate.targets.kcal,
                proteinG: candidate.targets.proteinG,
                carbsG: candidate.targets.carbsG,
                fatG: candidate.targets.fatG,
                fiberG: candidate.targets.fiberG,
                waterMl: candidate.targets.waterMl,
                source: candidate.source.key,
                bmrFormula: candidate.formula.key,
                bmrKcal: candidate.bmrKcal,
                tdeeKcal: candidate.tdeeKcal,
                goal: candidate.goal.key,
                createdAt: candidate.createdAt,
              ),
            );
        await _db.enqueueOutbox(
          userId: userId,
          entityTable: 'nutrition_targets_history',
          entityId: candidate.id,
          operation: 'upsert',
          payload: _targetsPayload(candidate),
          now: now,
        );
      }
    });

    await _eventBus.publish(
      BiometricProfileUpdatedEvent(
        id: _db.idGenerator.newUuidV7(timestamp: now),
        userId: userId,
        occurredAt: now,
        profileId: profile.id,
        weightKg: profile.weightKg,
        heightCm: profile.heightCm,
        activityLevel: profile.activityLevel.key,
        goal: profile.goal.key,
        isInitial: existingProfile == null,
      ),
    );

    if (needsNewVersion) {
      await _eventBus.publish(
        NutritionTargetsChangedEvent(
          id: _db.idGenerator.newUuidV7(timestamp: now),
          userId: userId,
          occurredAt: now,
          targetsId: candidate.id,
          validFrom: candidate.validFrom,
          kcal: candidate.targets.kcal,
          proteinG: candidate.targets.proteinG,
          carbsG: candidate.targets.carbsG,
          fatG: candidate.targets.fatG,
          source: candidate.source.key,
        ),
      );
    }

    return ProfileGoalsSaveResult(
      profile: profile,
      activeTargets: needsNewVersion ? candidate : activeTargets,
      createdNewTargetsVersion: needsNewVersion,
    );
  }

  static bool _sameTargetsVersion(
    NutritionTargetsRecord a,
    NutritionTargetsRecord b,
  ) {
    return a.targets == b.targets &&
        a.source == b.source &&
        a.goal == b.goal &&
        a.formula == b.formula &&
        a.bmrKcal == b.bmrKcal &&
        a.tdeeKcal == b.tdeeKcal;
  }

  static Map<String, Object?> _profilePayload(BiometricProfile profile) {
    return {
      'id': profile.id,
      'user_id': profile.userId,
      'birth_date': _isoDate(profile.birthDate),
      'sex': profile.sex.key,
      'height_cm': profile.heightCm,
      'weight_kg': profile.weightKg,
      'body_fat_percent': profile.bodyFatPercent,
      'activity_level': profile.activityLevel.key,
      'goal': profile.goal.key,
      'created_at': profile.createdAt.toUtc().toIso8601String(),
      'updated_at': profile.updatedAt.toUtc().toIso8601String(),
    };
  }

  static Map<String, Object?> _targetsPayload(NutritionTargetsRecord record) {
    return {
      'id': record.id,
      'user_id': record.userId,
      'valid_from': record.validFrom.toUtc().toIso8601String(),
      'kcal': record.targets.kcal,
      'protein_g': record.targets.proteinG,
      'carbs_g': record.targets.carbsG,
      'fat_g': record.targets.fatG,
      'fiber_g': record.targets.fiberG,
      'water_ml': record.targets.waterMl,
      'source': record.source.key,
      'bmr_formula': record.formula.key,
      'bmr_kcal': record.bmrKcal,
      'tdee_kcal': record.tdeeKcal,
      'goal': record.goal.key,
      'created_at': record.createdAt.toUtc().toIso8601String(),
    };
  }

  static String _isoDate(DateTime date) {
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');
    return '${date.year.toString().padLeft(4, '0')}-$mm-$dd';
  }

  static DateTime _parseIsoDate(String raw) {
    final parts = raw.split('-').map(int.parse).toList();
    return DateTime(parts[0], parts[1], parts[2]);
  }

  static BiometricProfile _mapProfile(UserProfileRow row) {
    return BiometricProfile(
      id: row.id,
      userId: row.userId,
      birthDate: _parseIsoDate(row.birthDate),
      sex: BiologicalSex.fromKey(row.sex),
      heightCm: row.heightCm,
      weightKg: row.weightKg,
      bodyFatPercent: row.bodyFatPercent,
      activityLevel: ActivityLevel.fromKey(row.activityLevel),
      goal: GoalType.fromKey(row.goal),
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  static NutritionTargetsRecord _mapTargets(NutritionTargetsRow row) {
    return NutritionTargetsRecord(
      id: row.id,
      userId: row.userId,
      validFrom: row.validFrom,
      targets: MacroTargets(
        proteinG: row.proteinG,
        carbsG: row.carbsG,
        fatG: row.fatG,
        fiberG: row.fiberG,
        waterMl: row.waterMl,
      ),
      source: TargetsSource.fromKey(row.source),
      formula: BmrFormula.fromKey(row.bmrFormula),
      bmrKcal: row.bmrKcal,
      tdeeKcal: row.tdeeKcal,
      goal: GoalType.fromKey(row.goal),
      createdAt: row.createdAt,
    );
  }
}

final profileGoalsRepositoryProvider = Provider<ProfileGoalsRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final eventBus = ref.watch(domainEventBusProvider);
  return ProfileGoalsRepository(db: db, eventBus: eventBus);
});
