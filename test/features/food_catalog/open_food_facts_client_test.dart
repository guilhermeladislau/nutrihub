import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/features/food_catalog/data/barcode_lookup_service.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/data/open_food_facts_client.dart';
import 'package:nutrihub/features/food_catalog/data/remote_food_products_gateway.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';

const _barcode = '7891000100103';

Map<String, dynamic> _product({Map<String, Object?>? nutriments}) {
  return {
    'code': _barcode,
    'product_name': 'Granola tradicional',
    'brands': 'Marca Exemplo, Outra',
    'quantity': '250 g',
    'serving_size': '40 g',
    'serving_quantity': 40,
    'nutriments':
        nutriments ??
        {
          'energy-kcal_100g': 412,
          'proteins_100g': 9.5,
          'carbohydrates_100g': 68,
          'fat_100g': 11.2,
          'fiber_100g': 7.1,
          'sodium_100g': 0.05,
        },
  };
}

/// Cache compartilhado em memoria (substitui a tabela food_products).
final class _FakeSharedProducts implements RemoteFoodProductsGateway {
  _FakeSharedProducts({this.failReads = false});

  final bool failReads;
  final Map<String, Food> stored = {};
  var reads = 0;

  @override
  Future<Food?> findByBarcode(String barcode) async {
    reads++;
    if (failReads) {
      throw Exception('supabase fora do ar');
    }
    return stored[barcode];
  }

  @override
  Future<void> contribute(Food food) async {
    stored.putIfAbsent(food.barcode!, () => food);
  }
}

