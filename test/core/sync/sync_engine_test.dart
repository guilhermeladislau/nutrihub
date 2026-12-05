import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_engine.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';

void main() {
  test('retém registros em modo avião e sincroniza automaticamente ao reconectar', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final gateway = LocalLoopbackSyncGateway();

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        connectivityControllerProvider.overrideWith(
          () => ConnectivityController(listenToPlatform: false),
        ),
        localLoopbackGatewayProvider.overrideWithValue(gateway),
      ],
    );

    addTearDown(() async {
      container.dispose();
      await db.close();
    });

    // Ativa o SyncEngine e registra ouvinte de eventos de sync.
    container.read(syncEngineProvider);
    final bus = container.read(domainEventBusProvider);
    final syncedEvents = <OutboxSyncedEvent>[];
    final sub = bus.on<OutboxSyncedEvent>().listen(syncedEvents.add);
    addTearDown(sub.cancel);

    // Entra em Modo Aviao simulado e habilita gateway loopback para validar o DoD.
    container.read(connectivityControllerProvider.notifier).setSimulatedAirplaneMode(true);
    container.read(localSyncSimulationProvider.notifier).setEnabled(true);

    final entry = await db.saveDiagnosticEntryOffline(
      userId: 'user-sync',
      title: 'Vitamina de abacate',
      notes: 'Gravada durante voo',
    );

    final skipped = await container
        .read(syncEngineProvider.notifier)
        .flushPendingOutbox(userId: 'user-sync');
    expect(skipped.processedCount, equals(0));
    expect(gateway.syncedItems, isEmpty);

    final pendingBefore = await db.getPendingOutboxEntries(userId: 'user-sync');
    expect(pendingBefore, hasLength(1));

    // Sai do Modo Aviao: o SyncEngine deve disparar automaticamente.
    container.read(connectivityControllerProvider.notifier).setSimulatedAirplaneMode(false);

    for (var attempt = 0; attempt < 25; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (gateway.syncedItems.isNotEmpty) {
        break;
      }
    }

    expect(gateway.syncedItems, hasLength(1));
    expect(gateway.syncedItems.first.entityId, equals(entry.id));

    final pendingAfter = await db.getPendingOutboxEntries(userId: 'user-sync');
    expect(pendingAfter, isEmpty);

    final allOutbox = await db.watchOutboxEntries('user-sync').first;
    expect(allOutbox.first.status, equals('synced'));
    expect(allOutbox.first.syncedAt, isNotNull);

    await pumpEventQueue();
    expect(syncedEvents, hasLength(1));
    expect(syncedEvents.first.payload['entity_id'], equals(entry.id));
  });

  test('incrementa retry_count e marca failed quando gateway remoto falha', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final failingGateway = LocalLoopbackSyncGateway(
      onBeforePush: (_) async {
        throw StateError('Timeout simulado');
      },
    );

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        connectivityControllerProvider.overrideWith(
          () => ConnectivityController(listenToPlatform: false),
        ),
        localLoopbackGatewayProvider.overrideWithValue(failingGateway),
      ],
    );

    addTearDown(() async {
      container.dispose();
      await db.close();
    });

    container.read(localSyncSimulationProvider.notifier).setEnabled(true);
    await db.saveDiagnosticEntryOffline(
      userId: 'user-retry',
      title: 'Iogurte natural',
      notes: 'Teste de retentativa',
    );

    final result = await container
        .read(syncEngineProvider.notifier)
        .flushPendingOutbox(userId: 'user-retry');

    expect(result.processedCount, equals(1));
    expect(result.failedCount, equals(1));

    final entries = await db.watchOutboxEntries('user-retry').first;
    expect(entries.first.status, equals('failed'));
    expect(entries.first.retryCount, equals(1));
    expect(entries.first.lastError, contains('Timeout simulado'));
  });
}
