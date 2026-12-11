import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/features/body_tracking/domain/body_models.dart';
import 'package:nutrihub/shared/time/local_day.dart';

/// Peso, medidas e fotos de progresso (Modulo 5), offline-first.
final class BodyTrackingRepository {
  BodyTrackingRepository({
    required this._db,
    required this._eventBus,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DomainEventBus _eventBus;
  final DateTime Function() _clock;

  static const minWeightKg = 20.0;
  static const maxWeightKg = 400.0;
  static const minCm = 10.0;
  static const maxCm = 300.0;

  DateTime _now() => _clock().toUtc();

  // ---------------------------------------------------------------- Peso --

  Stream<List<WeightEntry>> watchWeights(String userId) {
    return (_db.select(_db.weightEntries)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.asc(t.localDate)]))
        .watch()
        .map((rows) => rows.map(_weightFromRow).toList());
  }

  Future<List<WeightEntry>> listWeights(String userId) {
    return (_db.select(_db.weightEntries)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.asc(t.localDate)]))
        .get()
        .then((rows) => rows.map(_weightFromRow).toList());
  }

  /// Registra (ou substitui) a pesagem do dia. Retorna a tendencia nova.
  Future<TrendPoint> logWeight({
    required String userId,
    required DateTime day,
    required double weightKg,
    double? bodyFatPercent,
    String? note,
  }) async {
    if (weightKg.isNaN || weightKg < minWeightKg || weightKg > maxWeightKg) {
      throw const AppException(
        'Informe um peso entre 20 e 400 kg.',
        code: 'invalid_weight',
      );
    }
    if (bodyFatPercent != null &&
        (bodyFatPercent < 2 || bodyFatPercent > 70)) {
      throw const AppException(
        'O percentual de gordura deve ficar entre 2% e 70%.',
        code: 'invalid_body_fat',
      );
    }
    final now = _now();
    final dayKey = LocalDay.key(day);
    final cleanNote = note?.trim().isEmpty ?? true ? null : note!.trim();

    await _db.transaction(() async {
      final existing =
          await (_db.select(_db.weightEntries)..where(
                (t) => t.userId.equals(userId) & t.localDate.equals(dayKey),
              ))
              .getSingleOrNull();
      final id = existing?.id ?? _db.idGenerator.newUuidV7(timestamp: now);
      final createdAt = existing?.createdAt ?? now;
      await _db
          .into(_db.weightEntries)
          .insertOnConflictUpdate(
            WeightEntriesCompanion.insert(
              id: id,
              userId: userId,
              localDate: dayKey,
              weightKg: weightKg,
              bodyFatPercent: Value(bodyFatPercent),
              note: Value(cleanNote),
              createdAt: createdAt,
              updatedAt: now,
            ),
          );
      await _db.enqueueOutbox(
        userId: userId,
        entityTable: 'weight_entries',
        entityId: id,
        operation: 'upsert',
        payload: {
          'id': id,
          'user_id': userId,
          'local_date': dayKey,
          'weight_kg': weightKg,
          'body_fat_percent': bodyFatPercent,
          'note': cleanNote,
          'created_at': createdAt.toIso8601String(),
          'updated_at': now.toIso8601String(),
        },
        now: now,
      );
    });

    final points = WeightTrend.compute(await listWeights(userId));
    final point = points.lastWhere(
      (p) => LocalDay.key(p.day) == dayKey,
      orElse: () => points.last,
    );
    await _eventBus.publish(
      WeightLoggedEvent(
        id: _db.idGenerator.newUuidV7(timestamp: now),
        userId: userId,
        occurredAt: now,
        localDate: dayKey,
        weightKg: weightKg,
        trendKg: point.trendKg,
        bodyFatPercent: bodyFatPercent,
      ),
    );
    return point;
  }

  Future<void> deleteWeight({
    required String userId,
    required String entryId,
  }) async {
    final now = _now();
    await _db.transaction(() async {
      final deleted =
          await (_db.delete(_db.weightEntries)..where(
                (t) => t.userId.equals(userId) & t.id.equals(entryId),
              ))
              .go();
      if (deleted > 0) {
        await _db.enqueueOutbox(
          userId: userId,
          entityTable: 'weight_entries',
          entityId: entryId,
          operation: 'delete',
          payload: {'id': entryId},
          now: now,
        );
      }
    });
  }

  // ------------------------------------------------------------- Medidas --

  Stream<List<MeasurementSet>> watchMeasurements(String userId) {
    return (_db.select(_db.bodyMeasurements)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.asc(t.localDate)]))
        .watch()
        .map(_groupMeasurements);
  }

  /// Grava as medidas do dia (substitui o mesmo local no mesmo dia).
  Future<void> logMeasurements({
    required String userId,
    required DateTime day,
    required Map<BodySite, double> valuesCm,
  }) async {
    if (valuesCm.isEmpty) {
      throw const AppException(
        'Preencha pelo menos uma medida.',
        code: 'empty_measurements',
      );
    }
    final invalid = valuesCm.values.where(
      (v) => v.isNaN || v < minCm || v > maxCm,
    );
    if (invalid.isNotEmpty) {
      throw const AppException(
        'As medidas devem ficar entre 10 e 300 cm.',
        code: 'invalid_measurement',
      );
    }
    final now = _now();
    final dayKey = LocalDay.key(day);
    await _db.transaction(() async {
      for (final MapEntry(key: site, value: cm) in valuesCm.entries) {
        final existing =
            await (_db.select(_db.bodyMeasurements)..where(
                  (t) =>
                      t.userId.equals(userId) &
                      t.localDate.equals(dayKey) &
                      t.site.equals(site.key),
                ))
                .getSingleOrNull();
        final id = existing?.id ?? _db.idGenerator.newUuidV7(timestamp: now);
        final createdAt = existing?.createdAt ?? now;
        await _db
            .into(_db.bodyMeasurements)
            .insertOnConflictUpdate(
              BodyMeasurementsCompanion.insert(
                id: id,
                userId: userId,
                localDate: dayKey,
                site: site.key,
                valueCm: cm,
                createdAt: createdAt,
                updatedAt: now,
              ),
            );
        await _db.enqueueOutbox(
          userId: userId,
          entityTable: 'body_measurements',
          entityId: id,
          operation: 'upsert',
          payload: {
            'id': id,
            'user_id': userId,
            'local_date': dayKey,
            'site': site.key,
            'value_cm': cm,
            'created_at': createdAt.toIso8601String(),
            'updated_at': now.toIso8601String(),
          },
          now: now,
        );
      }
    });
    await _eventBus.publish(
      MeasurementsLoggedEvent(
        id: _db.idGenerator.newUuidV7(timestamp: now),
        userId: userId,
        occurredAt: now,
        localDate: dayKey,
        valuesCm: {for (final e in valuesCm.entries) e.key.key: e.value},
      ),
    );
  }

  Future<void> deleteMeasurementsForDay({
    required String userId,
    required DateTime day,
  }) async {
    final now = _now();
    final dayKey = LocalDay.key(day);
    await _db.transaction(() async {
      final rows =
          await (_db.select(_db.bodyMeasurements)..where(
                (t) => t.userId.equals(userId) & t.localDate.equals(dayKey),
              ))
              .get();
      for (final row in rows) {
        await (_db.delete(
          _db.bodyMeasurements,
        )..where((t) => t.id.equals(row.id))).go();
        await _db.enqueueOutbox(
          userId: userId,
          entityTable: 'body_measurements',
          entityId: row.id,
          operation: 'delete',
          payload: {'id': row.id},
          now: now,
        );
      }
    });
  }

  // --------------------------------------------------------------- Fotos --

  /// Lista so metadados (sem carregar as imagens).
  Stream<List<ProgressPhoto>> watchPhotos(String userId) {
    final t = _db.progressPhotos;
    final query = _db.selectOnly(t)
      ..addColumns([t.id, t.localDate, t.pose, t.remotePath])
      ..where(t.userId.equals(userId))
      ..orderBy([OrderingTerm.asc(t.localDate), OrderingTerm.asc(t.pose)]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          ProgressPhoto(
            id: row.read(t.id)!,
            day: LocalDay.parse(row.read(t.localDate)!),
            pose: PhotoPose.fromKey(row.read(t.pose)!),
            isBackedUp: row.read(t.remotePath) != null,
          ),
      ],
    );
  }

  Future<Uint8List?> photoBytes(String userId, String photoId) async {
    final row =
        await (_db.select(_db.progressPhotos)..where(
              (t) => t.userId.equals(userId) & t.id.equals(photoId),
            ))
            .getSingleOrNull();
    return row?.imageBytes;
  }

  /// Fotos ainda sem copia na nuvem (para o backup opcional).
  Future<List<ProgressPhotoRow>> photosPendingBackup(String userId) {
    return (_db.select(_db.progressPhotos)..where(
          (t) => t.userId.equals(userId) & t.remotePath.isNull(),
        ))
        .get();
  }

  Future<void> markBackedUp(String photoId, String remotePath) async {
    await (_db.update(_db.progressPhotos)..where((t) => t.id.equals(photoId)))
        .write(ProgressPhotosCompanion(remotePath: Value(remotePath)));
  }

  Future<ProgressPhoto> addPhoto({
    required String userId,
    required DateTime day,
    required PhotoPose pose,
    required Uint8List bytes,
    String mimeType = 'image/jpeg',
  }) async {
    if (bytes.isEmpty) {
      throw const AppException('Imagem vazia.', code: 'invalid_photo');
    }
    final now = _now();
    final id = _db.idGenerator.newUuidV7(timestamp: now);
    final dayKey = LocalDay.key(day);
    await _db
        .into(_db.progressPhotos)
        .insert(
          ProgressPhotosCompanion.insert(
            id: id,
            userId: userId,
            localDate: dayKey,
            pose: pose.key,
            imageBytes: Value(bytes),
            mimeType: Value(mimeType),
            createdAt: now,
          ),
        );
    await _eventBus.publish(
      ProgressPhotoAddedEvent(
        id: _db.idGenerator.newUuidV7(timestamp: now),
        userId: userId,
        occurredAt: now,
        localDate: dayKey,
        pose: pose.key,
      ),
    );
    return ProgressPhoto(
      id: id,
      day: LocalDay.of(day),
      pose: pose,
      isBackedUp: false,
    );
  }

  /// Remove a foto do aparelho. Devolve o caminho remoto (se havia backup)
  /// para o chamador apagar tambem do bucket.
  Future<String?> deletePhoto({
    required String userId,
    required String photoId,
  }) async {
    final row =
        await (_db.select(_db.progressPhotos)..where(
              (t) => t.userId.equals(userId) & t.id.equals(photoId),
            ))
            .getSingleOrNull();
    if (row == null) {
      return null;
    }
    await (_db.delete(
      _db.progressPhotos,
    )..where((t) => t.id.equals(photoId))).go();
    return row.remotePath;
  }

  // ------------------------------------------------------------- Helpers --

  static WeightEntry _weightFromRow(WeightEntryRow row) {
    return WeightEntry(
      id: row.id,
      day: LocalDay.parse(row.localDate),
      weightKg: row.weightKg,
      bodyFatPercent: row.bodyFatPercent,
      note: row.note,
    );
  }

  static List<MeasurementSet> _groupMeasurements(
    List<BodyMeasurementRow> rows,
  ) {
    final byDay = <String, Map<BodySite, double>>{};
    for (final row in rows) {
      final site = BodySite.fromKey(row.site);
      if (site != null) {
        byDay.putIfAbsent(row.localDate, () => {})[site] = row.valueCm;
      }
    }
    return [
      for (final MapEntry(key: day, value: values) in byDay.entries)
        MeasurementSet(day: LocalDay.parse(day), valuesCm: values),
    ];
  }
}

final bodyTrackingRepositoryProvider = Provider<BodyTrackingRepository>((ref) {
  return BodyTrackingRepository(
    db: ref.watch(appDatabaseProvider),
    eventBus: ref.watch(domainEventBusProvider),
  );
});
