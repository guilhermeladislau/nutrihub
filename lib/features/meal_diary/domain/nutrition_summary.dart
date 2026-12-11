import 'package:nutrihub/features/food_catalog/domain/food.dart';

/// Totais de um dia do diario.
final class DayTotals {
  const DayTotals({
    required this.localDate,
    required this.nutrients,
    required this.entryCount,
  });

  final String localDate;
  final NutrientAmounts nutrients;
  final int entryCount;

  bool get hasEntries => entryCount > 0;
}

/// Situacao do saldo energetico do dia, sem tom punitivo.
///
/// Oscilacoes de ate 10% em torno da meta contam como equilibrio.
enum EnergyBalanceStatus {
  open('EM ABERTO'),
  underway('EM ANDAMENTO'),
  balanced('EQUILIBRADO'),
  above('ACIMA DA META');

  const EnergyBalanceStatus(this.label);

  final String label;

  static const double tolerance = 0.10;

  static EnergyBalanceStatus classify({
    required double consumedKcal,
    required double targetKcal,
  }) {
    if (consumedKcal <= 0) {
      return open;
    }
    if (targetKcal <= 0) {
      return underway;
    }
    final ratio = consumedKcal / targetKcal;
    if (ratio < 1 - tolerance) {
      return underway;
    }
    if (ratio <= 1 + tolerance) {
      return balanced;
    }
    return above;
  }
}

/// Media semanal/mensal: considera so dias com registro.
final class PeriodSummary {
  const PeriodSummary({
    required this.days,
    required this.loggedDays,
    required this.averages,
  });

  factory PeriodSummary.fromDays(List<DayTotals> days) {
    final logged = days.where((d) => d.hasEntries).toList();
    if (logged.isEmpty) {
      return PeriodSummary(
        days: days,
        loggedDays: 0,
        averages: NutrientAmounts.zero,
      );
    }
    final sum = logged.fold(
      NutrientAmounts.zero,
      (acc, day) => acc + day.nutrients,
    );
    final n = logged.length.toDouble();
    return PeriodSummary(
      days: days,
      loggedDays: logged.length,
      averages: NutrientAmounts(
        kcal: sum.kcal / n,
        proteinG: sum.proteinG / n,
        carbsG: sum.carbsG / n,
        fatG: sum.fatG / n,
        fiberG: sum.fiberG / n,
        sodiumMg: sum.sodiumMg == null ? null : sum.sodiumMg! / n,
      ),
    );
  }

  final List<DayTotals> days;
  final int loggedDays;
  final NutrientAmounts averages;

  /// Distribuicao da energia por macro (4/4/9), em fracoes que somam 1.
  ({double protein, double carbs, double fat}) get macroEnergyShare {
    final p = averages.proteinG * 4;
    final c = averages.carbsG * 4;
    final f = averages.fatG * 9;
    final total = p + c + f;
    if (total <= 0) {
      return (protein: 0, carbs: 0, fat: 0);
    }
    return (protein: p / total, carbs: c / total, fat: f / total);
  }
}
