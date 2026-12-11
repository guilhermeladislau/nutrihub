import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/core/theme/rank_tiers.dart';
import 'package:nutrihub/features/gamification/domain/gamification_models.dart';
import 'package:nutrihub/features/gamification/presentation/controllers/gamification_providers.dart';
import 'package:nutrihub/features/gamification/presentation/widgets/gamification_panel.dart';
import 'package:nutrihub/features/gamification/presentation/widgets/xp_celebration.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/time/local_day.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';
import 'package:nutrihub/shared/widgets/rank_badge.dart';

/// Nome amigavel de cada tipo de recompensa da razao.
String xpEventLabel(XpLedgerRow row) {
  final quest = QuestKind.values
      .where((q) => row.referenceId.endsWith(':${q.key}'))
      .firstOrNull;
  return switch (row.eventType) {
    'meal_slot_logged' => 'Refeição registrada',
    'day_logged' => 'Dia registrado',
    'protein_goal' => 'Proteína em dia',
    'fiber_goal' => 'Fibras em dia',
    'energy_balanced' => 'Energia equilibrada',
    'voice_logged' => 'Registro por voz',
    'weigh_in' => 'Pesagem',
    'measurements' => 'Medidas da semana',
    'progress_photo' => 'Foto da semana',
    'streak_milestone' =>
      'Sequência de ${row.referenceId.split(':').first} dias',
    'quest_daily' || 'quest_weekly' => 'Desafio: ${quest?.title ?? ''}',
    _ => row.eventType,
  };
}

class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(gamificationSummaryProvider).value;
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      appBar: AppBar(title: const Text('Progresso')),
      body: SafeArea(
        child: summary == null
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1100 : 640),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _left(summary)),
                              const SizedBox(width: 16),
                              Expanded(child: _right(summary)),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _left(summary),
                              const SizedBox(height: 12),
                              _right(summary),
                            ],
                          ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _left(GamificationSummary summary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LevelPanel(summary: summary),
        const SizedBox(height: 12),
        _RankPanel(rank: summary.rank, best: summary.bestRank),
        const SizedBox(height: 12),
        const _HowToEarnPanel(),
      ],
    );
  }

  Widget _right(GamificationSummary summary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _QuestsPanel(summary: summary),
        const SizedBox(height: 12),
        const _RecentXpPanel(),
      ],
    );
  }
}

class _LevelPanel extends StatelessWidget {
  const _LevelPanel({required this.summary});

