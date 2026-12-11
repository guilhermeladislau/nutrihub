/// Medidas que o parser (local ou Gemini) pode devolver. Os valores batem
/// com as chaves de `food_portions` do catalogo, mais g/kg/ml/l.
abstract final class SpokenUnits {
  static const grams = 'g';
  static const kilograms = 'kg';
  static const milliliters = 'ml';
  static const liters = 'l';

  static const all = <String>{
    grams,
    kilograms,
    milliliters,
    liters,
    'unidade',
    'fatia',
    'colher_sopa',
    'colher_cha',
    'colher_servir',
    'concha',
    'escumadeira',
    'xicara_cha',
    'copo_americano',
    'copo_grande',
    'prato',
    'pedaco',
    'bife',
    'file',
    'porcao',
    'lata',
    'pacote',
    'pote',
    'gomo',
    'folha',
  };

  /// Converte medidas de massa/volume direto para gramas (1 ml ~ 1 g).
  static double? directGrams(String unit, double quantity) {
    return switch (unit) {
      grams || milliliters => quantity,
      kilograms || liters => quantity * 1000,
      _ => null,
    };
  }
}

/// Um item como foi falado, ainda sem associacao ao catalogo.
final class SpokenFoodItem {
  const SpokenFoodItem({
    required this.spokenName,
    required this.foodQuery,
    this.quantity,
    this.unit,
    this.preparation,
  });

  factory SpokenFoodItem.fromJson(Map<String, Object?> json) {
    final spoken = (json['spoken_name'] as String? ?? '').trim();
    final query = (json['food_query'] as String? ?? '').trim();
    final unit = (json['unit'] as String?)?.trim();
    return SpokenFoodItem(
      spokenName: spoken.isEmpty ? query : spoken,
      foodQuery: query.isEmpty ? spoken : query,
      quantity: (json['quantity'] as num?)?.toDouble(),
      unit: unit != null && SpokenUnits.all.contains(unit) ? unit : null,
      preparation: (json['preparation'] as String?)?.trim(),
    );
  }

  /// Trecho original, ex.: `120g de frango`.
  final String spokenName;

  /// Texto para buscar no catalogo, ex.: `frango grelhado`.
  final String foodQuery;

  /// `null` quando a quantidade nao foi dita (porcao estimada).
  final double? quantity;

  /// Uma de [SpokenUnits.all]; `null` = contagem simples ("dois ovos").
  final String? unit;

  final String? preparation;

  bool get hasStatedQuantity => quantity != null && quantity! > 0;

  Map<String, Object?> toJson() => {
    'spoken_name': spokenName,
    'food_query': foodQuery,
    'quantity': quantity,
    'unit': unit,
    'preparation': preparation,
  };
}

/// Refeicao estruturada a partir da fala (antes da confirmacao).
final class VoiceMealDraft {
  const VoiceMealDraft({
    required this.transcript,
    required this.items,
    this.dayOffset = 0,
    this.slotKey,
    this.ambiguities = const [],
    this.source = VoiceDraftSource.localText,
  });

  factory VoiceMealDraft.fromJson(
    Map<String, Object?> json, {
    required VoiceDraftSource source,
  }) {
    final rawItems = json['items'] as List<Object?>? ?? const [];
    final offset = (json['day_offset'] as num?)?.round() ?? 0;
    return VoiceMealDraft(
      transcript: (json['transcript'] as String? ?? '').trim(),
      dayOffset: offset.clamp(-7, 0),
      slotKey: (json['slot_key'] as String?)?.trim(),
      items: [
        for (final raw in rawItems)
          if (raw is Map) SpokenFoodItem.fromJson(raw.cast<String, Object?>()),
      ].where((i) => i.foodQuery.isNotEmpty).toList(),
      ambiguities: [
        for (final a in json['ambiguities'] as List<Object?>? ?? const [])
          if (a is String && a.trim().isNotEmpty) a.trim(),
      ],
      source: source,
    );
  }

  final String transcript;

  /// 0 = hoje, -1 = ontem...
  final int dayOffset;

  /// Chave da refeicao (`lunch`); `null` = sugerir pelo horario.
  final String? slotKey;

  final List<SpokenFoodItem> items;

  final List<String> ambiguities;

  final VoiceDraftSource source;
}

enum VoiceDraftSource { gemini, localText }

/// Contexto enviado ao parser: relogio local e refeicoes do usuario.
final class VoiceParseContext {
  const VoiceParseContext({required this.now, required this.slots});

  final DateTime now;

  /// `(key, name, defaultTime)` das refeicoes ativas.
  final List<({String key, String name, String? defaultTime})> slots;

  static const weekdaysPtBr = [
    'segunda-feira',
    'terça-feira',
    'quarta-feira',
    'quinta-feira',
    'sexta-feira',
    'sábado',
    'domingo',
  ];

  Map<String, Object?> toJson() {
    String two(int v) => v.toString().padLeft(2, '0');
    final local =
        '${now.year}-${two(now.month)}-${two(now.day)}T'
        '${two(now.hour)}:${two(now.minute)}:00';
    return {
      'now_local': local,
      'weekday': weekdaysPtBr[now.weekday - 1],
      'slots': [
        for (final s in slots)
          {'key': s.key, 'name': s.name, 'default_time': s.defaultTime},
      ],
    };
  }
}
