import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/theme/rank_tiers.dart';
import 'package:nutrihub/features/gamification/data/gamification_repository.dart';
import 'package:nutrihub/features/gamification/domain/gamification_models.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';
import 'package:nutrihub/shared/time/local_day.dart';

/// Tudo que a Home e a tela de Progresso mostram.
final class GamificationSummary {
  const GamificationSummary({
    required this.totalXp,
    required this.xpToday,
    required this.streak,
    required this.rank,
    required this.bestRank,
    required this.dailyQuests,
    required this.weeklyQuests,
  });

  final int totalXp;
  final int xpToday;
  final StreakStatus streak;
  final RankPosition rank;
  final RankPosition bestRank;
  final List<QuestProgress> dailyQuests;
  final List<QuestProgress> weeklyQuests;

  int get level => LevelCurve.levelForXp(totalXp);
  double get levelProgress => LevelCurve.progress(totalXp);
  int get xpIntoLevel => totalXp - LevelCurve.xpAtLevel(level);
  int get xpForNext => LevelCurve.xpToNext(level);
  int get dailyDone => dailyQuests.where((q) => q.completed).length;
}

Future<GamificationSummary> _computeSummary(
  GamificationRepository repository,
  String userId,
  DateTime now,
) async {
  final today = LocalDay.of(now);
  final loggedDays = await repository.loggedDayKeys(userId);
  final day = await repository.daySnapshot(userId, today);
  final week = await repository.weekSnapshot(
    userId,
    today,
    loggedDays: loggedDays,
  );
  final rank = ConsistencyRank.position(loggedDays, today);
  final stored = await repository.getRank(userId, ConsistencyRank.rankKey);
  final best = stored == null || stored.bestScore < rank.score
      ? rank
      : RankPosition.fromScore(stored.bestScore);
  return GamificationSummary(
    totalXp: await repository.totalXp(userId),
    xpToday: await repository.xpForDay(userId, LocalDay.key(today)),
    streak: StreakCalculator.compute(loggedDays, today),
    rank: rank,
    bestRank: best,
    dailyQuests: [
      for (final kind in QuestCatalog.dailyFor(today))
        QuestCatalog.evaluate(kind, day, week),
    ],
    weeklyQuests: [
      for (final kind in QuestCatalog.weekly)
        QuestCatalog.evaluate(kind, day, week),
    ],
  );
}

/// Recalcula quando diario, corpo, metas ou a razao de XP mudam.
final gamificationSummaryProvider = StreamProvider<GamificationSummary?>((
  ref,
) async* {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    yield null;
    return;
  }
  final repository = ref.watch(gamificationRepositoryProvider);
  final clock = ref.watch(diaryClockProvider);
  yield await _computeSummary(repository, userId, clock());
  await for (final _ in repository.watchChanges()) {
    yield await _computeSummary(repository, userId, clock());
  }
});

final recentXpProvider = StreamProvider.autoDispose<List<XpLedgerRow>>((
  ref,
) async* {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    yield const [];
    return;
  }
  final repository = ref.watch(gamificationRepositoryProvider);
  yield await repository.recentLedger(userId);
  await for (final _ in repository.watchChanges()) {
    yield await repository.recentLedger(userId);
  }
});
