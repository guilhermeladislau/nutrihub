import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/features/food_catalog/domain/search_text.dart';

/// O que o usuario ja confirmou para um termo falado.
final class VoiceAlias {
  const VoiceAlias({
    required this.aliasKey,
    required this.foodId,
    required this.confirmCount,
    this.portionUnitKey,
  });

  final String aliasKey;
  final String foodId;
  final String? portionUnitKey;
  final int confirmCount;
}

/// Confirmacao a memorizar: termo falado -> alimento/medida escolhidos.
typedef VoiceAliasConfirmation = ({
  String foodQuery,
  String foodId,
  String? portionUnitKey,
});

/// Memoria pessoal do registro por voz (Prioridade 1 do resolvedor).
final class VoiceMemoryRepository {
  VoiceMemoryRepository({required this._db, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Chave estavel do termo: tokens significativos sem acento
  /// (`"O Frango"` -> `frango`).
  static String aliasKeyFor(String foodQuery) {
    return SearchText.tokens(foodQuery).join(' ');
  }

  Future<VoiceAlias?> find(String userId, String foodQuery) async {
    final key = aliasKeyFor(foodQuery);
    if (key.isEmpty) {
      return null;
    }
    final row =
        await (_db.select(_db.voiceFoodAliases)
              ..where((t) => t.userId.equals(userId) & t.aliasKey.equals(key)))
            .getSingleOrNull();
    if (row == null) {
      return null;
    }
    return VoiceAlias(
      aliasKey: row.aliasKey,
      foodId: row.foodId,
      portionUnitKey: row.portionUnitKey,
      confirmCount: row.confirmCount,
    );
  }

  /// Grava (ou reforca) as escolhas confirmadas e enfileira a sincronizacao.
  Future<void> remember(
    String userId,
    List<VoiceAliasConfirmation> confirmations,
  ) async {
    if (confirmations.isEmpty) {
      return;
    }
    final now = _clock().toUtc();
    await _db.transaction(() async {
      for (final c in confirmations) {
        final key = aliasKeyFor(c.foodQuery);
        if (key.isEmpty) {
          continue;
        }
        final existing =
            await (_db.select(_db.voiceFoodAliases)..where(
                  (t) => t.userId.equals(userId) & t.aliasKey.equals(key),
                ))
                .getSingleOrNull();
        final id = existing?.id ?? _db.idGenerator.newUuidV7(timestamp: now);
        // Trocar de alimento reinicia a confianca; repetir reforca.
        final count = existing == null
            ? 1
            : existing.foodId == c.foodId
            ? existing.confirmCount + 1
            : 1;
        final createdAt = existing?.createdAt ?? now;
        await _db
            .into(_db.voiceFoodAliases)
            .insertOnConflictUpdate(
              VoiceFoodAliasesCompanion.insert(
                id: id,
                userId: userId,
                aliasKey: key,
                foodId: c.foodId,
                portionUnitKey: Value(c.portionUnitKey),
                confirmCount: Value(count),
                createdAt: createdAt,
                updatedAt: now,
              ),
            );
        await _db.enqueueOutbox(
          userId: userId,
          entityTable: 'voice_food_aliases',
          entityId: id,
          operation: 'upsert',
          payload: {
            'id': id,
            'user_id': userId,
            'alias_key': key,
            'food_id': c.foodId,
            'portion_unit_key': c.portionUnitKey,
            'confirm_count': count,
            'created_at': createdAt.toIso8601String(),
            'updated_at': now.toIso8601String(),
          },
          now: now,
        );
      }
    });
  }

  Future<List<VoiceFoodAliasRow>> listForUser(String userId) {
    return (_db.select(_db.voiceFoodAliases)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.asc(t.aliasKey)]))
        .get();
  }
}

final voiceMemoryRepositoryProvider = Provider<VoiceMemoryRepository>((ref) {
  return VoiceMemoryRepository(db: ref.watch(appDatabaseProvider));
});
