import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/auth_privacy/data/auth_privacy_repository.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Tela obrigatoria de consentimento LGPD para dados de saude e aviso clinico.
class ConsentScreen extends ConsumerStatefulWidget {
  const ConsentScreen({super.key});

  @override
  ConsumerState<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends ConsumerState<ConsentScreen> {
  bool _healthDataConsent = false;
  bool _clinicalDisclaimerAck = false;
  bool _aiEphemeralConsent = false;

  Future<void> _acceptConsent() async {
    await ref
        .read(authPrivacyControllerProvider.notifier)
        .grantConsent(
          healthDataConsent: _healthDataConsent,
          clinicalDisclaimerAck: _clinicalDisclaimerAck,
          aiEphemeralProcessingConsent: _aiEphemeralConsent,
        );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authPrivacyControllerProvider).value;
    final isBusy = authState?.isBusy ?? false;
    final canContinue = _healthDataConsent && _clinicalDisclaimerAck && !isBusy;
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacidade e Cuidado'),
        actions: [
          const ConcourseThemeToggleButton(),
          const SizedBox(width: 8),
          TextButton(
            onPressed: isBusy
                ? null
                : () {
                    unawaited(
                      ref.read(authPrivacyControllerProvider.notifier).signOut(),
                    );
                  },
            child: const Text('Sair'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          'Antes de começar',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.recessedCell,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: tokens.ruleColor),
                        ),
                        child: Text(
                          AuthPrivacyRepository.currentPolicyVersion,
                          style: AppTextStyles.condensedHeader(
                            context,
                            fontSize: 13,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Confirme os termos abaixo para usar o NutriHub com segurança.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConcoursePanel(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            SignalLamp(color: tokens.signalEmerald),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '1. SEUS DADOS SOB CONTROLE (LGPD)',
                                style: AppTextStyles.condensedHeader(
                                  context,
                                  fontSize: 15,
                                  letterSpacing: 0.7,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '• Registros gravados primeiro no aparelho; na nuvem, protegidos por conta (RLS).\n'
                          '• Exporte em JSON/CSV ou apague sua conta permanentemente a qualquer hora.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.38,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            SignalLamp(color: tokens.signalCyan),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '2. AVISO CLÍNICO E SAÚDE MENTAL',
                                style: AppTextStyles.condensedHeader(
                                  context,
                                  fontSize: 15,
                                  letterSpacing: 0.7,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '• Ferramenta informativa: NÃO substitui nutricionista ou médico.\n'
                          '• Metas e ranks valorizam constância e equilíbrio, sem culpa alimentar.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.38,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConcoursePanel(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      children: [
                        CheckboxListTile(
                          key: const Key('consent_health_checkbox'),
                          dense: true,
                          value: _healthDataConsent,
                          onChanged: isBusy
                              ? null
                              : (value) {
                                  setState(() {
                                    _healthDataConsent = value ?? false;
                                  });
                                },
                          controlAffinity: ListTileControlAffinity.leading,
                          title: const Text(
                            'Concordo com o tratamento local/sincronizado dos meus dados de saúde (obrigatório).',
                          ),
                        ),
                        Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                        CheckboxListTile(
                          key: const Key('consent_clinical_checkbox'),
                          dense: true,
                          value: _clinicalDisclaimerAck,
                          onChanged: isBusy
                              ? null
                              : (value) {
                                  setState(() {
                                    _clinicalDisclaimerAck = value ?? false;
                                  });
                                },
                          controlAffinity: ListTileControlAffinity.leading,
                          title: const Text(
                            'Entendo que o app é informativo e não substitui orientação médica ou nutricional (obrigatório).',
                          ),
                        ),
                        Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                        CheckboxListTile(
                          key: const Key('consent_ai_checkbox'),
                          dense: true,
                          value: _aiEphemeralConsent,
                          onChanged: isBusy
                              ? null
                              : (value) {
                                  setState(() {
                                    _aiEphemeralConsent = value ?? false;
                                  });
                                },
                          controlAffinity: ListTileControlAffinity.leading,
                          title: const Text(
                            'Autorizo processamento efêmero de voz/imagem em recursos de IA (áudio nunca é salvo).',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    key: const Key('consent_accept_button'),
                    onPressed: canContinue ? _acceptConsent : null,
                    child: isBusy
                        ? SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colorScheme.onPrimary,
                            ),
                          )
                        : const Text('Aceitar e continuar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
