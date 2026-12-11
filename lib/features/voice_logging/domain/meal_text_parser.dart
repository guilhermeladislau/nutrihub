import 'package:nutrihub/features/food_catalog/domain/search_text.dart';
import 'package:nutrihub/features/voice_logging/domain/voice_meal.dart';

/// Parser local (offline) de frases de refeicao em PT-BR.
///
/// Cobre o jeito comum de falar/digitar: "hoje no almoco eu comi 100g de
/// arroz, 1 concha de feijao e dois ovos". Frases soltas ou confusas ficam
/// com o Gemini (Edge Function); este parser e o plano B sem internet.
final class LocalMealTextParser {
  const LocalMealTextParser();

  static const _numberWords = <String, double>{
    'meio': 0.5,
    'meia': 0.5,
    'um': 1,
    'uma': 1,
    'dois': 2,
    'duas': 2,
    'tres': 3,
    'quatro': 4,
    'cinco': 5,
    'seis': 6,
    'sete': 7,
    'oito': 8,
    'nove': 9,
    'dez': 10,
    'doze': 12,
    'vinte': 20,
    'trinta': 30,
    'cinquenta': 50,
    'cem': 100,
    'duzentos': 200,
    'duzentas': 200,
    'trezentos': 300,
    'trezentas': 300,
    'quinhentos': 500,
    'quinhentas': 500,
  };

  /// Sinonimos falados -> medida (mais longos primeiro na regex).
  static const _unitSynonyms = <String, String>{
    'colheres de sopa': 'colher_sopa',
    'colher de sopa': 'colher_sopa',
    'colheres de cha': 'colher_cha',
    'colher de cha': 'colher_cha',
    'colheres de servir': 'colher_servir',
    'colher de servir': 'colher_servir',
    'colherzinha': 'colher_cha',
    'colheradas': 'colher_sopa',
    'colherada': 'colher_sopa',
    'colheres': 'colher_sopa',
    'colher': 'colher_sopa',
    'xicaras de cha': 'xicara_cha',
    'xicara de cha': 'xicara_cha',
    'xicaras': 'xicara_cha',
    'xicara': 'xicara_cha',
    'copos americanos': 'copo_americano',
    'copo americano': 'copo_americano',
    'copos grandes': 'copo_grande',
    'copo grande': 'copo_grande',
    'copao': 'copo_grande',
    'copos': 'copo_americano',
    'copo': 'copo_americano',
    'conchas': 'concha',
    'concha': 'concha',
    'escumadeiras': 'escumadeira',
    'escumadeira': 'escumadeira',
    'fatias': 'fatia',
    'fatia': 'fatia',
    'pedacos': 'pedaco',
    'pedaco': 'pedaco',
    'bifes': 'bife',
    'bife': 'bife',
    'files': 'file',
    'file': 'file',
    'porcoes': 'porcao',
    'porcao': 'porcao',
    'pratos': 'prato',
    'prato': 'prato',
    'latas': 'lata',
    'lata': 'lata',
    'pacotes': 'pacote',
    'pacote': 'pacote',
    'potes': 'pote',
    'pote': 'pote',
    'gomos': 'gomo',
    'gomo': 'gomo',
    'folhas': 'folha',
    'folha': 'folha',
    'unidades': 'unidade',
    'unidade': 'unidade',
    'gramas': 'g',
    'grama': 'g',
    'grs': 'g',
    'gr': 'g',
    'g': 'g',
    'quilos': 'kg',
    'quilo': 'kg',
    'kg': 'kg',
    'mililitros': 'ml',
    'ml': 'ml',
    'litros': 'l',
    'litro': 'l',
    'l': 'l',
  };

