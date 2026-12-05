import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/ids/id_generator.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('FTS5 encontra preparacoes brasileiras sem acento e isola por usuario', () async {
    await db.saveDiagnosticEntryOffline(
      userId: 'user-1',
      title: 'Pão de queijo no café da manhã',
      notes: 'Duas unidades assadas na airfryer',
    );
    await db.saveDiagnosticEntryOffline(
      userId: 'user-1',
      title: 'Tigela de açaí com banana',
      notes: 'Lanche pós-treino',
    );
    await db.saveDiagnosticEntryOffline(
      userId: 'user-1',
      title: 'Peito de frango grelhado',
      notes: 'Almoço 120g',
    );
    await db.saveDiagnosticEntryOffline(
      userId: 'user-2',
      title: 'Pão de queijo de outro usuário',
      notes: 'Não deve aparecer para user-1',
    );

    final paoQueijo = await db.searchDiagnosticEntriesFts(
      userId: 'user-1',
      query: 'pao queijo',
    );
    expect(paoQueijo, hasLength(1));
    expect(paoQueijo.first.title, equals('Pão de queijo no café da manhã'));

    final acai = await db.searchDiagnosticEntriesFts(
      userId: 'user-1',
      query: 'acai',
    );
    expect(acai, hasLength(1));
    expect(acai.first.title, equals('Tigela de açaí com banana'));

    final prefixMatch = await db.searchDiagnosticEntriesFts(
      userId: 'user-1',
      query: 'frang grel',
    );
    expect(prefixMatch, hasLength(1));
    expect(prefixMatch.first.title, equals('Peito de frango grelhado'));
  });

  test('cada escrita offline grava UUIDv7 e enfileira registro pendente em sync_outbox', () async {
    final saved = await db.saveDiagnosticEntryOffline(
      userId: 'user-1',
      title: 'Cuscuz com ovos mexidos',
      notes: 'Jantar leve',
    );

    expect(IdGenerator.isValidUuidV7(saved.id), isTrue);

    final pending = await db.getPendingOutboxEntries(userId: 'user-1');
    expect(pending, hasLength(1));
    expect(IdGenerator.isValidUuidV7(pending.first.id), isTrue);
    expect(pending.first.entityTable, equals('diagnostic_entries'));
    expect(pending.first.entityId, equals(saved.id));
    expect(pending.first.operation, equals('upsert'));
    expect(pending.first.status, equals('pending'));
  });
}
