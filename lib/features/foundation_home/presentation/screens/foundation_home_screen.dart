import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/core/theme/rank_tiers.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';
import 'package:nutrihub/features/foundation_home/presentation/controllers/diagnostic_controller.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';
import 'package:nutrihub/shared/widgets/rank_badge.dart';
import 'package:nutrihub/shared/widgets/split_flap_metric_board.dart';
import 'package:nutrihub/shared/widgets/sync_status_banner.dart';

/// Painel diario principal do NutriHub (visao de produto + diagnostico offline).
class FoundationHomeScreen extends ConsumerStatefulWidget {
  const FoundationHomeScreen({super.key});

  @override
  ConsumerState<FoundationHomeScreen> createState() =>
      _FoundationHomeScreenState();
}

class _FoundationHomeScreenState extends ConsumerState<FoundationHomeScreen> {
  final _titleController = TextEditingController();
  final _notesController = TextEditingController();
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _saveCustomEntry() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      return;
    }
    await ref
        .read(diagnosticControllerProvider.notifier)
        .saveEntry(title: title, notes: _notesController.text.trim());
    _titleController.clear();
    _notesController.clear();
  }

  @override
  Widget build(BuildContext context) {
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

    final dailyTotals = _DailyMacroSnapshot.fromEntries(diagnostic.entries);
    final rankScore = (300 + diagnostic.entries.length * 18).clamp(1, 1000);
    final rankPosition = RankPosition.fromScore(rankScore);

    // Metas vigentes do perfil (Modulo 1); referencia neutra so como fallback.
    final activeTargets = ref.watch(activeTargetsProvider).value;
    final targets = activeTargets?.targets ?? _referenceTargets;
    final targetPrefix = activeTargets == null ? 'Ref.' : 'Meta';
    final remainingKcal = (targets.kcal - dailyTotals.kcal).clamp(
      0,
      targets.kcal,
    );

    double ratio(int value, int target) => target <= 0 ? 0 : value / target;

    final boardRows = [
      SplitFlapMetricRowData(
        label: 'Energia',
        valueText: '${dailyTotals.kcal}',
        unitText: 'KCAL',
        targetText: '$targetPrefix ${formatThousandsPtBr(targets.kcal)} kcal',
        statusLabel: dailyTotals.kcal == 0 ? 'EM ABERTO' : 'NO RITMO',
        statusColor: dailyTotals.kcal == 0
            ? tokens.signalAmber
            : tokens.signalEmerald,
        progress: ratio(dailyTotals.kcal, targets.kcal),
      ),
      SplitFlapMetricRowData(
        label: 'Proteína',
        valueText: '${dailyTotals.proteinG}',
        unitText: 'G',
        targetText: '$targetPrefix ${targets.proteinG} g',
        statusLabel: dailyTotals.proteinG >= targets.proteinG * 0.4
            ? 'EQUILIBRADO'
            : 'EM ABERTO',
        statusColor: dailyTotals.proteinG >= targets.proteinG * 0.4
            ? tokens.signalEmerald
            : tokens.signalAmber,
        progress: ratio(dailyTotals.proteinG, targets.proteinG),
      ),
      SplitFlapMetricRowData(
        label: 'Carboidrato',
        valueText: '${dailyTotals.carbsG}',
        unitText: 'G',
        targetText: '$targetPrefix ${targets.carbsG} g',
        statusLabel: dailyTotals.carbsG > 0 ? 'ATIVO' : 'EM ABERTO',
        statusColor: dailyTotals.carbsG > 0
            ? tokens.signalCyan
            : tokens.signalAmber,
        progress: ratio(dailyTotals.carbsG, targets.carbsG),
      ),
      SplitFlapMetricRowData(
        label: 'Gordura & Fibras',
        valueText: '${dailyTotals.fatG}/${dailyTotals.fiberG}',
        unitText: 'G',
        targetText: '$targetPrefix ${targets.fatG} / ${targets.fiberG} g',
        statusLabel: dailyTotals.fatG > 0 ? 'EQUILIBRADO' : 'EM ABERTO',
        statusColor: dailyTotals.fatG > 0
            ? tokens.signalEmerald
            : tokens.signalAmber,
        progress: ratio(dailyTotals.fatG, targets.fatG),
        secondaryProgress: ratio(dailyTotals.fiberG, targets.fiberG),
        secondaryColor: tokens.signalCyan,
      ),
    ];

    final entryCountLabel = diagnostic.entries.length == 1
        ? '1 REGISTRO'
        : '${diagnostic.entries.length} REGISTROS';

    final metricBoard = SplitFlapMetricBoard(
      title: 'Quadro do Dia',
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

    final quickLogPanel = ConcoursePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(
            title: 'Registro Rápido',
            subtitle: 'Salve rapidamente uma refeição mesmo sem internet.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('entry_title_field'),
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'O que você comeu?',
              hintText: 'Ex.: Peito de frango grelhado com feijão',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('entry_notes_field'),
            controller: _notesController,
            decoration: const InputDecoration(
              labelText: 'Porção ou observações (opcional)',
              hintText: 'Ex.: Almoço 120g + 2 colheres de arroz',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('entry_save_button'),
            onPressed: diagnostic.isSaving ? null : _saveCustomEntry,
            icon: const Icon(Icons.add_task_rounded),
            label: const Text('Registrar refeição'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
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
            icon: const Icon(Icons.restaurant_rounded),
            label: const Text(
              'Inserir exemplo brasileiro (Pão de queijo & Açaí)',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('open_food_catalog_button'),
            onPressed: () => unawaited(context.push('/foods')),
            icon: const Icon(Icons.menu_book_rounded),
            label: const Text('Catálogo de alimentos (TACO)'),
          ),
          if (diagnostic.lastWriteLatencyMs != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                SignalLamp(color: tokens.signalEmerald),
                const SizedBox(width: 8),
                Text(
                  'Salvo no aparelho em ${diagnostic.lastWriteLatencyMs!.toStringAsFixed(2)} ms',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: tokens.signalEmerald,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );

    final ftsAndEntriesPanel = ConcoursePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(
            title: 'Busca Brasileira & Diário',
            subtitle:
                'Encontre alimentos digitando com ou sem acentuação.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('fts_search_field'),
            controller: _searchController,
            onChanged: (value) {
              unawaited(
                ref.read(diagnosticControllerProvider.notifier).search(value),
              );
            },
            decoration: InputDecoration(
              hintText: 'Digite "pao queijo" ou "acai"...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpar busca',
                      onPressed: () {
                        _searchController.clear();
                        unawaited(
                          ref
                              .read(diagnosticControllerProvider.notifier)
                              .search(''),
                        );
                      },
                      icon: const Icon(Icons.clear_rounded),
                    ),
            ),
          ),
          if (diagnostic.lastSearchLatencyMs != null) ...[
            const SizedBox(height: 8),
            Text(
              'Busca local (${diagnostic.lastSearchLatencyMs!.toStringAsFixed(1)} ms) • ${diagnostic.entries.length} ${diagnostic.entries.length == 1 ? 'item' : 'itens'}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (diagnostic.entries.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tokens.recessedCell,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tokens.ruleColor),
              ),
              child: Text(
                'Nenhum registro encontrado ainda. Adicione uma refeição ou use o exemplo brasileiro ao lado.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            )
          else
            for (var i = 0; i < diagnostic.entries.length; i++) ...[
              _EntryDepartureRow(entry: diagnostic.entries[i]),
              if (i < diagnostic.entries.length - 1)
                Divider(height: 1, thickness: 1, color: tokens.ruleColor),
            ],
        ],
      ),
    );

    final consistencySummaryPanel = ConcoursePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConcourseSectionHeader(
            title: 'Constância & Saldo do Dia',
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
            label: 'Refeições gravadas hoje',
            value: '${diagnostic.entries.length}',
            valueColor: colorScheme.onSurface,
          ),
        ],
      ),
    );

    final diagnosticsDrawer = ConcoursePanel(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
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
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          children: [
            Divider(height: 1, thickness: 1, color: tokens.ruleColor),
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
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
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
                    if (isWide) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                metricBoard,
                                const SizedBox(height: 12),
                                quickLogPanel,
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ftsAndEntriesPanel,
                                const SizedBox(height: 12),
                                consistencySummaryPanel,
                                const SizedBox(height: 12),
                                diagnosticsDrawer,
                              ],
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      metricBoard,
                      const SizedBox(height: 12),
                      quickLogPanel,
                      const SizedBox(height: 12),
                      ftsAndEntriesPanel,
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
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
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

class _EntryDepartureRow extends StatelessWidget {
  const _EntryDepartureRow({required this.entry});

  final DiagnosticEntry entry;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final estimate = _DailyMacroSnapshot.estimateEntry(entry);
    final hh = entry.createdAt.toLocal().hour.toString().padLeft(2, '0');
    final mm = entry.createdAt.toLocal().minute.toString().padLeft(2, '0');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: tokens.recessedCell,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: tokens.ruleColor),
            ),
            child: Text(
              '$hh:$mm',
              style: AppTextStyles.tabularNumber(
                context,
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (entry.notes.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    entry.notes,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${estimate.kcal} kcal',
            style: AppTextStyles.condensedHeader(
              context,
              fontSize: 15,
              color: tokens.signalEmerald,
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

final class _DailyMacroSnapshot {
  const _DailyMacroSnapshot({
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.fiberG,
  });

  factory _DailyMacroSnapshot.fromEntries(List<DiagnosticEntry> entries) {
    var kcal = 0;
    var proteinG = 0;
    var carbsG = 0;
    var fatG = 0;
    var fiberG = 0;
    for (final entry in entries) {
      final item = estimateEntry(entry);
      kcal += item.kcal;
      proteinG += item.proteinG;
      carbsG += item.carbsG;
      fatG += item.fatG;
      fiberG += item.fiberG;
    }
    return _DailyMacroSnapshot(
      kcal: kcal,
      proteinG: proteinG,
      carbsG: carbsG,
      fatG: fatG,
      fiberG: fiberG,
    );
  }

  final int kcal;
  final int proteinG;
  final int carbsG;
  final int fatG;
  final int fiberG;

  static _DailyMacroSnapshot estimateEntry(DiagnosticEntry entry) {
    final normalized = entry.title.toLowerCase();
    if (normalized.contains('pão de queijo') ||
        normalized.contains('pao de queijo') ||
        normalized.contains('açaí') ||
        normalized.contains('acai')) {
      return const _DailyMacroSnapshot(
        kcal: 420,
        proteinG: 12,
        carbsG: 64,
        fatG: 14,
        fiberG: 6,
      );
    }
    if (normalized.contains('frango') ||
        normalized.contains('peito') ||
        normalized.contains('ovo') ||
        normalized.contains('carne') ||
        normalized.contains('arroz')) {
      return const _DailyMacroSnapshot(
        kcal: 540,
        proteinG: 42,
        carbsG: 58,
        fatG: 12,
        fiberG: 7,
      );
    }
    return const _DailyMacroSnapshot(
      kcal: 320,
      proteinG: 22,
      carbsG: 34,
      fatG: 10,
      fiberG: 5,
    );
  }
}
