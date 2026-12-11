import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/food_catalog/domain/search_text.dart';
import 'package:nutrihub/features/voice_logging/data/voice_memory_repository.dart';
import 'package:nutrihub/features/voice_logging/domain/voice_meal.dart';

/// Item falado ja associado (ou nao) ao catalogo, pronto para revisao.
final class ResolvedVoiceItem {
  const ResolvedVoiceItem({
    required this.spoken,
    required this.candidates,
    required this.serving,
    required this.isEstimated,
    required this.fromMemory,
  });

  final SpokenFoodItem spoken;

  /// Ate 3 opcoes provaveis (a escolhida inclusa) para troca em 1 toque.
  final List<Food> candidates;

  /// `null` = nao encontrado no banco.
  final Serving? serving;

  /// Quantidade nao dita (ou medida sem conversao): destaque amarelo.
  final bool isEstimated;

  /// Escolha veio da memoria pessoal do usuario.
  final bool fromMemory;

  Food? get food => serving?.food;

  bool get isResolved => serving != null;

  ResolvedVoiceItem copyWith({
    Serving? serving,
    bool? isEstimated,
    bool? fromMemory,
    List<Food>? candidates,
  }) {
    return ResolvedVoiceItem(
      spoken: spoken,
      candidates: candidates ?? this.candidates,
      serving: serving ?? this.serving,
      isEstimated: isEstimated ?? this.isEstimated,
      fromMemory: fromMemory ?? this.fromMemory,
    );
  }

  /// Troca o alimento mantendo o que foi dito (peso ou medida caseira).
  ResolvedVoiceItem swapTo(Food food) {
    final current = serving;
    final Serving next;
    if (current == null) {
      next = FoodVoiceResolver.servingFor(food, spoken).$1;
    } else if (current.portion.isGram || current.portion.isMilliliter) {
      final same = food.portions.where(
        (p) => p.unitKey == current.portion.unitKey,
      );
      next = Serving(
        food: food,
        portion: same.isEmpty ? FoodPortion.gram : same.first,
        quantity: current.quantity,
      );
    } else {
      final same = FoodVoiceResolver.portionFor(food, current.portion.unitKey);
      next = same != null
          ? Serving(food: food, portion: same, quantity: current.quantity)
          : Serving(
              food: food,
              portion: FoodPortion.gram,
              quantity: current.grams.roundToDouble(),
            );
    }
    return ResolvedVoiceItem(
      spoken: spoken,
      candidates: candidates.any((c) => c.id == food.id)
          ? candidates
          : [food, ...candidates.take(2)],
      serving: next,
      isEstimated: isEstimated,
      fromMemory: false,
    );
  }
}

/// Motor local de associacao: memoria pessoal > busca FTS5 no catalogo,
/// convertendo a medida falada para gramas pelas `food_portions`.
final class FoodVoiceResolver {
  FoodVoiceResolver({required this._catalog, required this._memory});

  final FoodCatalogRepository _catalog;
  final VoiceMemoryRepository _memory;

  static const maxCandidates = 3;

  Future<List<ResolvedVoiceItem>> resolve(
    String userId,
    VoiceMealDraft draft,
  ) async {
    return [for (final item in draft.items) await resolveItem(userId, item)];
  }

  Future<ResolvedVoiceItem> resolveItem(
    String userId,
    SpokenFoodItem spoken,
  ) async {
    final alias = await _memory.find(userId, spoken.foodQuery);
    final remembered = alias == null
        ? null
        : await _catalog.getFood(alias.foodId);

    final hits = await _catalog.search(
      spoken.foodQuery,
      userId: userId,
      limit: maxCandidates + 1,
    );
    final top = remembered ?? (hits.isEmpty ? null : hits.first.food);
    final siblings = top == null
        ? const <Food>[]
        : await _preparationSiblings(top, userId);
    final seen = <String>{};
    final candidates = <Food>[
      for (final food in [?top, ...siblings, for (final h in hits) h.food])
        if (seen.add(food.id)) food,
    ].take(maxCandidates).toList();

    if (candidates.isEmpty) {
      return ResolvedVoiceItem(
        spoken: spoken,
        candidates: const [],
        serving: null,
        isEstimated: true,
        fromMemory: false,
      );
    }

    final food = candidates.first;
    final (serving, estimated) = servingFor(
      food,
      spoken,
      rememberedUnitKey: remembered != null ? alias?.portionUnitKey : null,
    );
    return ResolvedVoiceItem(
      spoken: spoken,
      candidates: candidates,
      serving: serving,
      isEstimated: estimated,
      fromMemory: remembered != null,
    );
  }

  static final RegExp _preparationWords = RegExp(
    r'\b(grelhad|cozid|frit|assad|refogad|ensopad|mexid|empanad)[a-z]*\b|'
    r'\b(crua?s?)\b|\b(a|à) milanesa\b|\bno vapor\b',
  );

