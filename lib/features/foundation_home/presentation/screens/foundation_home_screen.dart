import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/core/theme/rank_tiers.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';
import 'package:nutrihub/features/foundation_home/presentation/controllers/diagnostic_controller.dart';
import 'package:nutrihub/features/foundation_home/presentation/widgets/calorie_ring_panel.dart';
import 'package:nutrihub/features/foundation_home/presentation/widgets/period_summary_panel.dart';
import 'package:nutrihub/features/foundation_home/presentation/widgets/today_meals_panel.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/time/local_day.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';
import 'package:nutrihub/shared/widgets/rank_badge.dart';
import 'package:nutrihub/shared/widgets/split_flap_metric_board.dart';
import 'package:nutrihub/shared/widgets/sync_status_banner.dart';

/// Dashboard diario (Modulo 3): saldo de calorias, macros, refeicoes de hoje
/// e medias do periodo, tudo vindo do diario local.
class FoundationHomeScreen extends ConsumerWidget {
  const FoundationHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authPrivacyControllerProvider).value;
    final session = authState?.session;
    if (session == null) {
      return const SizedBox.shrink();
    }

    final connectivity = ref.watch(connectivityControllerProvider);
    final simulateRemote = ref.watch(localSyncSimulationProvider);
    final supabaseConfig = ref.watch(supabaseConfigProvider);
    final diagnostic = ref.watch(diagnosticControllerProvider);
    final eventsAsync = ref.watch(domainEventsStreamProvider(session.userId));
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);

    final today = LocalDay.of(ref.watch(diaryClockProvider)());
    final dayTotals = ref.watch(dayTotalsProvider(LocalDay.key(today))).value;
    final consumed = dayTotals?.nutrients;
    final kcal = consumed?.kcal.round() ?? 0;
    final proteinG = consumed?.proteinG.round() ?? 0;
    final carbsG = consumed?.carbsG.round() ?? 0;
    final fatG = consumed?.fatG.round() ?? 0;
    final fiberG = consumed?.fiberG.round() ?? 0;
    final entryCount = dayTotals?.entryCount ?? 0;

    // Placeholder ate o motor de gamificacao (Modulo 6).
    final rankScore = (300 + entryCount * 18).clamp(1, 1000);
    final rankPosition = RankPosition.fromScore(rankScore);

    // Metas vigentes do perfil (Modulo 1); referencia neutra so como fallback.
    final activeTargets = ref.watch(activeTargetsProvider).value;
    final targets = activeTargets?.targets ?? _referenceTargets;
    final targetPrefix = activeTargets == null ? 'Ref.' : 'Meta';
    final remainingKcal = (targets.kcal - kcal).clamp(0, targets.kcal);

    double ratio(int value, int target) => target <= 0 ? 0 : value / target;

    // Macros: "no ritmo" ate 90% da meta; nunca vermelho. Rotulos curtos
    // cabem no selo do quadro em 390px.
    (String, Color) macroStatus(int value, int target) {
      if (value <= 0) {
        return ('EM ABERTO', tokens.signalAmber);
      }
      final r = ratio(value, target);
      if (r < 0.9) {
        return ('NO RITMO', tokens.signalCyan);
      }
      if (r <= 1.1) {
        return ('EQUILIBRADO', tokens.signalEmerald);
      }
      return ('ACIMA', tokens.signalAmber);
    }

    final proteinStatus = macroStatus(proteinG, targets.proteinG);
    final carbsStatus = macroStatus(carbsG, targets.carbsG);
    final fatStatus = macroStatus(fatG, targets.fatG);

    final boardRows = [
      SplitFlapMetricRowData(
        label: 'Proteína',
        valueText: '$proteinG',
        unitText: 'G',
        targetText: '$targetPrefix ${targets.proteinG} g',
        statusLabel: proteinStatus.$1,
        statusColor: proteinStatus.$2,
        progress: ratio(proteinG, targets.proteinG),
      ),
      SplitFlapMetricRowData(
        label: 'Carboidrato',
        valueText: '$carbsG',
        unitText: 'G',
        targetText: '$targetPrefix ${targets.carbsG} g',
        statusLabel: carbsStatus.$1,
        statusColor: carbsStatus.$2,
        progress: ratio(carbsG, targets.carbsG),
      ),
      SplitFlapMetricRowData(
        label: 'Gordura',
        valueText: '$fatG',
        unitText: 'G',
        targetText: '$targetPrefix ${targets.fatG} g',
        statusLabel: fatStatus.$1,
        statusColor: fatStatus.$2,
        progress: ratio(fatG, targets.fatG),
      ),
      SplitFlapMetricRowData(
        label: 'Fibras',
        valueText: '$fiberG',
        unitText: 'G',
        targetText: '$targetPrefix ${targets.fiberG} g',
        statusLabel: fiberG >= targets.fiberG ? 'EQUILIBRADO' : 'NO RITMO',
        statusColor: fiberG >= targets.fiberG
            ? tokens.signalEmerald
            : tokens.signalCyan,
        progress: ratio(fiberG, targets.fiberG),
      ),
    ];

    final entryCountLabel = entryCount == 1 ? '1 ITEM' : '$entryCount ITENS';

    final metricBoard = SplitFlapMetricBoard(
      title: 'Macros do Dia',
      subtitle: activeTargets == null
          ? 'Meta diária de referência'
          : 'Metas vigentes do seu perfil',
      rows: boardRows,
      trailingBadge: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: tokens.recessedCell,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: tokens.ruleColor),
        ),
        child: Text(
          entryCountLabel,
          style: AppTextStyles.condensedHeader(
            context,
            fontSize: 12,
            letterSpacing: 0.7,
            color: colorScheme.primary,
          ),
        ),
      ),
    );

    final ringPanel = CalorieRingPanel(
      consumedKcal: consumed?.kcal ?? 0,
      targetKcal: targets.kcal,
      isReferenceTarget: activeTargets == null,
    );

    final todayMeals = TodayMealsPanel(today: today);

    final periodPanel = PeriodSummaryPanel(today: today, targets: targets);

    final consistencySummaryPanel = ConcoursePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConcourseSectionHeader(
            title: 'Constância',
            trailing: RankBadge(
              tier: rankPosition.tier,
              subdivision: rankPosition.subdivision,
              score: rankPosition.score,
              compact: true,
            ),
          ),
          const SizedBox(height: 6),
          _SummaryMetricLine(
            label: 'Energia ainda disponível na meta de hoje',
            value: '${formatThousandsPtBr(remainingKcal)} kcal',
            valueColor: tokens.signalEmerald,
          ),
          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          _SummaryMetricLine(
            label: 'Progresso no nível ${rankPosition.displayLabel}',
            value: '${(rankPosition.progressInTier * 100).round()}%',
            valueColor: colorScheme.primary,
          ),
          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          _SummaryMetricLine(
            label: 'Itens registrados hoje',
            value: '$entryCount',
            valueColor: colorScheme.onSurface,
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            key: const Key('open_food_catalog_button'),
            onPressed: () => unawaited(context.push('/foods')),
            icon: const Icon(Icons.menu_book_rounded),
            label: const Text('Catálogo de alimentos (TACO)'),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            key: const Key('open_ranks_button'),
            onPressed: () => unawaited(context.push('/ranks')),
            icon: const Icon(Icons.military_tech_rounded),
            label: const Text('Os 9 ranks'),
          ),
        ],
      ),
    );

    final diagnosticsDrawer = ConcoursePanel(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: const Key('diagnostics_drawer'),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          leading: Icon(
            Icons.tune_rounded,
            size: 20,
            color: colorScheme.onSurfaceVariant,
          ),
          title: Text(
            'DIAGNÓSTICO DE SINCRONIZAÇÃO & EVENTOS',
            style: AppTextStyles.condensedHeader(
              context,
              fontSize: 15,
              letterSpacing: 0.7,
            ),
          ),
          subtitle: Text(
            'Modo avião simulado, loopback remoto e trilha de eventos',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colorScheme.onSurfaceVariant),
          ),
          children: [
            Divider(height: 1, thickness: 1, color: tokens.ruleColor),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('insert_sample_button'),
                onPressed: diagnostic.isSaving
                    ? null
                    : () {
                        unawaited(
                          ref
                              .read(diagnosticControllerProvider.notifier)
                              .saveBrazilianSample(),
                        );
                      },
                icon: const Icon(Icons.bolt_rounded),
                label: const Text('Testar gravação offline'),
              ),
            ),
            if (diagnostic.lastWriteLatencyMs != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  SignalLamp(color: tokens.signalEmerald),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Gravado no aparelho em '
                      '${diagnostic.lastWriteLatencyMs!.toStringAsFixed(2)} ms '
                      '(${diagnostic.entries.length} testes)',
                      key: const Key('diagnostic_write_latency'),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: tokens.signalEmerald,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            SwitchListTile(
              key: const Key('simulated_airplane_switch'),
              contentPadding: EdgeInsets.zero,
              value: connectivity.simulatedAirplaneMode,
              onChanged: (value) {
                ref
                    .read(connectivityControllerProvider.notifier)
                    .setSimulatedAirplaneMode(value);
              },
              title: const Text('Modo Avião Simulado'),
              subtitle: const Text(
                'Retém alterações na fila local até voltar a ficar online.',
              ),
            ),
            if (!supabaseConfig.isConfigured)
              SwitchListTile(
                key: const Key('simulate_remote_switch'),
                contentPadding: EdgeInsets.zero,
                value: simulateRemote,
                onChanged: (value) {
                  ref
                      .read(localSyncSimulationProvider.notifier)
                      .setEnabled(value);
                },
                title: const Text('Simular Servidor Remoto (Loopback)'),
                subtitle: const Text(
                  'Testa o envio automático da fila antes de conectar a nuvem.',
                ),
              ),
            Divider(height: 20, thickness: 1, color: tokens.ruleColor),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'TRILHA DE EVENTOS LOCAIS',
                style: AppTextStyles.condensedHeader(
                  context,
                  fontSize: 14,
                  letterSpacing: 0.7,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 8),
            eventsAsync.when(
              data: (events) {
                if (events.isEmpty) {
                  return const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Nenhum evento registrado ainda.'),
                  );
                }
                return Column(
                  children: [
                    for (final event in events.take(6))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.recessedCell,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: tokens.ruleColor),
                              ),
                              child: Text(
                                event.domain.toUpperCase(),
                                style: AppTextStyles.condensedHeader(
                                  context,
                                  fontSize: 11,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    event.eventType,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    event.payloadJson,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
              loading: () => const Text('Carregando eventos...'),
              error: (error, _) => Text('Erro ao ler eventos: $error'),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('Olá, ${session.displayName}'),
        actions: [
          LayoutBuilder(
            builder: (context, _) {
              final width = MediaQuery.sizeOf(context).width;
              final compact = width < 430;
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RankBadge(
                      tier: rankPosition.tier,
                      subdivision: rankPosition.subdivision,
                      score: rankPosition.score,
                      compact: compact,
                    ),
                    if (width < 720) ...[
                      const SizedBox(width: 8),
                      const ConcourseThemeToggleButton(),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SyncStatusBanner(userId: session.userId),
                    const SizedBox(height: 12),
                    if (isWide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ringPanel,
                                const SizedBox(height: 12),
                                todayMeals,
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 6,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                metricBoard,
                                const SizedBox(height: 12),
                                periodPanel,
                                const SizedBox(height: 12),
                                consistencySummaryPanel,
                                const SizedBox(height: 12),
                                diagnosticsDrawer,
                              ],
                            ),
                          ),
                        ],
                      )
                    else ...[
                      ringPanel,
                      const SizedBox(height: 12),
                      metricBoard,
                      const SizedBox(height: 12),
                      todayMeals,
                      const SizedBox(height: 12),
                      periodPanel,
                      const SizedBox(height: 12),
                      consistencySummaryPanel,
                      const SizedBox(height: 12),
                      diagnosticsDrawer,
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SummaryMetricLine extends StatelessWidget {
  const _SummaryMetricLine({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: AppTextStyles.condensedHeader(
              context,
              fontSize: 15,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Referencia neutra exibida apenas enquanto as metas do perfil carregam.
const MacroTargets _referenceTargets = MacroTargets(
  proteinG: 160,
  carbsG: 250,
  fatG: 65,
  fiberG: 30,
  waterMl: 2500,
);
