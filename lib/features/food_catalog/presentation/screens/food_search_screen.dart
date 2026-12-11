import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/food_catalog/presentation/controllers/food_search_controller.dart';
import 'package:nutrihub/features/food_catalog/presentation/widgets/food_portion_sheet.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Catalogo offline de alimentos: busca sem acento, codigo de barras e
/// consulta de porcoes em gramas ou medidas caseiras.
class FoodSearchScreen extends ConsumerStatefulWidget {
  const FoodSearchScreen({super.key});

  @override
  ConsumerState<FoodSearchScreen> createState() => _FoodSearchScreenState();
}

class _FoodSearchScreenState extends ConsumerState<FoodSearchScreen> {
  static const List<String> _suggestions = [
    'pao queijo',
    'aipim',
    'frango grelhado',
    'acai',
    'cuscuz',
    'arroz com feijao',
  ];

  final _queryController = TextEditingController();

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  void _search(String value) {
    unawaited(ref.read(foodSearchControllerProvider.notifier).search(value));
  }

  void _useSuggestion(String value) {
    _queryController.text = value;
    _search(value);
  }

  void _clear() {
    _queryController.clear();
    _search('');
  }

  Future<void> _openFood(Food food) async {
    await showFoodPortionSheet(context, food: food);
  }

  @override
  Widget build(BuildContext context) {
    final ready = ref.watch(foodCatalogReadyProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Catálogo de alimentos')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ready.when(
              data: (_) => _buildCatalog(context),
              loading: () => const _CatalogPreparing(),
              error: (error, _) => _CatalogError(
                onRetry: () => ref.invalidate(foodCatalogReadyProvider),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCatalog(BuildContext context) {
    final state = ref.watch(foodSearchControllerProvider);
    final count = ref.watch(foodCatalogCountProvider).value;
    final colorScheme = Theme.of(context).colorScheme;
    final hasQuery = state.query.trim().isNotEmpty;

    final statusParts = [
      if (count != null) '${formatThousandsPtBr(count)} alimentos offline',
      if (hasQuery && state.lastLatencyMs != null)
        'busca em ${formatDecimalPtBr(state.lastLatencyMs!)} ms',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            key: const Key('food_search_field'),
            controller: _queryController,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: _search,
            decoration: InputDecoration(
              hintText: 'Ex.: pao queijo, aipim, frango grelhado ou código',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: hasQuery
                  ? IconButton(
                      tooltip: 'Limpar busca',
                      onPressed: _clear,
                      icon: const Icon(Icons.clear_rounded),
                    )
                  : null,
            ),
          ),
        ),
        if (statusParts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              statusParts.join(' · '),
              key: const Key('food_search_status'),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (state.looksLikeBarcode) ...[
                _BarcodePanel(state: state, onOpenFood: _openFood),
                const SizedBox(height: 12),
              ],
              if (!hasQuery)
                _StartPanel(
                  suggestions: _suggestions,
                  onSuggestion: _useSuggestion,
                  onOpenFood: _openFood,
                )
              else if (state.hits.isEmpty && !state.isSearching)
                _NoResults(query: state.query)
              else
                _ResultsPanel(hits: state.hits, onOpenFood: _openFood),
              const SizedBox(height: 16),
              Text(
                'Fonte principal: ${FoodSource.taco.citationPtBr}. '
                'Medidas caseiras são aproximações de referência.',
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ResultsPanel extends StatelessWidget {
  const _ResultsPanel({required this.hits, required this.onOpenFood});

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
            _FoodResultRow(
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

class _FoodResultRow extends StatelessWidget {
  const _FoodResultRow({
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

class _StartPanel extends ConsumerWidget {
  const _StartPanel({
    required this.suggestions,
    required this.onSuggestion,
    required this.onOpenFood,
  });

  final List<String> suggestions;
  final ValueChanged<String> onSuggestion;
  final ValueChanged<Food> onOpenFood;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final frequent = ref.watch(frequentFoodsProvider).value ?? const [];
    final tokens = ConcourseThemeTokens.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (frequent.isNotEmpty) ...[
          ConcoursePanel(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ConcourseSectionHeader(title: 'Seus frequentes'),
                for (var i = 0; i < frequent.length; i++) ...[
                  _FoodResultRow(
                    food: frequent[i],
                    onTap: () => onOpenFood(frequent[i]),
                  ),
                  if (i < frequent.length - 1)
                    Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        ConcoursePanel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ConcourseSectionHeader(
                title: 'Busca brasileira',
                subtitle:
                    'Digite sem acento e do jeito que você fala: aipim, '
                    'macaxeira, cacetinho, pão de sal.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final suggestion in suggestions)
                    ActionChip(
                      key: Key('food_suggestion_$suggestion'),
                      label: Text(suggestion),
                      onPressed: () => onSuggestion(suggestion),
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

class _NoResults extends StatelessWidget {
  const _NoResults({required this.query});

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

class _BarcodePanel extends ConsumerWidget {
  const _BarcodePanel({required this.state, required this.onOpenFood});

  final FoodSearchState state;
  final ValueChanged<Food> onOpenFood;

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
            _FoodResultRow(food: food, onTap: () => onOpenFood(food)),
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
          ],
        ],
      ),
    );
  }
}

class _CatalogPreparing extends StatelessWidget {
  const _CatalogPreparing();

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

class _CatalogError extends StatelessWidget {
  const _CatalogError({required this.onRetry});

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
