import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';
import 'package:nutrihub/features/auth_privacy/presentation/screens/auth_screen.dart';
import 'package:nutrihub/features/auth_privacy/presentation/screens/consent_screen.dart';
import 'package:nutrihub/features/auth_privacy/presentation/screens/privacy_settings_screen.dart';
import 'package:nutrihub/features/foundation_home/presentation/screens/app_shell_screen.dart';
import 'package:nutrihub/features/foundation_home/presentation/screens/foundation_home_screen.dart';
import 'package:nutrihub/features/foundation_home/presentation/screens/ranks_showcase_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AsyncValue<AuthPrivacyState>>(
    authPrivacyControllerProvider,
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

      if (location == '/loading' ||
          location == '/auth' ||
          location == '/consent' ||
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
      GoRoute(
        path: '/auth',
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: '/consent',
        builder: (context, state) => const ConsentScreen(),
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
                path: '/ranks',
                builder: (context, state) => const RanksShowcaseScreen(),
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
