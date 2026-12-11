import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_engine.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/features/body_tracking/data/body_tracking_repository.dart';
import 'package:nutrihub/features/body_tracking/data/photo_backup.dart';
import 'package:nutrihub/features/body_tracking/domain/body_models.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';
import 'package:nutrihub/features/profile_goals/data/profile_goals_repository.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';
import 'package:nutrihub/shared/time/local_day.dart';

final weightEntriesProvider = StreamProvider<List<WeightEntry>>((ref) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(bodyTrackingRepositoryProvider).watchWeights(userId);
});

final weightTrendProvider = Provider<List<TrendPoint>>((ref) {
  final entries = ref.watch(weightEntriesProvider).value ?? const [];
  return WeightTrend.compute(entries);
});

final measurementSetsProvider = StreamProvider<List<MeasurementSet>>((ref) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(bodyTrackingRepositoryProvider).watchMeasurements(userId);
});

final progressPhotosProvider = StreamProvider<List<ProgressPhoto>>((ref) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(bodyTrackingRepositoryProvider).watchPhotos(userId);
});

final photoBytesProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>((ref, photoId) {
      final userId = ref.watch(sessionUserIdProvider);
      if (userId == null) {
        return null;
      }
      return ref
          .watch(bodyTrackingRepositoryProvider)
          .photoBytes(userId, photoId);
    });

final photoBackupEnabledProvider = StreamProvider<bool>((ref) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(false);
  }
  return ref.watch(photoBackupPreferenceProvider).watch(userId);
});

/// Contexto corporal atual: a ponte do Modulo 5 para metas e para o modulo
/// de treino (forca relativa usa o peso pela tendencia).
final class CurrentBodyContext {
  const CurrentBodyContext({
    required this.latestWeightKg,
    required this.trendWeightKg,
    required this.weeklyRateKg,
    required this.bodyFatPercent,
    required this.latestMeasurements,
    required this.updatedOn,
  });

  final double? latestWeightKg;
  final double? trendWeightKg;
  final double? weeklyRateKg;
  final double? bodyFatPercent;
  final Map<BodySite, double> latestMeasurements;
  final DateTime? updatedOn;

  double? get leanMassKg {
    final weight = trendWeightKg ?? latestWeightKg;
    final fat = bodyFatPercent;
    if (weight == null || fat == null) {
      return null;
    }
    return weight * (1 - fat / 100);
  }
}

final currentBodyContextProvider = Provider<CurrentBodyContext>((ref) {
  final points = ref.watch(weightTrendProvider);
  final entries = ref.watch(weightEntriesProvider).value ?? const [];
  final profile = ref.watch(currentProfileProvider).value;
  final sets = ref.watch(measurementSetsProvider).value ?? const [];
  final latestFat = entries.reversed
      .map((e) => e.bodyFatPercent)
      .whereType<double>()
      .firstOrNull;
  final latest = <BodySite, double>{};
  for (final set in sets) {
    latest.addAll(set.valuesCm);
  }
  return CurrentBodyContext(
    latestWeightKg: points.isEmpty ? profile?.weightKg : points.last.weightKg,
    trendWeightKg: points.isEmpty ? null : points.last.trendKg,
    weeklyRateKg: WeightTrend.weeklyRate(points),
    bodyFatPercent: latestFat ?? profile?.bodyFatPercent,
    latestMeasurements: latest,
    updatedOn: points.isEmpty ? null : points.last.day,
  );
});

/// Acoes da aba Corpo.
final class BodyActions {
  BodyActions(this._ref);

  final Ref _ref;

  BodyTrackingRepository get _repository =>
      _ref.read(bodyTrackingRepositoryProvider);

  String get _userId {
    final userId = _ref.read(sessionUserIdProvider);
    if (userId == null) {
      throw const AppException('Sessão expirada.', code: 'no_session');
    }
    return userId;
  }

  DateTime get today => LocalDay.of(_ref.read(diaryClockProvider)());

  Future<TrendPoint> logWeight({
    required DateTime day,
    required double weightKg,
    double? bodyFatPercent,
    String? note,
  }) async {
    final userId = _userId;
    final point = await _repository.logWeight(
      userId: userId,
      day: day,
      weightKg: weightKg,
      bodyFatPercent: bodyFatPercent,
      note: note,
    );
    // So a pesagem mais recente vira o "peso atual" do perfil.
    final all = await _repository.listWeights(userId);
    if (all.isNotEmpty && LocalDay.isSameDay(all.last.day, day)) {
      await _ref
          .read(profileGoalsRepositoryProvider)
          .updateCurrentBody(
            userId: userId,
            weightKg: weightKg,
            bodyFatPercent: bodyFatPercent,
          );
    }
    _flush();
    return point;
  }

  Future<void> deleteWeight(String entryId) async {
    await _repository.deleteWeight(userId: _userId, entryId: entryId);
    _flush();
  }

  Future<void> logMeasurements(DateTime day, Map<BodySite, double> values) {
    return _repository
        .logMeasurements(userId: _userId, day: day, valuesCm: values)
        .then((_) => _flush());
  }

  Future<void> deleteMeasurements(DateTime day) async {
    await _repository.deleteMeasurementsForDay(userId: _userId, day: day);
    _flush();
  }

  Future<void> addPhoto({
    required DateTime day,
    required PhotoPose pose,
    required Uint8List bytes,
  }) async {
    await _repository.addPhoto(
      userId: _userId,
      day: day,
      pose: pose,
      bytes: bytes,
    );
    if (_ref.read(photoBackupEnabledProvider).value ?? false) {
      unawaited(_backupPending());
    }
  }

  Future<void> deletePhoto(String photoId) async {
    final remotePath = await _repository.deletePhoto(
      userId: _userId,
      photoId: photoId,
    );
    if (remotePath != null) {
      try {
        await _ref
            .read(photoBackupGatewayProvider)
            .delete(photoId: photoId, remotePath: remotePath);
      } on Object {
        // Sem rede: a copia remota some na exclusao da conta ou no proximo
        // backup manual; o aparelho ja nao mostra a foto.
      }
    }
  }

  /// Liga/desliga o backup privado. Ao ligar, envia as fotos pendentes.
  Future<int> setPhotoBackup({required bool enabled}) async {
    await _ref
        .read(photoBackupPreferenceProvider)
        .set(_userId, enabled: enabled);
    return enabled ? _backupPending() : 0;
  }

  Future<int> _backupPending() async {
    final gateway = _ref.read(photoBackupGatewayProvider);
    if (!gateway.isAvailable ||
        !_ref.read(connectivityControllerProvider).isOnline) {
      return 0;
    }
    final userId = _userId;
    var sent = 0;
    for (final row in await _repository.photosPendingBackup(userId)) {
      final bytes = row.imageBytes;
      if (bytes == null) {
        continue;
      }
      try {
        final path = await gateway.upload(
          userId: userId,
          photoId: row.id,
          localDate: row.localDate,
          pose: row.pose,
          bytes: bytes,
          mimeType: row.mimeType,
        );
        await _repository.markBackedUp(row.id, path);
        sent++;
      } on Object {
        break;
      }
    }
    return sent;
  }

  void _flush() {
    final isOnline = _ref.read(connectivityControllerProvider).isOnline;
    final configured = _ref.read(syncRemoteGatewayProvider).isRemoteConfigured;
    if (isOnline && configured) {
      unawaited(
        _ref
            .read(syncEngineProvider.notifier)
            .flushPendingOutbox(userId: _userId),
      );
    }
  }
}

final bodyActionsProvider = Provider<BodyActions>(BodyActions.new);
