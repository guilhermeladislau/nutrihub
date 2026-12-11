import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/theme/rank_tiers.dart';
import 'package:nutrihub/features/gamification/domain/gamification_models.dart';
import 'package:nutrihub/shared/time/local_day.dart';

final _today = DateTime(2026, 12, 10);

Set<String> _days(Iterable<int> daysAgo) => {
  for (final d in daysAgo) LocalDay.key(LocalDay.addDays(_today, -d)),
};

DaySnapshot _day({
  Set<String> slots = const {'breakfast', 'lunch', 'dinner'},
  double kcal = 2000,
  double protein = 0,
  double fiber = 0,
  Set<String> sources = const {'search'},
}) {
  return DaySnapshot(
    day: _today,
    slotKeys: slots,
    sources: sources,
    kcal: kcal,
    proteinG: protein,
    fiberG: fiber,
    targetKcal: 2000,
    targetProteinG: 120,
    targetFiberG: 30,
    weighedIn: false,
  );
}

final _week = WeekSnapshot(
  weekStart: LocalDay.startOfWeek(_today),
  loggedDays: 1,
  weighIns: 0,
  measured: false,
  photographed: false,
);

void main() {
  test('curva de nivel: rapida no comeco, quadratica depois', () {
    expect(LevelCurve.levelForXp(0), 1);
    expect(LevelCurve.levelForXp(59), 1);
    expect(LevelCurve.levelForXp(60), 2);
    expect(LevelCurve.levelForXp(160), 3);
    expect(LevelCurve.xpToNext(1), 60);
    expect(LevelCurve.xpToNext(10), 420);
    expect(LevelCurve.progress(110), closeTo(0.5, 0.001));
  });

  group('sequencia e escudo', () {
    test('hoje sem registro ainda nao quebra a sequencia', () {
      final s = StreakCalculator.compute(_days([1, 2, 3]), _today);
      expect(s.current, 3);
      expect(s.loggedToday, isFalse);
      final withToday = StreakCalculator.compute(_days([0, 1, 2, 3]), _today);
      expect(withToday.current, 4);
    });

    test('7 dias seguidos dao 1 escudo, que salva um dia sem registro', () {
      // 9..3 dias atras (7 seguidos), falha 2 dias atras, volta ontem e hoje.
      final logged = _days([9, 8, 7, 6, 5, 4, 3, 1, 0]);
      final s = StreakCalculator.compute(logged, _today);
      expect(s.current, 9);
      expect(s.shields, 0);
      expect(s.protectedDays.map(LocalDay.key), [
        LocalDay.key(LocalDay.addDays(_today, -2)),
      ]);
    });

    test('sem escudo a sequencia recomeca; escudos acumulam ate 2', () {
      final broken = StreakCalculator.compute(_days([5, 4, 2, 1]), _today);
      expect(broken.current, 2);
      expect(broken.best, 2);
      final long = StreakCalculator.compute(
        _days(List.generate(30, (i) => i + 1)),
        _today,
      );
      expect(long.shields, StreakCalculator.maxShields);
    });
  });

  test('rank de constancia: comeca em Madeira, um ano vira Olimpico', () {
    expect(ConsistencyRank.position(_days([0]), _today).tier, RankTier.wood);
    final month = ConsistencyRank.position(
      _days(List.generate(30, (i) => i)),
      _today,
    );
    expect(month.tier, RankTier.silver);
    final year = ConsistencyRank.score(
      _days(List.generate(365, (i) => i)),
      _today,
    );
    expect(year, 1000);
  });

  test('desafios do dia: 3 distintos, um de cada familia, rotacionando', () {
    final seen = <QuestKind>{};
    for (var i = 0; i < 12; i++) {
      final quests = QuestCatalog.dailyFor(LocalDay.addDays(_today, i));
      expect(quests.toSet(), hasLength(3));
      expect(quests[0], anyOf(QuestKind.logBreakfast, QuestKind.logThreeMeals));
      expect(quests[1], anyOf(QuestKind.fiber80, QuestKind.protein90));
      expect(quests[2], anyOf(QuestKind.useVoice, QuestKind.repeatMeal));
      seen.addAll(quests);
    }
    expect(seen, hasLength(6));
  });

  group('regra de ouro: comer menos nunca rende XP', () {
    Set<String> types(DaySnapshot day) =>
        XpRules.forDay(day, _week).map((a) => a.eventType).toSet();

    test('energia equilibrada so na faixa 90-110% com o dia registrado', () {
      expect(types(_day(kcal: 2000)), contains('energy_balanced'));
      expect(types(_day(kcal: 1900)), contains('energy_balanced'));
      expect(types(_day(kcal: 1200)), isNot(contains('energy_balanced')));
      expect(types(_day(kcal: 2600)), isNot(contains('energy_balanced')));
      expect(
        types(_day(kcal: 2000, slots: {'lunch'})),
        isNot(contains('energy_balanced')),
      );
    });

    test('dia com pouca comida nao ganha mais que um dia completo', () {
      int xp(DaySnapshot d) =>
          XpRules.forDay(d, _week).fold(0, (sum, a) => sum + a.xp);
      final restricted = _day(kcal: 900, slots: {'lunch'});
      final balanced = _day(kcal: 2000, protein: 120, fiber: 30);
      expect(xp(restricted), lessThan(xp(balanced)));
    });

    test('proteina e fibras suficientes rendem XP', () {
      final t = types(_day(protein: 110, fiber: 25));
      expect(t, containsAll(['protein_goal', 'fiber_goal', 'day_logged']));
      expect(
        types(_day(protein: 50, fiber: 10)),
        isNot(contains('fiber_goal')),
      );
    });
  });

  test('marcos da sequencia: uma vez por sequencia', () {
    final streak = StreakCalculator.compute(
      _days(List.generate(7, (i) => i)),
      _today,
    );
    final awards = XpRules.forStreak(streak, _today);
    expect(awards.map((a) => a.referenceId.split(':').first), ['3', '7']);
    expect(awards.first.referenceId, endsWith(LocalDay.key(streak.startedOn!)));
  });
}
