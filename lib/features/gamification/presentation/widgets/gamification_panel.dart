import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/gamification/domain/gamification_models.dart';
import 'package:nutrihub/features/gamification/presentation/controllers/gamification_providers.dart';
import 'package:nutrihub/features/gamification/presentation/widgets/xp_celebration.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';
import 'package:nutrihub/shared/widgets/rank_badge.dart';

/// Nivel + barra de XP.
class LevelLine extends StatelessWidget {
  const LevelLine({required this.summary, super.key});

  final GamificationSummary summary;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'NÍVEL',
              style: AppTextStyles.condensedHeader(
                context,
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${summary.level}',
              key: const Key('level_value'),
              style: AppTextStyles.tabularNumber(context, fontSize: 26),
            ),
            const Spacer(),
            Text(
              '${summary.xpIntoLevel}/${summary.xpForNext} XP',
              key: const Key('level_xp_value'),
              style: AppTextStyles.tabularNumber(
                context,
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        XpProgressBar(
          key: const Key('xp_progress_bar'),
          to: summary.levelProgress,
        ),
      ],
    );
  }
}

/// Sequencia + escudos.
class StreakLine extends StatelessWidget {
  const StreakLine({required this.streak, super.key});

  final StreakStatus streak;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final active = streak.current > 0;
    final days = streak.current == 1 ? 'dia seguido' : 'dias seguidos';
    final hint = !active
        ? 'Registre uma refeição para começar.'
        : streak.loggedToday
        ? 'Hoje já conta.'
        : 'Registre hoje para continuar.';
    return Row(
      children: [
        Icon(
          Icons.local_fire_department_rounded,
          color: active ? tokens.signalAmber : colorScheme.onSurfaceVariant,
          size: 28,
        ),
        const SizedBox(width: 8),
        Text(
          '${streak.current}',
          key: const Key('streak_value'),
          style: AppTextStyles.tabularNumber(context, fontSize: 24),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(days, style: Theme.of(context).textTheme.bodyMedium),
              Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        Tooltip(
          message:
              'Escudos de constância: a cada 7 dias seguidos você ganha 1 '
              '(até 2). Um escudo salva a sequência num dia sem registro.',
          child: Row(
            key: const Key('streak_shields'),
            children: [
              for (var i = 0; i < StreakCalculator.maxShields; i++)
                Icon(
                  i < streak.shields
                      ? Icons.shield_rounded
                      : Icons.shield_outlined,
                  size: 20,
                  color: i < streak.shields
                      ? tokens.signalCyan
                      : colorScheme.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Linha de desafio com progresso.
class QuestRow extends StatelessWidget {
  const QuestRow({required this.quest, super.key});

  final QuestProgress quest;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final done = quest.completed;
    return Padding(
      key: Key('quest_${quest.kind.key}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            key: Key(
              'quest_status_${quest.kind.key}_${done ? 'done' : 'open'}',
            ),
            size: 20,
            color: done ? tokens.signalEmerald : colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  quest.kind.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: done ? colorScheme.onSurfaceVariant : null,
                  ),
                ),
                if (!done && quest.ratio > 0) ...[
                  const SizedBox(height: 4),
                  XpProgressBar(to: quest.ratio, height: 4),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '+${quest.kind.xp}',
            style: AppTextStyles.tabularNumber(
              context,
              fontSize: 13,
              color: done ? tokens.signalEmerald : colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Painel "Constancia" da Home.
class GamificationPanel extends ConsumerWidget {
  const GamificationPanel({this.footer = const [], super.key});

  final List<Widget> footer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = ConcourseThemeTokens.of(context);
    final summary = ref.watch(gamificationSummaryProvider).value;

    return ConcoursePanel(
      key: const Key('gamification_panel'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConcourseSectionHeader(
            title: 'Constância',
            trailing: summary == null
                ? null
                : RankBadge(
                    key: const Key('home_rank_badge'),
                    tier: summary.rank.tier,
                    subdivision: summary.rank.subdivision,
                    score: summary.rank.score,
                    compact: true,
                  ),
          ),
          if (summary != null) ...[
            const SizedBox(height: 12),
            LevelLine(summary: summary),
            const SizedBox(height: 14),
            StreakLine(streak: summary.streak),
            const SizedBox(height: 10),
            Divider(height: 1, thickness: 1, color: tokens.ruleColor),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'DESAFIOS DE HOJE',
                    style: AppTextStyles.condensedHeader(context, fontSize: 13),
                  ),
                ),
                Text(
                  '${summary.dailyDone}/${summary.dailyQuests.length}',
                  key: const Key('daily_quests_done'),
                  style: AppTextStyles.tabularNumber(context, fontSize: 13),
                ),
              ],
            ),
            for (final quest in summary.dailyQuests) QuestRow(quest: quest),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              key: const Key('open_progress_button'),
              onPressed: () => unawaited(context.push('/progress')),
              icon: const Icon(Icons.insights_rounded),
              label: const Text('Ver progresso e desafios'),
            ),
          ],
          for (final widget in footer) ...[const SizedBox(height: 6), widget],
        ],
      ),
    );
  }
}
