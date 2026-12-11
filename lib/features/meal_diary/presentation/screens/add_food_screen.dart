import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/custom_foods/presentation/screens/custom_food_form_screen.dart';
import 'package:nutrihub/features/custom_foods/presentation/widgets/custom_food_list.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/food_catalog/presentation/controllers/food_search_controller.dart';
import 'package:nutrihub/features/food_catalog/presentation/widgets/food_portion_sheet.dart';
import 'package:nutrihub/features/food_catalog/presentation/widgets/food_search_widgets.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_item_food.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/meal_diary/presentation/widgets/barcode_scan_launcher.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/time/local_day.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Adicao multipla ao diario: busca, recentes da refeicao, favoritos, combos
/// e codigo de barras alimentam uma bandeja salva de uma vez.
class AddFoodScreen extends ConsumerStatefulWidget {
  const AddFoodScreen({required this.dayKey, super.key, this.slotId});

  /// `YYYY-MM-DD`.
  final String dayKey;
  final String? slotId;

  @override
  ConsumerState<AddFoodScreen> createState() => _AddFoodScreenState();
}

class _AddFoodScreenState extends ConsumerState<AddFoodScreen> {
  final _queryController = TextEditingController();
  final List<(MealItem, EntrySource)> _tray = [];
  String? _slotId;
  int _tab = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _slotId = widget.slotId;
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  DateTime get _day => LocalDay.parse(widget.dayKey);

  MealSlot? _currentSlot(List<MealSlot> slots) {
    final enabled = slots.where((s) => s.isEnabled).toList();
    if (enabled.isEmpty) {
      return null;
    }
    final chosen = enabled.where((s) => s.id == _slotId);
    if (chosen.isNotEmpty) {
      return chosen.first;
    }
    final now = ref.read(diaryClockProvider)();
    return DefaultMealSlots.suggestFor(now, enabled) ?? enabled.first;
  }

  void _search(String value) {
    setState(() {});
    unawaited(ref.read(foodSearchControllerProvider.notifier).search(value));
  }