  /// Mesmo alimento em outros preparos (`Peito de frango grelhado` ->
  /// cozido, assado...), para a troca de preparo em 1 toque.
  Future<List<Food>> _preparationSiblings(Food top, String userId) async {
    final display = SearchText.fold(top.displayName);
    final base = display
        .replaceAll(_preparationWords, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (base == display || base.isEmpty) {
      return const [];
    }
    final hits = await _catalog.search(base, userId: userId, limit: 12);
    final siblings = [
      for (final h in hits)
        if (h.food.id != top.id &&
            SearchText.fold(h.food.displayName).startsWith(base) &&
            _preparationWords.hasMatch(SearchText.fold(h.food.displayName)))
          h.food,
    ];
    // Escolhido ja preparado: a versao crua nao vira atalho (feijao cru e
    // raro); ela continua acessivel pela busca normal.
    final raw = RegExp(r'\bcrua?s?\b');
    if (!raw.hasMatch(display)) {
      siblings.removeWhere((f) => raw.hasMatch(SearchText.fold(f.displayName)));
    }
    siblings.sort((a, b) => b.popularity.compareTo(a.popularity));
    return siblings;
  }

  /// Porcao a partir do que foi dito. Retorna `(porcao, estimada?)`.
  static (Serving, bool) servingFor(
    Food food,
    SpokenFoodItem spoken, {
    String? rememberedUnitKey,
  }) {
    final unit = spoken.unit;
    final quantity = spoken.quantity;

    if (unit != null) {
      final grams = SpokenUnits.directGrams(unit, quantity ?? 0);
      if (grams != null && grams > 0) {
        final isVolume =
            unit == SpokenUnits.milliliters || unit == SpokenUnits.liters;
        final ml = food.portions.where((p) => p.isMilliliter);
        return (
          Serving(
            food: food,
            portion: isVolume && ml.isNotEmpty ? ml.first : FoodPortion.gram,
            quantity: grams,
          ),
          false,
        );
      }
      final portion = portionFor(food, unit);
      if (portion != null) {
        return (
          Serving(food: food, portion: portion, quantity: quantity ?? 1),
          !spoken.hasStatedQuantity,
        );
      }
      // Medida dita mas inexistente para este alimento: estima.
      return (_suggested(food, quantity), true);
    }

    if (spoken.hasStatedQuantity) {
      // Contagem simples ("dois ovos"): unidade ou medida caseira padrao.
      final unitPortion = portionFor(food, 'unidade');
      final household = unitPortion ?? food.suggestedPortion;
      if (!household.isGram && !household.isMilliliter) {
        return (
          Serving(food: food, portion: household, quantity: quantity!),
          false,
        );
      }
      return (_suggested(food, null), true);
    }

    if (rememberedUnitKey != null) {
      final remembered = portionFor(food, rememberedUnitKey);
      if (remembered != null && !remembered.isGram) {
        return (Serving(food: food, portion: remembered, quantity: 1), true);
      }
    }
    return (_suggested(food, null), true);
  }

  static Serving _suggested(Food food, double? quantity) {
    final portion = food.suggestedPortion;
    final isWeight = portion.isGram || portion.isMilliliter;
    return Serving(
      food: food,
      portion: portion,
      quantity: isWeight ? 100 : (quantity ?? 1),
    );
  }

  /// Medida do alimento para a medida falada, com familias equivalentes
  /// (`unidade` ~ `unidade_m`, `copo_americano` ~ `copo_grande`...).
  static FoodPortion? portionFor(Food food, String unit) {
    final portions = food.portions;
    for (final p in portions) {
      if (p.unitKey == unit) {
        return p;
      }
    }
    final family = switch (unit) {
      'unidade' => ['unidade_m', 'unidade', 'unidade_g', 'unidade_p'],
      'copo_americano' || 'copo_grande' => ['copo_americano', 'copo_grande'],
      'xicara_cha' => ['xicara_cha', 'xicara_cafe', 'caneca'],
      'bife' || 'file' => ['bife', 'file'],
      'porcao' => ['porcao', 'porcao_rotulo'],
      'pedaco' => ['pedaco', 'fatia'],
      _ => const <String>[],
    };
    for (final key in family) {
      for (final p in portions) {
        if (p.unitKey == key) {
          return p;
        }
      }
    }
    if (unit.startsWith('unidade') || unit == 'porcao') {
      for (final p in portions) {
        if (p.unitKey.startsWith('unidade')) {
          return p;
        }
      }
    }
    return null;
  }
}

final foodVoiceResolverProvider = Provider<FoodVoiceResolver>((ref) {
  return FoodVoiceResolver(
    catalog: ref.watch(foodCatalogRepositoryProvider),
    memory: ref.watch(voiceMemoryRepositoryProvider),
  );
});
