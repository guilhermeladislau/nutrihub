import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/meal_diary/presentation/screens/diary_screen.dart';
import 'package:nutrihub/features/voice_logging/presentation/widgets/voice_capture_sheet.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/time/local_day.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Refeicoes de hoje com subtotal e atalho para registrar.
class TodayMealsPanel extends ConsumerWidget {
  const TodayMealsPanel({required this.today, super.key});

  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slots = ref.watch(mealSlotsProvider).value ?? const <MealSlot>[];
    final entries =
        ref.watch(dayEntriesProvider(LocalDay.key(today))).value ??
        const <MealEntry>[];
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final visible = slots.where(
      (s) => s.isEnabled || entries.any((e) => e.slotId == s.id),
    );

    return ConcoursePanel(
      key: const Key('today_meals_panel'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConcourseSectionHeader(
            title: 'Refeições de Hoje',
            trailing: TextButton(
              key: const Key('home_open_diary_button'),
              onPressed: () {
                ref.read(selectedDiaryDayProvider.notifier).today();
                context.go('/diary');
              },
              child: const Text('Abrir diário'),
            ),
          ),
          for (final slot in visible) ...[
            _MealLine(
              slot: slot,
              entries: entries.where((e) => e.slotId == slot.id).toList(),
              onAdd: () =>
                  unawaited(openAddFood(context, day: today, slotId: slot.id)),
            ),
            Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('home_log_meal_button'),
                  onPressed: () => unawaited(openAddFood(context, day: today)),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Registrar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('home_voice_button'),
                  onPressed: () =>
                      unawaited(startVoiceLogging(context, ref, day: today)),
                  icon: const Icon(Icons.mic_none_rounded),
                  label: const Text('Falar'),
                ),
              ),
            ],
          ),
          if (entries.isEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Comece pelo que você já comeu hoje. Busca sem acento, '
              'medidas caseiras e código de barras funcionam offline.',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MealLine extends StatelessWidget {
  const _MealLine({
    required this.slot,
    required this.entries,
    required this.onAdd,
  });

  final MealSlot slot;
  final List<MealEntry> entries;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final kcal = entries.fold<double>(
      0,
      (sum, e) => sum + e.item.nutrients.kcal,
    );
    final names = entries.map((e) => e.item.foodName).join(', ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SignalLamp(
            color: entries.isEmpty ? tokens.ruleColor : tokens.signalEmerald,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  slot.name,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  entries.isEmpty ? 'Em aberto' : names,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (entries.isNotEmpty)
            Text(
              '${formatThousandsPtBr(kcal.round())} kcal',
              key: Key('home_meal_kcal_${slot.key}'),
              style: AppTextStyles.condensedHeader(context, fontSize: 15),
            ),
          IconButton(
            key: Key('home_meal_add_${slot.key}'),
            tooltip: 'Adicionar em ${slot.name}',
            onPressed: onAdd,
            icon: Icon(Icons.add_rounded, color: colorScheme.primary),
          ),
        ],
      ),
    );
  }
}
