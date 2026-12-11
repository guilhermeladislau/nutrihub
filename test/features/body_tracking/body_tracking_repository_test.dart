import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/features/body_tracking/data/body_tracking_repository.dart';
import 'package:nutrihub/features/body_tracking/domain/body_models.dart';

const _user = 'user-corpo';

/// Semana com oscilacoes de agua em torno de uma perda real lenta.
const _week = [80.0, 81.2, 79.6, 80.4, 79.1, 80.6, 79.4];

void main() {
  group('WeightTrend', () {
    final start = DateTime(2026, 12, 1);
    List<WeightEntry> entries(List<double> weights, {int step = 1}) => [
      for (var i = 0; i < weights.length; i++)
        WeightEntry(
          id: '$i',
          day: start.add(Duration(days: i * step)),
          weightKg: weights[i],
        ),
    ];

    test('suaviza as oscilacoes de agua da semana', () {
      final points = WeightTrend.compute(entries(_week));
      final rawSwing =
          _week.reduce((a, b) => a > b ? a : b) -
          _week.reduce((a, b) => a < b ? a : b);
      final trends = points.map((p) => p.trendKg).toList();
      final trendSwing =
          trends.reduce((a, b) => a > b ? a : b) -
          trends.reduce((a, b) => a < b ? a : b);
      expect(rawSwing, closeTo(2.1, 0.001));
      expect(trendSwing, lessThan(rawSwing / 2));
      expect(points.first.trendKg, 80.0);
      expect(points.last.trendKg, lessThan(80.2));
    });

    test('intervalo sem pesagem aplica a suavizacao pelos dias passados', () {
      final daily = WeightTrend.compute([
        WeightEntry(id: 'a', day: start, weightKg: 80),
        WeightEntry(
          id: 'b',
          day: start.add(const Duration(days: 1)),
          weightKg: 78,
        ),
      ]);
      final gap = WeightTrend.compute([
        WeightEntry(id: 'a', day: start, weightKg: 80),
        WeightEntry(
          id: 'b',
          day: start.add(const Duration(days: 4)),
          weightKg: 78,
        ),
      ]);
      expect(daily.last.trendKg, closeTo(79.5, 0.001));
      expect(gap.last.trendKg, lessThan(daily.last.trendKg));
    });

    test('ritmo semanal pela tendencia e filtro de periodo', () {
      final points = WeightTrend.compute(
        entries([for (var i = 0; i < 21; i++) 90 - i * 0.1]),
      );
      final rate = WeightTrend.weeklyRate(points)!;
      expect(rate, lessThan(0));
      expect(rate, greaterThan(-1));
      expect(WeightTrend.weeklyRate(points.take(2).toList()), isNull);

      final today = start.add(const Duration(days: 20));
      expect(TrendRange.week.apply(points, today), hasLength(7));
      expect(TrendRange.all.apply(points, today), hasLength(21));
    });
  });

  group('BodyTrackingRepository', () {
    late AppDatabase db;
    late DomainEventBus bus;
    late BodyTrackingRepository repository;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      bus = DomainEventBus(database: db);
      repository = BodyTrackingRepository(db: db, eventBus: bus);
    });

    tearDown(() async {
      await bus.dispose();
      await db.close();
    });

    test('pesagem do mesmo dia substitui; evento leva a tendencia', () async {
      final day = DateTime(2026, 12, 10);
      await repository.logWeight(userId: _user, day: day, weightKg: 80);
      final point = await repository.logWeight(
        userId: _user,
        day: day,
        weightKg: 79.4,
        bodyFatPercent: 22,
      );
      final weights = await repository.listWeights(_user);
      expect(weights, hasLength(1));
      expect(weights.single.weightKg, 79.4);
      expect(point.trendKg, 79.4);

      final events = await db.select(db.domainEventRecords).get();
      expect(events.where((e) => e.eventType == 'weight_logged'), hasLength(2));
      final outbox = await db.select(db.syncOutboxEntries).get();
      expect(outbox.where((o) => o.entityTable == 'weight_entries').length, 2);
    });

    test('valida peso, gordura e medidas', () async {
      final day = DateTime(2026, 12, 10);
      expect(
        () => repository.logWeight(userId: _user, day: day, weightKg: 12),
        throwsA(isA<AppException>()),
      );
      expect(
        () => repository.logWeight(
          userId: _user,
          day: day,
          weightKg: 70,
          bodyFatPercent: 90,
        ),
        throwsA(isA<AppException>()),
      );
      expect(
        () => repository.logMeasurements(
          userId: _user,
          day: day,
          valuesCm: {BodySite.waist: 3},
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('medidas agrupadas por dia e comparacao entre datas', () async {
      await repository.logMeasurements(
        userId: _user,
        day: DateTime(2026, 11, 10),
        valuesCm: {
          BodySite.waist: 90,
          BodySite.hip: 104,
          BodySite.armFlexed: 36,
        },
      );
      await repository.logMeasurements(
        userId: _user,
        day: DateTime(2026, 12, 10),
        valuesCm: {BodySite.waist: 86.5, BodySite.hip: 102},
      );
      final sets = await repository.watchMeasurements(_user).first;
      expect(sets, hasLength(2));
      final rows = MeasurementComparison.compare(sets.first, sets.last);
      final waist = rows.firstWhere((r) => r.site == BodySite.waist);
      expect(waist.delta, closeTo(-3.5, 0.001));
      final arm = rows.firstWhere((r) => r.site == BodySite.armFlexed);
      expect(arm.after, isNull);
      expect(arm.delta, isNull);
    });

    test('fotos: metadados sem bytes, bytes sob demanda, sem sync', () async {
      final photo = await repository.addPhoto(
        userId: _user,
        day: DateTime(2026, 12, 10),
        pose: PhotoPose.side,
        bytes: Uint8List.fromList([1, 2, 3]),
      );
      final list = await repository.watchPhotos(_user).first;
      expect(list.single.pose, PhotoPose.side);
      expect(list.single.isBackedUp, isFalse);
      expect(await repository.photoBytes(_user, photo.id), [1, 2, 3]);
      final outbox = await db.select(db.syncOutboxEntries).get();
      expect(outbox.where((o) => o.entityTable == 'progress_photos'), isEmpty);

      expect(
        await repository.deletePhoto(userId: _user, photoId: photo.id),
        isNull,
      );
      expect(await repository.watchPhotos(_user).first, isEmpty);
    });
  });
}
