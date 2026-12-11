import 'dart:math' as math;

import 'package:nutrihub/core/theme/rank_tiers.dart';
import 'package:nutrihub/shared/time/local_day.dart';

/// Nivel continuo da conta. Custo para subir do nivel L: `60 + 40*(L-1)` XP
/// (acumulado quadratico): os primeiros niveis chegam em poucos dias e os
/// seguintes pedem constancia.
abstract final class LevelCurve {
  static int xpToNext(int level) => 60 + 40 * (level - 1);

  /// XP total necessario para estar no nivel [level].
  static int xpAtLevel(int level) {
    final n = level - 1;
    return 60 * n + 20 * n * (n - 1);
  }

  static int levelForXp(int totalXp) {
    var level = 1;
    while (xpAtLevel(level + 1) <= totalXp) {
      level++;
    }
    return level;
  }

  /// Progresso (0..1) dentro do nivel atual.
  static double progress(int totalXp) {
    final level = levelForXp(totalXp);
    final base = xpAtLevel(level);
    return (totalXp - base) / xpToNext(level);
  }
}

/// Sequencia de dias com diario + Escudo de Constancia.
final class StreakStatus {
  const StreakStatus({
    required this.current,
    required this.best,
    required this.shields,
    required this.loggedToday,
    required this.startedOn,
    required this.protectedDays,
  });

  static const empty = StreakStatus(
    current: 0,
    best: 0,
    shields: 0,
    loggedToday: false,
    startedOn: null,
    protectedDays: [],
  );

  /// Dias na sequencia atual (dias protegidos por escudo nao contam).
  final int current;
  final int best;

  /// Escudos disponiveis (0..2).
  final int shields;
  final bool loggedToday;

  /// Primeiro dia da sequencia atual.
  final DateTime? startedOn;

  /// Dias sem registro salvos por escudo.
  final List<DateTime> protectedDays;
}

abstract final class StreakCalculator {
  static const maxShields = 2;
  static const daysPerShield = 7;

  /// Calcula a sequencia a partir dos dias com registro. Hoje ainda esta
  /// aberto: nao registrar hoje nao quebra nada.
  static StreakStatus compute(Set<String> loggedDayKeys, DateTime today) {
    if (loggedDayKeys.isEmpty) {
      return StreakStatus.empty;
    }
    final todayDay = LocalDay.of(today);
    final sorted = loggedDayKeys.toList()..sort();
    var day = LocalDay.parse(sorted.first);
    if (day.isAfter(todayDay)) {
      return StreakStatus.empty;
    }
    var current = 0;
    var best = 0;
    var shields = 0;
    var run = 0;
    DateTime? startedOn;
    var protectedDays = <DateTime>[];
    final loggedToday = loggedDayKeys.contains(LocalDay.key(todayDay));

    while (day.isBefore(todayDay) || (loggedToday && day == todayDay)) {
      if (loggedDayKeys.contains(LocalDay.key(day))) {
        if (current == 0) {
          startedOn = day;
          protectedDays = [];
        }
        current++;
        run++;
        if (run == daysPerShield) {
          run = 0;
          shields = math.min(maxShields, shields + 1);
        }
      } else if (current > 0 && shields > 0) {
        shields--;
        run = 0;
        protectedDays.add(day);
      } else {
        current = 0;
        run = 0;
        startedOn = null;
        protectedDays = [];
      }
      best = math.max(best, current);
      day = LocalDay.addDays(day, 1);
    }
    return StreakStatus(
      current: current,
      best: best,
      shields: shields,
      loggedToday: loggedToday,
      startedOn: startedOn,
      protectedDays: protectedDays,
    );
  }

  /// Marcos que dao XP uma vez por sequencia.
  static const milestones = <int, int>{
    3: 25,
    7: 50,
    14: 75,
    30: 100,
    60: 150,
    100: 200,
    180: 250,
    365: 300,
  };
}

/// Rank de Constancia Nutricional (1-1000): 60% regularidade nos ultimos 90
/// dias + 40% tempo de casa (dias registrados, ate 365). Um ano inteiro de
/// registro chega a Olimpico; nao ha punicao por pausas alem da janela.
abstract final class ConsistencyRank {
  static const rankKey = 'nutrition_consistency';
  static const windowDays = 90;
  static const tenureDays = 365;

  static int score(Set<String> loggedDayKeys, DateTime today) {
    final todayDay = LocalDay.of(today);
    final windowStart = LocalDay.key(
      LocalDay.addDays(todayDay, -(windowDays - 1)),
    );
    final todayKey = LocalDay.key(todayDay);
    final inWindow = loggedDayKeys
        .where(
          (k) => k.compareTo(windowStart) >= 0 && k.compareTo(todayKey) <= 0,
        )
        .length;
    final tenure = loggedDayKeys
        .where((k) => k.compareTo(todayKey) <= 0)
        .length;
    final f =
        0.6 * (inWindow / windowDays) + 0.4 * math.min(1, tenure / tenureDays);
    return (1 + 999 * f).round().clamp(1, 1000);
  }

