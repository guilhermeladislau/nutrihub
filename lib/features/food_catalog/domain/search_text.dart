/// Normalizacao de texto para busca: minusculas e sem diacriticos.
abstract final class SearchText {
  static const Map<String, String> _folding = {
    'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', //
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', //
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', //
    'ç': 'c', 'ñ': 'n',
  };

  /// Palavras ignoradas na busca (`pao de queijo` -> `pao queijo`).
  static const Set<String> stopwords = {
    'a', 'o', 'e', 'de', 'da', 'do', 'das', 'dos', 'com', 'em', 'no', 'na', //
    'um', 'uma',
  };

  static final RegExp _nonWord = RegExp('[^a-z0-9]+');

  static String fold(String input) {
    final lower = input.toLowerCase();
    final buffer = StringBuffer();
    for (final rune in lower.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(_folding[char] ?? char);
    }
    return buffer.toString();
  }

  /// Tokens significativos da consulta, ja normalizados.
  static List<String> tokens(String input) {
    final all = fold(input)
        .split(_nonWord)
        .where((token) => token.isNotEmpty)
        .toList();
    final meaningful = all.where((t) => !stopwords.contains(t)).toList();
    return meaningful.isEmpty ? all : meaningful;
  }

  /// Consulta FTS5 segura: cada token entre aspas com prefixo (`"pao"*`),
  /// com radical simples para casar genero/numero (`cozido` ~ `cozida`).
  ///
  /// Com [matchAll] falso, basta casar um dos termos (busca de resgate).
  static String? ftsQuery(String input, {bool matchAll = true}) {
    final parts = tokens(input);
    if (parts.isEmpty) {
      return null;
    }
    return parts
        .map((token) => '"${stem(token)}"*')
        .join(matchAll ? ' ' : ' OR ');
  }

  /// Radical leve PT-BR: tira plural e vogal tematica final de palavras
  /// longas (`cozidas` -> `cozid`, `ovos` -> `ovo`, `macaxeira` -> `macaxeir`).
  static String stem(String token) {
    var result = token;
    if (result.length >= 4 && result.endsWith('s')) {
      result = result.substring(0, result.length - 1);
    }
    if (result.length >= 5 &&
        (result.endsWith('a') ||
            result.endsWith('o') ||
            result.endsWith('e'))) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  /// `true` quando a entrada parece um codigo de barras EAN/UPC.
  static bool looksLikeBarcode(String input) {
    return RegExp(r'^\d{8,14}$').hasMatch(input.trim());
  }
}
