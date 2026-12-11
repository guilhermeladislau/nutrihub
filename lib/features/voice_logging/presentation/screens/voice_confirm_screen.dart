import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/food_catalog/presentation/widgets/food_portion_sheet.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/voice_logging/data/food_voice_resolver.dart';
import 'package:nutrihub/features/voice_logging/presentation/controllers/voice_log_controller.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/time/local_day.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Tela obrigatoria de confirmacao do registro por voz: refeicao + dia
/// editaveis, troca de preparo em 1 toque, ajuste de quantidade, remocao e
/// totais em tempo real antes de salvar.
class VoiceConfirmScreen extends ConsumerStatefulWidget {
  const VoiceConfirmScreen({required this.review, super.key});

  final VoiceReview review;

  @override
  ConsumerState<VoiceConfirmScreen> createState() => _VoiceConfirmScreenState();
}

class _VoiceConfirmScreenState extends ConsumerState<VoiceConfirmScreen> {
  late final List<ResolvedVoiceItem> _items = [...widget.review.items];
  late DateTime _day = widget.review.day;
  late String _slotId = widget.review.slotId;
  bool _saving = false;

  void _update(int index, ResolvedVoiceItem item) {
    setState(() => _items[index] = item);
  }

  void _step(int index, int direction) {
    final item = _items[index];
    final serving = item.serving;
    if (serving == null) {
      return;
    }
    final isWeight = serving.portion.isGram || serving.portion.isMilliliter;
    final step = isWeight ? 10.0 : 0.5;
    final next = (serving.quantity + step * direction).clamp(step, 5000.0);
    _update(
      index,
      item.copyWith(
        serving: serving.copyWith(quantity: next),
        isEstimated: false,
      ),
    );
  }

  Future<void> _adjust(int index) async {
    final item = _items[index];
    final serving = item.serving;
    if (serving == null) {
      return;
    }
    final updated = await showFoodPortionSheet(
      context,
      food: serving.food,
      confirmLabel: 'Usar esta porção',
      initialServing: serving,
    );
    if (updated != null && mounted) {
      _update(index, item.copyWith(serving: updated, isEstimated: false));
    }
  }

  Future<void> _searchManually(int index) async {
    final item = _items[index];
    final food = await showModalBottomSheet<Food>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _FoodPickerSheet(initialQuery: item.spoken.foodQuery),
    );
    if (food == null || !mounted) {
      return;
    }
    final (serving, _) = FoodVoiceResolver.servingFor(food, item.spoken);
    final chosen = await showFoodPortionSheet(
      context,
      food: food,
      confirmLabel: 'Usar este alimento',
      initialServing: serving,
    );
    if (chosen != null && mounted) {
      _update(
        index,
        ref
            .read(voiceCaptureControllerProvider.notifier)
            .replaceWith(item, chosen),
      );
    }
  }

  Future<void> _pickDay() async {
    final today = LocalDay.of(ref.read(diaryClockProvider)());
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (var offset = 0; offset > -7; offset--)
              ListTile(
                key: Key('voice_day_option_$offset'),
                title: Text(
                  LocalDay.relativeLabel(
                    LocalDay.addDays(today, offset),
                    today: today,
                  ),
                ),
                selected: LocalDay.isSameDay(
                  LocalDay.addDays(today, offset),
                  _day,
                ),
                onTap: () =>
                    Navigator.of(context).pop(LocalDay.addDays(today, offset)),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _day = picked);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final count = await ref
          .read(voiceCaptureControllerProvider.notifier)
          .save(day: _day, slotId: _slotId, items: _items);
      if (mounted) {
        Navigator.of(context).pop(count);
      }
    } on AppException catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final slots = ref.watch(mealSlotsProvider).value ?? const <MealSlot>[];
    final slot = slots.where((s) => s.id == _slotId).firstOrNull;
    final today = LocalDay.of(ref.watch(diaryClockProvider)());
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final resolved = _items.where((i) => i.isResolved).toList();
    final totals = resolved.fold(
      NutrientAmounts.zero,
      (sum, i) => sum + i.serving!.nutrients,
    );
    final pending = _items.length - resolved.length;
    final draft = widget.review.draft;

    return Scaffold(
      appBar: AppBar(title: const Text('Confirmar refeição')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            // Poucos itens: tudo construido (cards com estado de edicao).
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: const Key('voice_slot_dropdown'),
                          initialValue: slot?.id,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Refeição',
                            isDense: true,
                          ),
                          items: [
                            for (final s in slots)
                              DropdownMenuItem(
                                value: s.id,
                                child: Text(s.name),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _slotId = value);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      ActionChip(
                        key: const Key('voice_day_chip'),
                        avatar: const Icon(Icons.event_rounded, size: 18),
                        label: Text(LocalDay.relativeLabel(_day, today: today)),
                        onPressed: () => unawaited(_pickDay()),
                      ),
                    ],
                  ),
                  if (draft.transcript.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      '“${draft.transcript}”',
                      key: const Key('voice_transcript'),
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                  if (widget.review.notice != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      widget.review.notice!,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  for (final ambiguity in draft.ambiguities)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Confira: $ambiguity',
                        style: textTheme.labelSmall,
                      ),
                    ),
                  const SizedBox(height: 12),
                  for (var i = 0; i < _items.length; i++) ...[
                    _VoiceItemCard(
                      index: i,
                      item: _items[i],
                      onSwap: (food) => _update(i, _items[i].swapTo(food)),
                      onStep: (direction) => _step(i, direction),
                      onAdjust: () => unawaited(_adjust(i)),
                      onSearch: () => unawaited(_searchManually(i)),
                      onRemove: () => setState(() => _items.removeAt(i)),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_items.isEmpty)
                    Text(
                      'Nenhum item para salvar.',
                      style: textTheme.bodyMedium,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: _TotalsBar(
        itemCount: resolved.length,
        pending: pending,
        totals: totals,
        slotName: slot?.name ?? '',
        saving: _saving,
        onSave: resolved.isEmpty || _saving ? null : () => unawaited(_save()),
      ),
    );
  }
}

