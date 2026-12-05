import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';

/// Barramento interno de eventos tipados que desacopla fluxos de dominio
/// (Diario, Corpo, Treino) dos consumidores (Gamificacao, Auditoria, Sync).
final class DomainEventBus {
  DomainEventBus({
    this._database,
    this._persistEvents = true,
  });

  final AppDatabase? _database;
  final bool _persistEvents;
  final StreamController<AppDomainEvent> _controller =
      StreamController<AppDomainEvent>.broadcast();
  final List<AppDomainEvent> _recentEvents = <AppDomainEvent>[];

  bool _disposed = false;

  /// Stream de todos os eventos publicados enquanto o bus estiver ativo.
  Stream<AppDomainEvent> get stream => _controller.stream;

  /// Ultimos eventos em memoria (mais recente primeiro), limitado a 50 itens.
  List<AppDomainEvent> get recentEvents => List.unmodifiable(_recentEvents);

  /// Filtra eventos de um dominio especifico (`nutrition`, `body`, `workout`, `system`).
  Stream<AppDomainEvent> onDomain(DomainCategory domain) {
    return _controller.stream.where((event) => event.domain == domain);
  }

  /// Filtra eventos pelo tipo concreto [T].
  Stream<T> on<T extends AppDomainEvent>() {
    return _controller.stream.where((event) => event is T).cast<T>();
  }

  /// Publica [event] para assinantes em memoria e persiste no SQLite quando
  /// configurado (exceto [AccountDeletedEvent], disparado apos o purge).
  Future<void> publish(AppDomainEvent event) async {
    if (_disposed) {
      return;
    }

    _recentEvents.insert(0, event);
    if (_recentEvents.length > 50) {
      _recentEvents.removeLast();
    }

    if (!_controller.isClosed) {
      _controller.add(event);
    }

    final db = _database;
    if (db != null && _persistEvents && event is! AccountDeletedEvent) {
      await db.appendDomainEventLog(
        id: event.id,
        userId: event.userId,
        domain: event.domain.key,
        eventType: event.eventType,
        aggregateId: event.aggregateId,
        payload: event.payload,
        occurredAt: event.occurredAt,
      );
    }
  }

  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await _controller.close();
  }
}

/// Provider global do [DomainEventBus] ligado ao banco SQLite local.
final domainEventBusProvider = Provider<DomainEventBus>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final bus = DomainEventBus(database: db);
  ref.onDispose(() {
    unawaited(bus.dispose());
  });
  return bus;
});
