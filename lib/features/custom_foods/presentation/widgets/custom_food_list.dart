import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/custom_foods/presentation/controllers/custom_food_providers.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Medida principal e energia dela: `fatia (50 g) · 130 kcal`.
String customFoodServingSummary(Food food) {
  final portion = food.suggestedPortion;
  final kcal = (food.per100g.kcal * portion.grams / 100).round();
  return '${portion.chipLabel} · $kcal kcal';
}

/// Lista dos alimentos da pessoa (tela "Meus alimentos" e aba do registro).
class CustomFoodList extends ConsumerWidget {
  const CustomFoodList({
    super.key,
    required this.onOpen,
    required this.onCreate,
    this.trailingFor,
  });

  final ValueChanged<Food> onOpen;
  final VoidCallback onCreate;
  final Widget Function(Food food)? trailingFor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final foods = ref.watch(customFoodsProvider).value ?? const <Food>[];
    final tokens = ConcourseThemeTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.tonalIcon(
          key: const Key('custom_food_create_button'),
          onPressed: onCreate,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Cadastrar alimento'),
        ),
        const SizedBox(height: 12),
        if (foods.isEmpty)
          Container(
            key: const Key('custom_foods_empty'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tokens.recessedCell,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tokens.ruleColor),
            ),
            child: Text(
              'Pão da padaria, marmita do restaurante, a marca nova do '
              'mercado: cadastre uma vez (foto do rótulo, voz ou à mão) e '
              'registre sempre, inclusive falando.',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          )
        else
          ConcoursePanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < foods.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: tokens.ruleColor),
                  ListTile(
                    key: Key('custom_food_row_${foods[i].id}'),
                    onTap: () => onOpen(foods[i]),
                    title: Text(
                      foods[i].displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      [
                        if (foods[i].brand != null) foods[i].brand!,
                        customFoodServingSummary(foods[i]),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.tabularNumber(
                        context,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    trailing: trailingFor?.call(foods[i]),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