class _VoiceItemCard extends StatelessWidget {
  const _VoiceItemCard({
    required this.index,
    required this.item,
    required this.onSwap,
    required this.onStep,
    required this.onAdjust,
    required this.onSearch,
    required this.onRemove,
  });

  final int index;
  final ResolvedVoiceItem item;
  final ValueChanged<Food> onSwap;
  final ValueChanged<int> onStep;
  final VoidCallback onAdjust;
  final VoidCallback onSearch;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final serving = item.serving;

    return ConcoursePanel(
      key: Key('voice_item_$index'),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      serving?.food.displayName ?? item.spoken.spokenName,
                      key: Key('voice_item_name_$index'),
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Você disse: “${item.spoken.spokenName}”',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (serving != null) ...[
                const SizedBox(width: 8),
                Text(
                  formatThousandsPtBr(serving.nutrients.kcal.round()),
                  key: Key('voice_item_kcal_$index'),
                  style: AppTextStyles.tabularNumber(context, fontSize: 20),
                ),
                const SizedBox(width: 3),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('kcal', style: textTheme.labelSmall),
                ),
              ],
              IconButton(
                key: Key('voice_item_remove_$index'),
                tooltip: 'Remover item',
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (serving == null)
                _Badge(
                  key: Key('voice_item_not_found_$index'),
                  color: tokens.signalAmber,
                  label: 'Não encontrado no banco',
                ),
              if (serving != null && item.isEstimated)
                _Badge(
                  key: Key('voice_item_estimated_$index'),
                  color: tokens.signalAmber,
                  label: 'Quantidade estimada — confira',
                ),
              if (item.fromMemory)
                _Badge(
                  color: tokens.signalEmerald,
                  label: 'Como da última vez',
                ),
            ],
          ),
          if (serving == null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: Key('voice_item_search_$index'),
                onPressed: onSearch,
                icon: const Icon(Icons.search_rounded),
                label: const Text('Buscar manualmente'),
              ),
            ),
          ] else ...[
            if (item.candidates.length > 1) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final food in item.candidates)
                    ChoiceChip(
                      key: Key('voice_alt_${index}_${food.id}'),
                      label: Text(food.displayName),
                      selected: food.id == serving.food.id,
                      onSelected: (_) => onSwap(food),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                IconButton(
                  key: Key('voice_item_decrement_$index'),
                  tooltip: 'Diminuir',
                  onPressed: () => onStep(-1),
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                Expanded(
                  child: InkWell(
                    onTap: onAdjust,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        _servingLabel(serving),
                        key: Key('voice_item_portion_$index'),
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: Key('voice_item_increment_$index'),
                  tooltip: 'Aumentar',
                  onPressed: () => onStep(1),
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
                IconButton(
                  key: Key('voice_item_adjust_$index'),
                  tooltip: 'Trocar medida',
                  onPressed: onAdjust,
                  icon: const Icon(Icons.tune_rounded),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _servingLabel(Serving serving) {
    final grams = formatDecimalPtBr(serving.grams, fractionDigits: 0);
    if (serving.portion.isGram) {
      return '$grams g';
    }
    if (serving.portion.isMilliliter) {
      return '$grams ml';
    }
    final qty = formatDecimalPtBr(
      serving.quantity,
      fractionDigits: serving.quantity == serving.quantity.roundToDouble()
          ? 0
          : 1,
    );
    return '$qty × ${serving.portion.label} · $grams g';
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.color, required this.label, super.key});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.recessedCell,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SignalLamp(color: color, size: 6),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: AppTextStyles.condensedHeader(
                context,
                fontSize: 11,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TotalsBar extends StatelessWidget {
  const _TotalsBar({
    required this.itemCount,
    required this.pending,
    required this.totals,
    required this.slotName,
    required this.saving,
    required this.onSave,
  });

  final int itemCount;
  final int pending;
  final NutrientAmounts totals;
  final String slotName;
  final bool saving;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    String g(double v) => formatDecimalPtBr(v, fractionDigits: 0);

    return Material(
      color: tokens.panelSurface,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: tokens.ruleColor)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${itemCount == 1 ? '1 item' : '$itemCount itens'} · '
                        '${formatThousandsPtBr(totals.kcal.round())} kcal',
                        key: const Key('voice_total_summary'),
                        style: AppTextStyles.condensedHeader(
                          context,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        'P ${g(totals.proteinG)} g · C ${g(totals.carbsG)} g · '
                        'G ${g(totals.fatG)} g',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (pending > 0)
                        Text(
                          '$pending sem alimento não serão salvos',
                          style: textTheme.labelSmall?.copyWith(
                            color: tokens.signalAmber,
                          ),
                        )
                      else if (slotName.isNotEmpty)
                        Text(
                          'em $slotName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  key: const Key('voice_confirm_button'),
                  onPressed: onSave,
                  icon: saving
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                  label: const Text('Salvar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Busca simples no catalogo para itens nao encontrados.
class _FoodPickerSheet extends ConsumerStatefulWidget {
  const _FoodPickerSheet({required this.initialQuery});

  final String initialQuery;

  @override
  ConsumerState<_FoodPickerSheet> createState() => _FoodPickerSheetState();
}

class _FoodPickerSheetState extends ConsumerState<_FoodPickerSheet> {
  late final _query = TextEditingController(text: widget.initialQuery);
  List<Food> _results = const [];
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_search(widget.initialQuery));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search(String text) async {
    final seq = ++_seq;
    final hits = await ref
        .read(foodCatalogRepositoryProvider)
        .search(text, limit: 20);
    if (mounted && seq == _seq) {
      setState(() => _results = [for (final h in hits) h.food]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            TextField(
              key: const Key('voice_picker_field'),
              controller: _query,
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Buscar alimento',
              ),
              onChanged: (value) => unawaited(_search(value)),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _results.isEmpty
                  ? Center(
                      child: Text(
                        'Nada encontrado. Tente outro nome.',
                        style: textTheme.bodySmall,
                      ),
                    )
                  : ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (context, i) {
                        final food = _results[i];
                        return ListTile(
                          key: Key('voice_picker_${food.id}'),
                          title: Text(food.displayName),
                          subtitle: Text(food.category),
                          trailing: Text(
                            '${food.per100g.kcal.round()} kcal/100 g',
                            style: textTheme.labelSmall,
                          ),
                          onTap: () => Navigator.of(context).pop(food),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
