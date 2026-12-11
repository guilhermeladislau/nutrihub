import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/app.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/shared/widgets/split_flap_metric_board.dart';
import 'package:nutrihub/shared/widgets/sync_status_banner.dart';

import '../helpers/onboarding_helpers.dart';

void main() {
  testWidgets(
    'fluxo completo offline: Auth -> Consentimento LGPD -> Home + SplitFlap + FTS5',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      var dbClosed = false;

      addTearDown(() async {
        if (!dbClosed) {
          await db.close();
        }
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            connectivityControllerProvider.overrideWith(
              () => ConnectivityController(listenToPlatform: false),
            ),
          ],
          child: const NutriHubApp(),
        ),
      );

      await tester.pumpAndSettle();

      // Redireciona inicialmente para /auth.
      expect(find.byKey(const Key('auth_email_field')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('auth_name_field')),
        'Gui Tester',
      );
      await tester.enterText(
        find.byKey(const Key('auth_email_field')),
        'tester@nutrihub.dev',
      );
      await tester.enterText(
        find.byKey(const Key('auth_password_field')),
        'senha123',
      );

      await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
      await tester.tap(find.byKey(const Key('auth_submit_button')));
      await tester.pumpAndSettle();

      // Apos criar conta local, redireciona obrigatoriamente para /consent.
      expect(find.byKey(const Key('consent_accept_button')), findsOneWidget);
      final acceptButtonBefore = tester.widget<FilledButton>(
        find.byKey(const Key('consent_accept_button')),
      );
      expect(acceptButtonBefore.onPressed, isNull);

      await tester.ensureVisible(find.byKey(const Key('consent_health_checkbox')));
      await tester.tap(find.byKey(const Key('consent_health_checkbox')));
      await tester.ensureVisible(
        find.byKey(const Key('consent_clinical_checkbox')),
      );
      await tester.tap(find.byKey(const Key('consent_clinical_checkbox')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('consent_accept_button')));
      await tester.tap(find.byKey(const Key('consent_accept_button')));
      await tester.pumpAndSettle();

      // Modulo 1: perfil fisiologico + metas antes da Home.
      await completeOnboardingWithSuggestion(tester);

      // Chega na Home da Fundacao com SplitFlapMetricBoard zerado inicialmente.
      expect(find.text('Olá, Gui Tester'), findsOneWidget);
      expect(find.byType(SplitFlapMetricBoard), findsOneWidget);
      expect(find.byKey(const Key('insert_sample_button')), findsOneWidget);

      // Insere registro brasileiro offline e observa SplitFlap + Outbox + FTS5.
      await tester.ensureVisible(find.byKey(const Key('insert_sample_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('insert_sample_button')));
      await tester.pumpAndSettle();

      expect(find.text('420'), findsOneWidget);

      await tester.ensureVisible(find.byType(SyncStatusBanner));
      await tester.pumpAndSettle();
      // Consentimento + perfil + metas + registro de exemplo.
      expect(find.text('Pendentes na fila: 4'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('fts_search_field')));
      await tester.pumpAndSettle();
      expect(find.text('Pão de queijo e Açaí com banana'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('fts_search_field')),
        'pao queijo',
      );
      await tester.pumpAndSettle();

      expect(find.text('Pão de queijo e Açaí com banana'), findsOneWidget);

      dbClosed = true;
      await db.close();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'shell adaptativo alterna NavigationBar (390px) e NavigationRail (1024px) e alterna tema',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      var dbClosed = false;

      addTearDown(() async {
        if (!dbClosed) {
          await db.close();
        }
      });

      await tester.binding.setSurfaceSize(const Size(1024, 768));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            connectivityControllerProvider.overrideWith(
              () => ConnectivityController(listenToPlatform: false),
            ),
          ],
          child: const NutriHubApp(),
        ),
      );

      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('auth_quick_fill_button')));
      await tester.tap(find.byKey(const Key('auth_quick_fill_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
      await tester.tap(find.byKey(const Key('auth_submit_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('consent_health_checkbox')));
      await tester.tap(find.byKey(const Key('consent_health_checkbox')));
      await tester.ensureVisible(find.byKey(const Key('consent_clinical_checkbox')));
      await tester.tap(find.byKey(const Key('consent_clinical_checkbox')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('consent_accept_button')));
      await tester.tap(find.byKey(const Key('consent_accept_button')));
      await tester.pumpAndSettle();

      await completeOnboardingWithSuggestion(tester);

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      // Alterna do modo escuro padrao para claro no NavigationRail.
      await tester.tap(find.byKey(const Key('theme_toggle_button')));
      await tester.pumpAndSettle();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
      expect(Theme.of(tester.element(find.byType(Scaffold).last)).brightness, Brightness.light);

      // Reduz para largura compacta de telefone (390x844).
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(scaffold, isNotNull);

      dbClosed = true;
      await db.close();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );
}
