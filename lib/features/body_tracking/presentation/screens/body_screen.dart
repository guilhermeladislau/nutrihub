import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/body_tracking/domain/body_models.dart';
import 'package:nutrihub/features/body_tracking/presentation/controllers/body_providers.dart';
import 'package:nutrihub/features/body_tracking/presentation/widgets/body_entry_sheets.dart';
import 'package:nutrihub/features/body_tracking/presentation/widgets/progress_photos_panel.dart';
import 'package:nutrihub/features/body_tracking/presentation/widgets/weight_trend_chart.dart';
import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/time/local_day.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';
import 'package:nutrihub/shared/widgets/split_flap_metric_board.dart';

String _kg(double value) => formatDecimalPtBr(value, fractionDigits: 1);

String _date(DateTime day) =>
    '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}';

/// Aba Corpo (Modulo 5): peso com tendencia, medidas e fotos.
class BodyScreen extends ConsumerWidget {
  const BodyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final body = ref.watch(currentBodyContextProvider);
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;

    final weightPanel = const _WeightPanel();
    final measurementsPanel = const _MeasurementsPanel();
    const photosPanel = ProgressPhotosPanel();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Corpo'),
        actions: [
          IconButton(
            key: const Key('body_add_measurements_button'),
            tooltip: 'Registrar medidas',
            onPressed: () => unawaited(
              showMeasurementsSheet(context, previous: body.latestMeasurements),
            ),
            icon: const Icon(Icons.straighten_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('body_add_weight_fab'),
        // As abas ficam vivas no shell: tags unicas evitam conflito de Hero.
        heroTag: 'body_add_weight_fab',
        onPressed: () => unawaited(
          showWeightEntrySheet(context, lastWeight: body.latestWeightKg),
        ),
        icon: const Icon(Icons.monitor_weight_outlined),
        label: const Text('Pesar'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _BodyHeadline(),
                          const SizedBox(height: 12),
                          weightPanel,
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          measurementsPanel,
                          const SizedBox(height: 12),
                          photosPanel,
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _BodyHeadline(),
                    const SizedBox(height: 12),
                    weightPanel,
                    const SizedBox(height: 12),
                    measurementsPanel,
                    const SizedBox(height: 12),
                    photosPanel,
                  ],
                ),
        ),
      ),
    );
  }
}

/// Tendencia, ultima balanca e ritmo semanal.
class _BodyHeadline extends ConsumerWidget {
  const _BodyHeadline();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final body = ref.watch(currentBodyContextProvider);
    final goal = ref.watch(currentProfileProvider).value?.goal;
    final rate = body.weeklyRateKg;

    final (rateText, rateColor, rateStatus) = switch (rate) {
      null => ('—', colorScheme.onSurfaceVariant, 'Poucos dados'),
      final r => (
        '${r > 0 ? '+' : ''}${formatDecimalPtBr(r, fractionDigits: 2)}',
        _rateColor(r, goal, tokens),
        _rateLabel(r, goal),
      ),
    };

