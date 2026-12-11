import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';
import 'package:nutrihub/features/profile_goals/presentation/profile_goals_editing_model.dart';
import 'package:nutrihub/features/profile_goals/presentation/widgets/profile_form_section.dart';
import 'package:nutrihub/features/profile_goals/presentation/widgets/targets_editor.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Onboarding do Modulo 1: perfil fisiologico -> metas sugeridas editaveis.
///
/// Concluir salva o perfil e a primeira vigencia de metas; o roteador entao
/// libera a Home automaticamente.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final ProfileGoalsEditingModel _model = ProfileGoalsEditingModel();
  final ScrollController _scrollController = ScrollController();
  int _step = 0;

  @override
  void dispose() {
    _model.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _goToStep(int step) {
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  Future<void> _save() async {
    final targets = _model.targets;
    if (targets == null) {
      return;
    }
    FocusScope.of(context).unfocus();
    final ok = await ref
        .read(profileGoalsControllerProvider.notifier)
        .save(draft: _model.draft, targets: targets, source: _model.source);
    if (!ok && mounted) {
      final message = ref.read(profileGoalsControllerProvider).errorMessage;
      if (message != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final saveState = ref.watch(profileGoalsControllerProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Perfil e metas'),
        actions: [
          const ConcourseThemeToggleButton(),
          const SizedBox(width: 8),
          TextButton(
            onPressed: saveState.isSaving
                ? null
                : () {
                    unawaited(
                      ref
                          .read(authPrivacyControllerProvider.notifier)
                          .signOut(),
                    );
                  },
            child: const Text('Sair'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListenableBuilder(
                listenable: _model,
                builder: (context, _) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _step == 0
                            ? 'Vamos calcular suas metas'
                            : 'Confira suas metas',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _step == 0
                            ? 'Com poucos dados estimamos seu gasto diário. Você pode mudar tudo depois na aba Metas.'
                            : 'Sugestão calculada para o seu perfil. Edite qualquer valor; as calorias se recalculam sozinhas.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _StepIndicator(step: _step),
                      const SizedBox(height: 14),
                      if (_step == 0) ...[
                        ProfileFormSection(model: _model),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          key: const Key('onboarding_next_button'),
                          onPressed: _model.isProfileValid
                              ? () => _goToStep(1)
                              : null,
                          icon: const Icon(Icons.calculate_outlined),
                          label: const Text('Calcular minhas metas'),
                        ),
                        if (!_model.isProfileValid) ...[
                          const SizedBox(height: 8),
                          Text(
                            _model.draft.sex == null
                                ? 'Preencha nascimento, sexo biológico, altura e peso para continuar.'
                                : 'Preencha nascimento, altura e peso para continuar.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ] else ...[
                        TargetsEditor(
                          model: _model,
                          enabled: !saveState.isSaving,
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          key: const Key('onboarding_save_button'),
                          onPressed: _model.canSave && !saveState.isSaving
                              ? _save
                              : null,
                          icon: saveState.isSaving
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colorScheme.onPrimary,
                                  ),
                                )
                              : const Icon(Icons.check_rounded),
                          label: const Text('Salvar metas e começar'),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          key: const Key('onboarding_back_button'),
                          onPressed: saveState.isSaving
                              ? null
                              : () => _goToStep(0),
                          icon: const Icon(Icons.arrow_back_rounded),
                          label: const Text('Voltar ao perfil'),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    const labels = ['1 · Seu corpo', '2 · Suas metas'];

    return Semantics(
      label: 'Etapa ${step + 1} de 2',
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: i <= step
                          ? colorScheme.primary
                          : tokens.strongRuleColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    labels[i].toUpperCase(),
                    style: AppTextStyles.condensedHeader(
                      context,
                      fontSize: 13,
                      letterSpacing: 0.7,
                      color: i == step
                          ? colorScheme.onSurface
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (i < labels.length - 1) const SizedBox(width: 10),
          ],
        ],
      ),
    );
  }
}