  static RankPosition position(Set<String> loggedDayKeys, DateTime today) {
    return RankPosition.fromScore(score(loggedDayKeys, today));
  }
}

/// Fotografia de um dia para regras e desafios.
final class DaySnapshot {
  const DaySnapshot({
    required this.day,
    required this.slotKeys,
    required this.sources,
    required this.kcal,
    required this.proteinG,
    required this.fiberG,
    required this.targetKcal,
    required this.targetProteinG,
    required this.targetFiberG,
    required this.weighedIn,
  });

  final DateTime day;

  /// Refeicoes com pelo menos 1 item.
  final Set<String> slotKeys;

  /// Origens dos itens (`voice`, `favorite`, `combo`, `copy`...).
  final Set<String> sources;
  final double kcal;
  final double proteinG;
  final double fiberG;
  final int? targetKcal;
  final int? targetProteinG;
  final int? targetFiberG;
  final bool weighedIn;

  bool get hasEntries => slotKeys.isNotEmpty;

  double? get proteinRatio => targetProteinG == null || targetProteinG == 0
      ? null
      : proteinG / targetProteinG!;

  double? get fiberRatio =>
      targetFiberG == null || targetFiberG == 0 ? null : fiberG / targetFiberG!;

  double? get energyRatio =>
      targetKcal == null || targetKcal == 0 ? null : kcal / targetKcal!;
}

final class WeekSnapshot {
  const WeekSnapshot({
    required this.weekStart,
    required this.loggedDays,
    required this.weighIns,
    required this.measured,
    required this.photographed,
  });

  final DateTime weekStart;
  final int loggedDays;
  final int weighIns;
  final bool measured;
  final bool photographed;
}

enum QuestPeriod { daily, weekly }

/// Desafio leve. Nenhum desafio pede comer menos.
enum QuestKind {
  logBreakfast(
    'log_breakfast',
    'Registre o café da manhã',
    QuestPeriod.daily,
    'nutrition',
  ),
  logThreeMeals(
    'log_3_meals',
    'Registre 3 refeições',
    QuestPeriod.daily,
    'nutrition',
  ),
  fiber80(
    'fiber_80',
    'Atinja 80% da meta de fibras',
    QuestPeriod.daily,
    'nutrition',
  ),
  protein90(
    'protein_90',
    'Atinja 90% da meta de proteína',
    QuestPeriod.daily,
    'nutrition',
  ),
  useVoice(
    'use_voice',
    'Use o registro por voz 1x',
    QuestPeriod.daily,
    'nutrition',
  ),
  repeatMeal(
    'repeat_meal',
    'Repita uma refeição (favorito, combo ou cópia)',
    QuestPeriod.daily,
    'nutrition',
  ),
  logSixOfSeven(
    'log_6_of_7',
    'Registre refeições em 6 dos 7 dias',
    QuestPeriod.weekly,
    'nutrition',
  ),
  weighInWeek(
    'weigh_in_week',
    'Registre seu peso na semana',
    QuestPeriod.weekly,
    'body',
  );

  const QuestKind(this.key, this.title, this.period, this.domain);

  final String key;
  final String title;
  final QuestPeriod period;
  final String domain;

  int get xp => period == QuestPeriod.daily ? 20 : 60;
}

final class QuestProgress {
  const QuestProgress({
    required this.kind,
    required this.current,
    required this.target,
    required this.periodKey,
  });

  final QuestKind kind;
  final double current;
  final double target;

  /// Dia (`YYYY-MM-DD`) ou inicio da semana.
  final String periodKey;

  bool get completed => current >= target;

  double get ratio => target <= 0 ? 1 : (current / target).clamp(0.0, 1.0);

  String get referenceId => '$periodKey:${kind.key}';
}

abstract final class QuestCatalog {
  static final _epochMonday = DateTime(2024);

  /// 3 desafios do dia, um de cada familia (registro, qualidade, habito),
  /// rotacionando pela data.
  static List<QuestKind> dailyFor(DateTime day) {
    final d = LocalDay.of(day).difference(_epochMonday).inDays;
    return [
      [QuestKind.logBreakfast, QuestKind.logThreeMeals][d % 2],
      [QuestKind.fiber80, QuestKind.protein90][(d ~/ 2) % 2],
      [QuestKind.useVoice, QuestKind.repeatMeal][(d ~/ 3) % 2],
    ];
  }

  static const weekly = [QuestKind.logSixOfSeven, QuestKind.weighInWeek];