    Widget metric(
      String label,
      String value,
      String unit,
      Key key, {
      Color? accent,
    }) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.condensedHeader(
                context,
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 6),
            SplitFlapCell(
              key: key,
              valueText: value,
              unitText: unit,
              minWidth: 0,
              fontSize: 20,
              accentColor: accent,
            ),
          ],
        ),
      );
    }

    return ConcoursePanel(
      key: const Key('body_headline'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              metric(
                'Tendência',
                body.trendWeightKg == null ? '—' : _kg(body.trendWeightKg!),
                'kg',
                const Key('body_trend_value'),
                accent: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              metric(
                'Balança',
                body.latestWeightKg == null ? '—' : _kg(body.latestWeightKg!),
                'kg',
                const Key('body_scale_value'),
              ),
              const SizedBox(width: 8),
              metric(
                'Ritmo',
                rateText,
                'kg/sem',
                const Key('body_rate_value'),
                accent: rate == null ? null : rateColor,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              SignalLamp(color: rateColor, size: 10),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  rateStatus,
                  key: const Key('body_rate_status'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          if (body.leanMassKg != null) ...[
            const SizedBox(height: 4),
            Text(
              'Massa magra estimada: ${_kg(body.leanMassKg!)} kg '
              '(${formatDecimalPtBr(body.bodyFatPercent!, fractionDigits: 1)}% de gordura)',
              key: const Key('body_lean_mass'),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  /// Faixa estavel (+-0,15 kg/sem), comparada pelo valor exibido.
  static bool _isStable(double rate) => (rate * 100).round().abs() < 15;

  static Color _rateColor(double rate, GoalType? goal, ConcourseThemeTokens t) {
    if (_isStable(rate)) {
      return goal == GoalType.maintain || goal == null
          ? t.signalEmerald
          : t.signalCyan;
    }
    return switch (goal) {
      GoalType.cut => rate < -1.2 || rate > 0 ? t.signalAmber : t.signalEmerald,
      GoalType.bulk => rate > 0.6 || rate < 0 ? t.signalAmber : t.signalEmerald,
      GoalType.maintain || null => t.signalCyan,
    };
  }

  static String _rateLabel(double rate, GoalType? goal) {
    final abs = formatDecimalPtBr(rate.abs(), fractionDigits: 2);
    if (_isStable(rate)) {
      return goal == GoalType.maintain
          ? 'Peso estável — alinhado com manter.'
          : 'Peso estável na última semana.';
    }
    final direction = rate < 0 ? 'Perdendo' : 'Ganhando';
    final base = '$direction $abs kg por semana pela tendência';
    return switch (goal) {
      GoalType.cut when rate < -1.2 =>
        '$base — rápido demais; risco de perder massa magra.',
      GoalType.cut when rate < 0 => '$base — no rumo de emagrecer.',
      GoalType.bulk when rate > 0.6 =>
        '$base — rápido demais; tende a acumular gordura.',
      GoalType.bulk when rate > 0 => '$base — no rumo de ganhar massa.',
      _ => '$base.',
    };
  }
}

class _WeightPanel extends ConsumerStatefulWidget {
  const _WeightPanel();

  @override
  ConsumerState<_WeightPanel> createState() => _WeightPanelState();
}

class _WeightPanelState extends ConsumerState<_WeightPanel> {
  TrendRange _range = TrendRange.month;

  @override
  Widget build(BuildContext context) {
    final points = ref.watch(weightTrendProvider);
    final entries = ref.watch(weightEntriesProvider).value ?? const [];
    final today = ref.read(bodyActionsProvider).today;
    final visible = _range.apply(points, today);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return ConcoursePanel(
      key: const Key('weight_panel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(
            title: 'Peso e tendência',
            subtitle:
                'Pontos = balança. Linha = média móvel exponencial de 7 dias.',
          ),
          const SizedBox(height: 10),
          SegmentedButton<TrendRange>(
            key: const Key('trend_range_selector'),
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 4),
              ),
            ),
            segments: [
              for (final range in TrendRange.values)
                ButtonSegment(
                  value: range,
                  label: Text(
                    range.label,
                    key: Key('trend_range_${range.name}'),
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
            ],
            selected: {_range},
            onSelectionChanged: (s) => setState(() => _range = s.first),
          ),
          const SizedBox(height: 12),
          WeightTrendChart(points: visible),
          if (entries.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'ÚLTIMAS PESAGENS',
              style: AppTextStyles.condensedHeader(
                context,
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            for (final point in points.reversed.take(5))
              _WeighInRow(
                point: point,
                entry: entries.firstWhere(
                  (e) => LocalDay.isSameDay(e.day, point.day),
                ),
                today: today,
              ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Toque em "Pesar" para começar. Uma pesagem por dia; pesar de '
                'novo no mesmo dia corrige o valor.',
                style: textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _WeighInRow extends ConsumerWidget {
  const _WeighInRow({
    required this.point,
    required this.entry,
    required this.today,
  });

  final TrendPoint point;
  final WeightEntry entry;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      key: Key('weigh_in_${LocalDay.key(point.day)}'),
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              LocalDay.relativeLabel(point.day, today: today),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium,
            ),
          ),
          Text(
            '${_kg(point.weightKg)} kg',
            style: AppTextStyles.tabularNumber(context, fontSize: 15),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 72,
            child: Text(
              '↳ ${_kg(point.trendKg)}',
              textAlign: TextAlign.end,
              style: AppTextStyles.tabularNumber(
                context,
                fontSize: 13,
                color: colorScheme.primary,
              ),
            ),
          ),
          IconButton(
            key: Key('weigh_in_delete_${LocalDay.key(point.day)}'),
            tooltip: 'Apagar pesagem',
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                unawaited(ref.read(bodyActionsProvider).deleteWeight(entry.id)),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

class _MeasurementsPanel extends ConsumerStatefulWidget {
  const _MeasurementsPanel();

  @override
  ConsumerState<_MeasurementsPanel> createState() => _MeasurementsPanelState();
}

class _MeasurementsPanelState extends ConsumerState<_MeasurementsPanel> {
  String? _beforeKey;
  String? _afterKey;

  @override
  Widget build(BuildContext context) {
    final sets = ref.watch(measurementSetsProvider).value ?? const [];
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);
    final keys = [for (final s in sets) LocalDay.key(s.day)];
    final before = keys.contains(_beforeKey) ? _beforeKey : keys.firstOrNull;
    final after = keys.contains(_afterKey) ? _afterKey : keys.lastOrNull;
    MeasurementSet? setFor(String? key) =>
        sets.where((s) => LocalDay.key(s.day) == key).firstOrNull;
    final beforeSet = setFor(before);
    final afterSet = setFor(after);
    final rows = beforeSet == null || afterSet == null
        ? const <MeasurementDelta>[]
        : MeasurementComparison.compare(beforeSet, afterSet);

    DropdownButton<String> picker(
      String id,
      String? value,
      ValueChanged<String> onChanged,
    ) {
      return DropdownButton<String>(
        key: Key(id),
        isExpanded: true,
        value: value,
        items: [
          for (final k in keys)
            DropdownMenuItem(
              value: k,
              child: Text('${_date(LocalDay.parse(k))}/${k.substring(2, 4)}'),
            ),
        ],
        onChanged: (k) {
          if (k != null) {
            onChanged(k);
          }
        },
      );
    }

    return ConcoursePanel(
      key: const Key('measurements_panel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConcourseSectionHeader(
            title: 'Medidas',
            subtitle: sets.isEmpty
                ? 'Cintura e quadril contam mais que o peso na recomposição.'
                : 'Compare duas datas. Valores em cm.',
            trailing: IconButton(
              key: const Key('measurements_add_button'),
              tooltip: 'Registrar medidas',
              onPressed: () => unawaited(
                showMeasurementsSheet(
                  context,
                  previous: ref
                      .read(currentBodyContextProvider)
                      .latestMeasurements,
                ),
              ),
              icon: const Icon(Icons.add_rounded),
            ),
          ),
          if (sets.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Nenhuma medida registrada.',
                style: textTheme.bodySmall,
              ),
            )
          else ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: picker(
                    'measure_compare_before',
                    before,
                    (k) => setState(() => _beforeKey = k),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.arrow_forward_rounded, size: 18),
                ),
                Expanded(
                  child: picker(
                    'measure_compare_after',
                    after,
                    (k) => setState(() => _afterKey = k),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            for (final row in rows)
              Padding(
                key: Key('measure_row_${row.site.key}'),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        row.site.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(
                      width: 52,
                      child: Text(
                        row.before == null ? '—' : _kg(row.before!),
                        textAlign: TextAlign.end,
                        style: AppTextStyles.tabularNumber(
                          context,
                          fontSize: 14,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 52,
                      child: Text(
                        row.after == null ? '—' : _kg(row.after!),
                        textAlign: TextAlign.end,
                        style: AppTextStyles.tabularNumber(
                          context,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 60,
                      child: Text(
                        row.delta == null
                            ? ''
                            : '${row.delta! > 0 ? '+' : ''}${_kg(row.delta!)}',
                        key: Key('measure_delta_${row.site.key}'),
                        textAlign: TextAlign.end,
                        style: AppTextStyles.tabularNumber(
                          context,
                          fontSize: 14,
                          color: row.delta == null || row.delta!.abs() < 0.05
                              ? colorScheme.onSurfaceVariant
                              : tokens.signalCyan,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
