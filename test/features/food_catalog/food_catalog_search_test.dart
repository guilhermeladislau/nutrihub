import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_seeder.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';

import '../../helpers/food_catalog_helpers.dart';

const _userId = '0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b';

void main() {
  late AppDatabase db;
  late FoodCatalogRepository repository;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repository = FoodCatalogRepository(db: db);
    await diskCatalogSeeder(db).ensureSeeded();
  });

  tearDown(() => db.close());

  Future<String?> topDisplayName(String query) async {
    final hits = await repository.search(query, userId: _userId);
    return hits.isEmpty ? null : hits.first.food.displayName;
  }

  group('seeder', () {
    test(
      'importa o catalogo uma vez e pula quando a versao e a mesma',
      () async {
        final seeder = diskCatalogSeeder(db);
        final again = await seeder.ensureSeeded();

        expect(again.skipped, isTrue);
        expect(await repository.countFoods(), greaterThan(590));
        expect(await seeder.installedVersion(), again.version);

        final portions = await db.select(db.foodPortions).get();
        expect(portions.where((p) => p.foodId == 'taco-53'), hasLength(2));
      },
    );

    test(
      'nova versao remove itens descontinuados e preserva produtos de marca',
      () async {
        await repository.upsertExternalFood(
          const Food(
            id: 'off-7891000100103',
            source: FoodSource.openFoodFacts,
            name: 'Biscoito teste (Marca)',
            displayName: 'Biscoito teste',
            category: 'Produtos industrializados',
            barcode: '7891000100103',
            per100g: NutrientAmounts(
              kcal: 450,
              proteinG: 6,
              carbsG: 70,
              fatG: 16,
              fiberG: 2,
            ),
          ),
        );

        final original = jsonDecode(
          utf8.decode(await loadBundledCatalogFromDisk()),
        ) as Map<String, dynamic>;
        final foods = (original['foods'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .where((f) => f['id'] != 'taco-3')
            .toList();
        final next = Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'version': 'test-next',
              'citation': original['citation'],
              'foods': foods,
            }),
          ),
        );

        final result = await FoodCatalogSeeder(
          db: db,
          loadCatalog: () async => next,
        ).ensureSeeded();

        expect(result.skipped, isFalse);
        expect(await repository.getFood('taco-3'), isNull);
        expect(await repository.getFood('off-7891000100103'), isNotNull);
        final orphanPortions = await (db.select(
          db.foodPortions,
        )..where((t) => t.foodId.equals('taco-3'))).get();
        expect(orphanPortions, isEmpty);
        final fts = await db
            .customSelect(
              "SELECT COUNT(*) AS c FROM foods_fts WHERE food_id = 'taco-3'",
            )
            .getSingle();
        expect(fts.read<int>('c'), 0);
      },
    );
  });

  group('busca FTS5 sem acento', () {
    test('pao queijo encontra Pão de queijo', () async {
      expect(await topDisplayName('pao queijo'), 'Pão de queijo assado');
      expect(await topDisplayName('PÃO DE QUEIJO'), 'Pão de queijo assado');
    });

    test('regionalismos levam ao mesmo alimento', () async {
      for (final query in ['aipim cozido', 'macaxeira cozida']) {
        final hits = await repository.search(query);
        expect(
          hits.take(3).map((h) => h.food.id),
          contains('taco-129'),
          reason: query,
        );
      }
      expect(await topDisplayName('cacetinho'), 'Pão francês');
      expect(await topDisplayName('pao de sal'), 'Pão francês');
    });

    test('nomes amigaveis e tecnicos funcionam', () async {
      expect(
        await topDisplayName('frango grelhado'),
        'Peito de frango grelhado',
      );
      expect(
        await topDisplayName('frango, peito, sem pele, grelhado'),
        'Peito de frango grelhado',
      );
      expect(await topDisplayName('acai'), startsWith('Açaí'));
      expect(
        await topDisplayName('feijao carioca cozido'),
        'Feijão carioca cozido',
      );
      expect(await topDisplayName('arroz com feijao'), 'Arroz com feijão');
      expect(await topDisplayName('tapioca'), 'Tapioca com manteiga');
      expect(await topDisplayName('cuscuz'), startsWith('Cuscuz'));
    });

    test('resultado traz medidas caseiras do alimento', () async {
      final hits = await repository.search('pao frances');
      final pao = hits.first.food;
      expect(pao.portions.map((p) => p.unitKey), contains('unidade'));
      expect(pao.suggestedPortion.grams, 50);
    });

    test('frequencia de uso pessoal sobe o alimento no ranking', () async {
      final before = await repository.search('arroz', userId: _userId);
      expect(before.first.food.id, isNot('taco-1'));

      for (var i = 0; i < 5; i++) {
        await repository.recordUsage(_userId, 'taco-1');
      }

      final after = await repository.search('arroz', userId: _userId);
      expect(after.first.food.id, 'taco-1');
      expect(after.first.usageCount, 5);

      final frequent = await repository.frequentFoods(_userId);
      expect(frequent.single.id, 'taco-1');
    });

    test('consultas vazias ou so com simbolos nao quebram o FTS', () async {
      expect(await repository.search(''), isEmpty);
      expect(await repository.search('  ,.;  '), isEmpty);
      expect(await repository.search('"pao'), isNotEmpty);
      // Operadores FTS5 viram texto comum: nada de erro de sintaxe.
      expect(await repository.search('pao*) OR ('), isA<List<Object>>());
      expect(await repository.search('NEAR(pao queijo)'), isNotEmpty);
    });

    test('DoD: busca local sem acento em menos de 15 ms', () async {
      const queries = [
        'pao queijo',
        'arroz',
        'feijao',
        'frango grelhado',
        'banana prata',
        'ovo cozido',
        'macaxeira',
        'leite integral',
        'acai',
        'cafe',
      ];
      // Aquece cache de paginas e statements.
      for (final q in queries) {
        await repository.search(q, userId: _userId);
      }

      final durations = <int>[];
      for (var round = 0; round < 3; round++) {
        for (final q in queries) {
          final watch = Stopwatch()..start();
          final hits = await repository.search(q, userId: _userId);
          watch.stop();
          expect(hits, isNotEmpty, reason: q);
          durations.add(watch.elapsedMicroseconds);
        }
      }
      durations.sort();
      final median = durations[durations.length ~/ 2];
      final p90 = durations[(durations.length * 0.9).floor()];
      expect(median, lessThan(15000), reason: 'mediana ${median}us');
      expect(p90, lessThan(15000), reason: 'p90 ${p90}us');
    });
  });
}
