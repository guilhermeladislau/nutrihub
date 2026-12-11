import 'package:drift/drift.dart';

/// Pesagens (Modulo 5): uma por dia; pesar de novo no mesmo dia substitui.
@DataClassName('WeightEntryRow')
class WeightEntries extends Table {
  @override
  String get tableName => 'weight_entries';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  /// `YYYY-MM-DD` no fuso local.
  TextColumn get localDate => text()();

  RealColumn get weightKg => real()();

  RealColumn get bodyFatPercent => real().nullable()();

  TextColumn get note => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId, localDate},
  ];
}

/// Circunferencias corporais em cm, uma por local por dia.
@DataClassName('BodyMeasurementRow')
class BodyMeasurements extends Table {
  @override
  String get tableName => 'body_measurements';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  TextColumn get localDate => text()();

  /// `neck` | `chest` | `waist` | `abdomen` | `hip` | `arm_relaxed` |
  /// `arm_flexed` | `thigh` | `calf`.
  TextColumn get site => text()();

  RealColumn get valueCm => real()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId, localDate, site},
  ];
}

/// Fotos de progresso. Os bytes (JPEG reduzido) ficam no SQLite privado do
/// app, que funciona igual no celular e na web.
@DataClassName('ProgressPhotoRow')
class ProgressPhotos extends Table {
  @override
  String get tableName => 'progress_photos';

  TextColumn get id => text()();

  TextColumn get userId => text()();

  TextColumn get localDate => text()();

  /// `front` | `side` | `back`.
  TextColumn get pose => text()();

  BlobColumn get imageBytes => blob().nullable()();

  TextColumn get mimeType => text().withDefault(const Constant('image/jpeg'))();

  /// Caminho no bucket privado quando o backup na nuvem esta ligado.
  TextColumn get remotePath => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
