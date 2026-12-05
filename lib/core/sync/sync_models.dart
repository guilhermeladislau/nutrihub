/// Modo ativo do gateway de sincronizacao remota.
enum SyncRemoteMode {
  unconfiguredOffline('Offline local (Supabase não plugado)'),
  simulatedLoopback('Simulação local (Loopback ativo)'),
  supabase('Supabase conectado');

  const SyncRemoteMode(this.labelPtBr);

  final String labelPtBr;
}

/// Resultado de uma rodada de processamento da `sync_outbox`.
final class SyncBatchResult {
  const SyncBatchResult({
    required this.processedCount,
    required this.syncedCount,
    required this.failedCount,
    required this.executedAt,
    this.lastError,
  });

  final int processedCount;
  final int syncedCount;
  final int failedCount;
  final DateTime executedAt;
  final String? lastError;
}

/// Estado observavel do [SyncEngine].
final class SyncEngineState {
  const SyncEngineState({
    required this.isSyncing,
    required this.remoteMode,
    required this.localSyncSimulationEnabled,
    this.lastResult,
  });

  final bool isSyncing;
  final SyncRemoteMode remoteMode;
  final bool localSyncSimulationEnabled;
  final SyncBatchResult? lastResult;

  SyncEngineState copyWith({
    bool? isSyncing,
    SyncRemoteMode? remoteMode,
    bool? localSyncSimulationEnabled,
    SyncBatchResult? lastResult,
  }) {
    return SyncEngineState(
      isSyncing: isSyncing ?? this.isSyncing,
      remoteMode: remoteMode ?? this.remoteMode,
      localSyncSimulationEnabled:
          localSyncSimulationEnabled ?? this.localSyncSimulationEnabled,
      lastResult: lastResult ?? this.lastResult,
    );
  }
}