  static QuestProgress evaluate(
    QuestKind kind,
    DaySnapshot day,
    WeekSnapshot week,
  ) {
    final dayKey = LocalDay.key(day.day);
    final weekKey = LocalDay.key(week.weekStart);
    QuestProgress daily(double current, double target) => QuestProgress(
      kind: kind,
      current: current,
      target: target,
      periodKey: dayKey,
    );
    QuestProgress weeklyOf(double current, double target) => QuestProgress(
      kind: kind,
      current: current,
      target: target,
      periodKey: weekKey,
    );
    return switch (kind) {
      QuestKind.logBreakfast => daily(
        day.slotKeys.contains('breakfast') ? 1 : 0,
        1,
      ),
      QuestKind.logThreeMeals => daily(day.slotKeys.length.toDouble(), 3),
      QuestKind.fiber80 => daily(day.fiberRatio ?? 0, 0.8),
      QuestKind.protein90 => daily(day.proteinRatio ?? 0, 0.9),
      QuestKind.useVoice => daily(day.sources.contains('voice') ? 1 : 0, 1),
      QuestKind.repeatMeal => daily(
        day.sources.any((s) => const {'favorite', 'combo', 'copy'}.contains(s))
            ? 1
            : 0,
        1,
      ),
      QuestKind.logSixOfSeven => weeklyOf(week.loggedDays.toDouble(), 6),
      QuestKind.weighInWeek => weeklyOf(week.weighIns > 0 ? 1 : 0, 1),
    };
  }
}

/// Uma recompensa candidata.
final class XpAward {
  const XpAward({
    required this.eventType,
    required this.referenceId,
    required this.xp,
    required this.domain,
    required this.localDate,
    required this.label,
  });

  final String eventType;
  final String referenceId;
  final int xp;
  final String domain;
  final String localDate;

  /// Texto curto para a comemoracao.
  final String label;
}

/// Regras de XP. Regra de ouro: nada pontua comer menos que a meta. O que
/// rende XP e registrar, proteina/fibras suficientes, energia dentro da
/// faixa equilibrada (90-110%) e habitos.
abstract final class XpRules {
  /// Teto diario anti-spam (por dia de referencia).
  static const dailyCap = 300;

  /// Registro retroativo vale XP ate 7 dias atras.
  static const retroactiveDays = 7;

  static List<XpAward> forDay(DaySnapshot day, WeekSnapshot week) {
    final dayKey = LocalDay.key(day.day);
    final weekKey = LocalDay.key(week.weekStart);
    final awards = <XpAward>[];
    void add(
      String type,
      String ref,
      int xp,
      String label, {
      String domain = 'nutrition',
      String? localDate,
    }) {
      awards.add(
        XpAward(
          eventType: type,
          referenceId: ref,
          xp: xp,
          domain: domain,
          localDate: localDate ?? dayKey,
          label: label,
        ),
      );
    }

    for (final slot in day.slotKeys.toList()..sort()) {
      add('meal_slot_logged', '$dayKey:$slot', 10, 'Refeição registrada');
    }
    final fullDay = day.slotKeys.length >= 3;
    if (fullDay) {
      add('day_logged', dayKey, 20, 'Dia registrado');
    }
    if ((day.proteinRatio ?? 0) >= 0.9) {
      add('protein_goal', dayKey, 15, 'Proteína em dia');
    }
    if ((day.fiberRatio ?? 0) >= 0.8) {
      add('fiber_goal', dayKey, 15, 'Fibras em dia');
    }
    final energy = day.energyRatio;
    if (fullDay && energy != null && energy >= 0.9 && energy <= 1.1) {
      add('energy_balanced', dayKey, 10, 'Energia equilibrada');
    }
    if (day.sources.contains('voice')) {
      add('voice_logged', dayKey, 5, 'Registro por voz');
    }
    if (day.weighedIn) {
      add('weigh_in', dayKey, 10, 'Pesagem', domain: 'body');
    }
    if (week.measured) {
      add('measurements', weekKey, 15, 'Medidas da semana', domain: 'body');
    }
    if (week.photographed) {
      add('progress_photo', weekKey, 15, 'Foto da semana', domain: 'body');
    }
    for (final kind in [
      ...QuestCatalog.dailyFor(day.day),
      ...QuestCatalog.weekly,
    ]) {
      final progress = QuestCatalog.evaluate(kind, day, week);
      if (progress.completed) {
        add(
          kind.period == QuestPeriod.daily ? 'quest_daily' : 'quest_weekly',
          progress.referenceId,
          kind.xp,
          'Desafio: ${kind.title}',
          domain: kind.domain,
        );
      }
    }
    return awards;
  }

  static List<XpAward> forStreak(StreakStatus streak, DateTime today) {
    final start = streak.startedOn;
    if (start == null) {
      return const [];
    }
    return [
      for (final MapEntry(key: days, value: xp)
          in StreakCalculator.milestones.entries)
        if (streak.current >= days)
          XpAward(
            eventType: 'streak_milestone',
            referenceId: '$days:${LocalDay.key(start)}',
            xp: xp,
            domain: 'nutrition',
            localDate: LocalDay.key(today),
            label: 'Sequência de $days dias',
          ),
    ];
  }
}
