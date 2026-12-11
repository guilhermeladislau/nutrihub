import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/features/custom_foods/data/custom_food_repository.dart';
import 'package:nutrihub/features/custom_foods/domain/custom_food_draft.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/voice_logging/data/food_voice_resolver.dart';
import 'package:nutrihub/features/voice_logging/data/voice_memory_repository.dart';
import 'package:nutrihub/features/voice_logging/domain/meal_text_parser.dart';
import 'package:nutrihub/features/voice_logging/domain/voice_meal.dart';

import '../../helpers/food_catalog_helpers.dart';

const _user = 'user-padaria';
const _other = 'user-outro';

const _bread = CustomFoodDraft(
  name: 'Pão artesanal da padaria',
  brand: 'Padaria do Zé',
  servingUnit: ServingUnit.fatia,
  servingGrams: 50,
  kcal: 130,
  carbsG: 25,
  proteinG: 4,
  fatG: 1,
  fiberG: 1.5,
  sodiumMg: 210,
);

void main() {
  late AppDatabase db;
  late CustomFoodRepository repo;
  late FoodCatalogRepository catalog;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await diskCatalogSeeder(db).ensureSeeded();
    repo = CustomFoodRepository(
      db: db,
      clock: () => DateTime.utc(2026, 12, 10, 15),
    );
    catalog = FoodCatalogRepository(db: db);
  });

  tearDown(() => db.close());

  test('salvo entra no FTS5 na hora, so para o dono', () async {
    final food = await repo.create(_user, _bread);
    expect(food.id, startsWith('custom-'));

    final hits = await catalog.search('pao artesanal', userId: _user);
    expect(hits.first.food.id, food.id);
    expect(hits.first.food.portions.first.chipLabel, 'fatia (50 g)');
    expect(hits.first.food.per100g.kcal, 260);

    // Pela marca tambem.
    final byBrand = await catalog.search('padaria do ze', userId: _user);
    expect(byBrand.map((h) => h.food.id), contains(food.id));

    final others = await catalog.search('pao artesanal', userId: _other);
    expect(others.map((h) => h.food.id), isNot(contains(food.id)));
  });

  test('editar renomeia no indice; excluir tira da busca', () async {
    final food = await repo.create(_user, _bread);
    await repo.update(
      _user,
      food.id,
      _bread.copyWith(name: 'Pão de fermentação natural'),
    );
    expect(await catalog.search('artesanal', userId: _user), isEmpty);
    final renamed = await catalog.search('fermentacao natural', userId: _user);
    expect(renamed.first.food.id, food.id);
    expect(renamed.first.food.name, 'Meu alimento');
    expect(renamed.first.food.portions.first.label, 'fatia');

    await expectLater(
      repo.delete(_other, food.id),
      throwsA(isA<AppException>()),
    );
    await repo.delete(_user, food.id);
    expect(await catalog.getFood(food.id), isNull);
    // A busca de resgate ainda acha outros "natural" da TACO.
    final after = await catalog.search('fermentacao natural', userId: _user);
    expect(after.map((h) => h.food.id), isNot(contains(food.id)));

    final outbox = await (db.select(
      db.syncOutboxEntries,
    )..where((t) => t.entityTable.equals('custom_foods'))).get();
    expect(outbox.map((o) => o.operation), ['upsert', 'upsert', 'delete']);
  });

  test('payload do outbox bate com as colunas do Supabase', () async {
    final food = await repo.create(_user, _bread);
    final payload = CustomFoodRepository.payloadFor(
      food,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    expect(
      payload.keys,
      containsAll(<String>[
        'id',
        'user_id',
        'name',
        'brand',
        'barcode',
        'is_liquid',
        'kcal_100g',
        'protein_g_100g',
        'carbs_g_100g',
        'fat_g_100g',
        'fiber_g_100g',
        'sodium_mg_100g',
        'saturated_fat_g_100g',
        'portions',
      ]),
    );
    expect(payload['sodium_mg_100g'], 420);
  });

  test('rascunho invalido nao salva', () async {
    await expectLater(
      repo.create(_user, _bread.copyWith(name: ' ')),
      throwsA(isA<AppException>()),
    );
  });

  test('voz offline: "comi 2 fatias do pão artesanal da padaria"', () async {
    await repo.create(_user, _bread);
    final resolver = FoodVoiceResolver(
      catalog: catalog,
      memory: VoiceMemoryRepository(db: db),
    );
    final draft = const LocalMealTextParser().parse(
      'comi 2 fatias do pão artesanal da padaria',
      VoiceParseContext(
        now: DateTime(2026, 12, 10, 8),
        slots: const [(key: 'breakfast', name: 'Café', defaultTime: '07:00')],
      ),
    );
    final items = await resolver.resolve(_user, draft);
    expect(items, hasLength(1));
    final serving = items.single.serving!;
    expect(serving.food.displayName, 'Pão artesanal da padaria');
    expect(serving.portion.unitKey, 'fatia');
    expect(serving.quantity, 2);
    expect(serving.grams, 100);
    expect(items.single.isEstimated, isFalse);
  });

  test('exclusao da conta apaga os alimentos do usuario', () async {
    await repo.create(_user, _bread);
    await db.purgeAllUserData(_user);
    expect(
      await catalog.search('pao artesanal', userId: _user),
      isNot(contains(predicate((h) => (h as dynamic).food.userId == _user))),
    );
    final left = await (db.select(
      db.foods,
    )..where((t) => t.userId.equals(_user))).get();
    expect(left, isEmpty);
  });
}
