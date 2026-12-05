import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';

final class _WorkoutPlaceholderEvent extends AppDomainEvent {
  const _WorkoutPlaceholderEvent({
    required super.id,
    required super.userId,
    required super.occurredAt,
  }) : super(
         domain: DomainCategory.workout,
         eventType: 'workout_completed',
         aggregateId: 'session-1',
         payload: const {'volume_kg': 4200},
       );
}

void main() {
  late AppDatabase db;
  late DomainEventBus bus;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    bus = DomainEventBus(database: db);
  });

  tearDown(() async {
    await bus.dispose();
    await db.close();
  });

  test('filtra eventos por dominio e tipo concreto e persiste no domain_event_log', () async {
    final nutritionEvents = <AppDomainEvent>[];
    final workoutEvents = <AppDomainEvent>[];
    final savedTypedEvents = <DiagnosticEntrySavedEvent>[];

    final sub1 = bus.onDomain(DomainCategory.nutrition).listen(nutritionEvents.add);
    final sub2 = bus.onDomain(DomainCategory.workout).listen(workoutEvents.add);
    final sub3 = bus.on<DiagnosticEntrySavedEvent>().listen(savedTypedEvents.add);

    final now = DateTime.now().toUtc();
    await bus.publish(
      DiagnosticEntrySavedEvent(
        id: db.idGenerator.newUuidV7(timestamp: now),
        userId: 'user-1',
        occurredAt: now,
        entryId: db.idGenerator.newUuidV7(timestamp: now),
        title: 'Tapioca com queijo coalho',
      ),
    );
    await bus.publish(
      _WorkoutPlaceholderEvent(
        id: db.idGenerator.newUuidV7(),
        userId: 'user-1',
        occurredAt: DateTime.now().toUtc(),
      ),
    );

    await pumpEventQueue();

    expect(nutritionEvents, hasLength(1));
    expect(workoutEvents, hasLength(1));
    expect(savedTypedEvents, hasLength(1));
    expect(savedTypedEvents.first.payload['title'], equals('Tapioca com queijo coalho'));

    final stored = await db.watchDomainEvents('user-1').first;
    expect(stored, hasLength(2));
    expect(
      stored.map((row) => row.domain),
      containsAll(['nutrition', 'workout']),
    );

    await sub1.cancel();
    await sub2.cancel();
    await sub3.cancel();
  });

  test('AccountDeletedEvent notifica assinantes sem reescrever no domain_event_log', () async {
    final received = <AccountDeletedEvent>[];
    final sub = bus.on<AccountDeletedEvent>().listen(received.add);

    await bus.publish(
      AccountDeletedEvent(
        id: db.idGenerator.newUuidV7(),
        userId: 'user-deleted',
        occurredAt: DateTime.now().toUtc(),
      ),
    );
    await pumpEventQueue();

    expect(received, hasLength(1));
    final stored = await db.watchDomainEvents('user-deleted').first;
    expect(stored, isEmpty);

    await sub.cancel();
  });
}