  /// Refeicao por palavra-chave (sem acento). "cafe" sozinho e alimento.
  static const _slotKeywords = <(String, String)>[
    ('lanche da tarde', 'afternoon_snack'),
    ('cafe da manha', 'breakfast'),
    ('desjejum', 'breakfast'),
    ('hoje cedo', 'breakfast'),
    ('de manha', 'breakfast'),
    ('almocei', 'lunch'),
    ('almocar', 'lunch'),
    ('almoco', 'lunch'),
    ('lanchinho', 'afternoon_snack'),
    ('lanchei', 'afternoon_snack'),
    ('lanche', 'afternoon_snack'),
    ('de tarde', 'afternoon_snack'),
    ('jantei', 'dinner'),
    ('jantar', 'dinner'),
    ('janta', 'dinner'),
    ('ceia', 'supper'),
    ('antes de dormir', 'supper'),
  ];

  static const _preparations = [
    'grelhad',
    'cozid',
    'frit',
    'assad',
    'refogad',
    'ensopad',
    'mexid',
    'empanad',
    'milanesa',
    'cru',
    'crua',
  ];

  static final RegExp _leadVerb = RegExp(
    r'\b(comi|tomei|bebi|almocei|jantei|lanchei|foi|teve|registrar|registra|'
    r'adicionar|adiciona|anota|anotar)\b|:',
  );

  static final RegExp _separator = RegExp(
    r'(?<!\d),|,(?!\d)|;|\.(?!\d)|\be depois\b|\bdepois\b|\bmais\b|\btambem\b|'
    r'\bcomi\b|\btomei\b|\bbebi\b|\be\b',
  );

  static final String _unitAlt = () {
    final units = _unitSynonyms.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return units.map(RegExp.escape).join('|');
  }();

  /// "uma xicara e meia" (fracao) mas nao "e meio copo" (novo item).
  static final RegExp _andHalf = RegExp(
    ' e mei[ao]\\b(?!\\s+(?:$_unitAlt)(?![a-z]))',
  );

  static final RegExp _item = () {
    final unitAlt = _unitAlt;
    final words = _numberWords.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final numberAlt = words.join('|');
    return RegExp(
      '^(?:(\\d+(?:[.,]\\d+)?|(?:$numberAlt)(?![a-z]))(\\s*_meia)?\\s*)?'
      '(?:($unitAlt)(?![a-z])(\\s*_meia)?\\s*)?'
      '(?:(?:de|do|da|dos|das)\\s+)?'
      '(.+)\$',
    );
  }();

  VoiceMealDraft parse(String input, VoiceParseContext context) {
    final transcript = input.trim();
    final lower = transcript.toLowerCase();
    var folded = SearchText.fold(transcript);
    // fold troca 1 caractere por 1: os indices batem com o texto original.
    final original = folded.length == lower.length ? lower : folded;

    final dayOffset = RegExp(r'\banteontem\b').hasMatch(folded)
        ? -2
        : RegExp(r'\bontem\b').hasMatch(folded)
        ? -1
        : 0;
    folded = _blank(folded, RegExp(r'\b(anteontem|ontem|hoje)\b'));

    final slotKey = _detectSlot(folded, context);
    for (final (phrase, _) in _slotKeywords) {
      folded = _blank(folded, RegExp('\\b${RegExp.escape(phrase)}\\b'));
    }
    for (final slot in context.slots) {
      final name = SearchText.fold(slot.name);
      if (name.length > 3) {
        folded = _blank(folded, RegExp('\\b${RegExp.escape(name)}\\b'));
      }
    }

    // " e meia" vira marcador do mesmo tamanho para nao quebrar o item.
    folded = folded.replaceAllMapped(_andHalf, (m) => '  _meia');

    final lead = _leadVerb.firstMatch(folded);
    final start = lead?.end ?? 0;

    final items = <SpokenFoodItem>[];
    var cursor = start;
    final body = folded.substring(start);
    for (final match in [..._separator.allMatches(body), null]) {
      final end = match == null ? folded.length : start + match.start;
      final item = _parseItem(folded, original, cursor, end);
      if (item != null) {
        items.add(item);
      }
      if (match != null) {
        cursor = start + match.end;
      }
    }

    return VoiceMealDraft(
      transcript: transcript,
      dayOffset: dayOffset,
      slotKey: slotKey,
      items: items,
    );
  }