http.Response _json(Object body, {int status = 200}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  group('OpenFoodFactsClient.mapProduct', () {
    test('converte nutrientes, marca e porcao do rotulo', () {
      final food = OpenFoodFactsClient.mapProduct(_barcode, _product())!;

      expect(food.id, 'off-$_barcode');
      expect(food.source, FoodSource.openFoodFacts);
      expect(food.displayName, 'Granola tradicional');
      expect(food.brand, 'Marca Exemplo');
      expect(food.per100g.kcal, 412);
      expect(food.per100g.sodiumMg, 50);
      expect(food.isLiquid, isFalse);
      final serving = food.portions.last;
      expect(serving.unitKey, 'porcao_rotulo');
      expect(serving.grams, 40);
      expect(food.suggestedPortion, serving);
    });

    test('usa kJ e sal quando faltam kcal e sodio', () {
      final food = OpenFoodFactsClient.mapProduct(
        _barcode,
        _product(
          nutriments: {
            'energy-kj_100g': 418.4,
            'proteins_100g': 3,
            'carbohydrates_100g': 5,
            'fat_100g': 3,
            'salt_100g': 0.25,
          },
        ),
      )!;
      expect(food.per100g.kcal, 100);
      expect(food.per100g.sodiumMg, 100);
    });

    test('bebidas em ml ganham medida ml', () {
      final food = OpenFoodFactsClient.mapProduct(_barcode, {
        ..._product(),
        'quantity': '1 L',
      })!;
      expect(food.isLiquid, isTrue);
      expect(food.portions.map((p) => p.unitKey), contains('ml'));
    });

    test('rejeita produto sem energia e sem macros', () {
      expect(
        OpenFoodFactsClient.mapProduct(_barcode, _product(nutriments: {})),
        isNull,
      );
    });
  });

  group('fetchByBarcode', () {
    test('monta a URL do recorte Brasil com User-Agent', () async {
      late http.Request captured;
      final client = OpenFoodFactsClient(
        httpClient: MockClient((request) async {
          captured = request;
          return _json({'status': 1, 'product': _product()});
        }),
      );

      final food = await client.fetchByBarcode(_barcode);

      expect(food?.displayName, 'Granola tradicional');
      expect(captured.url.host, 'br.openfoodfacts.org');
      expect(captured.url.path, '/api/v2/product/$_barcode.json');
      expect(captured.url.queryParameters['fields'], contains('nutriments'));
      expect(captured.headers['User-Agent'], OpenFoodFactsClient.userAgent);
    });

    test('produto inexistente devolve null', () async {
      final notFound = OpenFoodFactsClient(
        httpClient: MockClient((_) async => _json({'status': 0}, status: 404)),
      );
      expect(await notFound.fetchByBarcode(_barcode), isNull);

      final statusZero = OpenFoodFactsClient(
        httpClient: MockClient((_) async => _json({'status': 0})),
      );
      expect(await statusZero.fetchByBarcode(_barcode), isNull);
    });

    test('erro de rede vira AppException', () async {
      final client = OpenFoodFactsClient(
        httpClient: MockClient((_) async => throw http.ClientException('off')),
      );
      expect(
        () => client.fetchByBarcode(_barcode),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', 'off_unreachable'),
        ),
      );
    });
  });

  group('BarcodeLookupService', () {
    late AppDatabase db;
    late FoodCatalogRepository repository;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repository = FoodCatalogRepository(db: db);
    });

    tearDown(() => db.close());

    test(
      'consulta o OFF uma vez e depois responde offline pelo cache',
      () async {
        var calls = 0;
        final service = BarcodeLookupService(
          repository: repository,
          client: OpenFoodFactsClient(
            httpClient: MockClient((_) async {
              calls++;
              return _json({'status': 1, 'product': _product()});
            }),
          ),
        );

        final first = await service.lookup(_barcode, online: true);
        expect(first.origin, BarcodeLookupOrigin.openFoodFacts);
        expect(first.food?.portions.last.grams, 40);

        final second = await service.lookup(_barcode, online: false);
        expect(second.origin, BarcodeLookupOrigin.localCache);
        expect(second.food?.displayName, 'Granola tradicional');
        expect(calls, 1);

        final hits = await repository.search('granola marca exemplo');
        expect(hits.single.food.barcode, _barcode);
      },
    );

    test(
      'produto do OFF vai para o cache compartilhado e outro aparelho '
      'encontra sem chamar o OFF',
      () async {
        final shared = _FakeSharedProducts();
        final first = BarcodeLookupService(
          repository: repository,
          client: OpenFoodFactsClient(
            httpClient: MockClient(
              (_) async => _json({'status': 1, 'product': _product()}),
            ),
          ),
          remote: shared,
        );
        final fromOff = await first.lookup(_barcode, online: true);
        expect(fromOff.origin, BarcodeLookupOrigin.openFoodFacts);
        expect(shared.stored.keys, [_barcode]);

        // Outro aparelho: banco local vazio, mesmo cache compartilhado.
        // Dois bancos em memoria independentes: o aviso do drift nao se aplica.
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        addTearDown(
          () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
        );
        final otherDb = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(otherDb.close);
        final otherRepository = FoodCatalogRepository(db: otherDb);
        final second = BarcodeLookupService(
          repository: otherRepository,
          client: OpenFoodFactsClient(
            httpClient: MockClient((_) async => fail('nao deveria chamar')),
          ),
          remote: shared,
        );
        final fromShared = await second.lookup(_barcode, online: true);
        expect(fromShared.origin, BarcodeLookupOrigin.sharedCache);
        expect(fromShared.food?.displayName, 'Granola tradicional');
        expect(
          (await otherRepository.findByBarcode(_barcode))?.id,
          fromShared.food?.id,
        );
      },
    );

    test('falha no cache compartilhado cai para o OFF', () async {
      final shared = _FakeSharedProducts(failReads: true);
      final service = BarcodeLookupService(
        repository: repository,
        client: OpenFoodFactsClient(
          httpClient: MockClient(
            (_) async => _json({'status': 1, 'product': _product()}),
          ),
        ),
        remote: shared,
      );
      final result = await service.lookup(_barcode, online: true);
      expect(result.origin, BarcodeLookupOrigin.openFoodFacts);
      expect(shared.reads, 1);
    });

    test('offline e sem cache devolve notFound sem chamar a rede', () async {
      final service = BarcodeLookupService(
        repository: repository,
        client: OpenFoodFactsClient(
          httpClient: MockClient((_) async => fail('nao deveria chamar')),
        ),
      );
      final result = await service.lookup(_barcode, online: false);
      expect(result.origin, BarcodeLookupOrigin.notFound);
    });
  });
}
