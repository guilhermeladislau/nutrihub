import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/core/theme/rank_tiers.dart';
import 'package:nutrihub/features/gamification/data/gamification_repository.dart';
import 'package:nutrihub/features/gamification/domain/gamification_models.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';
import 'package:nutrihub/shared/time/local_day.dart';

/// Resultado de uma avaliacao que rendeu algo (para a comemoracao).
final class GamificationUpdate {
  const GamificationUpdate({
    required this.awards,
    required this.xpBefore,
    required this.xpAfter,
    required this.rankBefore,
    required this.rankAfter,
    required this.streak,
  });

  final List<XpAward> awards;
  final int xpBefore;
  final int xpAfter;

  /// Melhor rank antes/depois (`null` antes do primeiro registro).
  final RankPosition? rankBefore;
  final RankPosition rankAfter;
  final StreakStatus streak;

  int get xpGained => xpAfter - xpBefore;
  int get levelBefore => LevelCurve.levelForXp(xpBefore);
  int get levelAfter => LevelCurve.levelForXp(xpAfter);
  bool get leveledUp => levelAfter > levelBefore;

  bool get rankedUp {
    final before = rankBefore;
    if (before == null) {
      return false;
    }
    final after = rankAfter;
    return after.tier.index > before.tier.index ||
        (after.tier == before.tier &&
            after.subdivision.index > before.subdivision.index);
  }

  List<XpAward> get questsCompleted => [
    for (final a in awards)
      if (a.eventType.startsWith('quest_')) a,
  ];
}

/// Motor orientado a eventos: cada refeicao/pesagem/medida/foto publicada no
/// [DomainEventBus] reavalia o dia correspondente. Tudo local e idempotente:
/// funciona sem internet e reprocessar nao duplica XP.
final class GamificationEngine {
  GamificationEngine({
    required this._repository,
    required DomainEventBus bus,
    required this._clock,
  }) {
    _subscription = bus.stream.listen(_onEvent);
  }

  final GamificationRepository _repository;
  final DateTime Function() _clock;
  late final StreamSubscription<AppDomainEvent> _subscription;
  final _updates = StreamController<GamificationUpdate>.broadcast();
  Future<void> _queue = Future<void>.value();

  Stream<GamificationUpdate> get updates => _updates.stream;

  /// Conclui quando a fila de avaliacoes esvaziar (uteis em testes).
  Future<void> get idle => _queue;

  void _onEvent(AppDomainEvent event) {
    final isRelevant =
        event is MealLoggedEvent ||
        event is WeightLoggedEvent ||
        event is MeasurementsLoggedEvent ||
        event is ProgressPhotoAddedEvent;
    final dayKey = event.payload['local_date'];
    if (!isRelevant || dayKey is! String) {
      return;
    }
    _queue = _queue.then((_) async {
      try {
        final update = await evaluate(event.userId, LocalDay.parse(dayKey));
        if (update != null && !_updates.isClosed) {
          _updates.add(update);
        }
      } on Object catch (error, stack) {
        debugPrint('Gamificacao: falha ao avaliar $dayKey: $error\n$stack');
      }
    });
  }

  /// Recuperacao ao abrir a sessao: reavalia os ultimos dias com dados
  /// (registros anteriores ao motor ou vindos de outro aparelho).
  void catchUp(String userId) {
    _queue = _queue.then((_) async {
      try {
        final today = LocalDay.of(_clock());
        final from = LocalDay.key(
          LocalDay.addDays(today, -XpRules.retroactiveDays),
        );
        final days = (await _repository.activeDaysSince(userId, from)).toList()
          ..sort();
        for (final day in days) {
          final update = await evaluate(userId, LocalDay.parse(day));
          if (update != null && !_updates.isClosed) {
            _updates.add(update);
          }
        }
      } on Object catch (error, stack) {
        debugPrint('Gamificacao: falha na recuperacao: $error\n$stack');
      }
    });
  }

  /// Reavalia [day] e a sequencia; grava o XP novo e o rank.
  Future<GamificationUpdate?> evaluate(String userId, DateTime day) async {
    final today = LocalDay.of(_clock());
    final target = LocalDay.of(day);
    if (target.isAfter(today) ||
        today.difference(target).inDays > XpRules.retroactiveDays) {
      return null;
    }
    final loggedDays = await _repository.loggedDayKeys(userId);
    final daySnap = await _repository.daySnapshot(userId, target);
    final weekSnap = await _repository.weekSnapshot(
      userId,
      target,
      loggedDays: loggedDays,
    );
    final streak = StreakCalculator.compute(loggedDays, today);

    final xpBefore = await _repository.totalXp(userId);
    final granted = await _repository.grant(userId, [
      ...XpRules.forDay(daySnap, weekSnap),
      ...XpRules.forStreak(streak, today),
    ]);

    final score = ConsistencyRank.score(loggedDays, today);
    final bestBefore = await _repository.updateRank(
      userId,
      ConsistencyRank.rankKey,
      score,
    );
    final bestAfter = bestBefore == null || score > bestBefore
        ? score
        : bestBefore;
    final update = GamificationUpdate(
      awards: granted,
      xpBefore: xpBefore,
      xpAfter: xpBefore + granted.fold(0, (sum, a) => sum + a.xp),
      rankBefore: bestBefore == null
          ? null
          : RankPosition.fromScore(bestBefore),
      rankAfter: RankPosition.fromScore(bestAfter),
      streak: streak,
    );
    return granted.isEmpty && !update.rankedUp ? null : update;
  }

  Future<void> dispose() async {
    await _subscription.cancel();
    await _updates.close();
  }
}

final gamificationEngineProvider = Provider<GamificationEngine>((ref) {
  final engine = GamificationEngine(
    repository: ref.watch(gamificationRepositoryProvider),
    bus: ref.watch(domainEventBusProvider),
    clock: ref.watch(diaryClockProvider),
  );
  ref.onDispose(() => unawaited(engine.dispose()));
  ref.listen<String?>(sessionUserIdProvider, (previous, next) {
    if (next != null && next != previous) {
      engine.catchUp(next);
    }
  }, fireImmediately: true);
  return engine;
});

/// Atualizacoes para a comemoracao na interface.
final gamificationUpdatesProvider = StreamProvider<GamificationUpdate>((ref) {
  return ref.watch(gamificationEngineProvider).updates;
});
