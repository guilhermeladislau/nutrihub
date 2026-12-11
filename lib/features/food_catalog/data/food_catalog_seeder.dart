import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/features/food_catalog/data/food_json_codec.dart';
import 'package:nutrihub/features/food_catalog/data/food_row_mapper.dart';

/// Carrega os bytes do catalogo empacotado (injetavel em testes).
typedef CatalogBytesLoader = Future<Uint8List> Function();

/// Resultado de uma verificacao/importacao do catalogo.
final class FoodCatalogSeedResult {
  const FoodCatalogSeedResult({
    required this.version,
    required this.importedFoods,
    required this.skipped,
  });

  final String version;
  final int importedFoods;

  /// `true` quando o banco ja estava na versao empacotada.
  final bool skipped;
}

/// Importa `assets/data/food_catalog.json` para o SQLite quando a versao
/// empacotada difere da registrada em `app_metadata`.
///
/// So toca alimentos das fontes do catalogo (TACO, NutriHub, USDA): produtos
/// de marca em cache e alimentos do usuario nunca sao apagados.
final class FoodCatalogSeeder {
  FoodCatalogSeeder({
    required this._db,
    CatalogBytesLoader? loadCatalog,
    this._clock,
  }) : _loadCatalog = loadCatalog ?? _loadBundledCatalog;

  static const String assetPath = 'assets/data/food_catalog.json';
  static const String metadataKey = 'food_catalog_version';
  static const List<String> catalogSources = ['taco', 'nutrihub', 'usda'];

  final AppDatabase _db;
  final CatalogBytesLoader _loadCatalog;
  final DateTime Function()? _clock;

  /// Le o asset sem `loadString` (que usa isolate para arquivos grandes e
  /// trava testes de widget com relogio falso).
  static Future<Uint8List> _loadBundledCatalog() async {
    final data = await rootBundle.load(assetPath);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// Extrai a `version` do inicio do JSON sem decodificar o arquivo inteiro.
  static String? peekVersion(Uint8List bytes) {
    final head = utf8.decode(
      bytes.sublist(0, bytes.length < 256 ? bytes.length : 256),
      allowMalformed: true,
    );
    return RegExp(r'"version"\s*:\s*"([^"]+)"').firstMatch(head)?.group(1);
  }

  Future<String?> installedVersion() async {
    final row = await (_db.select(
      _db.appMetadataEntries,
    )..where((t) => t.key.equals(metadataKey))).getSingleOrNull();
    return row?.value;
  }

  Future<FoodCatalogSeedResult> ensureSeeded() async {
    final bytes = await _loadCatalog();
    final bundledVersion = peekVersion(bytes);
    if (bundledVersion == null) {
      throw const AppException(
        'Catálogo de alimentos empacotado sem versão.',
        code: 'catalog_without_version',
      );
    }

    if (await installedVersion() == bundledVersion) {
      return FoodCatalogSeedResult(
        version: bundledVersion,
        importedFoods: 0,
        skipped: true,
      );
    }

    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic> || decoded['foods'] is! List) {
      throw const AppException(
        'Catálogo de alimentos inválido.',
        code: 'catalog_invalid',
      );
    }
    final foods = (decoded['foods'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(FoodJsonCodec.fromCatalogJson)
        .toList();

    final now = (_clock?.call() ?? DateTime.now()).toUtc();
    final ids = foods.map((f) => f.id).toSet();

    await _db.transaction(() async {
      // Remove itens que sairam do catalogo (portions caem em cascata).
      final existing = await (_db.select(
        _db.foods,
      )..where((t) => t.source.isIn(catalogSources))).map((r) => r.id).get();
      final removed = existing.where((id) => !ids.contains(id)).toList();
      if (removed.isNotEmpty) {
        await (_db.delete(_db.foods)..where((t) => t.id.isIn(removed))).go();
      }

      await _db.batch((batch) {
        batch.insertAllOnConflictUpdate(_db.foods, [
          for (final food in foods) FoodRowMapper.toCompanion(food, now: now),
        ]);
      });

      await _db.customStatement(
        'DELETE FROM food_portions WHERE food_id IN '
        "(SELECT id FROM foods WHERE source IN ('taco', 'nutrihub', 'usda'))",
      );
      await _db.batch((batch) {
        batch.insertAll(_db.foodPortions, [
          for (final food in foods) ...FoodRowMapper.portionCompanions(food),
        ]);
      });

      await _db
          .into(_db.appMetadataEntries)
          .insertOnConflictUpdate(
            AppMetadataEntriesCompanion.insert(
              key: metadataKey,
              value: bundledVersion,
              updatedAt: now,
            ),
          );
    });

    return FoodCatalogSeedResult(
      version: bundledVersion,
      importedFoods: foods.length,
      skipped: false,
    );
  }
}
