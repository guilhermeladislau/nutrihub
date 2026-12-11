import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';

/// Seletor de quantidade + medida com recalculo imediato de macros.
///
/// Trocar de medida converte a quantidade preservando o peso
/// (`2 fatias` -> `50 g`).
class FoodPortionPicker extends StatefulWidget {
  const FoodPortionPicker({
    required this.food,
    required this.onChanged,
    super.key,
    this.initialServing,
  });

  final Food food;
  final Serving? initialServing;
  final ValueChanged<Serving> onChanged;

  @override
  State<FoodPortionPicker> createState() => _FoodPortionPickerState();
}

class _FoodPortionPickerState extends State<FoodPortionPicker> {
  late Serving _serving;
  late final TextEditingController _quantityController;

  @override
  void initState() {
    super.initState();
    _serving =
        widget.initialServing ??
        Serving(
          food: widget.food,
          portion: widget.food.suggestedPortion,
          quantity: widget.food.suggestedPortion.isGram ? 100 : 1,
        );
    _quantityController = TextEditingController(
      text: _formatQuantity(_serving.quantity),
    );
  }

  @override
  void dispose() {
    _quantityController.dispose();
    super.dispose();
  }

  static String _formatQuantity(double value) {
    return formatCompactDecimalPtBr(value, maxFractionDigits: 2);
  }

  void _emit(Serving next, {bool syncText = true}) {
    setState(() => _serving = next);
    if (syncText) {
      _quantityController.text = _formatQuantity(next.quantity);
    }
    widget.onChanged(next);
  }

  void _selectPortion(FoodPortion portion) {
    if (portion == _serving.portion) {
      return;
    }
    _emit(_serving.convertTo(portion));
  }

  void _step(int direction) {
    final step = _serving.portion.isGram || _serving.portion.isMilliliter
        ? 10.0
        : 0.5;
    final next = (_serving.quantity + direction * step).clamp(0, 9999);
    _emit(_serving.copyWith(quantity: next.toDouble()));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final nutrients = _serving.nutrients;
    final portion = _serving.portion;
    final unitText = portion.isGram
        ? 'g'
        : portion.isMilliliter
        ? 'ml'
        : portion.label;
    final equivalence = portion.isGram
        ? '${_formatQuantity(_serving.grams)} g'
        : '${_formatQuantity(_serving.quantity)} × $unitText = '
              '${_formatQuantity(_serving.grams)} g';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton.outlined(
              key: const Key('portion_decrement_button'),
              tooltip: 'Diminuir',
              onPressed: _serving.quantity <= 0 ? null : () => _step(-1),
              icon: const Icon(Icons.remove_rounded),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const Key('portion_quantity_field'),
                controller: _quantityController,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                style: AppTextStyles.tabularNumber(context, fontSize: 24),
                decoration: InputDecoration(
                  labelText: 'Quantidade',
                  suffixText: portion.isGram || portion.isMilliliter
                      ? unitText
                      : null,
                ),
                onChanged: (raw) {
                  final value = parseDecimalPtBr(raw);
                  if (value == null || value < 0) {
                    return;
                  }
                  _emit(_serving.copyWith(quantity: value), syncText: false);
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              key: const Key('portion_increment_button'),
              tooltip: 'Aumentar',
              onPressed: () => _step(1),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Medida',
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in widget.food.portions)
              ChoiceChip(
                key: Key('portion_chip_${option.unitKey}'),
                label: Text(option.chipLabel),
                selected: option == portion,
                onSelected: (_) => _selectPortion(option),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: tokens.recessedCell,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: tokens.ruleColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                equivalence,
                key: const Key('portion_grams_label'),
                style: AppTextStyles.condensedHeader(
                  context,
                  fontSize: 15,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatThousandsPtBr(nutrients.kcal.round()),
                    key: const Key('portion_kcal_value'),
                    style: AppTextStyles.tabularNumber(context, fontSize: 34),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      'KCAL',
                      style: AppTextStyles.condensedHeader(
                        context,
                        fontSize: 13,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _MacroCell(
                    label: 'Proteína',
                    value: nutrients.proteinG,
                    valueKey: const Key('portion_protein_value'),
                  ),
                  _MacroCell(
                    label: 'Carboidrato',
                    value: nutrients.carbsG,
                    valueKey: const Key('portion_carbs_value'),
                  ),
                  _MacroCell(
                    label: 'Gordura',
                    value: nutrients.fatG,
                    valueKey: const Key('portion_fat_value'),
                  ),
                  _MacroCell(
                    label: 'Fibras',
                    value: nutrients.fiberG,
                    valueKey: const Key('portion_fiber_value'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MacroCell extends StatelessWidget {
  const _MacroCell({
    required this.label,
    required this.value,
    required this.valueKey,
  });

  final String label;
  final double value;
  final Key valueKey;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${formatDecimalPtBr(value)} g',
            key: valueKey,
            style: AppTextStyles.tabularNumber(context, fontSize: 18),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
