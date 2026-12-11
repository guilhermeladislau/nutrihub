import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/food_catalog/presentation/controllers/food_search_controller.dart';
import 'package:nutrihub/features/food_catalog/presentation/widgets/food_portion_sheet.dart';
import 'package:nutrihub/features/food_catalog/presentation/widgets/food_search_widgets.dart';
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
      appBar: AppBar(
        title: const Text('Catálogo de alimentos'),
        actions: [
          IconButton(
            key: const Key('open_my_foods_button'),
            tooltip: 'Meus alimentos',
            onPressed: () => unawaited(context.push('/my-foods')),
            icon: const Icon(Icons.edit_note_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ready.when(
              data: (_) => _buildCatalog(context),
              loading: () => const FoodCatalogPreparing(),
              error: (error, _) => FoodCatalogError(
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
                BarcodeLookupPanel(state: state, onOpenFood: _openFood),
                const SizedBox(height: 12),
              ],
              if (!hasQuery)
                _StartPanel(
                  suggestions: _suggestions,
                  onSuggestion: _useSuggestion,
                  onOpenFood: _openFood,
                )
              else if (state.hits.isEmpty && !state.isSearching)
                FoodNoResults(query: state.query)
              else
                FoodResultsPanel(hits: state.hits, onOpenFood: _openFood),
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
                  FoodResultRow(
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
