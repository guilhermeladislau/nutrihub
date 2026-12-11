import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/food_catalog/presentation/controllers/food_search_controller.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

// Blocos visuais compartilhados pela busca do catalogo e pela adicao ao
// diario (Modulo 3).

class FoodResultsPanel extends StatelessWidget {
  const FoodResultsPanel({
    super.key,
    required this.hits,
    required this.onOpenFood,
  });

  final List<FoodSearchHit> hits;
  final ValueChanged<Food> onOpenFood;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    return ConcoursePanel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < hits.length; i++) ...[
            FoodResultRow(
              food: hits[i].food,
              usageCount: hits[i].usageCount,
              onTap: () => onOpenFood(hits[i].food),
            ),
            if (i < hits.length - 1)
              Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          ],
        ],
      ),
    );
  }
}

class FoodResultRow extends StatelessWidget {
  const FoodResultRow({
    super.key,
    required this.food,
    required this.onTap,
    this.usageCount = 0,
  });

  final Food food;
  final int usageCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final subtitle = [
      food.category,
      ?food.brand,
      if (usageCount > 0) 'usado $usageCount×',
    ].join(' · ');

    return InkWell(
      key: Key('food_result_${food.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    food.displayName,
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatThousandsPtBr(food.per100g.kcal.round()),
                  style: AppTextStyles.tabularNumber(context, fontSize: 20),
                ),
                Text(
                  food.isLiquid ? 'kcal/100 ml' : 'kcal/100 g',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class FoodNoResults extends StatelessWidget {
  const FoodNoResults({super.key, required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('food_search_empty'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.recessedCell,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.ruleColor),
      ),
      child: Text(
        'Nada encontrado para "${query.trim()}". Tente um termo mais curto '
        'ou um sinônimo (ex.: aipim, macaxeira, mandioca).',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: colorScheme.onSurfaceVariant, height: 1.4),
      ),
    );
  }
}

class BarcodeLookupPanel extends ConsumerWidget {
  const BarcodeLookupPanel({
    super.key,
    required this.state,
    required this.onOpenFood,
    this.onCreateCustom,
  });

  final FoodSearchState state;
  final ValueChanged<Food> onOpenFood;

  /// Produto sem cadastro: abre o formulario com o codigo preenchido.
  final ValueChanged<String>? onCreateCustom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final code = state.query.trim();

    final (Color? lamp, String? message) = switch (state.barcodeStatus) {
      BarcodeLookupStatus.notFound => (
        tokens.signalAmber,
        'Produto não encontrado no Open Food Facts.',
      ),
      BarcodeLookupStatus.offline => (
        tokens.signalAmber,
        'Sem internet: só produtos já consultados ficam disponíveis offline.',
      ),
      BarcodeLookupStatus.failed => (
        tokens.signalAmber,
        state.barcodeMessage ?? 'Não foi possível consultar agora.',
      ),
      _ => (null, null),
    };

    return ConcoursePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.qr_code_2_rounded, color: colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Código de barras $code',
                  style: textTheme.titleSmall,
                ),
              ),
              FilledButton.tonal(
                key: const Key('barcode_lookup_button'),
                onPressed: state.barcodeStatus == BarcodeLookupStatus.searching
                    ? null
                    : () => unawaited(
                        ref
                            .read(foodSearchControllerProvider.notifier)
                            .lookupBarcode(),
                      ),
                child: const Text('Consultar'),
              ),
            ],
          ),
          if (state.barcodeStatus == BarcodeLookupStatus.searching) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          if (state.barcodeFood case final food?) ...[
            const SizedBox(height: 8),
            FoodResultRow(food: food, onTap: () => onOpenFood(food)),
          ],
          if (message != null && lamp != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                SignalLamp(color: lamp),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    message,
                    key: const Key('barcode_lookup_message'),
                    style: textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            if (onCreateCustom != null &&
                state.barcodeStatus == BarcodeLookupStatus.notFound)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: const Key('barcode_create_custom'),
                  onPressed: () => onCreateCustom!(code),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Cadastrar este produto'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class FoodCatalogPreparing extends StatelessWidget {
  const FoodCatalogPreparing({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 14),
          Text('Preparando catálogo offline...'),
        ],
      ),
    );
  }
}

class FoodCatalogError extends StatelessWidget {
  const FoodCatalogError({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Não foi possível preparar o catálogo de alimentos.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onRetry,
              child: const Text('Tentar de novo'),
            ),
          ],
        ),
      ),
    );
  }
}