  String? _detectSlot(String folded, VoiceParseContext context) {
    final available = {for (final s in context.slots) s.key};
    final names = [...context.slots]
      ..sort((a, b) => b.name.length.compareTo(a.name.length));
    for (final slot in names) {
      final name = SearchText.fold(slot.name);
      if (name.length > 3 &&
          RegExp('\\b${RegExp.escape(name)}\\b').hasMatch(folded)) {
        return slot.key;
      }
    }
    for (final (phrase, key) in _slotKeywords) {
      if (available.contains(key) &&
          RegExp('\\b${RegExp.escape(phrase)}\\b').hasMatch(folded)) {
        return key;
      }
    }
    return null;
  }

  SpokenFoodItem? _parseItem(
    String folded,
    String original,
    int start,
    int end,
  ) {
    var segment = folded.substring(start, end);
    final leading = segment.length - segment.trimLeft().length;
    segment = segment.trim();
    // Conectores que sobram no comeco: "eu", "no", "o", "um pouco de"...
    final filler = RegExp(
      r'^((eu|no|na|pro|pra|para|o|a|os|as|so|apenas|tipo|tambem|um pouco de|'
      r'pouco de|mais ou menos)\s+)+',
    ).firstMatch(segment);
    final skipped = filler?.end ?? 0;
    segment = segment
        .substring(skipped)
        .replaceAll(
          RegExp(r'(\s+(no|na|de|do|da|em|pro|pra|eu|que|hoje))+\s*$'),
          '',
        )
        .trim();
    if (segment.isEmpty || segment == '_meia') {
      return null;
    }

    final match = _item.firstMatch(segment);
    if (match == null) {
      return null;
    }
    final rawQty = match.group(1);
    final halfAfterQty = match.group(2) != null;
    final rawUnit = match.group(3);
    final halfAfterUnit = match.group(4) != null;
    var name = match.group(5)!.trim();
    name = name
        .replaceAll(RegExp(r'\s+(mais ou menos|aproximadamente|so)$'), '')
        .replaceAll('_meia', '')
        .trim();
    if (name.isEmpty || SearchText.tokens(name).isEmpty) {
      return null;
    }

    double? quantity;
    if (rawQty != null) {
      quantity =
          double.tryParse(rawQty.replaceAll(',', '.')) ?? _numberWords[rawQty];
    }
    if (halfAfterQty || halfAfterUnit) {
      quantity = (quantity ?? 1) + 0.5;
    }
    final unit = rawUnit == null ? null : _unitSynonyms[rawUnit];
    // "um arroz" nao e contagem: so vale com medida ou numero > 1/fracao.
    if (unit == null && quantity == 1 && rawQty != null && rawQty != '1') {
      final countable = RegExp(r'(ovo|banana|pao|maca|laranja|bife|file)');
      if (!countable.hasMatch(name)) {
        quantity = null;
      }
    }

    final preparation = _preparations
        .map((p) => RegExp('\\b$p[a-z]*').firstMatch(name)?.group(0))
        .whereType<String>()
        .firstOrNull;

    final spokenStart = start + leading + skipped;
    final spoken = original
        .substring(spokenStart, spokenStart + segment.length)
        .replaceAll('_meia', ' e meia')
        .trim();

    return SpokenFoodItem(
      spokenName: spoken.isEmpty ? name : spoken,
      foodQuery: name,
      quantity: quantity,
      unit: unit,
      preparation: preparation,
    );
  }

  /// Apaga trechos mantendo o comprimento (indices continuam validos).
  static String _blank(String text, RegExp pattern) {
    return text.replaceAllMapped(pattern, (m) => ' ' * m.group(0)!.length);
  }
}
