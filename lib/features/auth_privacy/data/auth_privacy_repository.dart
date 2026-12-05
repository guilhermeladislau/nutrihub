import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/events/app_domain_event.dart';
import 'package:nutrihub/core/events/domain_event_bus.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/features/auth_privacy/domain/auth_session.dart';
import 'package:nutrihub/features/auth_privacy/domain/privacy_consent.dart';

/// Repositorio offline-first de autenticacao, consentimento LGPD e exclusao.
final class AuthPrivacyRepository {
  AuthPrivacyRepository({
    required this._db,
    required this._eventBus,
    required this._remoteGateway,
    required this._isOnline,
  });

  static const String currentPolicyVersion = '1.0.0';

  final AppDatabase _db;
  final DomainEventBus _eventBus;
  final SyncRemoteGateway _remoteGateway;
  final bool Function() _isOnline;
  final Random _random = Random.secure();

  /// Restaura instantaneamente a sessao salva no SQLite (funciona em modo aviao).
  Future<AuthSession?> restoreActiveSession() async {
    final user = await (_db.select(_db.localUsers)
          ..where((t) => t.isActiveSession.equals(true))
          ..limit(1))
        .getSingleOrNull();
    if (user == null) {
      return null;
    }
    return _mapUserToSession(user);
  }

