import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/data/open_food_facts_client.dart';
import 'package:nutrihub/features/food_catalog/data/remote_food_products_gateway.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';

/// De onde veio o produto encontrado pelo codigo de barras.
enum BarcodeLookupOrigin { localCache, sharedCache, openFoodFacts, notFound }

final class BarcodeLookupResult {
  const BarcodeLookupResult({required this.origin, this.food});

  final BarcodeLookupOrigin origin;
  final Food? food;
}

/// Busca por codigo de barras: SQLite local -> cache compartilhado
/// (Supabase) -> Open Food Facts. O que vier de fora fica gravado no
/// aparelho para uso offline.
final class BarcodeLookupService {
  BarcodeLookupService({
    required this._repository,
    required this._client,
    this._remote = const NoRemoteFoodProducts(),
  });

  final FoodCatalogRepository _repository;
  final OpenFoodFactsClient _client;
  final RemoteFoodProductsGateway _remote;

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

    final shared = await _tryShared(barcode);
    if (shared != null) {
      await _repository.upsertExternalFood(shared);
      return BarcodeLookupResult(
        origin: BarcodeLookupOrigin.sharedCache,
        food: await _repository.getFood(shared.id) ?? shared,
      );
    }

    final remote = await _client.fetchByBarcode(barcode);
    if (remote == null) {
      return const BarcodeLookupResult(origin: BarcodeLookupOrigin.notFound);
    }
    await _repository.upsertExternalFood(remote);
    await _tryContribute(remote);
    return BarcodeLookupResult(
      origin: BarcodeLookupOrigin.openFoodFacts,
      food: await _repository.getFood(remote.id) ?? remote,
    );
  }

  /// Falha no cache compartilhado nunca impede a consulta ao OFF.
  Future<Food?> _tryShared(String barcode) async {
    try {
      return await _remote.findByBarcode(barcode);
    } on Object {
      return null;
    }
  }

  Future<void> _tryContribute(Food food) async {
    try {
      await _remote.contribute(food);
    } on Object {
      // Contribuicao e opcional.
    }
  }
}

final barcodeLookupServiceProvider = Provider<BarcodeLookupService>((ref) {
  return BarcodeLookupService(
    repository: ref.watch(foodCatalogRepositoryProvider),
    client: ref.watch(openFoodFactsClientProvider),
    remote: ref.watch(remoteFoodProductsGatewayProvider),
  );
});
