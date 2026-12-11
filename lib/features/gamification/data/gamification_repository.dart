import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/features/gamification/domain/gamification_models.dart';
import 'package:nutrihub/features/profile_goals/data/profile_goals_repository.dart';
import 'package:nutrihub/shared/time/local_day.dart';
import 'package:uuid/uuid.dart';

/// Leitura dos dados de diario/corpo e escrita na razao de XP (Modulo 6).
final class GamificationRepository {
  GamificationRepository({
    required this._db,
    required this._profiles,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final ProfileGoalsRepository _profiles;
  final DateTime Function() _clock;

  static const _uuid = Uuid();

  /// Tabelas que mudam o resumo de gamificacao.
  Set<ResultSetImplementation<dynamic, dynamic>> get watchedTables => {
    _db.mealEntries,
    _db.weightEntries,
    _db.bodyMeasurements,
    _db.progressPhotos,
    _db.xpLedger,
    _db.userRanks,
    _db.nutritionTargetsHistory,
  };

  Stream<void> watchChanges() {
    return _db
        .tableUpdates(TableUpdateQuery.onAllTables(watchedTables))
        .map((_) {});
  }

  /// Dias (`YYYY-MM-DD`) com pelo menos um item no diario.
  Future<Set<String>> loggedDayKeys(String userId) async {
    final t = _db.mealEntries;
    final query = _db.selectOnly(t, distinct: true)
      ..addColumns([t.localDate])
      ..where(t.userId.equals(userId));
    final rows = await query.get();
    return {for (final row in rows) row.read(t.localDate)!};
  }

  /// Dias desde [fromKey] com refeicao ou pesagem (para a recuperacao).
  Future<Set<String>> activeDaysSince(String userId, String fromKey) async {
    final e = _db.mealEntries;
    final w = _db.weightEntries;
    final meals =
        await (_db.selectOnly(e, distinct: true)
              ..addColumns([e.localDate])
              ..where(
                e.userId.equals(userId) &
                    e.localDate.isBiggerOrEqualValue(fromKey),
              ))
            .get();
    final weights =
        await (_db.selectOnly(w, distinct: true)
              ..addColumns([w.localDate])
              ..where(
                w.userId.equals(userId) &
                    w.localDate.isBiggerOrEqualValue(fromKey),
              ))
            .get();
    return {
      for (final row in meals) row.read(e.localDate)!,
      for (final row in weights) row.read(w.localDate)!,
    };
  }

  Future<DaySnapshot> daySnapshot(String userId, DateTime day) async {
    final dayKey = LocalDay.key(day);
    final e = _db.mealEntries;
    final s = _db.mealSlots;
    final rows = await (_db.select(e).join([
      innerJoin(s, s.id.equalsExp(e.slotId)),
    ])..where(e.userId.equals(userId) & e.localDate.equals(dayKey))).get();
    var kcal = 0.0;
    var protein = 0.0;
    var fiber = 0.0;
    final slots = <String>{};
    final sources = <String>{};
    for (final row in rows) {
      final entry = row.readTable(e);
      slots.add(row.readTable(s).slotKey);
      sources.add(entry.entrySource);
      kcal += entry.kcal;
      protein += entry.proteinG;
      fiber += entry.fiberG;
    }
    final targets = (await _profiles.getTargetsValidAt(
      userId,
      at: LocalDay.addDays(
        LocalDay.of(day),
        1,
      ).subtract(const Duration(seconds: 1)),
    ))?.targets;
    final weighed =
        await (_db.select(_db.weightEntries)..where(
              (t) => t.userId.equals(userId) & t.localDate.equals(dayKey),
            ))
            .getSingleOrNull();
    return DaySnapshot(
      day: LocalDay.of(day),
      slotKeys: slots,
      sources: sources,
      kcal: kcal,
      proteinG: protein,
      fiberG: fiber,
      targetKcal: targets?.kcal,
      targetProteinG: targets?.proteinG,
      targetFiberG: targets?.fiberG,
      weighedIn: weighed != null,
    );
  }

  Future<WeekSnapshot> weekSnapshot(
    String userId,
    DateTime day, {
    Set<String>? loggedDays,
  }) async {
    // Semana de segunda ate o proprio [day]: a conquista fica no dia em
    // que aconteceu (importa na recuperacao de dias passados).
    final start = LocalDay.startOfWeek(day);
    final startKey = LocalDay.key(start);
    final endKey = LocalDay.key(day);
    bool inWeek(String key) =>
        key.compareTo(startKey) >= 0 && key.compareTo(endKey) <= 0;
    final logged = (loggedDays ?? await loggedDayKeys(userId)).where(inWeek);

    Future<int> countIn(TableInfo<Table, dynamic> table) async {
      final userCol =
          table.columnsByName['user_id']! as GeneratedColumn<String>;
      final dateCol =
          table.columnsByName['local_date']! as GeneratedColumn<String>;
      final count = countAll();
      final query = _db.selectOnly(table)
        ..addColumns([count])
        ..where(
          userCol.equals(userId) &
              dateCol.isBiggerOrEqualValue(startKey) &
              dateCol.isSmallerOrEqualValue(endKey),
        );
      return (await query.getSingle()).read(count) ?? 0;
    }

    return WeekSnapshot(
      weekStart: start,
      loggedDays: logged.length,
      weighIns: await countIn(_db.weightEntries),
      measured: await countIn(_db.bodyMeasurements) > 0,
      photographed: await countIn(_db.progressPhotos) > 0,
    );
  }

  Future<int> totalXp(String userId) async {
    final t = _db.xpLedger;
    final sum = t.xpAmount.sum();
    final query = _db.selectOnly(t)
      ..addColumns([sum])
      ..where(t.userId.equals(userId));
    return (await query.getSingle()).read(sum) ?? 0;
  }

  Future<int> xpForDay(String userId, String dayKey) async {
    final t = _db.xpLedger;
    final sum = t.xpAmount.sum();
    final query = _db.selectOnly(t)
      ..addColumns([sum])
      ..where(t.userId.equals(userId) & t.localDate.equals(dayKey));
    return (await query.getSingle()).read(sum) ?? 0;
  }

  Future<List<XpLedgerRow>> recentLedger(String userId, {int limit = 20}) {
    return (_db.select(_db.xpLedger)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.createdAt),
            (t) => OrderingTerm.desc(t.localDate),
            (t) => OrderingTerm.desc(t.xpAmount),
          ])
          ..limit(limit))
        .get();
  }

  static String ledgerId(String userId, String eventType, String referenceId) {
    return _uuid.v5(
      Namespace.url.value,
      'nutrihub:xp:$userId|$eventType|$referenceId',
    );
  }

  /// Grava as recompensas ainda nao concedidas, respeitando o teto diario.
  /// Devolve so o que entrou (com o XP efetivamente creditado).
  Future<List<XpAward>> grant(String userId, List<XpAward> awards) async {
    if (awards.isEmpty) {
      return const [];
    }
    final now = _clock().toUtc();
    final granted = <XpAward>[];
    await _db.transaction(() async {
      final usedByDay = <String, int>{};
      for (final award in awards) {
        final id = ledgerId(userId, award.eventType, award.referenceId);
        final exists =
            await (_db.select(_db.xpLedger)..where(
                  (t) =>
                      t.userId.equals(userId) &
                      t.eventType.equals(award.eventType) &
                      t.referenceId.equals(award.referenceId),
                ))
                .getSingleOrNull();
        if (exists != null) {
          continue;
        }
        final used = usedByDay[award.localDate] ??= await xpForDay(
          userId,
          award.localDate,
        );
        final amount = award.xp.clamp(0, XpRules.dailyCap - used);
        if (amount <= 0) {
          continue;
        }
        usedByDay[award.localDate] = used + amount;
        await _db
            .into(_db.xpLedger)
            .insert(
              XpLedgerCompanion.insert(
                id: id,
                userId: userId,
                sourceDomain: award.domain,
                eventType: award.eventType,
                xpAmount: amount,
                referenceId: award.referenceId,
                localDate: award.localDate,
                createdAt: now,
              ),
            );
        await _db.enqueueOutbox(
          userId: userId,
          entityTable: 'xp_ledger',
          entityId: id,
          operation: 'upsert',
          payload: {
            'id': id,
            'user_id': userId,
            'source_domain': award.domain,
            'event_type': award.eventType,
            'xp_amount': amount,
            'reference_id': award.referenceId,
            'local_date': award.localDate,
            'created_at': now.toIso8601String(),
          },
          now: now,
        );
        granted.add(
          XpAward(
            eventType: award.eventType,
            referenceId: award.referenceId,
            xp: amount,
            domain: award.domain,
            localDate: award.localDate,
            label: award.label,
          ),
        );
      }
    });
    return granted;
  }

  Future<UserRankRow?> getRank(String userId, String rankKey) {
    return (_db.select(_db.userRanks)
          ..where((t) => t.userId.equals(userId) & t.rankKey.equals(rankKey)))
        .getSingleOrNull();
  }

  /// Atualiza a pontuacao; devolve o melhor anterior (null se novo).
  Future<int?> updateRank(String userId, String rankKey, int score) async {
    final now = _clock().toUtc();
    final existing = await getRank(userId, rankKey);
    if (existing != null && existing.score == score) {
      return existing.bestScore;
    }
    final id = existing?.id ?? _db.idGenerator.newUuidV7(timestamp: now);
    final best = existing == null
        ? score
        : (score > existing.bestScore ? score : existing.bestScore);
    await _db.transaction(() async {
      await _db
          .into(_db.userRanks)
          .insertOnConflictUpdate(
            UserRanksCompanion.insert(
              id: id,
              userId: userId,
              rankKey: rankKey,
              score: score,
              bestScore: best,
              updatedAt: now,
            ),
          );
      await _db.enqueueOutbox(
        userId: userId,
        entityTable: 'user_ranks',
        entityId: id,
        operation: 'upsert',
        payload: {
          'id': id,
          'user_id': userId,
          'rank_key': rankKey,
          'score': score,
          'best_score': best,
          'updated_at': now.toIso8601String(),
        },
        now: now,
      );
    });
    return existing?.bestScore;
  }
}

final gamificationRepositoryProvider = Provider<GamificationRepository>((ref) {
  return GamificationRepository(
    db: ref.watch(appDatabaseProvider),
    profiles: ref.watch(profileGoalsRepositoryProvider),
  );
});
