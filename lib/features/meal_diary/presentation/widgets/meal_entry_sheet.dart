import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/food_catalog/presentation/widgets/food_portion_picker.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_item_food.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';

Future<void> showMealEntrySheet(
  BuildContext context, {
  required MealEntry entry,
  required List<MealSlot> slots,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => MealEntrySheet(entry: entry, slots: slots),
  );
}

/// Edita um registro: quantidade/medida, refeicao, favorito ou remocao.
class MealEntrySheet extends ConsumerStatefulWidget {
  const MealEntrySheet({required this.entry, required this.slots, super.key});

  final MealEntry entry;
  final List<MealSlot> slots;

  @override
  ConsumerState<MealEntrySheet> createState() => _MealEntrySheetState();
}

class _MealEntrySheetState extends ConsumerState<MealEntrySheet> {
  Food? _food;
  Serving? _serving;
  late String _slotId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _slotId = widget.entry.slotId;
    unawaited(_load());
  }

  Future<void> _load() async {
    final catalogFood = await ref
        .read(foodCatalogRepositoryProvider)
        .getFood(widget.entry.item.foodId);
    if (!mounted) {
      return;
    }
    final food = MealItemFood.foodFor(
      widget.entry.item,
      catalogFood: catalogFood,
    );
    setState(() {
      _food = food;
      _serving = MealItemFood.servingFor(food, widget.entry.item);
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on AppException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _save() {
    final actions = ref.read(diaryActionsProvider);
    final serving = _serving!;
    return _run(() async {
      await actions.updateEntryItem(
        widget.entry.id,
        MealItem.fromServing(serving),
      );
      if (_slotId != widget.entry.slotId) {
        await actions.moveEntry(widget.entry.id, _slotId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final food = _food;
    final serving = _serving;
    final favorites = ref.watch(favoriteFoodsProvider).value ?? const [];
    final isFavorite = favorites.any(
      (f) => f.foodId == widget.entry.item.foodId,
    );
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              key: const Key('meal_entry_sheet'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.entry.item.foodName,
                        style: AppTextStyles.condensedHeader(
                          context,
                          fontSize: 24,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('entry_favorite_button'),
                      tooltip: isFavorite
                          ? 'Tirar dos favoritos'
                          : 'Marcar como favorito',
                      onPressed: serving == null
                          ? null
                          : () => unawaited(
                              ref
                                  .read(diaryActionsProvider)
                                  .toggleFavoriteFood(
                                    MealItem.fromServing(serving),
                                  ),
                            ),
                      icon: Icon(
                        isFavorite
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: isFavorite ? tokens.signalAmber : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('entry_slot_dropdown'),
                  initialValue: _slotId,
                  decoration: const InputDecoration(labelText: 'Refeição'),
                  items: [
                    for (final slot in widget.slots)
                      if (slot.isEnabled || slot.id == _slotId)
                        DropdownMenuItem(
                          value: slot.id,
                          child: Text(slot.name),
                        ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _slotId = value);
                    }
                  },
                ),
                const SizedBox(height: 16),
                if (food == null || serving == null)
                  const Center(child: CircularProgressIndicator())
                else
                  FoodPortionPicker(
                    food: food,
                    initialServing: serving,
                    onChanged: (next) => setState(() => _serving = next),
                  ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    TextButton.icon(
                      key: const Key('entry_delete_button'),
                      onPressed: _busy
                          ? null
                          : () => unawaited(
                              _run(
                                () => ref
                                    .read(diaryActionsProvider)
                                    .deleteEntry(widget.entry.id),
                              ),
                            ),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Remover'),
                      style: TextButton.styleFrom(
                        foregroundColor: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    FilledButton(
                      key: const Key('diary_entry_save_button'),
                      onPressed: _busy || serving == null || serving.grams <= 0
                          ? null
                          : () => unawaited(_save()),
                      child: const Text('Salvar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
