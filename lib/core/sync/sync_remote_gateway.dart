import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/config/supabase_config.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/sync/sync_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Contrato abstrato de transporte remoto para o [SyncEngine].
abstract interface class SyncRemoteGateway {
  SyncRemoteMode get mode;

  bool get isRemoteConfigured;

  Future<void> pushOutboxItem(SyncOutboxEntry item);

  Future<void> deleteRemoteAccountData(String userId);
}

/// Gateway padrao enquanto o usuario ainda nao plugou o projeto Supabase.
///
/// Mantem todos os registros seguros como `pending` no SQLite local.
final class UnconfiguredOfflineGateway implements SyncRemoteGateway {
  const UnconfiguredOfflineGateway();

  @override
  SyncRemoteMode get mode => SyncRemoteMode.unconfiguredOffline;

  @override
  bool get isRemoteConfigured => false;

  @override
  Future<void> pushOutboxItem(SyncOutboxEntry item) {
    throw const AppException(
      'Supabase não configurado: mantendo registro na fila local.',
      code: 'supabase_unconfigured',
    );
  }

  @override
  Future<void> deleteRemoteAccountData(String userId) async {}
}

/// Gateway em memoria usado para validar o fluxo Offline -> Online do Modulo 0
/// sem depender de servidor Supabase ativo.
final class LocalLoopbackSyncGateway implements SyncRemoteGateway {
  LocalLoopbackSyncGateway({
    this.onBeforePush,
    this.simulatedLatency = Duration.zero,
  });

  final Future<void> Function(SyncOutboxEntry item)? onBeforePush;
  final Duration simulatedLatency;

  final List<SyncOutboxEntry> _syncedItems = <SyncOutboxEntry>[];
  final List<String> _deletedUserIds = <String>[];

  List<SyncOutboxEntry> get syncedItems => List.unmodifiable(_syncedItems);
  List<String> get deletedUserIds => List.unmodifiable(_deletedUserIds);

  @override
  SyncRemoteMode get mode => SyncRemoteMode.simulatedLoopback;

  @override
  bool get isRemoteConfigured => true;

  @override
  Future<void> pushOutboxItem(SyncOutboxEntry item) async {
    if (simulatedLatency > Duration.zero) {
      await Future<void>.delayed(simulatedLatency);
    }
    final hook = onBeforePush;
    if (hook != null) {
      await hook(item);
    }
    _syncedItems.add(item);
  }

  @override
  Future<void> deleteRemoteAccountData(String userId) async {
    _deletedUserIds.add(userId);
    _syncedItems.removeWhere((item) => item.userId == userId);
  }
}

/// Gateway real para o Supabase (PostgREST + RPC LGPD) quando as chaves
/// estiverem configuradas via `--dart-define`.
final class SupabaseSyncRemoteGateway implements SyncRemoteGateway {
  SupabaseSyncRemoteGateway({
    required this._config,
    this._client,
  });

  final SupabaseConfig _config;
  final SupabaseClient? _client;

  @override
  SyncRemoteMode get mode => SyncRemoteMode.supabase;

  @override
  bool get isRemoteConfigured => _config.isConfigured;

  SupabaseClient get _resolvedClient => _client ?? Supabase.instance.client;

  @override
  Future<void> pushOutboxItem(SyncOutboxEntry item) async {
    if (!isRemoteConfigured) {
      throw const AppException(
        'Supabase não configurado neste build.',
        code: 'supabase_unconfigured',
      );
    }

    final decoded = jsonDecode(item.payloadJson);
    if (decoded is! Map<String, dynamic>) {
      throw const AppException(
        'Payload inválido na fila sync_outbox.',
        code: 'invalid_outbox_payload',
      );
    }

    switch (item.operation) {
      case 'upsert':
        await _resolvedClient.from(item.entityTable).upsert(decoded);
      case 'delete':
        await _resolvedClient
            .from(item.entityTable)
            .delete()
            .eq('id', item.entityId)
            .eq('user_id', item.userId);
      default:
        throw AppException(
          'Operação desconhecida na outbox: ${item.operation}',
          code: 'unknown_outbox_operation',
        );
    }
  }

  @override
  Future<void> deleteRemoteAccountData(String userId) async {
    if (!isRemoteConfigured) {
      return;
    }
    // Fotos de progresso (Modulo 5) ficam no Storage: apagar os arquivos
    // pela API antes do RPC que limpa as tabelas.
    try {
      final bucket = _resolvedClient.storage.from('progress-photos');
      final files = await bucket.list(path: userId);
      if (files.isNotEmpty) {
        await bucket.remove([for (final f in files) '$userId/${f.name}']);
      }
    } on Object {
      // Bucket ausente (backup nunca usado) nao impede a exclusao.
    }
    await _resolvedClient.rpc<void>('delete_my_account_data');
  }
}

/// Controla se a simulacao local de servidor remoto (Loopback) esta ligada
/// quando o Supabase real ainda nao foi configurado.
class LocalSyncSimulationController extends Notifier<bool> {
  @override
  bool build() => false;

  void setEnabled(bool enabled) {
    state = enabled;
  }

  void toggle() {
    state = !state;
  }
}

final localSyncSimulationProvider =
    NotifierProvider<LocalSyncSimulationController, bool>(
      LocalSyncSimulationController.new,
    );

final supabaseConfigProvider = Provider<SupabaseConfig>(
  (ref) => SupabaseConfig.fromEnvironment(),
);

final localLoopbackGatewayProvider = Provider<LocalLoopbackSyncGateway>(
  (ref) => LocalLoopbackSyncGateway(),
);

final syncRemoteGatewayProvider = Provider<SyncRemoteGateway>((ref) {
  final config = ref.watch(supabaseConfigProvider);
  if (config.isConfigured) {
    return SupabaseSyncRemoteGateway(config: config);
  }
  final simulateRemote = ref.watch(localSyncSimulationProvider);
  if (simulateRemote) {
    return ref.watch(localLoopbackGatewayProvider);
  }
  return const UnconfiguredOfflineGateway();
});
