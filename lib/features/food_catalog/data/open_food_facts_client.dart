import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';

/// Cliente minimo da API v2 do Open Food Facts (recorte Brasil).
///
/// Consulta somente por codigo de barras e devolve o produto ja convertido
/// para o dominio do catalogo (nutrientes por 100 g/100 ml).
final class OpenFoodFactsClient {
  OpenFoodFactsClient({
    http.Client? httpClient,
    Uri? baseUri,
    this._timeout = const Duration(seconds: 8),
  }) : _http = httpClient ?? http.Client(),
       _baseUri = baseUri ?? Uri.parse('https://br.openfoodfacts.org');

  static const String userAgent =
      'NutriHub/0.1 (Flutter; offline-first nutrition diary)';

  static const List<String> _fields = [
    'code',
    'product_name',
    'product_name_pt',
    'brands',
    'quantity',
    'serving_size',
    'serving_quantity',
    'nutrition_data_per',
    'categories',
    'nutriments',
  ];

  final http.Client _http;
  final Uri _baseUri;
  final Duration _timeout;

  /// `null` quando o produto nao existe ou nao tem nutrientes suficientes.
  Future<Food?> fetchByBarcode(String barcode) async {
    final code = barcode.trim();
    final uri = _baseUri.replace(
      path: '/api/v2/product/$code.json',
      queryParameters: {'fields': _fields.join(','), 'lc': 'pt'},
    );

    final http.Response response;
    try {
      response = await _http
          .get(uri, headers: {'User-Agent': userAgent})
          .timeout(_timeout);
    } on TimeoutException catch (error) {
      throw AppException(
        'O Open Food Facts demorou para responder.',
        code: 'off_timeout',
        cause: error,
      );
    } on http.ClientException catch (error) {
      throw AppException(
        'Sem conexão com o Open Food Facts.',
        code: 'off_unreachable',
        cause: error,
      );
    }

    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode != 200) {
      throw AppException(
        'Open Food Facts respondeu ${response.statusCode}.',
        code: 'off_http_error',
      );
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      return null;
    }
    if (decoded['status'] != 1 || decoded['product'] is! Map<String, dynamic>) {
      return null;
    }
    return mapProduct(code, decoded['product'] as Map<String, dynamic>);
  }

  /// Converte o JSON `product` do OFF; `null` se faltar energia e macros.
  static Food? mapProduct(String barcode, Map<String, dynamic> product) {
    final nutriments = product['nutriments'];
    if (nutriments is! Map<String, dynamic>) {
      return null;
    }

    double? read(String key) {
      final value = nutriments[key];
      if (value is num) {
        return value.toDouble();
      }
      if (value is String) {
        return double.tryParse(value.replaceAll(',', '.'));
      }
      return null;
    }

    final protein = read('proteins_100g');
    final carbs = read('carbohydrates_100g');
    final fat = read('fat_100g');
    var kcal = read('energy-kcal_100g');
    final kj = read('energy-kj_100g') ?? read('energy_100g');
    if (kcal == null && kj != null) {
      kcal = kj / 4.184;
    }
    if (kcal == null && protein != null && carbs != null && fat != null) {
      kcal = 4 * protein + 4 * carbs + 9 * fat;
    }
    if (kcal == null || (protein == null && carbs == null && fat == null)) {
      return null;
    }

    final sodiumG = read('sodium_100g');
    final saltG = read('salt_100g');
    final sodiumMg = sodiumG != null
        ? sodiumG * 1000
        : (saltG != null ? saltG * 1000 / 2.5 : null);

    final name = _firstNonEmpty([
      product['product_name_pt'],
      product['product_name'],
    ]);
    if (name == null) {
      return null;
    }
    final brand = _firstBrand(product['brands']);
    final quantity = (product['quantity'] as String? ?? '').toLowerCase();
    final per = (product['nutrition_data_per'] as String? ?? '').toLowerCase();
    final isLiquid =
        per.contains('ml') || RegExp(r'\d\s*(ml|l)\b').hasMatch(quantity);

    final portions = <FoodPortion>[
      FoodPortion.gram,
      if (isLiquid)
        const FoodPortion(unitKey: 'ml', label: 'ml (≈ 1 g)', grams: 1),
    ];
    final servingGrams = _servingGrams(product['serving_quantity']);
    if (servingGrams != null) {
      final servingLabel = (product['serving_size'] as String?)?.trim();
      portions.add(
        FoodPortion(
          unitKey: 'porcao_rotulo',
          label: servingLabel == null || servingLabel.isEmpty
              ? 'porção do rótulo'
              : 'porção do rótulo · $servingLabel',
          grams: servingGrams,
        ),
      );
    }

    return Food(
      id: 'off-$barcode',
      source: FoodSource.openFoodFacts,
      name: brand == null ? name : '$name ($brand)',
      displayName: name,
      category: 'Produtos industrializados',
      brand: brand,
      barcode: barcode,
      isLiquid: isLiquid,
      per100g: NutrientAmounts(
        kcal: _round(kcal),
        proteinG: _round(protein ?? 0),
        carbsG: _round(carbs ?? 0),
        fatG: _round(fat ?? 0),
        fiberG: _round(read('fiber_100g') ?? 0),
        sodiumMg: sodiumMg == null ? null : _round(sodiumMg),
      ),
      portions: portions,
    );
  }

  static String? _firstNonEmpty(List<Object?> values) {
    for (final value in values) {
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }
    return null;
  }

  static String? _firstBrand(Object? brands) {
    if (brands is! String) {
      return null;
    }
    final first = brands.split(',').first.trim();
    return first.isEmpty ? null : first;
  }

  static double? _servingGrams(Object? value) {
    final grams = value is num
        ? value.toDouble()
        : (value is String
              ? double.tryParse(value.replaceAll(',', '.'))
              : null);
    if (grams == null || grams <= 0 || grams > 2000) {
      return null;
    }
    return grams;
  }

  static double _round(double value) => (value * 100).roundToDouble() / 100;

  void close() => _http.close();
}

final openFoodFactsClientProvider = Provider<OpenFoodFactsClient>((ref) {
  final client = OpenFoodFactsClient();
  ref.onDispose(client.close);
  return client;
});
