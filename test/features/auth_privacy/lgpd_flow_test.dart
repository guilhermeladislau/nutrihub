import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/features/auth_privacy/data/auth_privacy_repository.dart';
import 'package:nutrihub/features/auth_privacy/data/lgpd_data_exporter.dart';

void main() {
  late AppDatabase db;
  late DomainEventBus eventBus;
  late LocalLoopbackSyncGateway remoteGateway;
  late AuthPrivacyRepository repository;
  late LgpdDataExporter exporter;
  late Directory tempDir;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    eventBus = DomainEventBus(database: db);
    remoteGateway = LocalLoopbackSyncGateway();
    repository = AuthPrivacyRepository(
      db: db,
      eventBus: eventBus,
      remoteGateway: remoteGateway,
      isOnline: () => false, // Simula modo aviao durante o fluxo local.
    );
    tempDir = Directory.systemTemp.createTempSync('nutrihub_lgpd_test_');
    exporter = LgpdDataExporter(
      db: db,
      eventBus: eventBus,
      directoryResolver: () async => tempDir,
    );
  });

  tearDown(() async {
    await eventBus.dispose();
    await db.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('autentica offline, restaura sessao salva, registra consentimento, exporta JSON/CSV e apaga conta', () async {
    final session = await repository.signInOrRegisterOffline(
      email: 'gui@nutrihub.dev',
      password: 'segredo123',
      displayName: 'Gui',
    );
    expect(session.isOfflineLocal, isTrue);

    // Simula reabrir o app em modo aviao: restaura sessao salva no SQLite.
    final restored = await repository.restoreActiveSession();
    expect(restored, isNotNull);
    expect(restored!.userId, equals(session.userId));
    expect(restored.email, equals('gui@nutrihub.dev'));

    // Logout e login com senha incorreta vs correta.
    await repository.signOut();
    expect(await repository.restoreActiveSession(), isNull);

    await expectLater(
      repository.signInOrRegisterOffline(
        email: 'gui@nutrihub.dev',
        password: 'errada',
      ),
      throwsA(isA<AppException>()),
    );

    final relogin = await repository.signInOrRegisterOffline(
      email: 'gui@nutrihub.dev',
      password: 'segredo123',
    );
    expect(relogin.userId, equals(session.userId));

    // Consentimento LGPD exige marcacao obrigatoria dos termos de saude e clinico.
    await expectLater(
      repository.grantConsent(
        userId: session.userId,
        healthDataConsent: true,
        clinicalDisclaimerAck: false,
      ),
      throwsA(isA<AppException>()),
    );

    final consent = await repository.grantConsent(
      userId: session.userId,
      healthDataConsent: true,
      clinicalDisclaimerAck: true,
      aiEphemeralProcessingConsent: true,
    );
    expect(consent.isValid, isTrue);
    expect(
      await repository.getLatestValidConsent(session.userId),
      isNotNull,
    );

    // Grava dado de saude para validar portabilidade LGPD.
    await db.saveDiagnosticEntryOffline(
      userId: session.userId,
      title: 'Aveia com mel e banana',
      notes: 'Café pré-treino',
    );

    final jsonExport = await exporter.exportAllUserData(
      userId: session.userId,
      format: ExportFormat.json,
    );
    expect(File(jsonExport.filePath).existsSync(), isTrue);
    final decoded = jsonDecode(jsonExport.content) as Map<String, dynamic>;
    expect((decoded['user'] as Map<String, dynamic>)['email'], equals('gui@nutrihub.dev'));
    expect((decoded['privacy_consents'] as List<dynamic>), hasLength(1));
    expect((decoded['diagnostic_entries'] as List<dynamic>), hasLength(1));

    final csvExport = await exporter.exportAllUserData(
      userId: session.userId,
      format: ExportFormat.csv,
    );
    expect(File(csvExport.filePath).existsSync(), isTrue);
    expect(csvExport.content, contains('section,record_id,created_at,summary,details_json'));
    expect(csvExport.content, contains('Aveia com mel e banana'));
    expect(csvExport.content, contains('gui@nutrihub.dev'));

    // Exclusao definitiva LGPD (zero dados remanescentes no SQLite).
    await repository.deleteAccountAndAllData(session.userId);
    expect(await repository.restoreActiveSession(), isNull);
    expect(await db.listDiagnosticEntries(session.userId), isEmpty);
    expect(await db.getPendingOutboxEntries(userId: session.userId), isEmpty);
    expect(await db.watchDomainEvents(session.userId).first, isEmpty);
  });
}
