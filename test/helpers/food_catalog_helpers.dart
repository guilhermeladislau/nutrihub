import 'dart:io';
import 'dart:typed_data';

import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_seeder.dart';

/// Bytes reais de `assets/data/food_catalog.json` (lidos do disco).
Future<Uint8List> loadBundledCatalogFromDisk() {
  return File(FoodCatalogSeeder.assetPath).readAsBytes();
}

/// Seeder apontando para o catalogo real, sem `rootBundle`.
FoodCatalogSeeder diskCatalogSeeder(AppDatabase db) {
  return FoodCatalogSeeder(db: db, loadCatalog: loadBundledCatalogFromDisk);
}

/// Seeder sincrono para testes de widget (sem I/O real no relogio falso).
FoodCatalogSeeder syncDiskCatalogSeeder(AppDatabase db) {
  final bytes = File(FoodCatalogSeeder.assetPath).readAsBytesSync();
  return FoodCatalogSeeder(db: db, loadCatalog: () async => bytes);
}