  final GamificationSummary summary;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final streak = summary.streak;
    return ConcoursePanel(
      key: const Key('progress_level_panel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(title: 'Nível e sequência'),
          const SizedBox(height: 12),
          LevelLine(summary: summary),
          const SizedBox(height: 6),
          Text(
            '${formatThousandsPtBr(summary.totalXp)} XP no total · '
            '${summary.xpToday} XP hoje (teto de ${XpRules.dailyCap})',
            key: const Key('progress_total_xp'),
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          StreakLine(streak: streak),
          const SizedBox(height: 8),
          Text(
            'Melhor sequência: ${streak.best} '
            '${streak.best == 1 ? 'dia' : 'dias'}.'
            '${streak.protectedDays.isEmpty ? '' : ' Escudos já salvaram ${streak.protectedDays.length} '
                      '${streak.protectedDays.length == 1 ? 'dia' : 'dias'} desta sequência.'}',
            key: const Key('progress_streak_best'),
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: tokens.recessedCell,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tokens.ruleColor),
            ),
            child: Text(
              'Escudo de constância: a cada 7 dias seguidos você ganha 1 '
              '(guarda até 2). Se um dia passar sem registro, o escudo é '
              'usado sozinho e a sequência continua.',
              style: textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _RankPanel extends StatelessWidget {
  const _RankPanel({required this.rank, required this.best});

  final RankPosition rank;
  final RankPosition best;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final next = rank.tier.index + 1 < RankTier.values.length
        ? RankTier.values[rank.tier.index + 1]
        : null;
    return ConcoursePanel(
      key: const Key('progress_rank_panel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConcourseSectionHeader(
            title: 'Rank de constância',
            trailing: TextButton(
              key: const Key('progress_open_ranks'),
              onPressed: () => unawaited(context.push('/ranks')),
              child: const Text('Os 9 ranks'),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: RankBadge(
                      tier: rank.tier,
                      subdivision: rank.subdivision,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${rank.score}/1000',
                key: const Key('progress_rank_score'),
                style: AppTextStyles.tabularNumber(context, fontSize: 18),
              ),
            ],
          ),
          const SizedBox(height: 10),
          XpProgressBar(to: rank.progressInTier, height: 6),
          const SizedBox(height: 8),
          Text(
            next == null
                ? 'Topo da escada.'
                : 'Próximo tier: ${next.labelPtBr} (${next.minScore}).',
            style: textTheme.bodySmall,
          ),
          if (best.score > rank.score)
            Text(
              'Melhor já alcançado: ${best.displayLabel}.',
              style: textTheme.bodySmall,
            ),
          const SizedBox(height: 6),
          Text(
            'Vem da regularidade dos últimos 90 dias (60%) e dos dias '
            'registrados até 1 ano (40%). Pausas só pesam dentro da janela.',
            style: textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestsPanel extends StatelessWidget {
  const _QuestsPanel({required this.summary});

  final GamificationSummary summary;

  @override
  Widget build(BuildContext context) {
    return ConcoursePanel(
      key: const Key('progress_quests_panel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(
            title: 'Desafios',
            subtitle:
                'Três por dia e dois por semana. Nenhum pede comer menos.',
          ),
          const SizedBox(height: 8),
          Text(
            'HOJE',
            style: AppTextStyles.condensedHeader(context, fontSize: 13),
          ),
          for (final quest in summary.dailyQuests) QuestRow(quest: quest),
          const SizedBox(height: 8),
          Text(
            'ESTA SEMANA',
            style: AppTextStyles.condensedHeader(context, fontSize: 13),
          ),
          for (final quest in summary.weeklyQuests) QuestRow(quest: quest),
        ],
      ),
    );
  }
}

class _HowToEarnPanel extends StatelessWidget {
  const _HowToEarnPanel();

  static const _rows = [
    ('Cada refeição registrada', '+10'),
    ('Dia com 3+ refeições', '+20'),
    ('Proteína ≥ 90% da meta', '+15'),
    ('Fibras ≥ 80% da meta', '+15'),
    ('Energia entre 90% e 110% da meta', '+10'),
    ('Pesagem do dia', '+10'),
    ('Medidas ou foto na semana', '+15'),
    ('Desafio do dia / da semana', '+20 / +60'),
    ('Sequência de 3, 7, 14, 30… dias', '+25 a +300'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ConcoursePanel(
      key: const Key('progress_how_to_earn'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(title: 'Como ganhar XP'),
          const SizedBox(height: 6),
          for (final (label, xp) in _rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(child: Text(label, style: textTheme.bodyMedium)),
                  Text(
                    xp,
                    style: AppTextStyles.tabularNumber(context, fontSize: 14),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: SignalLamp(color: tokens.signalEmerald, size: 8),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Comer menos que a meta nunca rende XP. Cada recompensa '
                  'vale uma vez por dia (ou semana), com teto de '
                  '${XpRules.dailyCap} XP por dia.',
                  key: const Key('progress_golden_rule'),
                  style: textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecentXpPanel extends ConsumerWidget {
  const _RecentXpPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(recentXpProvider).value ?? const [];
    final colorScheme = Theme.of(context).colorScheme;
    final today = LocalDay.of(ref.read(diaryClockProvider)());
    return ConcoursePanel(
      key: const Key('progress_recent_xp'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(title: 'XP recente'),
          const SizedBox(height: 6),
          if (rows.isEmpty)
            Text(
              'Nada ainda: registre uma refeição para começar.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      xpEventLabel(row),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    LocalDay.relativeLabel(
                      LocalDay.parse(row.localDate),
                      today: today,
                    ),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '+${row.xpAmount}',
                      textAlign: TextAlign.end,
                      style: AppTextStyles.tabularNumber(
                        context,
                        fontSize: 14,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
