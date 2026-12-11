import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/connection/database_connection.dart';
import 'package:nutrihub/core/database/tables/body_tracking_tables.dart';
import 'package:nutrihub/core/database/tables/food_catalog_tables.dart';
import 'package:nutrihub/core/database/tables/foundation_tables.dart';
import 'package:nutrihub/core/database/tables/gamification_tables.dart';
import 'package:nutrihub/core/database/tables/meal_diary_tables.dart';
import 'package:nutrihub/core/database/tables/voice_logging_tables.dart';
import 'package:nutrihub/core/ids/id_generator.dart';

part 'app_database.g.dart';

/// Contagem agregada da fila local de sincronizacao (`sync_outbox`).
final class OutboxSummary {
  const OutboxSummary({
    required this.pendingCount,
    required this.processingCount,
    required this.syncedCount,
    required this.failedCount,
  });

  final int pendingCount;
  final int processingCount;
  final int syncedCount;
  final int failedCount;

  int get totalWaiting => pendingCount + failedCount;
}

/// Banco SQLite local (Drift + FTS5) do NutriHub.
///
/// Toda leitura e escrita de UI passa primeiro por este banco (`<5ms`).
@DriftDatabase(
  tables: [
    LocalUsers,
    PrivacyConsents,
    SyncOutboxEntries,
    DomainEventRecords,
    DiagnosticEntries,
    UserProfiles,
    NutritionTargetsHistory,
    Foods,
    FoodPortions,
    FoodUsageStats,
    AppMetadataEntries,
    MealSlots,
    MealEntries,
    FavoriteFoods,
    FavoriteMeals,
    VoiceFoodAliases,
    WeightEntries,
    BodyMeasurements,
    ProgressPhotos,
    XpLedger,
    UserRanks,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase({
    QueryExecutor? executor,
    IdGenerator? idGenerator,
  }) : _idGenerator = idGenerator ?? IdGenerator(),
       super(executor ?? openAppDatabaseConnection());

  /// Construtor dedicado para testes unitarios/widget com `NativeDatabase.memory()`.
  AppDatabase.forTesting(
    super.executor, {
    IdGenerator? idGenerator,
  }) : _idGenerator = idGenerator ?? IdGenerator();

  final IdGenerator _idGenerator;

  IdGenerator get idGenerator => _idGenerator;

  @override
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (Migrator m) async {
        await m.createAll();
        await _createFtsAndIndexes();
        await _createModule1Indexes();
        await _createFoodCatalogFtsAndIndexes();
        await _createMealDiaryIndexes();
        await _createBodyTrackingIndexes();
        await _createGamificationIndexes();
      },
      onUpgrade: (Migrator m, int from, int to) async {
        if (from < 2) {
          // Modulo 1: perfil fisiologico + historico versionado de metas.
          await m.createTable(userProfiles);
          await m.createTable(nutritionTargetsHistory);
          await _createModule1Indexes();
        }
        if (from < 3) {
          // Modulo 2: catalogo TACO + medidas caseiras + uso pessoal + FTS5.
          await m.createTable(foods);
          await m.createTable(foodPortions);
          await m.createTable(foodUsageStats);
          await m.createTable(appMetadataEntries);
          await _createFoodCatalogFtsAndIndexes();
        }
        if (from < 4) {
          // Modulo 3: diario alimentar, favoritos e combos.
          await m.createTable(mealSlots);
          await m.createTable(mealEntries);
          await m.createTable(favoriteFoods);
          await m.createTable(favoriteMeals);
          await _createMealDiaryIndexes();
        }
        if (from < 5) {
          // Modulo 4: memoria pessoal do registro por voz.
          await m.createTable(voiceFoodAliases);
        }
        if (from < 6) {
          // Modulo 5: peso, medidas e fotos de progresso.
          await m.createTable(weightEntries);
          await m.createTable(bodyMeasurements);
          await m.createTable(progressPhotos);
          await _createBodyTrackingIndexes();
        }
        if (from < 7) {
          // Modulo 6: razao de XP e ranks.
          await m.createTable(xpLedger);
          await m.createTable(userRanks);
          await _createGamificationIndexes();
        }
      },
      beforeOpen: (OpeningDetails details) async {
        await customStatement('PRAGMA foreign_keys = ON;');
      },
    );
  }

  Future<void> _createFtsAndIndexes() async {
    await customStatement('''
      CREATE VIRTUAL TABLE IF NOT EXISTS diagnostic_entries_fts USING fts5(
        entry_id UNINDEXED,
        user_id UNINDEXED,
        title,
        notes,
        tokenize='unicode61 remove_diacritics 2'
      );
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS diagnostic_entries_ai
      AFTER INSERT ON diagnostic_entries BEGIN
        INSERT INTO diagnostic_entries_fts(entry_id, user_id, title, notes)
        VALUES (new.id, new.user_id, new.title, new.notes);
      END;
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS diagnostic_entries_au
      AFTER UPDATE ON diagnostic_entries BEGIN
        DELETE FROM diagnostic_entries_fts WHERE entry_id = old.id;
        INSERT INTO diagnostic_entries_fts(entry_id, user_id, title, notes)
        VALUES (new.id, new.user_id, new.title, new.notes);
      END;
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS diagnostic_entries_ad
      AFTER DELETE ON diagnostic_entries BEGIN
        DELETE FROM diagnostic_entries_fts WHERE entry_id = old.id;
      END;
    ''');

    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_privacy_consents_user '
      'ON privacy_consents (user_id, consented_at DESC);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sync_outbox_queue '
      'ON sync_outbox (user_id, status, created_at ASC);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_domain_event_log_user '
      'ON domain_event_log (user_id, occurred_at DESC);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_diagnostic_entries_user '
      'ON diagnostic_entries (user_id, created_at DESC);',
    );
  }

  Future<void> _createModule1Indexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_nutrition_targets_user_valid '
      'ON nutrition_targets_history (user_id, valid_from DESC);',
    );
  }

  /// Indice FTS5 do catalogo de alimentos sem diacriticos (`pao queijo` ->
  /// `Pão de queijo`), mantido por triggers em `foods`.
  Future<void> _createFoodCatalogFtsAndIndexes() async {
    await customStatement('''
      CREATE VIRTUAL TABLE IF NOT EXISTS foods_fts USING fts5(
        food_id UNINDEXED,
        display_name,
        name,
        keywords,
        brand,
        tokenize='unicode61 remove_diacritics 2'
      );
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS foods_fts_ai
      AFTER INSERT ON foods BEGIN
        INSERT INTO foods_fts(food_id, display_name, name, keywords, brand)
        VALUES (new.id, new.display_name, new.name, new.keywords,
                COALESCE(new.brand, ''));
      END;
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS foods_fts_au
      AFTER UPDATE ON foods BEGIN
        DELETE FROM foods_fts WHERE food_id = old.id;
        INSERT INTO foods_fts(food_id, display_name, name, keywords, brand)
        VALUES (new.id, new.display_name, new.name, new.keywords,
                COALESCE(new.brand, ''));
      END;
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS foods_fts_ad
      AFTER DELETE ON foods BEGIN
        DELETE FROM foods_fts WHERE food_id = old.id;
      END;
    ''');

    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_food_portions_food '
      'ON food_portions (food_id, sort_order);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_foods_barcode ON foods (barcode);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_food_usage_user '
      'ON food_usage (user_id, usage_count DESC);',
    );
  }

  Future<void> _createMealDiaryIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_meal_entries_user_date '
      'ON meal_entries (user_id, local_date);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_meal_entries_user_slot_food '
      'ON meal_entries (user_id, slot_id, food_id, logged_at);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_meal_slots_user '
      'ON meal_slots (user_id, sort_order);',
    );
  }

  Future<void> _createBodyTrackingIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_weight_entries_user_date '
      'ON weight_entries (user_id, local_date);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_body_measurements_user_date '
      'ON body_measurements (user_id, local_date);',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_progress_photos_user_date '
      'ON progress_photos (user_id, local_date);',
    );
  }

  Future<void> _createGamificationIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_xp_ledger_user_date '
      'ON xp_ledger (user_id, local_date);',
    );
  }

  /// Enfileira uma operacao na tabela `sync_outbox` usando UUIDv7.
  Future<String> enqueueOutbox({
    required String userId,
    required String entityTable,
    required String entityId,
    required String operation,
    required Map<String, Object?> payload,
    DateTime? now,
  }) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    // ID monotonico (sem timestamp fixo): itens com o mesmo `created_at` saem
    // da fila na ordem de insercao (ex.: pai antes do filho com FK remota).
    final outboxId = _idGenerator.newUuidV7();

    await into(syncOutboxEntries).insert(
      SyncOutboxEntriesCompanion.insert(
        id: outboxId,
        userId: userId,
        entityTable: entityTable,
        entityId: entityId,
        operation: operation,
        payloadJson: jsonEncode(payload),
        createdAt: timestamp,
        updatedAt: timestamp,
      ),
    );
    return outboxId;
  }

  /// Salva uma entrada de diagnostico localmente e enfileira o sync na mesma
  /// transacao atomica (acionando os triggers FTS5 automaticamente).
  Future<DiagnosticEntry> saveDiagnosticEntryOffline({
    required String userId,
    required String title,
    required String notes,
  }) {
    return transaction(() async {
      final now = DateTime.now().toUtc();
      final entryId = _idGenerator.newUuidV7(timestamp: now);
      final cleanTitle = title.trim();
      final cleanNotes = notes.trim();

      final companion = DiagnosticEntriesCompanion.insert(
        id: entryId,
        userId: userId,
        title: cleanTitle,
        notes: cleanNotes,
        createdAt: now,
        updatedAt: now,
      );
      await into(diagnosticEntries).insert(companion);

      await enqueueOutbox(
        userId: userId,
        entityTable: 'diagnostic_entries',
        entityId: entryId,
        operation: 'upsert',
        payload: {
          'id': entryId,
          'user_id': userId,
          'title': cleanTitle,
          'notes': cleanNotes,
          'created_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        },
        now: now,
      );

      return DiagnosticEntry(
        id: entryId,
        userId: userId,
        title: cleanTitle,
        notes: cleanNotes,
        createdAt: now,
        updatedAt: now,
      );
    });
  }

  /// Lista todas as entradas de diagnostico do usuario ordenadas das mais recentes.
  Future<List<DiagnosticEntry>> listDiagnosticEntries(String userId) {
    return (select(diagnosticEntries)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  /// Observa as entradas de diagnostico em tempo real.
  Stream<List<DiagnosticEntry>> watchDiagnosticEntries(String userId) {
    return (select(diagnosticEntries)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// Busca textual local via FTS5 com remocao automatica de diacriticos.
  ///
  /// Ex.: buscar `'pao queijo'` encontra `'Pão de queijo'`.
  Future<List<DiagnosticEntry>> searchDiagnosticEntriesFts({
    required String userId,
    required String query,
    int limit = 30,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return listDiagnosticEntries(userId);
    }

    final ftsQuery = buildSafeFtsPrefixQuery(trimmed);
    if (ftsQuery.isEmpty) {
      return listDiagnosticEntries(userId);
    }

    final rows = await customSelect(
      '''
      SELECT de.*
      FROM diagnostic_entries_fts
      INNER JOIN diagnostic_entries AS de
        ON de.id = diagnostic_entries_fts.entry_id
      WHERE diagnostic_entries_fts MATCH ? AND de.user_id = ?
      ORDER BY bm25(diagnostic_entries_fts), de.created_at DESC
      LIMIT ?
      ''',
      variables: [
        Variable.withString(ftsQuery),
        Variable.withString(userId),
        Variable.withInt(limit),
      ],
      readsFrom: {diagnosticEntries},
    ).get();

    return rows.map((row) => diagnosticEntries.map(row.data)).toList();
  }

  /// Construtor seguro de expressao FTS5 com prefix matching (`"termo"*`).
  static String buildSafeFtsPrefixQuery(String rawQuery) {
    final tokens = rawQuery
        .split(RegExp(r'\s+'))
        .map((part) => part.replaceAll(RegExp(r'[^\p{L}\p{N}_]+', unicode: true), ''))
        .where((token) => token.isNotEmpty)
        .map((token) => '"$token"*')
        .toList();
    return tokens.join(' ');
  }

  /// Lista itens pendentes ou com falha recuperavel da `sync_outbox`.
  Future<List<SyncOutboxEntry>> getPendingOutboxEntries({
    String? userId,
    int maxRetries = 5,
    int limit = 50,
  }) {
    final query = select(syncOutboxEntries)
      ..where((t) {
        final statusFilter = t.status.equals('pending') |
            (t.status.equals('failed') &
                t.retryCount.isSmallerThanValue(maxRetries));
        if (userId != null) {
          return t.userId.equals(userId) & statusFilter;
        }
        return statusFilter;
      })
      ..orderBy([
        (t) => OrderingTerm.asc(t.createdAt),
        (t) => OrderingTerm.asc(t.id),
      ])
      ..limit(limit);
    return query.get();
  }

  /// Observa os itens da fila `sync_outbox` para exibicao e diagnostico.
  Stream<List<SyncOutboxEntry>> watchOutboxEntries(String userId) {
    return (select(syncOutboxEntries)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
          ..limit(30))
        .watch();
  }

  /// Observa contagem agregada da `sync_outbox` do usuario.
  Stream<OutboxSummary> watchOutboxSummary(String userId) {
    return (select(syncOutboxEntries)
          ..where((t) => t.userId.equals(userId)))
        .watch()
        .map((entries) {
          var pending = 0;
          var processing = 0;
          var synced = 0;
          var failed = 0;
          for (final entry in entries) {
            switch (entry.status) {
              case 'pending':
                pending++;
              case 'processing':
                processing++;
              case 'synced':
                synced++;
              case 'failed':
                failed++;
            }
          }
          return OutboxSummary(
            pendingCount: pending,
            processingCount: processing,
            syncedCount: synced,
            failedCount: failed,
          );
        });
  }

  /// Registra um evento de dominio no log local auditavel.
  Future<void> appendDomainEventLog({
    required String id,
    required String userId,
    required String domain,
    required String eventType,
    required String? aggregateId,
    required Map<String, Object?> payload,
    required DateTime occurredAt,
  }) async {
    await into(domainEventRecords).insert(
      DomainEventRecordsCompanion.insert(
        id: id,
        userId: userId,
        domain: domain,
        eventType: eventType,
        aggregateId: Value(aggregateId),
        payloadJson: jsonEncode(payload),
        occurredAt: occurredAt.toUtc(),
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  /// Observa eventos persistidos no `domain_event_log` do usuario.
  Stream<List<DomainEventRecord>> watchDomainEvents(
    String userId, {
    int limit = 25,
  }) {
    return (select(domainEventRecords)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)])
          ..limit(limit))
        .watch();
  }

  /// Apaga integralmente todos os dados do usuario em transacao atomica (LGPD).
  Future<void> purgeAllUserData(String userId) {
    return transaction(() async {
      await (delete(voiceFoodAliases)..where((t) => t.userId.equals(userId)))
          .go();
      await (delete(weightEntries)..where((t) => t.userId.equals(userId)))
          .go();
      await (delete(bodyMeasurements)..where((t) => t.userId.equals(userId)))
          .go();
      await (delete(progressPhotos)..where((t) => t.userId.equals(userId)))
          .go();
      await (delete(xpLedger)..where((t) => t.userId.equals(userId))).go();
      await (delete(userRanks)..where((t) => t.userId.equals(userId))).go();
      await (delete(appMetadataEntries)
            ..where((t) => t.key.equals('photo_cloud_backup:$userId')))
          .go();
      await (delete(mealEntries)..where((t) => t.userId.equals(userId))).go();
      await (delete(mealSlots)..where((t) => t.userId.equals(userId))).go();
      await (delete(favoriteFoods)..where((t) => t.userId.equals(userId))).go();
      await (delete(favoriteMeals)..where((t) => t.userId.equals(userId))).go();
      await (delete(foodUsageStats)..where((t) => t.userId.equals(userId))).go();
      await (delete(foods)..where((t) => t.userId.equals(userId))).go();
      await (delete(nutritionTargetsHistory)
            ..where((t) => t.userId.equals(userId)))
          .go();
      await (delete(userProfiles)..where((t) => t.userId.equals(userId))).go();
      await (delete(diagnosticEntries)
            ..where((t) => t.userId.equals(userId)))
          .go();
      await (delete(privacyConsents)
            ..where((t) => t.userId.equals(userId)))
          .go();
      await (delete(domainEventRecords)
            ..where((t) => t.userId.equals(userId)))
          .go();
      await (delete(syncOutboxEntries)
            ..where((t) => t.userId.equals(userId)))
          .go();
      await (delete(localUsers)..where((t) => t.id.equals(userId))).go();
    });
  }
}

/// Provider global do banco SQLite offline-first.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
