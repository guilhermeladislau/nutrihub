import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/features/body_tracking/domain/body_models.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/time/local_day.dart';

/// Peso da balanca (pontos discretos) + tendencia suavizada (linha).
class WeightTrendChart extends StatelessWidget {
  const WeightTrendChart({required this.points, super.key});

  final List<TrendPoint> points;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (points.length < 2) {
      return SizedBox(
        height: 96,
        child: Center(
          child: Text(
            'Registre pelo menos 2 pesagens para ver a linha de tendência.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final origin = points.first.day;
    double x(DateTime day) => day.difference(origin).inDays.toDouble();
    final values = [
      for (final p in points) ...[p.weightKg, p.trendKg],
    ];
    final minY = (values.reduce(math.min) - 0.6).floorToDouble();
    final maxY = (values.reduce(math.max) + 0.6).ceilToDouble();
    final spanX = math.max(1, x(points.last.day));
    final labelStep = math.max(1, (spanX / 4).ceil()).toDouble();
    final yStep = math.max(0.5, ((maxY - minY) / 4).ceilToDouble());

    Widget bottom(double value, TitleMeta meta) {
      if (value % labelStep != 0 && value != meta.max) {
        return const SizedBox.shrink();
      }
      final day = LocalDay.addDays(origin, value.round());
      return SideTitleWidget(
        meta: meta,
        child: Text(
          '${day.day}/${day.month}',
          style: textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    Widget left(double value, TitleMeta meta) {
      return SideTitleWidget(
        meta: meta,
        child: Text(
          formatDecimalPtBr(value, fractionDigits: 0),
          style: textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
    }

    return Semantics(
      label:
          'Gráfico de peso: tendência atual '
          '${formatDecimalPtBr(points.last.trendKg, fractionDigits: 1)} kg',
      child: SizedBox(
        key: const Key('weight_trend_chart'),
        height: 220,
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: spanX.toDouble(),
            minY: minY,
            maxY: maxY,
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: yStep,
              getDrawingHorizontalLine: (_) =>
                  FlLine(color: tokens.ruleColor, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 34,
                  interval: yStep,
                  getTitlesWidget: left,
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 26,
                  interval: 1,
                  getTitlesWidget: bottom,
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => tokens.panelSurface,
                getTooltipItems: (spots) => [
                  for (final s in spots)
                    LineTooltipItem(
                      '${s.barIndex == 0 ? 'Balança' : 'Tendência'} '
                      '${formatDecimalPtBr(s.y, fractionDigits: 1)} kg',
                      textTheme.labelSmall!.copyWith(
                        color: s.barIndex == 0
                            ? colorScheme.onSurfaceVariant
                            : colorScheme.primary,
                      ),
                    ),
                ],
              ),
            ),
            lineBarsData: [
              // Balanca: so pontos, discretos.
              LineChartBarData(
                spots: [for (final p in points) FlSpot(x(p.day), p.weightKg)],
                barWidth: 0,
                color: Colors.transparent,
                dotData: FlDotData(
                  getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                    radius: 3,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                    strokeWidth: 0,
                  ),
                ),
              ),
              // Tendencia: a linha que importa.
              LineChartBarData(
                spots: [for (final p in points) FlSpot(x(p.day), p.trendKg)],
                isCurved: true,
                preventCurveOverShooting: true,
                barWidth: 3,
                color: colorScheme.primary,
                dotData: const FlDotData(show: false),
              ),
            ],
          ),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 250),
        ),
      ),
    );
  }
}
