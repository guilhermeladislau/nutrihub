import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';
import 'package:nutrihub/features/auth_privacy/presentation/screens/auth_screen.dart';
import 'package:nutrihub/features/auth_privacy/presentation/screens/consent_screen.dart';
import 'package:nutrihub/features/auth_privacy/presentation/screens/privacy_settings_screen.dart';
import 'package:nutrihub/features/body_tracking/presentation/screens/body_screen.dart';
import 'package:nutrihub/features/custom_foods/presentation/screens/custom_food_form_screen.dart';
import 'package:nutrihub/features/custom_foods/presentation/screens/my_foods_screen.dart';
import 'package:nutrihub/features/food_catalog/presentation/screens/food_search_screen.dart';
import 'package:nutrihub/features/foundation_home/presentation/screens/app_shell_screen.dart';
import 'package:nutrihub/features/foundation_home/presentation/screens/foundation_home_screen.dart';
import 'package:nutrihub/features/foundation_home/presentation/screens/ranks_showcase_screen.dart';
import 'package:nutrihub/features/gamification/presentation/screens/progress_screen.dart';
import 'package:nutrihub/features/meal_diary/presentation/screens/add_food_screen.dart';
import 'package:nutrihub/features/meal_diary/presentation/screens/diary_screen.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';
import 'package:nutrihub/features/profile_goals/presentation/screens/goals_screen.dart';
import 'package:nutrihub/features/profile_goals/presentation/screens/onboarding_screen.dart';
import 'package:nutrihub/features/voice_logging/presentation/controllers/voice_log_controller.dart';
import 'package:nutrihub/features/voice_logging/presentation/screens/voice_confirm_screen.dart';
import 'package:nutrihub/shared/time/local_day.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  // So os campos que o redirect le: refresh do go_router perde o resultado
  // de rotas empilhadas (`await context.push`), entao mudancas que nao
  // alteram o destino (ex.: consentimento de IA) nao devem disparar.
  ref.listen(
    authPrivacyControllerProvider.select(
      (auth) => (
        auth.isLoading && !auth.hasValue,
        auth.value?.session?.userId,
        auth.value?.hasValidConsent ?? false,
      ),
    ),
    (_, _) => refreshNotifier.refresh(),
  );
  ref.listen(
    onboardingStatusProvider.select(
      (status) => (
        status.hasError,
        status.value?.userId,
        status.value?.isComplete,
      ),
    ),
    (_, _) => refreshNotifier.refresh(),
  );
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/loading',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authAsync = ref.read(authPrivacyControllerProvider);
      final location = state.matchedLocation;

      if (authAsync.isLoading && !authAsync.hasValue) {
        return location == '/loading' ? null : '/loading';
      }

      final authState = authAsync.value;
      if (authState == null || !authState.isAuthenticated) {
        return location == '/auth' ? null : '/auth';
      }

      if (!authState.hasValidConsent) {
        return location == '/consent' ? null : '/consent';
      }

      // Modulo 1: perfil fisiologico + metas sao obrigatorios antes da Home.
      final onboarding = ref.read(onboardingStatusProvider);
      final status = onboarding.value;
      if (status == null || status.userId != authState.session!.userId) {
        if (onboarding.hasError) {
          return location == '/onboarding' ? null : '/onboarding';
        }
        return location == '/loading' ? null : '/loading';
      }

      if (!status.isComplete) {
        return location == '/onboarding' ? null : '/onboarding';
      }

      if (location == '/loading' ||
          location == '/auth' ||
          location == '/consent' ||
          location == '/onboarding' ||
          location == '/') {
        return '/home';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/loading',
        builder: (context, state) => const _SessionRestoreScreen(),
      ),
      GoRoute(path: '/auth', builder: (context, state) => const AuthScreen()),
      GoRoute(
        path: '/consent',
        builder: (context, state) => const ConsentScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/foods',
        builder: (context, state) => const FoodSearchScreen(),
      ),
      GoRoute(
        path: '/my-foods',
        builder: (context, state) => const MyFoodsScreen(),
      ),
      GoRoute(
        path: '/custom-food',
        builder: (context, state) => CustomFoodFormScreen(
          args: state.extra is CustomFoodFormArgs
              ? state.extra! as CustomFoodFormArgs
              : const CustomFoodFormArgs(),
        ),
      ),
      GoRoute(
        path: '/voice-confirm',
        redirect: (context, state) =>
            state.extra is VoiceReview ? null : '/diary',
        builder: (context, state) =>
            VoiceConfirmScreen(review: state.extra! as VoiceReview),
      ),
      GoRoute(
        path: '/progress',
        builder: (context, state) => const ProgressScreen(),
      ),
      GoRoute(
        path: '/ranks',
        builder: (context, state) => const RanksShowcaseScreen(),
      ),
      GoRoute(
        path: '/log-food',
        builder: (context, state) {
          final params = state.uri.queryParameters;
          final date = params['date'];
          return AddFoodScreen(
            dayKey:
                date != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)
                ? date
                : LocalDay.key(DateTime.now()),
            slotId: params['slot'],
          );
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShellScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const FoundationHomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/diary',
                builder: (context, state) => const DiaryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/goals',
                builder: (context, state) => const GoalsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/body',
                builder: (context, state) => const BodyScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/privacy',
                builder: (context, state) => const PrivacySettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class _SessionRestoreScreen extends StatelessWidget {
  const _SessionRestoreScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text('Carregando sessão local...'),
          ],
        ),
      ),
    );
  }
}
