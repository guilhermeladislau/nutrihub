import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/meal_diary/presentation/widgets/meal_entry_sheet.dart';
import 'package:nutrihub/features/meal_diary/presentation/widgets/slot_settings_sheet.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';
import 'package:nutrihub/features/voice_logging/presentation/widgets/voice_capture_sheet.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/time/local_day.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';
import 'package:nutrihub/shared/widgets/text_prompt_dialog.dart';

/// Abre a adicao multipla e mostra o resultado ao voltar.
Future<void> openAddFood(
  BuildContext context, {
  required DateTime day,
  String? slotId,
}) async {
  final query = {'date': LocalDay.key(day), 'slot': ?slotId};
  final count = await context.push<int>(
    Uri(path: '/log-food', queryParameters: query).toString(),
  );
  if (count != null && count > 0 && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(count == 1 ? '1 item salvo' : '$count itens salvos'),
      ),
    );
  }
}

/// Diario alimentar: semana, swipe entre dias e refeicoes do dia.
class DiaryScreen extends ConsumerStatefulWidget {
  const DiaryScreen({super.key});

  @override
  ConsumerState<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends ConsumerState<DiaryScreen> {
  static const int _anchorPage = 10000;
  late final DateTime _anchorDay;
  late final PageController _pages;

  @override
  void initState() {
    super.initState();
    _anchorDay = LocalDay.of(ref.read(diaryClockProvider)());
    final selected = ref.read(selectedDiaryDayProvider);
    _pages = PageController(initialPage: _pageFor(selected));
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  int _pageFor(DateTime day) =>
      _anchorPage + LocalDay.of(day).difference(_anchorDay).inDays;

  DateTime _dayFor(int page) =>
      LocalDay.addDays(_anchorDay, page - _anchorPage);

  Future<void> _copyPreviousDay(DateTime day) async {
    final previous = LocalDay.addDays(day, -1);
    final count = await ref
        .read(diaryActionsProvider)
        .copyDay(fromDay: previous, toDay: day);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          count == 0
              ? 'O dia anterior não tem registros para copiar.'
              : '$count itens copiados do dia anterior',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(selectedDiaryDayProvider);
    ref.listen<DateTime>(selectedDiaryDayProvider, (_, next) {
      final page = _pageFor(next);
      if (_pages.hasClients && _pages.page?.round() != page) {
        _pages.jumpToPage(page);
      }
    });
    final today = ref.watch(diaryClockProvider)();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Diário'),
        actions: [
          if (!LocalDay.isSameDay(selected, today))
            TextButton(
              key: const Key('diary_today_button'),
              onPressed: () =>
                  ref.read(selectedDiaryDayProvider.notifier).today(),
              child: const Text('Hoje'),
            ),
          IconButton(
            key: const Key('diary_voice_button'),
            tooltip: 'Registrar por voz',
            onPressed: () => unawaited(
              startVoiceLogging(context, ref, day: selected),
            ),
            icon: const Icon(Icons.mic_none_rounded),
          ),
          PopupMenuButton<String>(
            key: const Key('diary_menu_button'),
            tooltip: 'Mais opções',
            onSelected: (value) {
              switch (value) {
                case 'copy_day':
                  unawaited(_copyPreviousDay(selected));
                case 'slots':
                  unawaited(showSlotSettingsSheet(context));
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                key: Key('diary_copy_previous_day'),
                value: 'copy_day',
                child: Text('Copiar dia anterior'),
              ),
              PopupMenuItem(
                key: Key('diary_manage_slots'),
                value: 'slots',
                child: Text('Refeições do dia'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('diary_add_fab'),
        // As abas ficam vivas no shell: tags unicas evitam conflito de Hero.
        heroTag: 'diary_add_fab',
        onPressed: () => unawaited(openAddFood(context, day: selected)),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Adicionar'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              children: [
                _WeekStrip(selected: selected, today: today),
                _DaySummaryLine(day: selected, today: today),
                Expanded(
                  child: PageView.builder(
                    key: const Key('diary_day_pages'),
                    controller: _pages,
                    onPageChanged: (page) => ref
                        .read(selectedDiaryDayProvider.notifier)
                        .select(_dayFor(page)),
                    itemBuilder: (context, page) =>
                        _DayPage(day: _dayFor(page)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekStrip extends ConsumerWidget {
  const _WeekStrip({required this.selected, required this.today});

  final DateTime selected;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final start = LocalDay.startOfWeek(selected);
    final end = LocalDay.addDays(start, 6);
    final totals =
        ref
            .watch(periodTotalsProvider((endKey: LocalDay.key(end), days: 7)))
            .value ??
        const [];
    final logged = {
      for (final d in totals)
        if (d.hasEntries) d.localDate,
    };
    final notifier = ref.read(selectedDiaryDayProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      child: Row(
        children: [
          IconButton(
            key: const Key('diary_prev_week'),
            tooltip: 'Semana anterior',
            onPressed: () => notifier.shift(-7),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          for (var i = 0; i < 7; i++)
            Expanded(
              child: _DayCell(
                day: LocalDay.addDays(start, i),
                isSelected: LocalDay.isSameDay(
                  LocalDay.addDays(start, i),
                  selected,
                ),
                isToday: LocalDay.isSameDay(LocalDay.addDays(start, i), today),
                hasEntries: logged.contains(
                  LocalDay.key(LocalDay.addDays(start, i)),
                ),
                onTap: () => notifier.select(LocalDay.addDays(start, i)),
              ),
            ),
          IconButton(
            key: const Key('diary_next_week'),
            tooltip: 'Próxima semana',
            onPressed: () => notifier.shift(7),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.isSelected,
    required this.isToday,
    required this.hasEntries,
    required this.onTap,
  });

  final DateTime day;
  final bool isSelected;
  final bool isToday;
  final bool hasEntries;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final foreground = isSelected
        ? colorScheme.onPrimaryContainer
        : colorScheme.onSurface;

    return Semantics(
      selected: isSelected,
      button: true,
      label: LocalDay.relativeLabel(day, today: day),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: isSelected
              ? colorScheme.primaryContainer
              : tokens.recessedCell,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: isToday ? colorScheme.primary : tokens.ruleColor,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: Key('diary_day_${LocalDay.key(day)}'),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  Text(
                    LocalDay.weekdayShort(day),
                    style: AppTextStyles.condensedHeader(
                      context,
                      fontSize: 11,
                      color: foreground,
                    ),
                  ),
                  Text(
                    '${day.day}',
                    style: AppTextStyles.tabularNumber(
                      context,
                      fontSize: 18,
                      color: foreground,
                    ),
                  ),
                  const SizedBox(height: 3),
                  SignalLamp(
                    size: 5,
                    color: hasEntries
                        ? tokens.signalEmerald
                        : Colors.transparent,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DaySummaryLine extends ConsumerWidget {
  const _DaySummaryLine({required this.day, required this.today});

  final DateTime day;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totals = ref.watch(dayTotalsProvider(LocalDay.key(day))).value;
    final target = ref.watch(activeTargetsProvider).value?.targets.kcal;
    final kcal = totals?.nutrients.kcal.round() ?? 0;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Row(
        children: [
          Text(
            LocalDay.relativeLabel(day, today: today),
            key: const Key('diary_day_label'),
            style: AppTextStyles.condensedHeader(context, fontSize: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              target == null
                  ? '${formatThousandsPtBr(kcal)} kcal'
                  : '${formatThousandsPtBr(kcal)} de ${formatThousandsPtBr(target)} kcal',
              key: const Key('diary_day_kcal'),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayPage extends ConsumerWidget {
  const _DayPage({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slots = ref.watch(mealSlotsProvider);
    final entries =
        ref.watch(dayEntriesProvider(LocalDay.key(day))).value ??
        const <MealEntry>[];

    return slots.when(
      data: (all) {
        final visible = all.where(
          (s) => s.isEnabled || entries.any((e) => e.slotId == s.id),
        );
        // Poucas refeicoes: tudo construido de uma vez (sem lista preguicosa).
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final slot in visible) ...[
                _SlotCard(
                  day: day,
                  slot: slot,
                  slots: all,
                  entries: entries.where((e) => e.slotId == slot.id).toList(),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) =>
          const Center(child: Text('Não foi possível abrir o diário.')),
    );
  }
}

class _SlotCard extends ConsumerWidget {
  const _SlotCard({
    required this.day,
    required this.slot,
    required this.slots,
    required this.entries,
  });

  final DateTime day;
  final MealSlot slot;
  final List<MealSlot> slots;
  final List<MealEntry> entries;

  Future<void> _copyYesterday(BuildContext context, WidgetRef ref) async {
    final count = await ref
        .read(diaryActionsProvider)
        .copyMeal(
          fromDay: LocalDay.addDays(day, -1),
          fromSlotId: slot.id,
          toDay: day,
          toSlotId: slot.id,
        );
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          count == 0
              ? 'O dia anterior não tem registros em ${slot.name}.'
              : '$count itens copiados para ${slot.name}',
        ),
      ),
    );
  }

  Future<void> _saveCombo(BuildContext context, WidgetRef ref) async {
    final name = await showTextPromptDialog(
      context,
      title: 'Salvar como combo',
      confirmLabel: 'Salvar',
      initialText: '${slot.name} favorito',
      labelText: 'Nome do combo',
      maxLength: 80,
      fieldKey: const Key('combo_name_field'),
      confirmKey: const Key('combo_save_button'),
    );
    if (name == null || !context.mounted) {
      return;
    }
    try {
      await ref
          .read(diaryActionsProvider)
          .saveFavoriteMeal(
            name: name,
            items: [for (final e in entries) e.item],
            defaultSlotKey: slot.key,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Combo "$name" salvo')));
      }
    } on AppException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final kcal = entries.fold<double>(
      0,
      (sum, e) => sum + e.item.nutrients.kcal,
    );
    final summary = entries.isEmpty
        ? 'Nada registrado'
        : '${entries.length == 1 ? '1 item' : '${entries.length} itens'} · '
              '${formatThousandsPtBr(kcal.round())} kcal';

    return ConcoursePanel(
      key: Key('diary_slot_${slot.key}'),
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      slot.name.toUpperCase(),
                      style: AppTextStyles.condensedHeader(
                        context,
                        fontSize: 17,
                        letterSpacing: 0.9,
                      ),
                    ),
                    Text(
                      summary,
                      key: Key('diary_slot_summary_${slot.key}'),
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: Key('slot_add_${slot.key}'),
                tooltip: 'Adicionar em ${slot.name}',
                onPressed: () =>
                    unawaited(openAddFood(context, day: day, slotId: slot.id)),
                icon: Icon(
                  Icons.add_circle_outline_rounded,
                  color: colorScheme.primary,
                ),
              ),
              PopupMenuButton<String>(
                key: Key('slot_menu_${slot.key}'),
                tooltip: 'Opções de ${slot.name}',
                onSelected: (value) {
                  switch (value) {
                    case 'copy_yesterday':
                      unawaited(_copyYesterday(context, ref));
                    case 'save_combo':
                      unawaited(_saveCombo(context, ref));
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    key: Key('slot_copy_yesterday_${slot.key}'),
                    value: 'copy_yesterday',
                    child: const Text('Copiar do dia anterior'),
                  ),
                  PopupMenuItem(
                    key: Key('slot_save_combo_${slot.key}'),
                    value: 'save_combo',
                    enabled: entries.isNotEmpty,
                    child: const Text('Salvar como combo'),
                  ),
                ],
              ),
            ],
          ),
          if (entries.isNotEmpty) ...[
            const SizedBox(height: 4),
            Divider(height: 1, thickness: 1, color: tokens.ruleColor),
            for (var i = 0; i < entries.length; i++) ...[
              _EntryRow(entry: entries[i], slots: slots),
              if (i < entries.length - 1)
                Divider(height: 1, thickness: 1, color: tokens.ruleColor),
            ],
          ],
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, required this.slots});

  final MealEntry entry;
  final List<MealSlot> slots;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);
    final item = entry.item;

    return InkWell(
      key: Key('entry_row_${entry.id}'),
      onTap: () =>
          unawaited(showMealEntrySheet(context, entry: entry, slots: slots)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 10, 10, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.foodName,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Row(
                    children: [
                      if (entry.isEstimated) ...[
                        SignalLamp(color: tokens.signalAmber, size: 6),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          // Em gramas/ml o peso ja e a propria quantidade.
                          item.isGramPortion
                              ? item.quantityLabel
                              : '${item.quantityLabel} · '
                                    '${formatDecimalPtBr(item.grams, fractionDigits: 0)} g',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatThousandsPtBr(item.nutrients.kcal.round()),
              style: AppTextStyles.tabularNumber(context, fontSize: 18),
            ),
            const SizedBox(width: 4),
            Text(
              'kcal',
              style: textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
