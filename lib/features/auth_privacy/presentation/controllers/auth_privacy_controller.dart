import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/features/auth_privacy/data/auth_privacy_repository.dart';
import 'package:nutrihub/features/auth_privacy/data/lgpd_data_exporter.dart';
import 'package:nutrihub/features/auth_privacy/domain/auth_session.dart';
import 'package:nutrihub/features/auth_privacy/domain/privacy_consent.dart';

/// Estado completo de sessao local + consentimento LGPD do usuario.
final class AuthPrivacyState {
  const AuthPrivacyState({
    this.session,
    this.consent,
    this.isBusy = false,
    this.errorMessage,
    this.lastExport,
  });

  final AuthSession? session;
  final PrivacyConsentModel? consent;
  final bool isBusy;
  final String? errorMessage;
  final ExportedUserData? lastExport;

  bool get isAuthenticated => session != null;

  bool get hasValidConsent => consent?.isValid ?? false;

  AuthPrivacyState copyWith({
    AuthSession? session,
    bool clearSession = false,
    PrivacyConsentModel? consent,
    bool clearConsent = false,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
    ExportedUserData? lastExport,
    bool clearLastExport = false,
  }) {
    return AuthPrivacyState(
      session: clearSession ? null : (session ?? this.session),
      consent: clearConsent ? null : (consent ?? this.consent),
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastExport: clearLastExport ? null : (lastExport ?? this.lastExport),
    );
  }
}

/// Controlador principal de autenticacao offline, consentimento LGPD e exclusao.
class AuthPrivacyController extends AsyncNotifier<AuthPrivacyState> {
  bool _disposed = false;

  @override
  FutureOr<AuthPrivacyState> build() async {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
    });

    final repo = ref.read(authPrivacyRepositoryProvider);
    final session = await repo.restoreActiveSession();
    if (session == null) {
      return const AuthPrivacyState();
    }

    final consent = await repo.getLatestValidConsent(session.userId);
    return AuthPrivacyState(session: session, consent: consent);
  }

  AuthPrivacyState get _current => state.value ?? const AuthPrivacyState();

  Future<bool> signInOrRegisterOffline({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final repo = ref.read(authPrivacyRepositoryProvider);
    state = AsyncData(_current.copyWith(isBusy: true, clearError: true));

    try {
      final session = await repo.signInOrRegisterOffline(
        email: email,
        password: password,
        displayName: displayName,
      );
      final consent = await repo.getLatestValidConsent(session.userId);
      if (!_disposed) {
        state = AsyncData(
          AuthPrivacyState(session: session, consent: consent),
        );
      }
      return true;
    } on AppException catch (error) {
      if (!_disposed) {
        state = AsyncData(
          _current.copyWith(isBusy: false, errorMessage: error.message),
        );
      }
      return false;
    } catch (error) {
      if (!_disposed) {
        state = AsyncData(
          _current.copyWith(
            isBusy: false,
            errorMessage: 'Não foi possível entrar: $error',
          ),
        );
      }
      return false;
    }
  }

  Future<bool> grantConsent({
    required bool healthDataConsent,
    required bool clinicalDisclaimerAck,
    bool aiEphemeralProcessingConsent = false,
  }) async {
    final session = _current.session;
    if (session == null) {
      return false;
    }

    final repo = ref.read(authPrivacyRepositoryProvider);
    state = AsyncData(_current.copyWith(isBusy: true, clearError: true));

    try {
      final consent = await repo.grantConsent(
        userId: session.userId,
        healthDataConsent: healthDataConsent,
        clinicalDisclaimerAck: clinicalDisclaimerAck,
        aiEphemeralProcessingConsent: aiEphemeralProcessingConsent,
      );
      if (!_disposed) {
        state = AsyncData(
          _current.copyWith(consent: consent, isBusy: false, clearError: true),
        );
      }
      return true;
    } on AppException catch (error) {
      if (!_disposed) {
        state = AsyncData(
          _current.copyWith(isBusy: false, errorMessage: error.message),
        );
      }
      return false;
    }
  }

  Future<ExportedUserData?> exportUserData(ExportFormat format) async {
    final session = _current.session;
    if (session == null) {
      return null;
    }

    final exporter = ref.read(lgpdDataExporterProvider);
    state = AsyncData(_current.copyWith(isBusy: true, clearError: true));

    try {
      final exported = await exporter.exportAllUserData(
        userId: session.userId,
        format: format,
      );
      if (!_disposed) {
        state = AsyncData(
          _current.copyWith(isBusy: false, lastExport: exported),
        );
      }
      return exported;
    } catch (error) {
      if (!_disposed) {
        state = AsyncData(
          _current.copyWith(
            isBusy: false,
            errorMessage: 'Falha ao exportar dados: $error',
          ),
        );
      }
      return null;
    }
  }

  Future<void> signOut() async {
    final repo = ref.read(authPrivacyRepositoryProvider);
    state = AsyncData(_current.copyWith(isBusy: true, clearError: true));
    await repo.signOut();
    if (!_disposed) {
      state = const AsyncData(AuthPrivacyState());
    }
  }

  Future<void> deleteAccountAndAllData() async {
    final session = _current.session;
    if (session == null) {
      return;
    }
    final repo = ref.read(authPrivacyRepositoryProvider);
    state = AsyncData(_current.copyWith(isBusy: true, clearError: true));
    await repo.deleteAccountAndAllData(session.userId);
    if (!_disposed) {
      state = const AsyncData(AuthPrivacyState());
    }
  }

  void clearError() {
    if (!_disposed && _current.errorMessage != null) {
      state = AsyncData(_current.copyWith(clearError: true));
    }
  }
}

final authPrivacyControllerProvider =
    AsyncNotifierProvider<AuthPrivacyController, AuthPrivacyState>(
      AuthPrivacyController.new,
    );
