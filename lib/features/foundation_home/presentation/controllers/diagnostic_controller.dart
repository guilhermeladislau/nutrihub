import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_engine.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';

/// Estado da tela de laboratorio offline-first / FTS5 do Modulo 0.
final class DiagnosticState {
  const DiagnosticState({
    this.searchQuery = '',
    this.entries = const [],
    this.lastWriteLatencyMs,
    this.lastSearchLatencyMs,
    this.isSaving = false,
  });

  final String searchQuery;
  final List<DiagnosticEntry> entries;
  final double? lastWriteLatencyMs;
  final double? lastSearchLatencyMs;
  final bool isSaving;

  DiagnosticState copyWith({
    String? searchQuery,
    List<DiagnosticEntry>? entries,
    double? lastWriteLatencyMs,
    double? lastSearchLatencyMs,
    bool? isSaving,
  }) {
    return DiagnosticState(
      searchQuery: searchQuery ?? this.searchQuery,
      entries: entries ?? this.entries,
      lastWriteLatencyMs: lastWriteLatencyMs ?? this.lastWriteLatencyMs,
      lastSearchLatencyMs: lastSearchLatencyMs ?? this.lastSearchLatencyMs,
      isSaving: isSaving ?? this.isSaving,
    );
  }
}

/// Controlador de gravacao offline, busca FTS5 e emissao de eventos de dominio.
class DiagnosticController extends Notifier<DiagnosticState> {
  bool _disposed = false;

  @override
  DiagnosticState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
    });

    final userId = ref.watch(
      authPrivacyControllerProvider.select((v) => v.value?.session?.userId),
    );
    if (userId != null) {
      unawaited(_runSearch(userId: userId, query: ''));
    }

    return const DiagnosticState();
  }

  Future<void> saveEntry({
    required String title,
    required String notes,
  }) async {
    final userId = ref.read(authPrivacyControllerProvider).value?.session?.userId;
    if (userId == null || title.trim().isEmpty) {
      return;
    }

    state = state.copyWith(isSaving: true);
    final db = ref.read(appDatabaseProvider);
    final bus = ref.read(domainEventBusProvider);

    final stopwatch = Stopwatch()..start();
    final saved = await db.saveDiagnosticEntryOffline(
      userId: userId,
      title: title,
      notes: notes,
    );
    stopwatch.stop();

    await bus.publish(
      DiagnosticEntrySavedEvent(
        id: db.idGenerator.newUuidV7(timestamp: saved.createdAt),
        userId: userId,
        occurredAt: saved.createdAt,
        entryId: saved.id,
        title: saved.title,
      ),
    );

    final isOnline = ref.read(connectivityControllerProvider).isOnline;
    final gatewayConfigured =
        ref.read(syncRemoteGatewayProvider).isRemoteConfigured;
    if (isOnline && gatewayConfigured) {
      unawaited(
        ref.read(syncEngineProvider.notifier).flushPendingOutbox(userId: userId),
      );
    }

    if (!_disposed) {
      state = state.copyWith(
        isSaving: false,
        lastWriteLatencyMs: stopwatch.elapsedMicroseconds / 1000.0,
      );
    }

    await _runSearch(userId: userId, query: state.searchQuery);
  }

  Future<void> saveBrazilianSample() {
    return saveEntry(
      title: 'Pão de queijo e Açaí com banana',
      notes:
          'Café da manhã brasileiro gravado offline em SQLite com UUIDv7 e índice FTS5.',
    );
  }

  Future<void> search(String query) async {
    final userId = ref.read(authPrivacyControllerProvider).value?.session?.userId;
    if (userId == null) {
      return;
    }
    state = state.copyWith(searchQuery: query);
    await _runSearch(userId: userId, query: query);
  }

  Future<void> _runSearch({
    required String userId,
    required String query,
  }) async {
    final db = ref.read(appDatabaseProvider);
    final stopwatch = Stopwatch()..start();
    final results = await db.searchDiagnosticEntriesFts(
      userId: userId,
      query: query,
    );
    stopwatch.stop();

    if (!_disposed) {
      state = state.copyWith(
        entries: results,
        lastSearchLatencyMs: stopwatch.elapsedMicroseconds / 1000.0,
      );
    }
  }
}

final diagnosticControllerProvider =
    NotifierProvider<DiagnosticController, DiagnosticState>(
      DiagnosticController.new,
    );

final domainEventsStreamProvider =
    StreamProvider.family<List<DomainEventRecord>, String>((ref, userId) {
      final db = ref.watch(appDatabaseProvider);
      return db.watchDomainEvents(userId);
    });
