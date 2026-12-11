import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/app.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/network/connectivity_controller.dart';
import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_calculator.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';

import '../../helpers/onboarding_helpers.dart';

String _fieldText(WidgetTester tester, String key) {
  return tester.widget<TextField>(find.byKey(Key(key))).controller!.text;
}

void main() {
  testWidgets(
    'DoD Modulo 1: onboarding -> metas sugeridas -> macro manual recalcula kcal '
    '-> piso calorico bloqueia -> salva e chega na Home com a meta',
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

      // Auth + consentimento.
      await tester.enterText(find.byKey(const Key('auth_name_field')), 'Gui');
      await tester.enterText(
        find.byKey(const Key('auth_email_field')),
        'gui@nutrihub.dev',
      );
      await tester.enterText(
        find.byKey(const Key('auth_password_field')),
        'senha123',
      );
      await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
      await tester.tap(find.byKey(const Key('auth_submit_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('consent_health_checkbox')),
      );
      await tester.tap(find.byKey(const Key('consent_health_checkbox')));
      await tester.ensureVisible(
        find.byKey(const Key('consent_clinical_checkbox')),
      );
      await tester.tap(find.byKey(const Key('consent_clinical_checkbox')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('consent_accept_button')),
      );
      await tester.tap(find.byKey(const Key('consent_accept_button')));
      await tester.pumpAndSettle();

      // Sem perfil, o roteador exige o onboarding.
      expect(find.byKey(const Key('profile_birth_date_field')), findsOneWidget);
      final nextButton = tester.widget<FilledButton>(
        find.byKey(const Key('onboarding_next_button')),
      );
      expect(nextButton.onPressed, isNull);

      await fillOnboardingProfile(tester);

      // Metas sugeridas calculadas para o perfil informado.
      final now = DateTime.now();
      final metrics = BodyMetrics(
        sex: BiologicalSex.male,
        ageYears: ageInYears(birthDate: testBirthDate, on: now),
        heightCm: 180,
        weightKg: 80,
        activityLevel: ActivityLevel.moderate,
        goal: GoalType.maintain,
      );
      final suggested = NutritionCalculator.suggest(metrics).targets;
      expect(_fieldText(tester, 'targets_kcal_field'), '${suggested.kcal}');
      expect(
        _fieldText(tester, 'targets_protein_field'),
        '${suggested.proteinG}',
      );
      expect(find.text('SUGERIDA'), findsOneWidget);

      // Edicao manual de proteina recalcula as calorias (4/4/9).
      await tester.enterText(
        find.byKey(const Key('targets_protein_field')),
        '150',
      );
      await tester.pumpAndSettle();
      final expectedKcal = suggested.copyWith(proteinG: 150).kcal;
      expect(_fieldText(tester, 'targets_kcal_field'), '$expectedKcal');
      expect(find.text('PERSONALIZADA'), findsOneWidget);
      expect(find.byKey(const Key('targets_restore_button')), findsOneWidget);

      // Abaixo do piso clinico: aviso educativo e salvamento bloqueado.
      await tester.enterText(
        find.byKey(const Key('targets_kcal_field')),
        '1000',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('guardrail_kcal_below_floor')),
      );
      expect(
        find.byKey(const Key('guardrail_kcal_below_floor')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('onboarding_save_button')),
            )
            .onPressed,
        isNull,
      );

      // Ajusta para 2.500 kcal: carboidratos completam e o bloqueio some.
      await tester.enterText(
        find.byKey(const Key('targets_kcal_field')),
        '2500',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('guardrail_kcal_below_floor')), findsNothing);
      expect(
        _fieldText(tester, 'targets_carbs_field'),
        '${suggested.copyWith(proteinG: 150).withKcal(2500).carbsG}',
      );

      await tester.ensureVisible(
        find.byKey(const Key('onboarding_save_button')),
      );
      await tester.tap(find.byKey(const Key('onboarding_save_button')));
      await tester.pumpAndSettle();

      // Home exibe a meta vigente do perfil no anel e no quadro do dia.
      expect(find.text('Olá, Gui'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('ring_target_value'))).data,
        formatThousandsPtBr(2500),
      );
      expect(find.text('Meta 150 g'), findsOneWidget);

      final history = await db.select(db.nutritionTargetsHistory).get();
      expect(history.single.source, 'manual');
      expect(history.single.kcal, 2500);

      dbClosed = true;
      await db.close();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets('aba Metas edita o objetivo e cria nova vigencia no historico', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    var dbClosed = false;
    addTearDown(() async {
      if (!dbClosed) {
        await db.close();
      }
    });

    await tester.binding.setSurfaceSize(const Size(1024, 900));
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
    await tester.ensureVisible(
      find.byKey(const Key('consent_health_checkbox')),
    );
    await tester.tap(find.byKey(const Key('consent_health_checkbox')));
    await tester.ensureVisible(
      find.byKey(const Key('consent_clinical_checkbox')),
    );
    await tester.tap(find.byKey(const Key('consent_clinical_checkbox')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('consent_accept_button')));
    await tester.tap(find.byKey(const Key('consent_accept_button')));
    await tester.pumpAndSettle();

    await completeOnboardingWithSuggestion(tester);

    // Navega para a aba Metas pelo NavigationRail.
    await tester.tap(find.byIcon(Icons.flag_outlined));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('goals_active_panel')), findsOneWidget);

    final saveFinder = find.byKey(const Key('goals_save_button'));
    expect(tester.widget<FilledButton>(saveFinder).onPressed, isNull);

    // Troca o objetivo para "Emagrecer": a sugestao recalcula o deficit.
    await tester.ensureVisible(find.text(GoalType.cut.labelPtBr));
    await tester.tap(find.text(GoalType.cut.labelPtBr));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveFinder).onPressed, isNotNull);

    await tester.ensureVisible(saveFinder);
    await tester.tap(saveFinder);
    await tester.pumpAndSettle();

    final history = await (db.select(db.nutritionTargetsHistory)).get();
    expect(history, hasLength(2));
    expect(history.map((row) => row.goal).toSet(), {'maintain', 'cut'});
    expect(tester.widget<FilledButton>(saveFinder).onPressed, isNull);

    // Desmonta e deixa os timers (SnackBar/streams) correrem antes de fechar.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    dbClosed = true;
    await db.close();
  });
}
