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

    final exportedAt = DateTime.now().toUtc();
    final totalRecords =
        1 +
        (profile == null ? 0 : 1) +
        targetsHistory.length +
        foodUsage.length +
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
    required List<PrivacyConsent> consents,
    required List<DiagnosticEntry> entries,
    required List<DomainEventRecord> events,
    required List<SyncOutboxEntry> outbox,
  }) {
    final payload = <String, Object?>{
      'schema_version': '1.2.0',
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

final lgpdDataExporterProvider = Provider<LgpdDataExporter>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final eventBus = ref.watch(domainEventBusProvider);
  return LgpdDataExporter(db: db, eventBus: eventBus);
});
