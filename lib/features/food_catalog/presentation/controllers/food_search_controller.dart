import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/features/food_catalog/data/barcode_lookup_service.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/food_catalog/domain/search_text.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';

/// Situacao da consulta por codigo de barras.
enum BarcodeLookupStatus { idle, searching, found, notFound, offline, failed }

final class FoodSearchState {
  const FoodSearchState({
    this.query = '',
    this.hits = const [],
    this.isSearching = false,
    this.lastLatencyMs,
    this.barcodeStatus = BarcodeLookupStatus.idle,
    this.barcodeFood,
    this.barcodeMessage,
  });

  final String query;
  final List<FoodSearchHit> hits;
  final bool isSearching;
  final double? lastLatencyMs;
  final BarcodeLookupStatus barcodeStatus;
  final Food? barcodeFood;
  final String? barcodeMessage;

  bool get looksLikeBarcode => SearchText.looksLikeBarcode(query);

  FoodSearchState copyWith({
    String? query,
    List<FoodSearchHit>? hits,
    bool? isSearching,
    double? lastLatencyMs,
    BarcodeLookupStatus? barcodeStatus,
    Food? barcodeFood,
    String? barcodeMessage,
    bool clearBarcode = false,
  }) {
    return FoodSearchState(
      query: query ?? this.query,
      hits: hits ?? this.hits,
      isSearching: isSearching ?? this.isSearching,
      lastLatencyMs: lastLatencyMs ?? this.lastLatencyMs,
      barcodeStatus: clearBarcode
          ? BarcodeLookupStatus.idle
          : barcodeStatus ?? this.barcodeStatus,
      barcodeFood: clearBarcode ? null : barcodeFood ?? this.barcodeFood,
      barcodeMessage: clearBarcode
          ? null
          : barcodeMessage ?? this.barcodeMessage,
    );
  }
}

/// Busca incremental no catalogo local; so aplica a resposta mais recente.
class FoodSearchController extends Notifier<FoodSearchState> {
  int _requestSeq = 0;

  @override
  FoodSearchState build() => const FoodSearchState();

  Future<void> search(String query) async {
    final seq = ++_requestSeq;
    state = state.copyWith(query: query, isSearching: true, clearBarcode: true);
    if (SearchText.tokens(query).isEmpty) {
      state = state.copyWith(hits: const [], isSearching: false);
      return;
    }

    final watch = Stopwatch()..start();
    final hits = await ref
        .read(foodCatalogRepositoryProvider)
        .search(query, userId: ref.read(sessionUserIdProvider));
    watch.stop();
    if (seq != _requestSeq || !ref.mounted) {
      return;
    }
    state = state.copyWith(
      hits: hits,
      isSearching: false,
      lastLatencyMs: watch.elapsedMicroseconds / 1000,
    );
  }

  Future<void> lookupBarcode() async {
    final code = state.query.trim();
    if (!SearchText.looksLikeBarcode(code)) {
      return;
    }
    state = state.copyWith(barcodeStatus: BarcodeLookupStatus.searching);
    final online = ref.read(connectivityControllerProvider).isOnline;
    try {
      final result = await ref
          .read(barcodeLookupServiceProvider)
          .lookup(code, online: online);
      if (!ref.mounted || state.query.trim() != code) {
        return;
      }
      state = switch (result.origin) {
        BarcodeLookupOrigin.localCache ||
        BarcodeLookupOrigin.sharedCache ||
        BarcodeLookupOrigin.openFoodFacts => state.copyWith(
          barcodeStatus: BarcodeLookupStatus.found,
          barcodeFood: result.food,
        ),
        BarcodeLookupOrigin.notFound => state.copyWith(
          barcodeStatus: online
              ? BarcodeLookupStatus.notFound
              : BarcodeLookupStatus.offline,
        ),
      };
    } on AppException catch (error) {
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        barcodeStatus: BarcodeLookupStatus.failed,
        barcodeMessage: error.message,
      );
    }
  }
}

final foodSearchControllerProvider =
    NotifierProvider.autoDispose<FoodSearchController, FoodSearchState>(
      FoodSearchController.new,
    );

/// Alimentos mais usados pelo usuario da sessao (lista inicial).
final frequentFoodsProvider = FutureProvider.autoDispose<List<Food>>((
  ref,
) async {
  final userId = ref.watch(sessionUserIdProvider);
  await ref.watch(foodCatalogReadyProvider.future);
  if (userId == null) {
    return const [];
  }
  return ref.read(foodCatalogRepositoryProvider).frequentFoods(userId);
});

/// Total de alimentos disponiveis offline.
final foodCatalogCountProvider = FutureProvider.autoDispose<int>((ref) async {
  await ref.watch(foodCatalogReadyProvider.future);
  return ref.read(foodCatalogRepositoryProvider).countFoods();
});