  /// Autentica ou cria uma conta local persistente no SQLite com UUIDv7.
  Future<AuthSession> signInOrRegisterOffline({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!_looksLikeEmail(normalizedEmail)) {
      throw const AppException(
        'Informe um e-mail válido.',
        code: 'invalid_email',
      );
    }
    if (password.length < 6) {
      throw const AppException(
        'A senha deve ter pelo menos 6 caracteres.',
        code: 'weak_password',
      );
    }

    final existing = await (_db.select(_db.localUsers)
          ..where((t) => t.email.equals(normalizedEmail))
          ..limit(1))
        .getSingleOrNull();

    final now = DateTime.now().toUtc();
    late final LocalUser activeUser;

    if (existing != null) {
      final salt = existing.passwordSalt;
      final storedHash = existing.passwordHash;
      if (salt == null ||
          storedHash == null ||
          _hashPassword(password, salt) != storedHash) {
        throw const AppException(
          'E-mail ou senha incorretos.',
          code: 'invalid_credentials',
        );
      }

      activeUser = await _db.transaction(() async {
        await _db.update(_db.localUsers).write(
          const LocalUsersCompanion(isActiveSession: Value(false)),
        );
        await (_db.update(_db.localUsers)
              ..where((t) => t.id.equals(existing.id)))
            .write(
              LocalUsersCompanion(
                isActiveSession: const Value(true),
                updatedAt: Value(now),
              ),
            );
        return existing.copyWith(isActiveSession: true, updatedAt: now);
      });
    } else {
      final cleanName = (displayName ?? '').trim();
      final fallbackName = normalizedEmail.split('@').first;
      final resolvedName = cleanName.isNotEmpty ? cleanName : fallbackName;
      final userId = _db.idGenerator.newUuidV7(timestamp: now);
      final salt = _generateSaltHex();
      final hash = _hashPassword(password, salt);

      activeUser = await _db.transaction(() async {
        await _db.update(_db.localUsers).write(
          const LocalUsersCompanion(isActiveSession: Value(false)),
        );
        await _db.into(_db.localUsers).insert(
          LocalUsersCompanion.insert(
            id: userId,
            email: normalizedEmail,
            displayName: resolvedName,
            passwordSalt: Value(salt),
            passwordHash: Value(hash),
            authProvider: const Value('local_offline'),
            isActiveSession: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );
        return LocalUser(
          id: userId,
          email: normalizedEmail,
          displayName: resolvedName,
          passwordSalt: salt,
          passwordHash: hash,
          authProvider: 'local_offline',
          isActiveSession: true,
          createdAt: now,
          updatedAt: now,
        );
      });
    }

    await _eventBus.publish(
      SessionAuthenticatedEvent(
        id: _db.idGenerator.newUuidV7(timestamp: now),
        userId: activeUser.id,
        occurredAt: now,
        email: activeUser.email,
        authProvider: activeUser.authProvider,
      ),
    );

    return _mapUserToSession(activeUser);
  }

  /// Encerra apenas a sessao ativa mantendo os dados locais intactos.
  Future<void> signOut() async {
    await _db.update(_db.localUsers).write(
      const LocalUsersCompanion(isActiveSession: Value(false)),
    );
  }

  /// Retorna o consentimento valido mais recente da versao atual da politica.
  Future<PrivacyConsentModel?> getLatestValidConsent(String userId) async {
    final row = await (_db.select(_db.privacyConsents)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.policyVersion.equals(currentPolicyVersion) &
                t.healthDataConsent.equals(true) &
                t.clinicalDisclaimerAck.equals(true) &
                t.revokedAt.isNull(),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.consentedAt)])
          ..limit(1))
        .getSingleOrNull();

    if (row == null) {
      return null;
    }

    return PrivacyConsentModel(
      id: row.id,
      userId: row.userId,
      policyVersion: row.policyVersion,
      healthDataConsent: row.healthDataConsent,
      clinicalDisclaimerAck: row.clinicalDisclaimerAck,
      aiEphemeralProcessingConsent: row.aiEphemeralProcessingConsent,
      consentedAt: row.consentedAt,
      revokedAt: row.revokedAt,
    );
  }

  /// Registra consentimento LGPD + ciencia do aviso clinico e enfileira sync.
  Future<PrivacyConsentModel> grantConsent({
    required String userId,
    required bool healthDataConsent,
    required bool clinicalDisclaimerAck,
    bool aiEphemeralProcessingConsent = false,
  }) async {
    if (!healthDataConsent || !clinicalDisclaimerAck) {
      throw const AppException(
        'É necessário aceitar o tratamento de dados de saúde e o aviso clínico para continuar.',
        code: 'consent_required',
      );
    }

    final now = DateTime.now().toUtc();
    final consentId = _db.idGenerator.newUuidV7(timestamp: now);

    await _db.transaction(() async {
      await _db.into(_db.privacyConsents).insert(
        PrivacyConsentsCompanion.insert(
          id: consentId,
          userId: userId,
          policyVersion: currentPolicyVersion,
          healthDataConsent: healthDataConsent,
          clinicalDisclaimerAck: clinicalDisclaimerAck,
          aiEphemeralProcessingConsent: Value(aiEphemeralProcessingConsent),
          consentedAt: now,
        ),
      );

      await _db.enqueueOutbox(
        userId: userId,
        entityTable: 'privacy_consents',
        entityId: consentId,
        operation: 'upsert',
        payload: {
          'id': consentId,
          'user_id': userId,
          'policy_version': currentPolicyVersion,
          'health_data_consent': healthDataConsent,
          'clinical_disclaimer_ack': clinicalDisclaimerAck,
          'ai_ephemeral_processing_consent': aiEphemeralProcessingConsent,
          'consented_at': now.toIso8601String(),
        },
        now: now,
      );
    });

    await _eventBus.publish(
      PrivacyConsentGrantedEvent(
        id: _db.idGenerator.newUuidV7(timestamp: now),
        userId: userId,
        occurredAt: now,
        consentId: consentId,
        policyVersion: currentPolicyVersion,
        aiEphemeralConsent: aiEphemeralProcessingConsent,
      ),
    );

    return PrivacyConsentModel(
      id: consentId,
      userId: userId,
      policyVersion: currentPolicyVersion,
      healthDataConsent: healthDataConsent,
      clinicalDisclaimerAck: clinicalDisclaimerAck,
      aiEphemeralProcessingConsent: aiEphemeralProcessingConsent,
      consentedAt: now,
    );
  }

  /// Exclui integralmente conta e dados do usuario (remoto se ativo + SQLite).
  Future<void> deleteAccountAndAllData(String userId) async {
    if (_remoteGateway.isRemoteConfigured && _isOnline()) {
      await _remoteGateway.deleteRemoteAccountData(userId);
    }

    await _db.purgeAllUserData(userId);

    final now = DateTime.now().toUtc();
    await _eventBus.publish(
      AccountDeletedEvent(
        id: _db.idGenerator.newUuidV7(timestamp: now),
        userId: userId,
        occurredAt: now,
      ),
    );
  }

  static AuthSession _mapUserToSession(LocalUser user) {
    return AuthSession(
      userId: user.id,
      email: user.email,
      displayName: user.displayName,
      authProvider: user.authProvider,
      createdAt: user.createdAt,
    );
  }

  String _generateSaltHex() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String _hashPassword(String password, String salt) {
    final digest = sha256.convert(utf8.encode('$salt:$password'));
    return digest.toString();
  }

  static bool _looksLikeEmail(String email) {
    final atIndex = email.indexOf('@');
    if (atIndex <= 0) {
      return false;
    }
    final domain = email.substring(atIndex + 1);
    return domain.contains('.') && !domain.startsWith('.') && !domain.endsWith('.');
  }
}

final authPrivacyRepositoryProvider = Provider<AuthPrivacyRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final eventBus = ref.watch(domainEventBusProvider);
  final gateway = ref.watch(syncRemoteGatewayProvider);
  return AuthPrivacyRepository(
    db: db,
    eventBus: eventBus,
    remoteGateway: gateway,
    isOnline: () => ref.read(connectivityControllerProvider).isOnline,
  );
});
