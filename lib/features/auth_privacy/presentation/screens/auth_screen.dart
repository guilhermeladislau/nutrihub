import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Tela de acesso local offline-first (entrar ou criar conta no SQLite).
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isCreateMode = true;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    await ref
        .read(authPrivacyControllerProvider.notifier)
        .signInOrRegisterOffline(
          email: _emailController.text,
          password: _passwordController.text,
          displayName: _isCreateMode ? _nameController.text : null,
        );
  }

  void _fillQuickPersonalProfile() {
    setState(() {
      _isCreateMode = true;
      _nameController.text = 'Uso Pessoal';
      _emailController.text = 'eu@nutrihub.local';
      _passwordController.text = 'nutrihub123';
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authPrivacyControllerProvider).value;
    final isBusy = authState?.isBusy ?? false;
    final errorMessage = authState?.errorMessage;
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);

    final headerBlock = _AuthHeaderBlock(
      tokens: tokens,
      colorScheme: colorScheme,
    );

    final statusPanel = ConcoursePanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SignalLamp(color: tokens.signalEmerald),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'BANCO LOCAL OFFLINE-FIRST ATIVO',
                  style: AppTextStyles.condensedHeader(
                    context,
                    fontSize: 15,
                    letterSpacing: 0.8,
                    color: tokens.signalEmerald,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          const SizedBox(height: 10),
          Text(
            'Sua conta e seus registros ficam gravados primeiro no aparelho para funcionar mesmo sem internet, com sincronização pronta quando quiser conectar à nuvem.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 10),
          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          const _SpecRow(label: 'Resposta local', value: 'Instantânea (< 5 ms)'),
          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          const _SpecRow(label: 'Escala de evolução', value: '9 Ranks (1–1000)'),
          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          const _SpecRow(label: 'Comunicação', value: 'Sem culpa alimentar'),
        ],
      ),
    );

    final formPanel = ConcoursePanel(
      padding: const EdgeInsets.all(18),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConcourseSectionHeader(
              title: _isCreateMode ? 'Nova conta local' : 'Acessar conta local',
            ),
            const SizedBox(height: 14),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: true,
                  label: Text('Criar conta local'),
                ),
                ButtonSegment(
                  value: false,
                  label: Text('Entrar'),
                ),
              ],
              selected: {_isCreateMode},
              onSelectionChanged: (selected) {
                ref.read(authPrivacyControllerProvider.notifier).clearError();
                setState(() {
                  _isCreateMode = selected.first;
                });
              },
            ),
            const SizedBox(height: 14),
            if (_isCreateMode) ...[
              TextFormField(
                key: const Key('auth_name_field'),
                controller: _nameController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nome de exibição',
                  hintText: 'Ex.: Gui',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              key: const Key('auth_email_field'),
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'E-mail',
                hintText: 'voce@exemplo.com',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              validator: (value) {
                final text = (value ?? '').trim();
                if (text.isEmpty || !text.contains('@')) {
                  return 'Informe um e-mail válido.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('auth_password_field'),
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => unawaited(_submit()),
              decoration: InputDecoration(
                labelText: 'Senha (mín. 6 caracteres)',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? 'Mostrar senha'
                      : 'Ocultar senha',
                  onPressed: () {
                    setState(() {
                      _obscurePassword = !_obscurePassword;
                    });
                  },
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) {
                if ((value ?? '').length < 6) {
                  return 'Mínimo de 6 caracteres.';
                }
                return null;
              },
            ),
            if (errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: tokens.signalAmber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: tokens.signalAmber),
                ),
                child: Row(
                  children: [
                    SignalLamp(color: tokens.signalAmber),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        errorMessage,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('auth_submit_button'),
              onPressed: isBusy ? null : _submit,
              child: isBusy
                  ? SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.onPrimary,
                      ),
                    )
                  : Text(
                      _isCreateMode
                          ? 'Criar conta e continuar'
                          : 'Entrar no app',
                    ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const Key('auth_quick_fill_button'),
              onPressed: isBusy ? null : _fillQuickPersonalProfile,
              icon: const Icon(Icons.bolt_rounded),
              label: const Text('Preencher acesso rápido local'),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 840;
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isWide ? 940 : 480),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      headerBlock,
                      const SizedBox(height: 16),
                      if (isWide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: statusPanel),
                            const SizedBox(width: 18),
                            Expanded(flex: 6, child: formPanel),
                          ],
                        )
                      else ...[
                        formPanel,
                        const SizedBox(height: 14),
                        statusPanel,
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AuthHeaderBlock extends StatelessWidget {
  const _AuthHeaderBlock({
    required this.tokens,
    required this.colorScheme,
  });

  final ConcourseThemeTokens tokens;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: tokens.recessedCell,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colorScheme.primary),
          ),
          child: Icon(
            Icons.eco_rounded,
            color: colorScheme.primary,
            size: 26,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NutriHub',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              Text(
                'Diário nutricional offline-first',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const ConcourseThemeToggleButton(),
      ],
    );
  }
}

class _SpecRow extends StatelessWidget {
  const _SpecRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
