import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_engine.dart';
import 'package:nutrihub/core/sync/sync_models.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

final outboxSummaryStreamProvider = StreamProvider.family<OutboxSummary, String>((
  ref,
  userId,
) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchOutboxSummary(userId);
});

/// Faixa compacta exibindo estado local/rede e contadores da fila outbox.
class SyncStatusBanner extends ConsumerWidget {
  const SyncStatusBanner({
    required this.userId,
    super.key,
  });

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectivity = ref.watch(connectivityControllerProvider);
    final syncState = ref.watch(syncEngineProvider);
    final summaryAsync = ref.watch(outboxSummaryStreamProvider(userId));
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);

    final statusColor = switch (connectivity.status) {
      NetworkStatus.online => tokens.signalEmerald,
      NetworkStatus.simulatedAirplane => tokens.signalAmber,
      NetworkStatus.offline => tokens.signalAmber,
    };

    final statusLabel = switch (connectivity.status) {
      NetworkStatus.online => syncState.remoteMode == SyncRemoteMode.unconfiguredOffline
          ? 'Modo local ativo'
          : 'Online',
      NetworkStatus.simulatedAirplane => 'Modo avião simulado',
      NetworkStatus.offline => 'Sem conexão (modo local)',
    };

    final summary = summaryAsync.value;
    final waiting = summary?.totalWaiting ?? 0;
    final synced = summary?.syncedCount ?? 0;
    final canManualSync =
        connectivity.isOnline &&
        syncState.remoteMode != SyncRemoteMode.unconfiguredOffline &&
        waiting > 0 &&
        !syncState.isSyncing;

    return ConcoursePanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          SignalLamp(color: statusColor),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  statusLabel,
                  style: AppTextStyles.condensedHeader(
                    context,
                    fontSize: 15,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  'Pendentes na fila: $waiting',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: waiting > 0
                        ? tokens.signalAmber
                        : colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  'Sincronizados: $synced',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: synced > 0
                        ? tokens.signalEmerald
                        : colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          if (syncState.isSyncing)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (canManualSync)
            TextButton.icon(
              onPressed: () {
                unawaited(
                  ref
                      .read(syncEngineProvider.notifier)
                      .flushPendingOutbox(userId: userId),
                );
              },
              icon: const Icon(Icons.sync_rounded, size: 18),
              label: const Text('Sincronizar'),
            ),
        ],
      ),
    );
  }
}