  void _addToTray(MealItem item, EntrySource source) {
    setState(() => _tray.add((item, source)));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1200),
          content: Text('${item.foodName} na bandeja'),
        ),
      );
  }

  Future<void> _pickFood(Food food, EntrySource source) async {
    final serving = await showFoodPortionSheet(
      context,
      food: food,
      confirmLabel: 'Adicionar',
    );
    if (serving == null || !mounted) {
      return;
    }
    _addToTray(MealItem.fromServing(serving), source);
  }

  Future<void> _pickItem(MealItem item, EntrySource source) async {
    final catalogFood = await ref
        .read(foodCatalogRepositoryProvider)
        .getFood(item.foodId);
    if (!mounted) {
      return;
    }
    final food = MealItemFood.foodFor(item, catalogFood: catalogFood);
    final serving = await showFoodPortionSheet(
      context,
      food: food,
      confirmLabel: 'Adicionar',
      initialServing: MealItemFood.servingFor(food, item),
    );
    if (serving == null || !mounted) {
      return;
    }
    _addToTray(MealItem.fromServing(serving), source);
  }

  /// Cadastra um alimento novo e ja abre a porcao para a bandeja.
  Future<void> _createCustom({String? name, String? barcode}) async {
    final food = await context.push<Food>(
      '/custom-food',
      extra: CustomFoodFormArgs(initialName: name, barcode: barcode),
    );
    if (food == null || !mounted) {
      return;
    }
    if (_queryController.text.trim().isNotEmpty) {
      _search(_queryController.text);
    }
    await _pickFood(food, EntrySource.search);
  }

  Future<void> _scanBarcode() async {
    final code = await launchBarcodeScanner(context);
    if (code == null || !mounted) {
      return;
    }
    _queryController.text = code;
    _search(code);
    await ref.read(foodSearchControllerProvider.notifier).lookupBarcode();
    final food = ref.read(foodSearchControllerProvider).barcodeFood;
    if (food != null && mounted) {
      await _pickFood(food, EntrySource.barcode);
    }
  }

  Future<void> _save(MealSlot slot) async {
    if (_tray.isEmpty || _saving) {
      return;
    }
    setState(() => _saving = true);
    try {
      final count = await ref
          .read(diaryActionsProvider)
          .addItems(day: _day, slotId: slot.id, items: List.of(_tray));
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(count);
    } on AppException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final slots = ref.watch(mealSlotsProvider).value ?? const <MealSlot>[];
    final ready = ref.watch(foodCatalogReadyProvider);
    final slot = _currentSlot(slots);
    final today = ref.watch(diaryClockProvider)();
    final dayLabel = LocalDay.relativeLabel(_day, today: today);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Adicionar alimentos'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: const Key('add_food_slot_dropdown'),
                    initialValue: slot?.id,
                    isDense: true,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    items: [
                      for (final s in slots.where((s) => s.isEnabled))
                        DropdownMenuItem(value: s.id, child: Text(s.name)),
                    ],
                    onChanged: (value) => setState(() => _slotId = value),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  dayLabel,
                  style: AppTextStyles.condensedHeader(context, fontSize: 16),
                ),
              ],
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ready.when(
              data: (_) => _buildBody(context, slot),
              loading: () => const FoodCatalogPreparing(),
              error: (_, _) => FoodCatalogError(
                onRetry: () => ref.invalidate(foodCatalogReadyProvider),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: _tray.isEmpty || slot == null
          ? null
          : _TrayBar(
              tray: _tray,
              slotName: slot.name,
              saving: _saving,
              onRemove: (index) => setState(() => _tray.removeAt(index)),
              onSave: () => unawaited(_save(slot)),
            ),
    );
  }

  Widget _buildBody(BuildContext context, MealSlot? slot) {
    final search = ref.watch(foodSearchControllerProvider);
    final hasQuery = _queryController.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            key: const Key('add_food_search_field'),
            controller: _queryController,
            textInputAction: TextInputAction.search,
            onChanged: _search,
            decoration: InputDecoration(
              hintText: 'Buscar alimento ou código de barras',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasQuery)
                    IconButton(
                      tooltip: 'Limpar busca',
                      onPressed: () {
                        _queryController.clear();
                        _search('');
                      },
                      icon: const Icon(Icons.clear_rounded),
                    ),
                  if (barcodeScannerSupported)
                    IconButton(
                      key: const Key('add_food_scan_button'),
                      tooltip: 'Ler código de barras',
                      onPressed: () => unawaited(_scanBarcode()),
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                    ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              if (search.looksLikeBarcode && hasQuery) ...[
                BarcodeLookupPanel(
                  state: search,
                  onOpenFood: (food) =>
                      unawaited(_pickFood(food, EntrySource.barcode)),
                  onCreateCustom: (code) =>
                      unawaited(_createCustom(barcode: code)),
                ),
                const SizedBox(height: 12),
              ],
              if (hasQuery) ...[
                if (search.hits.isEmpty && !search.isSearching)
                  FoodNoResults(query: search.query)
                else
                  FoodResultsPanel(
                    hits: search.hits,
                    onOpenFood: (food) =>
                        unawaited(_pickFood(food, EntrySource.search)),
                  ),
                if (!search.looksLikeBarcode && !search.isSearching) ...[
                  const SizedBox(height: 12),
                  _CreateCustomButton(
                    query: _queryController.text.trim(),
                    prominent: search.hits.isEmpty,
                    onPressed: () => unawaited(
                      _createCustom(name: _queryController.text.trim()),
                    ),
                  ),
                ],
              ]
              else ...[
                SegmentedButton<int>(
                  key: const Key('add_food_tabs'),
                  segments: const [
                    ButtonSegment(
                      value: 0,
                      label: Text('Recentes'),
                      icon: Icon(Icons.history_rounded),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Text('Favoritos'),
                      icon: Icon(Icons.star_outline_rounded),
                    ),
                    ButtonSegment(
                      value: 2,
                      label: Text('Meus'),
                      icon: Icon(Icons.edit_note_rounded),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (value) =>
                      setState(() => _tab = value.first),
                ),
                const SizedBox(height: 12),
                if (slot == null)
                  const SizedBox.shrink()
                else if (_tab == 2)
                  CustomFoodList(
                    onCreate: () => unawaited(_createCustom()),
                    onOpen: (food) =>
                        unawaited(_pickFood(food, EntrySource.search)),
                    trailingFor: (_) => const Icon(Icons.add_rounded),
                  )
                else if (_tab == 0)
                  _RecentsList(
                    slot: slot,
                    onQuickAdd: (item) => _addToTray(item, EntrySource.recent),
                    onOpen: (item) =>
                        unawaited(_pickItem(item, EntrySource.recent)),
                  )
                else
                  _FavoritesList(
                    onQuickAdd: (item) =>
                        _addToTray(item, EntrySource.favorite),
                    onOpen: (item) =>
                        unawaited(_pickItem(item, EntrySource.favorite)),
                    onAddCombo: (meal) {
                      setState(() {
                        for (final item in meal.items) {
                          _tray.add((item, EntrySource.combo));
                        }
                      });
                    },
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RecentsList extends ConsumerWidget {
  const _RecentsList({
    required this.slot,
    required this.onQuickAdd,
    required this.onOpen,
  });

  final MealSlot slot;
  final ValueChanged<MealItem> onQuickAdd;
  final ValueChanged<MealItem> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recents = ref.watch(recentItemsProvider(slot.id));
    return recents.when(
      data: (items) {
        if (items.isEmpty) {
          return const _EmptyHint(
            text:
                'Seus recentes aparecem aqui depois dos primeiros registros. '
                'Use a busca acima para começar.',
          );
        }
        return _QuickItemsPanel(
          title: 'Costuma ir no ${slot.name}',
          items: items,
          onQuickAdd: onQuickAdd,
          onOpen: onOpen,
        );
      },
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _FavoritesList extends ConsumerWidget {
  const _FavoritesList({
    required this.onQuickAdd,
    required this.onOpen,
    required this.onAddCombo,
  });

  final ValueChanged<MealItem> onQuickAdd;
  final ValueChanged<MealItem> onOpen;
  final ValueChanged<FavoriteMeal> onAddCombo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final foods = ref.watch(favoriteFoodsProvider).value ?? const [];
    final meals = ref.watch(favoriteMealsProvider).value ?? const [];
    final tokens = ConcourseThemeTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    if (foods.isEmpty && meals.isEmpty) {
      return const _EmptyHint(
        text:
            'Marque alimentos com a estrela ao editar um registro, ou salve '
            'uma refeição inteira como combo pelo menu da refeição no Diário.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (meals.isNotEmpty) ...[
          ConcoursePanel(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ConcourseSectionHeader(title: 'Combos'),
                for (var i = 0; i < meals.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                meals[i].name,
                                style: textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${meals[i].items.length} itens · '
                                '${formatThousandsPtBr(meals[i].totals.kcal.round())} kcal',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonalIcon(
                          key: Key('combo_add_${meals[i].id}'),
                          onPressed: () => onAddCombo(meals[i]),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Tudo'),
                        ),
                      ],
                    ),
                  ),
                  if (i < meals.length - 1)
                    Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (foods.isNotEmpty)
          _QuickItemsPanel(
            title: 'Alimentos favoritos',
            items: foods,
            onQuickAdd: onQuickAdd,
            onOpen: onOpen,
          ),
      ],
    );
  }
}

class _QuickItemsPanel extends StatelessWidget {
  const _QuickItemsPanel({
    required this.title,
    required this.items,
    required this.onQuickAdd,
    required this.onOpen,
  });

  final String title;
  final List<MealItem> items;
  final ValueChanged<MealItem> onQuickAdd;
  final ValueChanged<MealItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    return ConcoursePanel(
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ConcourseSectionHeader(title: title),
          ),
          for (var i = 0; i < items.length; i++) ...[
            InkWell(
              key: Key('quick_item_${items[i].foodId}'),
              onTap: () => onOpen(items[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            items[i].foodName,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${items[i].quantityLabel} · '
                            '${formatThousandsPtBr(items[i].nutrients.kcal.round())} kcal',
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: Key('quick_add_${items[i].foodId}'),
                      tooltip: 'Adicionar ${items[i].foodName}',
                      onPressed: () => onQuickAdd(items[i]),
                      icon: Icon(
                        Icons.add_circle_outline_rounded,
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (i < items.length - 1)
              Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          ],
        ],
      ),
    );
  }
}

/// "Nao achou?": cadastra o alimento com o nome buscado.
class _CreateCustomButton extends StatelessWidget {
  const _CreateCustomButton({
    required this.query,
    required this.prominent,
    required this.onPressed,
  });

  final String query;
  final bool prominent;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      prominent ? 'Cadastrar "$query"' : 'Não achou? Cadastrar "$query"',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    const icon = Icon(Icons.add_rounded);
    const key = Key('add_food_create_custom');
    return prominent
        ? FilledButton.tonalIcon(
            key: key,
            onPressed: onPressed,
            icon: icon,
            label: label,
          )
        : OutlinedButton.icon(
            key: key,
            onPressed: onPressed,
            icon: icon,
            label: label,
          );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.recessedCell,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.ruleColor),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          height: 1.4,
        ),
      ),
    );
  }
}

/// Bandeja com os itens escolhidos, salva tudo na refeicao de uma vez.
class _TrayBar extends StatelessWidget {
  const _TrayBar({
    required this.tray,
    required this.slotName,
    required this.saving,
    required this.onRemove,
    required this.onSave,
  });

  final List<(MealItem, EntrySource)> tray;
  final String slotName;
  final bool saving;
  final ValueChanged<int> onRemove;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final total = tray.fold<double>(0, (sum, t) => sum + t.$1.nutrients.kcal);
    final countLabel = tray.length == 1 ? '1 item' : '${tray.length} itens';

    return Material(
      color: tokens.panelSurface,
      shape: Border(top: BorderSide(color: tokens.strongRuleColor)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: tray.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, index) => InputChip(
                    key: Key('tray_item_$index'),
                    label: Text(tray[index].$1.foodName),
                    onDeleted: () => onRemove(index),
                    deleteButtonTooltipMessage: 'Tirar da bandeja',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$countLabel · ${formatThousandsPtBr(total.round())} kcal',
                          key: const Key('diary_tray_summary'),
                          style: AppTextStyles.condensedHeader(
                            context,
                            fontSize: 17,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          'em $slotName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    key: const Key('diary_tray_save_button'),
                    onPressed: saving ? null : onSave,
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Salvar'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
