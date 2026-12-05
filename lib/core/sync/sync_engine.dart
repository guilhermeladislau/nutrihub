import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_models.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';

/// Motor de sincronizacao baseado no Outbox Pattern.
///
/// Escuta mudancas de conectividade e de gateway para disparar a descarga da
/// fila `sync_outbox` automaticamente quando o app volta a ficar online.
class SyncEngine extends Notifier<SyncEngineState> {
  static const int maxRetries = 5;

  bool _disposed = false;

  @override
  SyncEngineState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
    });

    final initialGateway = ref.read(syncRemoteGatewayProvider);
    final initialSimulation = ref.read(localSyncSimulationProvider);

    ref.listen<ConnectivityState>(
      connectivityControllerProvider,
      (previous, next) {
        final becameOnline = !(previous?.isOnline ?? false) && next.isOnline;
        final gateway = ref.read(syncRemoteGatewayProvider);
        if (becameOnline && gateway.isRemoteConfigured) {
          unawaited(flushPendingOutbox());
        }
      },
    );

    ref.listen<SyncRemoteGateway>(
      syncRemoteGatewayProvider,
      (previous, next) {
        final simulation = ref.read(localSyncSimulationProvider);
        if (!_disposed) {
          state = state.copyWith(
            remoteMode: next.mode,
            localSyncSimulationEnabled: simulation,
          );
        }
        final becameConfigured =
            !(previous?.isRemoteConfigured ?? false) && next.isRemoteConfigured;
        final isOnline = ref.read(connectivityControllerProvider).isOnline;
        if (becameConfigured && isOnline) {
          unawaited(flushPendingOutbox());
        }
      },
    );

    return SyncEngineState(
      isSyncing: false,
      remoteMode: initialGateway.mode,
      localSyncSimulationEnabled: initialSimulation,
    );
  }

  /// Processa todos os itens `pending` e `failed` recuperaveis em ordem
  /// cronologica caso haja internet e gateway remoto ativo.
  Future<SyncBatchResult> flushPendingOutbox({String? userId}) async {
    final now = DateTime.now().toUtc();
    if (state.isSyncing) {
      return state.lastResult ??
          SyncBatchResult(
            processedCount: 0,
            syncedCount: 0,
            failedCount: 0,
            executedAt: now,
          );
    }

    final connectivity = ref.read(connectivityControllerProvider);
    final gateway = ref.read(syncRemoteGatewayProvider);
    if (!connectivity.isOnline || !gateway.isRemoteConfigured) {
      final skipped = SyncBatchResult(
        processedCount: 0,
        syncedCount: 0,
        failedCount: 0,
        executedAt: now,
      );
      if (!_disposed) {
        state = state.copyWith(
          remoteMode: gateway.mode,
          lastResult: skipped,
        );
      }
      return skipped;
    }

    state = state.copyWith(
      isSyncing: true,
      remoteMode: gateway.mode,
    );

    final db = ref.read(appDatabaseProvider);
    final eventBus = ref.read(domainEventBusProvider);

    var processed = 0;
    var synced = 0;
    var failed = 0;
    String? lastError;

    try {
      final pendingItems = await db.getPendingOutboxEntries(
        userId: userId,
        maxRetries: maxRetries,
      );

      for (final item in pendingItems) {
        if (!ref.read(connectivityControllerProvider).isOnline) {
          break;
        }

        processed++;
        final stepNow = DateTime.now().toUtc();
        await (db.update(db.syncOutboxEntries)
              ..where((t) => t.id.equals(item.id)))
            .write(
              SyncOutboxEntriesCompanion(
                status: const Value('processing'),
                updatedAt: Value(stepNow),
              ),
            );

        try {
          await gateway.pushOutboxItem(item);
          final syncedAt = DateTime.now().toUtc();

          await (db.update(db.syncOutboxEntries)
                ..where((t) => t.id.equals(item.id)))
              .write(
                SyncOutboxEntriesCompanion(
                  status: const Value('synced'),
                  syncedAt: Value(syncedAt),
                  updatedAt: Value(syncedAt),
                  lastError: const Value(null),
                ),
              );

          await eventBus.publish(
            OutboxSyncedEvent(
              id: db.idGenerator.newUuidV7(timestamp: syncedAt),
              userId: item.userId,
              occurredAt: syncedAt,
              outboxId: item.id,
              entityTable: item.entityTable,
              entityId: item.entityId,
              mode: gateway.mode.name,
            ),
          );
          synced++;
        } catch (error) {
          failed++;
          lastError = error.toString();
          final failedAt = DateTime.now().toUtc();
          await (db.update(db.syncOutboxEntries)
                ..where((t) => t.id.equals(item.id)))
              .write(
                SyncOutboxEntriesCompanion(
                  status: const Value('failed'),
                  retryCount: Value(item.retryCount + 1),
                  lastError: Value(lastError),
                  updatedAt: Value(failedAt),
                ),
              );
        }
      }

      final result = SyncBatchResult(
        processedCount: processed,
        syncedCount: synced,
        failedCount: failed,
        executedAt: DateTime.now().toUtc(),
        lastError: lastError,
      );

      if (!_disposed) {
        state = state.copyWith(
          isSyncing: false,
          remoteMode: gateway.mode,
          lastResult: result,
        );
      }
      return result;
    } finally {
      if (!_disposed && state.isSyncing) {
        state = state.copyWith(isSyncing: false);
      }
    }
  }
}

final syncEngineProvider = NotifierProvider<SyncEngine, SyncEngineState>(
  SyncEngine.new,
);
