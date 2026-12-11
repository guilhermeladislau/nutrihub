import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/data/open_food_facts_client.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';

/// De onde veio o produto encontrado pelo codigo de barras.
enum BarcodeLookupOrigin { localCache, openFoodFacts, notFound }

final class BarcodeLookupResult {
  const BarcodeLookupResult({required this.origin, this.food});

  final BarcodeLookupOrigin origin;
  final Food? food;
}

/// Busca por codigo de barras: cache SQLite primeiro e, se online,
/// Open Food Facts (gravando o produto para uso offline depois).
final class BarcodeLookupService {
  BarcodeLookupService({required this._repository, required this._client});

  final FoodCatalogRepository _repository;
  final OpenFoodFactsClient _client;

  Future<BarcodeLookupResult> lookup(
    String barcode, {
    required bool online,
  }) async {
    final cached = await _repository.findByBarcode(barcode);
    if (cached != null) {
      return BarcodeLookupResult(
        origin: BarcodeLookupOrigin.localCache,
        food: cached,
      );
    }
    if (!online) {
      return const BarcodeLookupResult(origin: BarcodeLookupOrigin.notFound);
    }

    final remote = await _client.fetchByBarcode(barcode);
    if (remote == null) {
      return const BarcodeLookupResult(origin: BarcodeLookupOrigin.notFound);
    }
    await _repository.upsertExternalFood(remote);
    return BarcodeLookupResult(
      origin: BarcodeLookupOrigin.openFoodFacts,
      food: await _repository.getFood(remote.id) ?? remote,
    );
  }
}

final barcodeLookupServiceProvider = Provider<BarcodeLookupService>((ref) {
  return BarcodeLookupService(
    repository: ref.watch(foodCatalogRepositoryProvider),
    client: ref.watch(openFoodFactsClientProvider),
  );
});
