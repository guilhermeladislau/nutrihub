import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';

/// Data de nascimento usada nos testes de widget (adulto em qualquer ano).
final DateTime testBirthDate = DateTime(1990, 3, 15);

/// Preenche a etapa "Seu corpo" do onboarding (homem, 180 cm, 80 kg,
/// moderadamente ativo, objetivo manter) e avanca para "Suas metas".
Future<void> fillOnboardingProfile(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const Key('profile_birth_date_field')),
    '15031990',
  );
  await tester.ensureVisible(find.text(BiologicalSex.male.labelPtBr));
  await tester.tap(find.text(BiologicalSex.male.labelPtBr));
  await tester.enterText(find.byKey(const Key('profile_height_field')), '180');
  await tester.enterText(find.byKey(const Key('profile_weight_field')), '80');
  await tester.ensureVisible(find.byKey(const Key('activity_level_moderate')));
  await tester.tap(find.byKey(const Key('activity_level_moderate')));
  await tester.pumpAndSettle();

  await tester.ensureVisible(find.byKey(const Key('onboarding_next_button')));
  await tester.tap(find.byKey(const Key('onboarding_next_button')));
  await tester.pumpAndSettle();
}

/// Conclui o onboarding aceitando as metas sugeridas.
Future<void> completeOnboardingWithSuggestion(WidgetTester tester) async {
  await fillOnboardingProfile(tester);
  await tester.ensureVisible(find.byKey(const Key('onboarding_save_button')));
  await tester.tap(find.byKey(const Key('onboarding_save_button')));
  await tester.pumpAndSettle();
}

/// Cria conta offline e aceita o consentimento LGPD (Auth -> Consent).
Future<void> signUpAndConsent(WidgetTester tester) async {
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
  for (final key in ['consent_health_checkbox', 'consent_clinical_checkbox']) {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
  }
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const Key('consent_accept_button')));
  await tester.tap(find.byKey(const Key('consent_accept_button')));
  await tester.pumpAndSettle();
}
