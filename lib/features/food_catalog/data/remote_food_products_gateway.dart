import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/config/supabase_config.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/features/food_catalog/data/food_json_codec.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Cache compartilhado de produtos com codigo de barras (etapa entre o
/// SQLite local e o Open Food Facts).
abstract interface class RemoteFoodProductsGateway {
  Future<Food?> findByBarcode(String barcode);

  /// Contribui um produto vindo do Open Food Facts (primeira gravacao vale).
  Future<void> contribute(Food food);
}

/// Sem nuvem configurada: a etapa e pulada.
final class NoRemoteFoodProducts implements RemoteFoodProductsGateway {
  const NoRemoteFoodProducts();

  @override
  Future<Food?> findByBarcode(String barcode) async => null;

  @override
  Future<void> contribute(Food food) async {}
}

/// Tabela `public.food_products` do Supabase (migration 0003).
final class SupabaseFoodProductsGateway implements RemoteFoodProductsGateway {
  SupabaseFoodProductsGateway({this._client});

  final SupabaseClient? _client;

  SupabaseClient get _resolved => _client ?? Supabase.instance.client;

  @override
  Future<Food?> findByBarcode(String barcode) async {
    final row = await _resolved
        .from('food_products')
        .select('food')
        .eq('barcode', barcode)
        .maybeSingle();
    final food = row?['food'];
    if (food is! Map<String, dynamic>) {
      return null;
    }
    return FoodJsonCodec.fromCatalogJson(food);
  }

  @override
  Future<void> contribute(Food food) async {
    final barcode = food.barcode;
    final uid = _resolved.auth.currentUser?.id;
    if (barcode == null || uid == null) {
      return;
    }
    await _resolved
        .from('food_products')
        .upsert(
          {
            'barcode': barcode,
            'food': FoodJsonCodec.toCatalogJson(food),
            'source': food.source.key,
            'contributed_by': uid,
          },
          onConflict: 'barcode',
          ignoreDuplicates: true,
        );
  }
}

final remoteFoodProductsGatewayProvider = Provider<RemoteFoodProductsGateway>((
  ref,
) {
  final SupabaseConfig config = ref.watch(supabaseConfigProvider);
  return config.isConfigured
      ? SupabaseFoodProductsGateway()
      : const NoRemoteFoodProducts();
});
