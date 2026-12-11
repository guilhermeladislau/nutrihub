import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/core/sync/sync_engine.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';
import 'package:nutrihub/features/profile_goals/data/profile_goals_repository.dart';
import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';
import 'package:nutrihub/features/profile_goals/domain/profile_validation.dart';
import 'package:nutrihub/features/profile_goals/domain/user_biometrics.dart';

/// Id do usuario da sessao ativa (ou `null` quando deslogado).
final sessionUserIdProvider = Provider<String?>((ref) {
  return ref.watch(
    authPrivacyControllerProvider.select((v) => v.value?.session?.userId),
  );
});

/// Situacao do onboarding de perfil/metas para o usuario da sessao.
final class OnboardingStatus {
  const OnboardingStatus({required this.userId, required this.isComplete});

  final String userId;
  final bool isComplete;
}

/// Observa se o usuario da sessao ja concluiu o onboarding (Modulo 1).
final onboardingStatusProvider = StreamProvider<OnboardingStatus?>((ref) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(null);
  }
  final repo = ref.watch(profileGoalsRepositoryProvider);
  return repo
      .watchOnboardingComplete(userId)
      .map(
        (complete) => OnboardingStatus(userId: userId, isComplete: complete),
      );
});

final currentProfileProvider = StreamProvider<BiometricProfile?>((ref) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(null);
  }
  return ref.watch(profileGoalsRepositoryProvider).watchProfile(userId);
});

final activeTargetsProvider = StreamProvider<NutritionTargetsRecord?>((ref) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(null);
  }
  return ref.watch(profileGoalsRepositoryProvider).watchActiveTargets(userId);
});

final targetsHistoryProvider = StreamProvider<List<NutritionTargetsRecord>>((
  ref,
) {
  final userId = ref.watch(sessionUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(profileGoalsRepositoryProvider).watchTargetsHistory(userId);
});

/// Ponte para o modulo de treino (Liftoff): contexto corporal atual.
final userBiometricsProvider = Provider<UserBiometrics?>((ref) {
  final profile = ref.watch(currentProfileProvider).value;
  final userId = ref.watch(sessionUserIdProvider);
  if (profile == null || profile.userId != userId) {
    return null;
  }
  return UserBiometrics.fromProfile(profile, on: DateTime.now());
});

/// Estado de salvamento do perfil/metas.
final class ProfileGoalsSaveState {
  const ProfileGoalsSaveState({this.isSaving = false, this.errorMessage});

  final bool isSaving;
  final String? errorMessage;
}

/// Controlador de escrita do perfil fisiologico e das metas.
class ProfileGoalsController extends Notifier<ProfileGoalsSaveState> {
  bool _disposed = false;

  @override
  ProfileGoalsSaveState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
    });
    return const ProfileGoalsSaveState();
  }

  Future<bool> save({
    required ProfileDraft draft,
    required MacroTargets targets,
    required TargetsSource source,
  }) async {
    final userId = ref.read(sessionUserIdProvider);
    if (userId == null || state.isSaving) {
      return false;
    }

    state = const ProfileGoalsSaveState(isSaving: true);
    try {
      await ref
          .read(profileGoalsRepositoryProvider)
          .saveProfileAndTargets(
            userId: userId,
            draft: draft,
            targets: targets,
            source: source,
          );
    } on AppException catch (error) {
      if (!_disposed) {
        state = ProfileGoalsSaveState(errorMessage: error.message);
      }
      return false;
    }

    final isOnline = ref.read(connectivityControllerProvider).isOnline;
    final gatewayConfigured = ref
        .read(syncRemoteGatewayProvider)
        .isRemoteConfigured;
    if (isOnline && gatewayConfigured) {
      unawaited(
        ref
            .read(syncEngineProvider.notifier)
            .flushPendingOutbox(userId: userId),
      );
    }

    if (!_disposed) {
      state = const ProfileGoalsSaveState();
    }
    return true;
  }

  void clearError() {
    if (!_disposed && state.errorMessage != null) {
      state = const ProfileGoalsSaveState();
    }
  }
}

final profileGoalsControllerProvider =
    NotifierProvider<ProfileGoalsController, ProfileGoalsSaveState>(
      ProfileGoalsController.new,
    );
