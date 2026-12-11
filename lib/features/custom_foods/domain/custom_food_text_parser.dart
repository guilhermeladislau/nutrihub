import 'package:nutrihub/features/custom_foods/domain/custom_food_draft.dart';
import 'package:nutrihub/features/food_catalog/domain/search_text.dart';

/// Leitura local (offline) de frases de cadastro, ex.:
/// "Cadastrar pão artesanal da padaria, 50 gramas, 130 calorias,
/// 25 de carboidrato, 4 de proteína e 1 de gordura".
///
/// O Gemini faz o mesmo com mais tolerancia; este parser cobre a forma
/// "nome, porcao, valores" e serve de reserva sem servidor.
final class CustomFoodTextParser {
  const CustomFoodTextParser();

  static final _lead = RegExp(
    r'^\s*(?:(?:quero|vou)\s+)?(?:cadastr\w*|cri\w*|adicion\w*|registr\w*|salv\w*|nov[oa]\b)'
    r'(?:\s+(?:um|uma|o|a)\b)?(?:\s+(?:novo|nova)\b)?'
    r'(?:\s+(?:alimento|produto|item|comida)\b)?'
    r'(?:\s+(?:chamad[oa]|com\s+o\s+nome(?:\s+de)?)\b)?\s*:?\s*',
  );

  /// Virgula entre digitos e decimal ("30,5"), nao separador.
  static final _separator = RegExp(
    r'\s*;\s*|\s*(?:(?<!\d),|,(?!\d))\s*|\s+e\s+(?=\d)|\s+com\s+(?=\d)'
    r'|\s+e\s+(?=(?:sodio|fibras?|gordura|proteina|carboidrato))',
  );

  static const _number = r'(\d+(?:[.,]\d+)?)';

  static final _kcal = RegExp(
    '(?:$_number\\s*(?:kcal|quilocalorias?|calorias?|cal)\\b)|(?:(?:calorias?|energia|valor energetico)\\s*(?:de\\s*)?$_number)',
  );

  static final _nutrients = <(String, RegExp)>[
    ('saturated', RegExp(r'gorduras?\s+saturadas?|\bsaturadas?\b')),
    ('carbs', RegExp(r'carboidratos?|\bcarbos?\b')),
    ('protein', RegExp(r'proteinas?')),
    ('fiber', RegExp(r'fibras?')),
    ('sodium', RegExp(r'sodio')),
    ('fat', RegExp(r'gorduras?(?:\s+tota(?:l|is))?|lipidios?')),
  ];

  static final _servingAmount = RegExp(
    '$_number\\s*(g|gr|gramas?|ml|mililitros?)\\b',
  );

  static final _milligrams = RegExp(r'\b(?:mg|miligramas?)\b');

  static final _unitWords = <ServingUnit, RegExp>{
    ServingUnit.fatia: RegExp(r'\bfatias?\b'),
    ServingUnit.unidade: RegExp(r'\bunidades?\b'),
    ServingUnit.pacote: RegExp(r'\bpacotes?\b'),
    ServingUnit.pote: RegExp(r'\bpotes?\b'),
    ServingUnit.colherSopa: RegExp(r'\bcolher(?:es)?\b'),
    ServingUnit.copo: RegExp(r'\bcopos?\b'),
    ServingUnit.lata: RegExp(r'\blatas?\b'),
    ServingUnit.pedaco: RegExp(r'\bpedacos?\b'),
    ServingUnit.porcao: RegExp(r'\bporc(?:ao|oes)\b'),
  };

  static double _toDouble(String raw) => double.parse(raw.replaceAll(',', '.'));

  CustomFoodDraft parse(String input) {
    final original = input.trim();
    final folded = SearchText.fold(original);
    // fold e 1:1 por caractere: os indices valem para o texto original.
    final lead = _lead.firstMatch(folded);
    final start = lead?.end ?? 0;

    var draft = const CustomFoodDraft();
    String? name;

    var cursor = start;
    final pieces = <(int, int)>[];
    for (final match in _separator.allMatches(folded, start)) {
      pieces.add((cursor, match.start));
      cursor = match.end;
    }
    pieces.add((cursor, folded.length));

    for (final (from, to) in pieces) {
      final segment = folded.substring(from, to).trim();
      if (segment.isEmpty) {
        continue;
      }
      final kcalMatch = _kcal.firstMatch(segment);
      if (kcalMatch != null) {
        draft = draft.copyWith(
          kcal: _toDouble(kcalMatch.group(1) ?? kcalMatch.group(2)!),
        );
        continue;
      }
      final nutrient = _nutrients
          .where((n) => n.$2.hasMatch(segment))
          .firstOrNull;
      final number = RegExp(_number).firstMatch(segment);
      if (nutrient != null && number != null) {
        var value = _toDouble(number.group(1)!);
        if (nutrient.$1 == 'sodium' && !_milligrams.hasMatch(segment)) {
          // "sodio 0,3 g" -> mg; numeros grandes ja sao mg.
          if (RegExp(r'\b(?:g|gramas?)\b').hasMatch(segment) && value < 10) {
            value *= 1000;
          }
        }
        draft = switch (nutrient.$1) {
          'carbs' => draft.copyWith(carbsG: value),
          'protein' => draft.copyWith(proteinG: value),
          'fat' => draft.copyWith(fatG: value),
          'saturated' => draft.copyWith(saturatedFatG: value),
          'fiber' => draft.copyWith(fiberG: value),
          _ => draft.copyWith(sodiumMg: value),
        };
        continue;
      }
      final amount = _servingAmount.firstMatch(segment);
      if (amount != null) {
        final unit = _unitWords.entries
            .where((e) => e.value.hasMatch(segment))
            .map((e) => e.key)
            .firstOrNull;
        draft = draft.copyWith(
          servingGrams: _toDouble(amount.group(1)!),
          isLiquid: amount.group(2)!.startsWith('m'),
          servingUnit: unit ?? draft.servingUnit,
        );
        // "pao artesanal 50 gramas": o que vem antes da porcao e o nome.
        if (name == null) {
          final before = segment.substring(0, amount.start).trim();
          final cleaned = before.replaceFirst(
            RegExp(
              r'\s*(?:(?:uma?|1)\s+)?(?:fatia|unidade|porcao|pacote|pote|copo|lata|pedaco|colher)?s?\s*(?:de|com)?$',
            ),
            '',
          );
          if (cleaned.length >= 2 && unit == null) {
            final offset = folded.indexOf(before, from);
            name = original.substring(offset, offset + cleaned.length);
          }
        }
        continue;
      }
      if (name == null && number == null) {
        name = original.substring(from, to).trim();
      }
    }

    if (name != null) {
      var clean = name.trim();
      final brand = RegExp(
        r'\s+(?:da\s+)?marca\s+(.+)$',
        caseSensitive: false,
      ).firstMatch(clean);
      if (brand != null) {
        draft = draft.copyWith(brand: brand.group(1)!.trim());
        clean = clean.substring(0, brand.start).trim();
      }
      if (clean.isNotEmpty) {
        clean = clean[0].toUpperCase() + clean.substring(1);
      }
      draft = draft.copyWith(name: clean);
    }
    return draft;
  }
}
