import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/food_catalog/presentation/widgets/food_portion_picker.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';

/// Abre a folha de porcao de [food]. Com [confirmLabel], devolve a porcao
/// escolhida ao confirmar; sem ele, funciona como consulta (so "Fechar").
Future<Serving?> showFoodPortionSheet(
  BuildContext context, {
  required Food food,
  String? confirmLabel,
  Serving? initialServing,
}) {
  return showModalBottomSheet<Serving>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) =>
        FoodPortionSheet(
          food: food,
          confirmLabel: confirmLabel,
          initialServing: initialServing,
        ),
  );
}

class FoodPortionSheet extends StatefulWidget {
  const FoodPortionSheet({
    required this.food,
    super.key,
    this.confirmLabel,
    this.initialServing,
  });

  final Food food;
  final String? confirmLabel;
  final Serving? initialServing;

  @override
  State<FoodPortionSheet> createState() => _FoodPortionSheetState();
}

class _FoodPortionSheetState extends State<FoodPortionSheet> {
  late Serving _serving;

  @override
  void initState() {
    super.initState();
    final portion = widget.food.suggestedPortion;
    _serving =
        widget.initialServing ??
        Serving(
          food: widget.food,
          portion: portion,
          quantity: portion.isGram ? 100 : 1,
        );
  }

  @override
  Widget build(BuildContext context) {
    final food = widget.food;
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final per100 = food.per100g;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final hasHouseholdMeasures = food.portions.any(
      (p) => !p.isGram && !p.isMilliliter,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              key: const Key('food_portion_sheet'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  food.displayName,
                  style: AppTextStyles.condensedHeader(context, fontSize: 24),
                ),
                const SizedBox(height: 4),
                Text(
                  [food.name, ?food.brand].join(' · '),
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                FoodPortionPicker(
                  food: food,
                  initialServing: _serving,
                  onChanged: (next) => setState(() => _serving = next),
                ),
                const SizedBox(height: 12),
                _MicronutrientLines(serving: _serving),
                const SizedBox(height: 12),
                Divider(height: 1, color: tokens.ruleColor),
                const SizedBox(height: 10),
                Text(
                  'Por 100 g: ${formatThousandsPtBr(per100.kcal.round())} kcal · '
                  'P ${formatDecimalPtBr(per100.proteinG)} g · '
                  'C ${formatDecimalPtBr(per100.carbsG)} g · '
                  'G ${formatDecimalPtBr(per100.fatG)} g',
                  style: textTheme.labelMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hasHouseholdMeasures
                      ? 'Fonte: ${food.source.citationPtBr}. Medidas caseiras '
                            'são aproximações de referência.'
                      : 'Fonte: ${food.source.citationPtBr}.',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                if (widget.confirmLabel != null)
                  FilledButton(
                    key: const Key('food_portion_confirm_button'),
                    onPressed: _serving.grams <= 0
                        ? null
                        : () => Navigator.of(context).pop(_serving),
                    child: Text(widget.confirmLabel!),
                  )
                else
                  OutlinedButton(
                    key: const Key('food_portion_close_button'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Fechar'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Sodio e principais micronutrientes da porcao, quando a fonte informa.
class _MicronutrientLines extends StatelessWidget {
  const _MicronutrientLines({required this.serving});

  final Serving serving;

  static const List<(String, String, String)> _labels = [
    ('calcium_mg', 'Cálcio', 'mg'),
    ('iron_mg', 'Ferro', 'mg'),
    ('potassium_mg', 'Potássio', 'mg'),
    ('magnesium_mg', 'Magnésio', 'mg'),
    ('zinc_mg', 'Zinco', 'mg'),
    ('vitamin_c_mg', 'Vitamina C', 'mg'),
    ('rae_mcg', 'Vitamina A (RAE)', 'mcg'),
  ];

  @override
  Widget build(BuildContext context) {
    final factor = serving.grams / 100;
    final sodium = serving.nutrients.sodiumMg;
    final lines = <(String, String)>[
      if (sodium != null)
        ('Sódio', '${formatDecimalPtBr(sodium, fractionDigits: 0)} mg'),
      for (final (key, label, unit) in _labels)
        if (serving.food.micronutrients[key] case final value?)
          (
            label,
            '${formatDecimalPtBr(value * factor, fractionDigits: value * factor < 10 ? 1 : 0)} $unit',
          ),
    ];
    if (lines.isEmpty) {
      return const SizedBox.shrink();
    }

    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    return ExpansionTile(
      key: const Key('food_micronutrients_tile'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      title: Text('Micronutrientes da porção', style: textTheme.titleSmall),
      children: [
        for (final (label, value) in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Text(
                  value,
                  style: textTheme.bodySmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
