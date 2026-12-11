import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/features/auth_privacy/data/export_file_writer.dart';

/// Formatos suportados para portabilidade de dados (LGPD).
enum ExportFormat {
  json('json', 'JSON'),
  csv('csv', 'CSV');

  const ExportFormat(this.extension, this.label);

  final String extension;
  final String label;
}

/// Resultado gerado pela exportacao LGPD em disco.
final class ExportedUserData {
  const ExportedUserData({
    required this.format,
    required this.filePath,
    required this.content,
    required this.recordCount,
    required this.exportedAt,
  });

  final ExportFormat format;
  final String filePath;
  final String content;
  final int recordCount;
  final DateTime exportedAt;
}

/// Exportador local de todos os dados de saude e auditoria do usuario (LGPD).
final class LgpdDataExporter {
  LgpdDataExporter({
    required this._db,
    required this._eventBus,
    this._directoryResolver,
  });

  final AppDatabase _db;
  final DomainEventBus _eventBus;
  final Future<Object> Function()? _directoryResolver;

  /// Gera e salva um arquivo `.json` ou `.csv` com todos os registros do usuario.
  Future<ExportedUserData> exportAllUserData({
    required String userId,
    required ExportFormat format,
  }) async {
    final user = await (_db.select(_db.localUsers)
          ..where((t) => t.id.equals(userId))
          ..limit(1))
        .getSingleOrNull();
    if (user == null) {
      throw const AppException(
        'Usuário não encontrado para exportação.',
        code: 'user_not_found',
      );
    }

    final consents = await (_db.select(_db.privacyConsents)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.consentedAt)]))
        .get();
    final entries = await _db.listDiagnosticEntries(userId);
    final events = await (_db.select(_db.domainEventRecords)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .get();
    final outbox = await (_db.select(_db.syncOutboxEntries)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
    final profile = await (_db.select(_db.userProfiles)
          ..where((t) => t.userId.equals(userId))
          ..limit(1))
        .getSingleOrNull();
    final targetsHistory = await (_db.select(_db.nutritionTargetsHistory)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.validFrom)]))
        .get();
    final foodUsage = await (_db.select(_db.foodUsageStats)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.usageCount)]))
        .get();
    final mealSlots = await (_db.select(_db.mealSlots)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final mealEntries = await (_db.select(_db.mealEntries)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.localDate),
            (t) => OrderingTerm.asc(t.loggedAt),
          ]))
        .get();
    final favoriteFoods = await (_db.select(_db.favoriteFoods)
          ..where((t) => t.userId.equals(userId)))
        .get();
    final favoriteMeals = await (_db.select(_db.favoriteMeals)
          ..where((t) => t.userId.equals(userId)))
        .get();
    final voiceAliases = await (_db.select(_db.voiceFoodAliases)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.asc(t.aliasKey)]))
        .get();
    final weights = await (_db.select(_db.weightEntries)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.asc(t.localDate)]))
        .get();
    final measurements = await (_db.select(_db.bodyMeasurements)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.asc(t.localDate)]))
        .get();
    final photos = await (_db.select(_db.progressPhotos)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.asc(t.localDate)]))
        .get();
    final xpLedger = await (_db.select(_db.xpLedger)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    final ranks = await (_db.select(
      _db.userRanks,
    )..where((t) => t.userId.equals(userId))).get();
    final customFoods =
        await (_db.select(_db.foods)
              ..where((t) => t.userId.equals(userId))
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
    final customPortions = customFoods.isEmpty
        ? const <FoodPortionRow>[]
        : await (_db.select(_db.foodPortions)..where(
                (t) => t.foodId.isIn(customFoods.map((f) => f.id).toList()),
              ))
              .get();
    final diary = _DiaryExport(
      slots: mealSlots,
      entries: mealEntries,
      favoriteFoods: favoriteFoods,
      favoriteMeals: favoriteMeals,
      voiceAliases: voiceAliases,
      weights: weights,
      measurements: measurements,
      photos: photos,
      xpLedger: xpLedger,
      ranks: ranks,
      customFoods: customFoods,
      customPortions: customPortions,
    );

    final exportedAt = DateTime.now().toUtc();
    final totalRecords =
        1 +
        (profile == null ? 0 : 1) +
        targetsHistory.length +
        foodUsage.length +
        diary.recordCount +
        consents.length +
        entries.length +
        events.length +
        outbox.length;

    final content = switch (format) {
      ExportFormat.json => _buildJson(
        exportedAt: exportedAt,
        user: user,
        profile: profile,
        targetsHistory: targetsHistory,
        foodUsage: foodUsage,
        diary: diary,
        consents: consents,
        entries: entries,
        events: events,
        outbox: outbox,
      ),
      ExportFormat.csv => _buildCsv(
        user: user,
        profile: profile,
        targetsHistory: targetsHistory,
        foodUsage: foodUsage,
        diary: diary,
        consents: consents,
        entries: entries,
        events: events,
        outbox: outbox,
      ),
    };

    final safeStamp = exportedAt
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-');
    final fileName = 'nutrihub_export_$safeStamp.${format.extension}';
    final filePath = await writeExportFile(
      fileName: fileName,
      content: content,
      directoryResolver: _directoryResolver,
    );

    await _eventBus.publish(
      UserDataExportedEvent(
        id: _db.idGenerator.newUuidV7(timestamp: exportedAt),
        userId: userId,
        occurredAt: exportedAt,
        format: format.extension,
        recordCount: totalRecords,
      ),
    );

    return ExportedUserData(
      format: format,
      filePath: filePath,
      content: content,
      recordCount: totalRecords,
      exportedAt: exportedAt,
    );
  }

  String _buildJson({
    required DateTime exportedAt,
    required LocalUser user,
    required UserProfileRow? profile,
    required List<NutritionTargetsRow> targetsHistory,
    required List<FoodUsageRow> foodUsage,
    required _DiaryExport diary,
    required List<PrivacyConsent> consents,
    required List<DiagnosticEntry> entries,
    required List<DomainEventRecord> events,
    required List<SyncOutboxEntry> outbox,
  }) {
    final payload = <String, Object?>{
      'schema_version': '1.7.0',
      'exported_at': exportedAt.toIso8601String(),
      'user': {
        'id': user.id,
        'email': user.email,
        'display_name': user.displayName,
        'auth_provider': user.authProvider,
        'created_at': user.createdAt.toIso8601String(),
      },
      'user_profile': profile == null ? null : _profileJson(profile),
      'nutrition_targets_history': [
        for (final row in targetsHistory) _targetsJson(row),
      ],
      'meal_slots': [for (final row in diary.slots) _slotJson(row)],
      'meal_entries': [for (final row in diary.entries) _mealEntryJson(row)],
      'favorite_foods': [
        for (final row in diary.favoriteFoods)
          {
            'id': row.id,
            'food_id': row.foodId,
            'item': _tryDecodeJson(row.itemJson),
            'created_at': row.createdAt.toIso8601String(),
          },
      ],
      'favorite_meals': [
        for (final row in diary.favoriteMeals)
          {
            'id': row.id,
            'name': row.name,
            'items': _tryDecodeJson(row.itemsJson),
            'default_slot_key': row.defaultSlotKey,
            'created_at': row.createdAt.toIso8601String(),
            'updated_at': row.updatedAt.toIso8601String(),
          },
      ],
      'weight_entries': [
        for (final row in diary.weights)
          {
            'id': row.id,
            'local_date': row.localDate,
            'weight_kg': row.weightKg,
            'body_fat_percent': row.bodyFatPercent,
            'note': row.note,
          },
      ],
      'body_measurements': [
        for (final row in diary.measurements)
          {
            'id': row.id,
            'local_date': row.localDate,
            'site': row.site,
            'value_cm': row.valueCm,
          },
      ],
      // Portabilidade (LGPD art. 18, V): a propria imagem vai junto.
      'progress_photos': [
        for (final row in diary.photos)
          {
            'id': row.id,
            'local_date': row.localDate,
            'pose': row.pose,
            'mime_type': row.mimeType,
            'cloud_backup_path': row.remotePath,
            'image_base64': row.imageBytes == null
                ? null
                : base64Encode(row.imageBytes!),
          },
      ],
      'xp_ledger': [
        for (final row in diary.xpLedger)
          {
            'id': row.id,
            'source_domain': row.sourceDomain,
            'event_type': row.eventType,
            'xp_amount': row.xpAmount,
            'reference_id': row.referenceId,
            'local_date': row.localDate,
            'created_at': row.createdAt.toUtc().toIso8601String(),
          },
      ],
      'user_ranks': [
        for (final row in diary.ranks)
          {
            'id': row.id,
            'rank_key': row.rankKey,
            'score': row.score,
            'best_score': row.bestScore,
            'updated_at': row.updatedAt.toUtc().toIso8601String(),
          },
      ],
      'custom_foods': [
        for (final row in diary.customFoods)
          {
            'id': row.id,
            'name': row.displayName,
            'brand': row.brand,
            'barcode': row.barcode,
            'is_liquid': row.isLiquid,
            'kcal_100g': row.kcal,
            'protein_g_100g': row.proteinG,
            'carbs_g_100g': row.carbsG,
            'fat_g_100g': row.fatG,
            'fiber_g_100g': row.fiberG,
            'sodium_mg_100g': row.sodiumMg,
            'micronutrients': jsonDecode(row.micronutrientsJson),
            'portions': [
              for (final p in diary.customPortions)
                if (p.foodId == row.id)
                  {'unit_key': p.unitKey, 'label': p.label, 'grams': p.grams},
            ],
            'created_at': row.createdAt.toUtc().toIso8601String(),
            'updated_at': row.updatedAt.toUtc().toIso8601String(),
          },
      ],
      'voice_food_aliases': [
        for (final row in diary.voiceAliases)
          {
            'id': row.id,
            'alias_key': row.aliasKey,
            'food_id': row.foodId,
            'portion_unit_key': row.portionUnitKey,
            'confirm_count': row.confirmCount,
            'updated_at': row.updatedAt.toIso8601String(),
          },
      ],
      'food_usage': [
        for (final row in foodUsage)
          {
            'food_id': row.foodId,
            'usage_count': row.usageCount,
            'last_used_at': row.lastUsedAt.toIso8601String(),
          },
      ],
      'privacy_consents': [
        for (final consent in consents)
          {
            'id': consent.id,
            'policy_version': consent.policyVersion,
            'health_data_consent': consent.healthDataConsent,
            'clinical_disclaimer_ack': consent.clinicalDisclaimerAck,
            'ai_ephemeral_processing_consent':
                consent.aiEphemeralProcessingConsent,
            'consented_at': consent.consentedAt.toIso8601String(),
            'revoked_at': consent.revokedAt?.toIso8601String(),
          },
      ],
      'diagnostic_entries': [
        for (final entry in entries)
          {
            'id': entry.id,
            'title': entry.title,
            'notes': entry.notes,
            'created_at': entry.createdAt.toIso8601String(),
            'updated_at': entry.updatedAt.toIso8601String(),
          },
      ],
      'domain_events': [
        for (final event in events)
          {
            'id': event.id,
            'domain': event.domain,
            'event_type': event.eventType,
            'aggregate_id': event.aggregateId,
            'payload': _tryDecodeJson(event.payloadJson),
            'occurred_at': event.occurredAt.toIso8601String(),
          },
      ],
      'sync_outbox': [
        for (final item in outbox)
          {
            'id': item.id,
            'entity_table': item.entityTable,
            'entity_id': item.entityId,
            'operation': item.operation,
            'status': item.status,
            'retry_count': item.retryCount,
            'created_at': item.createdAt.toIso8601String(),
            'synced_at': item.syncedAt?.toIso8601String(),
          },
      ],
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  String _buildCsv({
    required LocalUser user,
    required UserProfileRow? profile,
    required List<NutritionTargetsRow> targetsHistory,
    required List<FoodUsageRow> foodUsage,
    required _DiaryExport diary,
    required List<PrivacyConsent> consents,
    required List<DiagnosticEntry> entries,
    required List<DomainEventRecord> events,
    required List<SyncOutboxEntry> outbox,
  }) {
    final buffer = StringBuffer()
      ..writeln('section,record_id,created_at,summary,details_json');

    buffer.writeln(
      _csvRow([
        'user',
        user.id,
        user.createdAt.toIso8601String(),
        '${user.displayName} (${user.email})',
        jsonEncode({'auth_provider': user.authProvider}),
      ]),
    );

    if (profile != null) {
      buffer.writeln(
        _csvRow([
          'user_profile',
          profile.id,
          profile.updatedAt.toIso8601String(),
          'Perfil fisiologico (${profile.goal})',
          jsonEncode(_profileJson(profile)),
        ]),
      );
    }

    for (final row in targetsHistory) {
      buffer.writeln(
        _csvRow([
          'nutrition_targets',
          row.id,
          row.validFrom.toIso8601String(),
          '${row.kcal} kcal (${row.source})',
          jsonEncode(_targetsJson(row)),
        ]),
      );
    }

    for (final row in diary.slots) {
      buffer.writeln(
        _csvRow([
          'meal_slot',
          row.id,
          row.createdAt.toIso8601String(),
          row.name,
          jsonEncode(_slotJson(row)),
        ]),
      );
    }

    for (final row in diary.entries) {
      buffer.writeln(
        _csvRow([
          'meal_entry',
          row.id,
          row.loggedAt.toIso8601String(),
          '${row.localDate} ${row.foodName} (${row.kcal.round()} kcal)',
          jsonEncode(_mealEntryJson(row)),
        ]),
      );
    }

    for (final row in diary.favoriteFoods) {
      buffer.writeln(
        _csvRow([
          'favorite_food',
          row.id,
          row.createdAt.toIso8601String(),
          row.foodId,
          row.itemJson,
        ]),
      );
    }

    for (final row in diary.favoriteMeals) {
      buffer.writeln(
        _csvRow([
          'favorite_meal',
          row.id,
          row.createdAt.toIso8601String(),
          row.name,
          row.itemsJson,
        ]),
      );
    }

    for (final row in diary.weights) {
      buffer.writeln(
        _csvRow([
          'weight_entry',
          row.id,
          row.localDate,
          '${row.weightKg} kg',
          jsonEncode({'body_fat_percent': row.bodyFatPercent, 'note': row.note}),
        ]),
      );
    }

    for (final row in diary.measurements) {
      buffer.writeln(
        _csvRow([
          'body_measurement',
          row.id,
          row.localDate,
          row.site,
          '${row.valueCm} cm',
        ]),
      );
    }

    // CSV leva so os metadados; a imagem vai na exportacao JSON.
    for (final row in diary.photos) {
      buffer.writeln(
        _csvRow([
          'progress_photo',
          row.id,
          row.localDate,
          row.pose,
          jsonEncode({'cloud_backup_path': row.remotePath}),
        ]),
      );
    }

    for (final row in diary.xpLedger) {
      buffer.writeln(
        _csvRow([
          'xp',
          row.id,
          row.localDate,
          '${row.eventType} ${row.referenceId}',
          '${row.xpAmount} XP',
        ]),
      );
    }

    for (final row in diary.ranks) {
      buffer.writeln(
        _csvRow([
          'rank',
          row.id,
          row.updatedAt.toUtc().toIso8601String(),
          row.rankKey,
          jsonEncode({'score': row.score, 'best_score': row.bestScore}),
        ]),
      );
    }

    for (final row in diary.customFoods) {
      buffer.writeln(
        _csvRow([
          'custom_food',
          row.id,
          row.updatedAt.toUtc().toIso8601String(),
          row.displayName,
          jsonEncode({
            'brand': row.brand,
            'kcal_100g': row.kcal,
            'protein_g_100g': row.proteinG,
            'carbs_g_100g': row.carbsG,
            'fat_g_100g': row.fatG,
            'fiber_g_100g': row.fiberG,
          }),
        ]),
      );
    }

    for (final row in diary.voiceAliases) {
      buffer.writeln(
        _csvRow([
          'voice_food_alias',
          row.id,
          row.updatedAt.toIso8601String(),
          row.aliasKey,
          jsonEncode({
            'food_id': row.foodId,
            'portion_unit_key': row.portionUnitKey,
            'confirm_count': row.confirmCount,
          }),
        ]),
      );
    }

    for (final row in foodUsage) {
      buffer.writeln(
        _csvRow([
          'food_usage',
          row.foodId,
          row.lastUsedAt.toIso8601String(),
          '${row.usageCount} registros',
          jsonEncode({'usage_count': row.usageCount}),
        ]),
      );
    }

    for (final consent in consents) {
      buffer.writeln(
        _csvRow([
          'privacy_consent',
          consent.id,
          consent.consentedAt.toIso8601String(),
          'Politica ${consent.policyVersion}',
          jsonEncode({
            'health_data_consent': consent.healthDataConsent,
            'clinical_disclaimer_ack': consent.clinicalDisclaimerAck,
            'ai_ephemeral_processing_consent':
                consent.aiEphemeralProcessingConsent,
          }),
        ]),
      );
    }

    for (final entry in entries) {
      buffer.writeln(
        _csvRow([
          'diagnostic_entry',
          entry.id,
          entry.createdAt.toIso8601String(),
          entry.title,
          jsonEncode({'notes': entry.notes}),
        ]),
      );
    }

    for (final event in events) {
      buffer.writeln(
        _csvRow([
          'domain_event',
          event.id,
          event.occurredAt.toIso8601String(),
          '${event.domain}:${event.eventType}',
          event.payloadJson,
        ]),
      );
    }

    for (final item in outbox) {
      buffer.writeln(
        _csvRow([
          'sync_outbox',
          item.id,
          item.createdAt.toIso8601String(),
          '${item.entityTable}:${item.operation}:${item.status}',
          item.payloadJson,
        ]),
      );
    }

    return buffer.toString();
  }

  static Map<String, Object?> _profileJson(UserProfileRow profile) {
    return {
      'id': profile.id,
      'birth_date': profile.birthDate,
      'sex': profile.sex,
      'height_cm': profile.heightCm,
      'weight_kg': profile.weightKg,
      'body_fat_percent': profile.bodyFatPercent,
      'activity_level': profile.activityLevel,
      'goal': profile.goal,
      'created_at': profile.createdAt.toIso8601String(),
      'updated_at': profile.updatedAt.toIso8601String(),
    };
  }

  static Map<String, Object?> _slotJson(MealSlotRow row) {
    return {
      'id': row.id,
      'slot_key': row.slotKey,
      'name': row.name,
      'sort_order': row.sortOrder,
      'is_enabled': row.isEnabled,
      'default_time': row.defaultTime,
    };
  }

  static Map<String, Object?> _mealEntryJson(MealEntryRow row) {
    return {
      'id': row.id,
      'local_date': row.localDate,
      'slot_id': row.slotId,
      'food_id': row.foodId,
      'food_name': row.foodName,
      'food_source': row.foodSource,
      'portion_label': row.portionLabel,
      'portion_grams': row.portionGrams,
      'quantity': row.quantity,
      'grams': row.grams,
      'kcal': row.kcal,
      'protein_g': row.proteinG,
      'carbs_g': row.carbsG,
      'fat_g': row.fatG,
      'fiber_g': row.fiberG,
      'sodium_mg': row.sodiumMg,
      'entry_source': row.entrySource,
      'is_estimated': row.isEstimated,
      'logged_at': row.loggedAt.toIso8601String(),
    };
  }

  static Map<String, Object?> _targetsJson(NutritionTargetsRow row) {
    return {
      'id': row.id,
      'valid_from': row.validFrom.toIso8601String(),
      'kcal': row.kcal,
      'protein_g': row.proteinG,
      'carbs_g': row.carbsG,
      'fat_g': row.fatG,
      'fiber_g': row.fiberG,
      'water_ml': row.waterMl,
      'source': row.source,
      'bmr_formula': row.bmrFormula,
      'bmr_kcal': row.bmrKcal,
      'tdee_kcal': row.tdeeKcal,
      'goal': row.goal,
      'created_at': row.createdAt.toIso8601String(),
    };
  }

  static Object _tryDecodeJson(String raw) {
    try {
      return jsonDecode(raw) as Object;
    } catch (_) {
      return raw;
    }
  }

  static String _csvRow(List<String> fields) {
    return fields.map(_escapeCsvField).join(',');
  }

  static String _escapeCsvField(String value) {
    final escaped = value.replaceAll('"', '""');
    final needsQuotes =
        escaped.contains(',') ||
        escaped.contains('"') ||
        escaped.contains('\n') ||
        escaped.contains('\r');
    return needsQuotes ? '"$escaped"' : escaped;
  }
}

/// Dados do diario alimentar (Modulo 3), da memoria de voz (Modulo 4) e do
/// acompanhamento corporal (Modulo 5) incluidos na exportacao.
final class _DiaryExport {
  const _DiaryExport({
    required this.slots,
    required this.entries,
    required this.favoriteFoods,
    required this.favoriteMeals,
    required this.voiceAliases,
    required this.weights,
    required this.measurements,
    required this.photos,
    required this.xpLedger,
    required this.ranks,
    required this.customFoods,
    required this.customPortions,
  });

  final List<MealSlotRow> slots;
  final List<MealEntryRow> entries;
  final List<FavoriteFoodRow> favoriteFoods;
  final List<FavoriteMealRow> favoriteMeals;
  final List<VoiceFoodAliasRow> voiceAliases;
  final List<WeightEntryRow> weights;
  final List<BodyMeasurementRow> measurements;
  final List<ProgressPhotoRow> photos;
  final List<XpLedgerRow> xpLedger;
  final List<UserRankRow> ranks;
  final List<FoodRow> customFoods;
  final List<FoodPortionRow> customPortions;

  int get recordCount =>
      slots.length +
      entries.length +
      favoriteFoods.length +
      favoriteMeals.length +
      voiceAliases.length +
      weights.length +
      measurements.length +
      photos.length +
      xpLedger.length +
      ranks.length +
      customFoods.length;
}

final lgpdDataExporterProvider = Provider<LgpdDataExporter>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final eventBus = ref.watch(domainEventBusProvider);
  return LgpdDataExporter(db: db, eventBus: eventBus);
});
