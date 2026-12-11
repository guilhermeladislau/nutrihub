import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/voice_logging/data/food_voice_resolver.dart';
import 'package:nutrihub/features/voice_logging/data/voice_memory_repository.dart';
import 'package:nutrihub/features/voice_logging/domain/meal_text_parser.dart';
import 'package:nutrihub/features/voice_logging/domain/voice_meal.dart';

import '../../helpers/food_catalog_helpers.dart';

const _user = 'user-voz';

final _context = VoiceParseContext(
  now: DateTime(2026, 12, 10, 12, 30),
  slots: const [(key: 'lunch', name: 'Almoço', defaultTime: '12:00')],
);

void main() {
  late AppDatabase db;
  late FoodVoiceResolver resolver;
  late VoiceMemoryRepository memory;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await diskCatalogSeeder(db).ensureSeeded();
    memory = VoiceMemoryRepository(db: db);
    resolver = FoodVoiceResolver(
      catalog: FoodCatalogRepository(db: db),
      memory: memory,
    );
  });

  tearDown(() => db.close());

  Future<List<ResolvedVoiceItem>> resolveText(String text) {
    return resolver.resolve(
      _user,
      const LocalMealTextParser().parse(text, _context),
    );
  }

  test('frase do DoD resolve 4 itens em gramas com alternativas', () async {
    final items = await resolveText(
      'Hoje no almoço eu comi 100g de arroz, 100g de feijão, 120g de frango '
      'e 200g de legumes variados',
    );
    expect(items, hasLength(4));
    expect(items.every((i) => i.isResolved), isTrue);
    expect(items.map((i) => i.serving!.grams), [100, 100, 120, 200]);
    expect(items.every((i) => !i.isEstimated), isTrue);
    final frango = items[2];
    expect(frango.food!.displayName.toLowerCase(), contains('frango'));
    expect(frango.candidates.length, greaterThanOrEqualTo(2));
  });

  test('memoria pessoal vira prioridade 1 na proxima fala', () async {
    final first = (await resolveText('almocei 120g de frango')).single;
    final other = first.candidates.last;
    expect(other.id, isNot(first.food!.id));

    await memory.remember(_user, [
      (foodQuery: 'frango', foodId: other.id, portionUnitKey: 'grama'),
    ]);

    final again = (await resolveText('almocei 150g de frango')).single;
    expect(again.food!.id, other.id);
    expect(again.fromMemory, isTrue);
    expect(again.serving!.grams, 150);
    expect(again.candidates.first.id, other.id);

    final outbox = await db.select(db.syncOutboxEntries).get();
    expect(
      outbox.where((o) => o.entityTable == 'voice_food_aliases'),
      hasLength(1),
    );
  });

  test(
    'sem quantidade usa porcao padrao estimada; contagem usa unidade',
    () async {
      final items = await resolveText('comi arroz e dois ovos cozidos');
      expect(items[0].isEstimated, isTrue);
      expect(items[0].serving!.grams, greaterThan(0));
      expect(items[1].isEstimated, isFalse);
      expect(items[1].serving!.quantity, 2);
      expect(items[1].serving!.portion.isGram, isFalse);
    },
  );

  test('medida caseira falada converte para gramas', () async {
    final items = await resolveText('almoço: 2 conchas de feijão');
    final serving = items.single.serving!;
    expect(serving.portion.unitKey, 'concha');
    expect(serving.grams, serving.portion.grams * 2);
  });

  test('item inexistente fica como nao encontrado', () async {
    final items = await resolveText('comi 1 unidade de zzzqwerty');
    expect(items.single.isResolved, isFalse);
  });

  test('trocar alternativa mantem os gramas ditos', () async {
    final frango = (await resolveText('almocei 120g de frango')).single;
    final swapped = frango.swapTo(frango.candidates[1]);
    expect(swapped.food!.id, frango.candidates[1].id);
    expect(swapped.serving!.grams, 120);
  });
}
