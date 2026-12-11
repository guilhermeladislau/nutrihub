import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/features/voice_logging/domain/meal_text_parser.dart';
import 'package:nutrihub/features/voice_logging/domain/voice_meal.dart';

final _context = VoiceParseContext(
  now: DateTime(2026, 12, 10, 12, 30),
  slots: const [
    (key: 'breakfast', name: 'Café da manhã', defaultTime: '07:00'),
    (key: 'lunch', name: 'Almoço', defaultTime: '12:00'),
    (key: 'afternoon_snack', name: 'Lanche da tarde', defaultTime: '16:00'),
    (key: 'dinner', name: 'Jantar', defaultTime: '19:30'),
    (key: 'supper', name: 'Ceia', defaultTime: '22:00'),
  ],
);

VoiceMealDraft _parse(String text) =>
    const LocalMealTextParser().parse(text, _context);

void main() {
  test('frase do DoD: almoco de hoje com 4 itens em gramas', () {
    final draft = _parse(
      'Hoje no almoço eu comi 100g de arroz, 100g de feijão, 120g de frango '
      'e 200g de legumes variados',
    );
    expect(draft.slotKey, 'lunch');
    expect(draft.dayOffset, 0);
    expect(
      [for (final i in draft.items) (i.foodQuery, i.quantity, i.unit)],
      [
        ('arroz', 100.0, 'g'),
        ('feijao', 100.0, 'g'),
        ('frango', 120.0, 'g'),
        ('legumes variados', 200.0, 'g'),
      ],
    );
    expect(draft.items[1].spokenName, '100g de feijão');
  });

  test('medidas caseiras, numeros por extenso e "e meia"', () {
    final draft = _parse(
      'ontem na janta comi duas conchas de feijão, uma xícara e meia de arroz, '
      'dois ovos mexidos e meio copo de suco de laranja',
    );
    expect(draft.dayOffset, -1);
    expect(draft.slotKey, 'dinner');
    expect(
      [for (final i in draft.items) (i.foodQuery, i.quantity, i.unit)],
      [
        ('feijao', 2.0, 'concha'),
        ('arroz', 1.5, 'xicara_cha'),
        ('ovos mexidos', 2.0, null),
        ('suco de laranja', 0.5, 'copo_americano'),
      ],
    );
    expect(draft.items[2].preparation, 'mexidos');
  });

  test('sem quantidade fica estimado e "cafe" sozinho e alimento', () {
    final draft = _parse(
      'tomei café com leite e comi pão francês com manteiga',
    );
    expect(draft.slotKey, isNull);
    expect(draft.items.map((i) => i.foodQuery), [
      'cafe com leite',
      'pao frances com manteiga',
    ]);
    expect(draft.items.every((i) => !i.hasStatedQuantity), isTrue);
  });

  test('cafe da manha com dois pontos e decimal com virgula', () {
    final draft = _parse('Café da manhã: 1,5 fatia de queijo minas, 1 banana');
    expect(draft.slotKey, 'breakfast');
    expect(
      [for (final i in draft.items) (i.foodQuery, i.quantity, i.unit)],
      [('queijo minas', 1.5, 'fatia'), ('banana', 1.0, null)],
    );
  });

  test('JSON do Gemini vira rascunho e ignora medidas desconhecidas', () {
    final draft = VoiceMealDraft.fromJson({
      'transcript': 'almocei arroz e um bife',
      'day_offset': 0,
      'slot_key': 'lunch',
      'items': [
        {'spoken_name': 'arroz', 'food_query': 'arroz cozido'},
        {
          'spoken_name': 'um bife',
          'food_query': 'bife grelhado',
          'quantity': 1,
          'unit': 'bife',
          'preparation': 'grelhado',
        },
        {'spoken_name': 'x', 'food_query': 'pizza', 'unit': 'tijolo'},
      ],
      'ambiguities': ['tipo de bife'],
    }, source: VoiceDraftSource.gemini);
    expect(draft.items, hasLength(3));
    expect(draft.items[0].hasStatedQuantity, isFalse);
    expect(draft.items[1].unit, 'bife');
    expect(draft.items[2].unit, isNull);
    expect(draft.ambiguities, ['tipo de bife']);
  });
}
