import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_engine.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/meal_diary/data/meal_diary_repository.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:nutrihub/features/meal_diary/domain/nutrition_summary.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';
import 'package:nutrihub/shared/time/local_day.dart';

/// Relogio do diario (sobrescrito em testes).
final diaryClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Dia exibido no Diario.
class SelectedDiaryDay extends Notifier<DateTime> {
  @override
  DateTime build() => LocalDay.of(ref.read(diaryClockProvider)());

  void select(DateTime day) => state = LocalDay.of(day);

  void shift(int days) => state = LocalDay.addDays(state, days);

  void today() => state = LocalDay.of(ref.read(diaryClockProvider)());
}

final selectedDiaryDayProvider = NotifierProvider<SelectedDiaryDay, DateTime>(
  SelectedDiaryDay.new,
);

/// Refeicoes do usuario (cria as padrao no primeiro acesso).
final mealSlotsProvider = StreamProvider<List<MealSlot>>((ref) async* {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    yield const [];
    return;
  }
  final repository = ref.watch(mealDiaryRepositoryProvider);
  await repository.ensureDefaultSlots(userId);
  yield* repository.watchSlots(userId);
});

/// Registros de um dia (`YYYY-MM-DD`).
final dayEntriesProvider = StreamProvider.family<List<MealEntry>, String>((
  ref,
  dayKey,
) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref
      .watch(mealDiaryRepositoryProvider)
      .watchEntriesForDay(userId, LocalDay.parse(dayKey));
});

/// Totais de um dia (`YYYY-MM-DD`).
final dayTotalsProvider = StreamProvider.family<DayTotals, String>((
  ref,
  dayKey,
) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(
      DayTotals(
        localDate: dayKey,
        nutrients: NutrientAmounts.zero,
        entryCount: 0,
      ),
    );
  }
  return ref
      .watch(mealDiaryRepositoryProvider)
      .watchDayTotals(userId, LocalDay.parse(dayKey));
});

/// Periodo (dias terminando em `endKey`).
typedef PeriodRequest = ({String endKey, int days});

final periodTotalsProvider =
    StreamProvider.family<List<DayTotals>, PeriodRequest>((ref, request) {
      final userId = ref.watch(sessionUserIdProvider);
      if (userId == null) {
        return Stream.value(const []);
      }
      return ref
          .watch(mealDiaryRepositoryProvider)
          .watchPeriodTotals(
            userId,
            endDay: LocalDay.parse(request.endKey),
            days: request.days,
          );
    });

final favoriteFoodsProvider = StreamProvider<List<MealItem>>((ref) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(mealDiaryRepositoryProvider).watchFavoriteFoods(userId);
});

final favoriteMealsProvider = StreamProvider<List<FavoriteMeal>>((ref) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(mealDiaryRepositoryProvider).watchFavoriteMeals(userId);
});

/// Recentes inteligentes da refeicao (recarregado a cada abertura).
final recentItemsProvider = FutureProvider.autoDispose
    .family<List<MealItem>, String>((ref, slotId) {
      final userId = ref.watch(sessionUserIdProvider);
      if (userId == null) {
        return const [];
      }
      return ref
          .read(mealDiaryRepositoryProvider)
          .recentItemsForSlot(
            userId: userId,
            slotId: slotId,
            today: ref.read(diaryClockProvider)(),
          );
    });

/// Acoes do diario com o usuario da sessao + sync oportunista.
final class DiaryActions {
  DiaryActions(this._ref);

  final Ref _ref;

  MealDiaryRepository get _repository => _ref.read(mealDiaryRepositoryProvider);

  String get _userId {
    final id = _ref.read(sessionUserIdProvider);
    if (id == null) {
      throw StateError('Sessao ausente no diario.');
    }
    return id;
  }

  Future<int> addItems({
    required DateTime day,
    required String slotId,
    required List<(MealItem, EntrySource)> items,
  }) async {
    final groups = <EntrySource, List<MealItem>>{};
    for (final (item, source) in items) {
      groups.putIfAbsent(source, () => []).add(item);
    }
    for (final MapEntry(key: source, value: group) in groups.entries) {
      await _repository.addItems(
        userId: _userId,
        day: day,
        slotId: slotId,
        items: group,
        source: source,
      );
    }
    _flush();
    return items.length;
  }

  /// Refeicao confirmada por voz: um unico registro/evento, com a marca de
  /// estimativa por item (quantidade nao dita).
  Future<int> addVoiceMeal({
    required DateTime day,
    required String slotId,
    required List<(MealItem, bool)> items,
  }) async {
    await _repository.addItems(
      userId: _userId,
      day: day,
      slotId: slotId,
      items: [for (final (item, _) in items) item],
      source: EntrySource.voice,
      estimatedIndexes: {
        for (final (i, (_, estimated)) in items.indexed)
          if (estimated) i,
      },
    );
    _flush();
    return items.length;
  }

  Future<void> updateEntryItem(String entryId, MealItem item) async {
    await _repository.updateEntryItem(
      userId: _userId,
      entryId: entryId,
      item: item,
    );
    _flush();
  }

  Future<void> moveEntry(String entryId, String slotId) async {
    await _repository.moveEntry(
      userId: _userId,
      entryId: entryId,
      slotId: slotId,
    );
    _flush();
  }

  Future<void> deleteEntry(String entryId) async {
    await _repository.deleteEntry(userId: _userId, entryId: entryId);
    _flush();
  }

  Future<int> copyMeal({
    required DateTime fromDay,
    required String fromSlotId,
    required DateTime toDay,
    required String toSlotId,
  }) async {
    final count = await _repository.copyMeal(
      userId: _userId,
      fromDay: fromDay,
      fromSlotId: fromSlotId,
      toDay: toDay,
      toSlotId: toSlotId,
    );
    _flush();
    return count;
  }

  Future<int> copyDay({
    required DateTime fromDay,
    required DateTime toDay,
  }) async {
    final count = await _repository.copyDay(
      userId: _userId,
      fromDay: fromDay,
      toDay: toDay,
    );
    _flush();
    return count;
  }

  Future<bool> toggleFavoriteFood(MealItem item) async {
    final result = await _repository.toggleFavoriteFood(_userId, item);
    _flush();
    return result;
  }

  Future<FavoriteMeal> saveFavoriteMeal({
    required String name,
    required List<MealItem> items,
    String? defaultSlotKey,
  }) async {
    final meal = await _repository.saveFavoriteMeal(
      userId: _userId,
      name: name,
      items: items,
      defaultSlotKey: defaultSlotKey,
    );
    _flush();
    return meal;
  }

  Future<void> deleteFavoriteMeal(String id) async {
    await _repository.deleteFavoriteMeal(_userId, id);
    _flush();
  }

  Future<void> updateSlot(MealSlot slot) async {
    await _repository.updateSlot(slot);
    _flush();
  }

  void _flush() {
    final isOnline = _ref.read(connectivityControllerProvider).isOnline;
    final configured = _ref.read(syncRemoteGatewayProvider).isRemoteConfigured;
    if (isOnline && configured) {
      unawaited(
        _ref
            .read(syncEngineProvider.notifier)
            .flushPendingOutbox(userId: _userId),
      );
    }
  }
}

final diaryActionsProvider = Provider<DiaryActions>(DiaryActions.new);
