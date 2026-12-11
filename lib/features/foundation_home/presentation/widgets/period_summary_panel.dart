import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/meal_diary/domain/nutrition_summary.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/time/local_day.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Visao semanal/mensal: media de calorias (so dias com registro) e
/// distribuicao de energia por macro.
class PeriodSummaryPanel extends ConsumerStatefulWidget {
  const PeriodSummaryPanel({
    required this.today,
    required this.targets,
    super.key,
  });

  final DateTime today;
  final MacroTargets targets;

  @override
  ConsumerState<PeriodSummaryPanel> createState() => _PeriodSummaryPanelState();
}

class _PeriodSummaryPanelState extends ConsumerState<PeriodSummaryPanel> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final days =
        ref
            .watch(
              periodTotalsProvider((
                endKey: LocalDay.key(widget.today),
                days: _days,
              )),
            )
            .value ??
        const <DayTotals>[];
    final summary = PeriodSummary.fromDays(days);
    final share = summary.macroEnergyShare;
    final avg = summary.averages;
    final targetKcal = widget.targets.kcal;
    final status = EnergyBalanceStatus.classify(
      consumedKcal: avg.kcal,
      targetKcal: targetKcal.toDouble(),
    );

    final statusColor = switch (status) {
      EnergyBalanceStatus.balanced => tokens.signalEmerald,
      EnergyBalanceStatus.above => tokens.signalAmber,
      _ => tokens.signalCyan,
    };

    return ConcoursePanel(
      key: const Key('period_summary_panel'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(
            title: 'Média do Período',
            subtitle: 'Considera só os dias com registro.',
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            key: const Key('period_selector'),
            segments: const [
              ButtonSegment(value: 7, label: Text('7 dias')),
              ButtonSegment(value: 30, label: Text('30 dias')),
            ],
            selected: {_days},
            onSelectionChanged: (value) => setState(() => _days = value.first),
          ),
          const SizedBox(height: 14),
          if (summary.loggedDays == 0)
            Text(
              'Sem registros neste período ainda.',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatThousandsPtBr(avg.kcal.round()),
                  key: const Key('period_avg_kcal'),
                  style: AppTextStyles.tabularNumber(context, fontSize: 30),
                ),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    'KCAL/DIA',
                    style: AppTextStyles.condensedHeader(
                      context,
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                SignalLamp(color: statusColor),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    status.label,
                    key: const Key('period_status_label'),
                    style: AppTextStyles.condensedHeader(
                      context,
                      fontSize: 12,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${summary.loggedDays} de $_days dias com registro · '
              'meta ${formatThousandsPtBr(targetKcal)} kcal',
              key: const Key('period_logged_days'),
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            _MacroShareBar(
              protein: share.protein,
              carbs: share.carbs,
              fat: share.fat,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _ShareLegend(
                  color: tokens.signalEmerald,
                  label: 'Proteína',
                  value: share.protein,
                  grams: avg.proteinG,
                ),
                _ShareLegend(
                  color: tokens.signalCyan,
                  label: 'Carboidrato',
                  value: share.carbs,
                  grams: avg.carbsG,
                ),
                _ShareLegend(
                  color: tokens.signalAmber,
                  label: 'Gordura',
                  value: share.fat,
                  grams: avg.fatG,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Fibras: ${formatDecimalPtBr(avg.fiberG, fractionDigits: 0)} g/dia '
              '(meta ${widget.targets.fiberG} g)',
              style: textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _MacroShareBar extends StatelessWidget {
  const _MacroShareBar({
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  final double protein;
  final double carbs;
  final double fat;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    int flex(double v) => (v * 1000).round().clamp(1, 1000);
    return Semantics(
      label:
          'Energia: proteína ${(protein * 100).round()}%, '
          'carboidrato ${(carbs * 100).round()}%, gordura ${(fat * 100).round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 12,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: flex(protein),
                child: ColoredBox(color: tokens.signalEmerald),
              ),
              const SizedBox(width: 2),
              Expanded(
                flex: flex(carbs),
                child: ColoredBox(color: tokens.signalCyan),
              ),
              const SizedBox(width: 2),
              Expanded(
                flex: flex(fat),
                child: ColoredBox(color: tokens.signalAmber),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShareLegend extends StatelessWidget {
  const _ShareLegend({
    required this.color,
    required this.label,
    required this.value,
    required this.grams,
  });

  final Color color;
  final String label;
  final double value;
  final double grams;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SignalLamp(color: color),
              const SizedBox(width: 6),
              Text(
                '${(value * 100).round()}%',
                style: AppTextStyles.tabularNumber(context, fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '$label · ${formatDecimalPtBr(grams, fractionDigits: 0)} g',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
