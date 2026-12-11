import 'dart:math' as math;

import 'package:nutrihub/shared/time/local_day.dart';

/// Pesagem de um dia.
final class WeightEntry {
  const WeightEntry({
    required this.id,
    required this.day,
    required this.weightKg,
    this.bodyFatPercent,
    this.note,
  });

  final String id;
  final DateTime day;
  final double weightKg;
  final double? bodyFatPercent;
  final String? note;
}

/// Ponto do grafico: peso da balanca + tendencia suavizada.
final class TrendPoint {
  const TrendPoint({
    required this.day,
    required this.weightKg,
    required this.trendKg,
  });

  final DateTime day;
  final double weightKg;
  final double trendKg;
}

/// Media Movel Exponencial de 7 dias, ciente de dias sem pesagem: um
/// intervalo de N dias aplica o fator de suavizacao N vezes. Filtra as
/// oscilacoes de agua (pos-refeicao livre, treino pesado, sal).
abstract final class WeightTrend {
  static const windowDays = 7;

  /// `alpha = 2 / (N + 1)`.
  static double get alpha => 2 / (windowDays + 1);

  static List<TrendPoint> compute(List<WeightEntry> entries) {
    final sorted = [...entries]..sort((a, b) => a.day.compareTo(b.day));
    final points = <TrendPoint>[];
    double? trend;
    DateTime? previous;
    for (final entry in sorted) {
      final day = LocalDay.of(entry.day);
      if (trend == null || previous == null) {
        trend = entry.weightKg;
      } else {
        final gap = math.max(1, day.difference(previous).inDays);
        final k = 1 - math.pow(1 - alpha, gap).toDouble();
        trend = trend + k * (entry.weightKg - trend);
      }
      previous = day;
      points.add(
        TrendPoint(day: day, weightKg: entry.weightKg, trendKg: trend),
      );
    }
    return points;
  }

  /// Variacao da tendencia em kg por semana (negativo = perdendo).
  /// `null` com menos de 3 dias de historico.
  static double? weeklyRate(List<TrendPoint> points) {
    if (points.length < 2) {
      return null;
    }
    final last = points.last;
    final target = LocalDay.addDays(last.day, -7);
    TrendPoint? reference;
    for (final p in points) {
      if (!p.day.isAfter(target)) {
        reference = p;
      }
    }
    reference ??= points.first;
    final days = last.day.difference(reference.day).inDays;
    if (days < 3) {
      return null;
    }
    return (last.trendKg - reference.trendKg) / days * 7;
  }
}

/// Filtros do grafico de evolucao.
enum TrendRange {
  week('7d', 7),
  month('30d', 30),
  quarter('90d', 90),
  year('1 ano', 365),
  all('Tudo', null);

  const TrendRange(this.label, this.days);

  final String label;
  final int? days;

  List<TrendPoint> apply(List<TrendPoint> points, DateTime today) {
    final limit = days;
    if (limit == null) {
      return points;
    }
    final start = LocalDay.addDays(LocalDay.of(today), -(limit - 1));
    return points.where((p) => !p.day.isBefore(start)).toList();
  }
}

/// Locais de circunferencia (fita metrica, lado dominante).
enum BodySite {
  neck('neck', 'Pescoço'),
  chest('chest', 'Tórax/peitoral'),
  waist('waist', 'Cintura'),
  abdomen('abdomen', 'Abdômen'),
  hip('hip', 'Quadril'),
  armRelaxed('arm_relaxed', 'Braço relaxado'),
  armFlexed('arm_flexed', 'Braço contraído'),
  thigh('thigh', 'Coxa'),
  calf('calf', 'Panturrilha');

  const BodySite(this.key, this.label);

  final String key;
  final String label;

  static BodySite? fromKey(String key) {
    for (final site in values) {
      if (site.key == key) {
        return site;
      }
    }
    return null;
  }
}

/// Medidas de um dia.
final class MeasurementSet {
  const MeasurementSet({required this.day, required this.valuesCm});

  final DateTime day;
  final Map<BodySite, double> valuesCm;
}

/// Linha da comparacao entre duas datas.
typedef MeasurementDelta = ({
  BodySite site,
  double? before,
  double? after,
  double? delta,
});

abstract final class MeasurementComparison {
  static List<MeasurementDelta> compare(
    MeasurementSet before,
    MeasurementSet after,
  ) {
    return [
      for (final site in BodySite.values)
        if (before.valuesCm.containsKey(site) ||
            after.valuesCm.containsKey(site))
          (
            site: site,
            before: before.valuesCm[site],
            after: after.valuesCm[site],
            delta:
                before.valuesCm[site] != null && after.valuesCm[site] != null
                ? after.valuesCm[site]! - before.valuesCm[site]!
                : null,
          ),
    ];
  }
}

/// Poses guiadas das fotos de progresso.
enum PhotoPose {
  front('front', 'Frente', 'De frente, braços soltos ao lado do corpo.'),
  side('side', 'Perfil', 'De lado (direito), postura natural.'),
  back('back', 'Costas', 'De costas, mesma distância e luz das outras.');

  const PhotoPose(this.key, this.label, this.guide);

  final String key;
  final String label;
  final String guide;

  static PhotoPose fromKey(String key) {
    return values.firstWhere((p) => p.key == key, orElse: () => front);
  }
}

/// Metadados de uma foto (os bytes sao carregados sob demanda).
final class ProgressPhoto {
  const ProgressPhoto({
    required this.id,
    required this.day,
    required this.pose,
    required this.isBackedUp,
  });

  final String id;
  final DateTime day;
  final PhotoPose pose;
  final bool isBackedUp;
}
