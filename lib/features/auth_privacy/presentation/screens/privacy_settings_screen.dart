import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/core/theme/theme_mode_controller.dart';
import 'package:nutrihub/features/auth_privacy/data/lgpd_data_exporter.dart';
import 'package:nutrihub/features/auth_privacy/presentation/controllers/auth_privacy_controller.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';
import 'package:share_plus/share_plus.dart';

/// Central LGPD: consulta de consentimento, aparencia, exportacao JSON/CSV, logout e exclusao.
class PrivacySettingsScreen extends ConsumerWidget {
  const PrivacySettingsScreen({super.key});

  Future<void> _export(
    BuildContext context,
    WidgetRef ref,
    ExportFormat format,
  ) async {
    final exported = await ref
        .read(authPrivacyControllerProvider.notifier)
        .exportUserData(format);

    if (exported == null || !context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Arquivo ${exported.format.label} salvo (${exported.recordCount} registros).',
        ),
      ),
    );
  }

  Future<void> _shareOrCopyExport(
    BuildContext context,
    ExportedUserData exported,
  ) async {
    if (kIsWeb) {
      await Clipboard.setData(ClipboardData(text: exported.content));
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Conteúdo ${exported.format.label} copiado para a área de transferência.',
          ),
        ),
      );
      return;
    }

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(exported.filePath)],
        text: 'Exportação LGPD NutriHub (${exported.format.label})',
      ),
    );
  }

  Future<void> _confirmDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Apagar conta e todos os dados?'),
          content: const Text(
            'Esta ação remove permanentemente sua conta local, consentimentos, registros e fila de sincronização deste aparelho (e da nuvem, se conectada). Não pode ser desfeita.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.destructiveAction,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Apagar tudo'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await ref
          .read(authPrivacyControllerProvider.notifier)
          .deleteAccountAndAllData();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authPrivacyControllerProvider).value;
    final session = authState?.session;
    final consent = authState?.consent;
    final lastExport = authState?.lastExport;
    final isBusy = authState?.isBusy ?? false;
    final supabaseConfig = ref.watch(supabaseConfigProvider);
    final themeMode = ref.watch(themeModeProvider);
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final showThemeAction = MediaQuery.sizeOf(context).width < 720;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacidade & LGPD'),
        actions: [
          if (showThemeAction)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: ConcourseThemeToggleButton(),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (session != null) ...[
                    ConcoursePanel(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const ConcourseSectionHeader(
                            title: 'Conta e Sessão Local',
                          ),
                          const SizedBox(height: 4),
                          _KeyValueRow(label: 'Nome', value: session.displayName),
                          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                          _KeyValueRow(label: 'E-mail', value: session.email),
                          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                          _KeyValueRow(
                            label: 'Identificador',
                            value: session.userId,
                            tabular: true,
                          ),
                          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                          _KeyValueRow(
                            label: 'Nuvem',
                            value: supabaseConfig.isConfigured
                                ? 'Sincronização conectada'
                                : 'Desconectada (modo local)',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  ConcoursePanel(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const ConcourseSectionHeader(
                          title: 'Aparência do Aplicativo',
                          subtitle:
                              'Alterne entre o painel escuro de academia e o modo claro de cozinha.',
                        ),
                        const SizedBox(height: 14),
                        SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.dark,
                              icon: Icon(Icons.dark_mode_outlined),
                              label: Text('Escuro'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              icon: Icon(Icons.light_mode_outlined),
                              label: Text('Claro'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.system,
                              icon: Icon(Icons.brightness_auto_outlined),
                              label: Text('Sistema'),
                            ),
                          ],
                          selected: {themeMode},
                          onSelectionChanged: (selected) {
                            ref
                                .read(themeModeProvider.notifier)
                                .setThemeMode(selected.first);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (consent != null) ...[
                    ConcoursePanel(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const ConcourseSectionHeader(
                            title: 'Consentimento Registrado',
                          ),
                          const SizedBox(height: 4),
                          _KeyValueRow(
                            label: 'Versão da política',
                            value: consent.policyVersion,
                            tabular: true,
                          ),
                          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                          _KeyValueRow(
                            label: 'Dados de saúde',
                            value: consent.healthDataConsent
                                ? 'Aceito'
                                : 'Pendente',
                            signalColor: consent.healthDataConsent
                                ? tokens.signalEmerald
                                : tokens.signalAmber,
                          ),
                          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                          _KeyValueRow(
                            label: 'Aviso clínico',
                            value: consent.clinicalDisclaimerAck
                                ? 'Ciente'
                                : 'Pendente',
                            signalColor: consent.clinicalDisclaimerAck
                                ? tokens.signalEmerald
                                : tokens.signalAmber,
                          ),
                          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                          _KeyValueRow(
                            label: 'IA efêmera (voz/foto)',
                            value: consent.aiEphemeralProcessingConsent
                                ? 'Autorizada'
                                : 'Desativada',
                            signalColor: consent.aiEphemeralProcessingConsent
                                ? tokens.signalEmerald
                                : tokens.signalAmber,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  ConcoursePanel(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const ConcourseSectionHeader(
                          title: 'Portabilidade de Dados (LGPD)',
                          subtitle:
                              'Gere um arquivo completo com seus dados locais em JSON ou CSV.',
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                key: const Key('export_json_button'),
                                onPressed: isBusy
                                    ? null
                                    : () => _export(
                                        context,
                                        ref,
                                        ExportFormat.json,
                                      ),
                                icon: const Icon(Icons.data_object_rounded),
                                label: const Text('Exportar JSON'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                key: const Key('export_csv_button'),
                                onPressed: isBusy
                                    ? null
                                    : () => _export(
                                        context,
                                        ref,
                                        ExportFormat.csv,
                                      ),
                                icon: const Icon(Icons.table_chart_outlined),
                                label: const Text('Exportar CSV'),
                              ),
                            ),
                          ],
                        ),
                        if (lastExport != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Última exportação (${lastExport.format.label}): ${lastExport.filePath}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            constraints: const BoxConstraints(maxHeight: 160),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: tokens.recessedCell,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: tokens.ruleColor),
                            ),
                            child: SingleChildScrollView(
                              child: SelectableText(
                                lastExport.content,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () =>
                                  _shareOrCopyExport(context, lastExport),
                              icon: Icon(
                                kIsWeb
                                    ? Icons.copy_all_rounded
                                    : Icons.share_rounded,
                              ),
                              label: Text(
                                kIsWeb
                                    ? 'Copiar conteúdo exportado'
                                    : 'Compartilhar arquivo',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ConcoursePanel(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const ConcourseSectionHeader(
                          title: 'Sessão e Exclusão de Conta',
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          key: const Key('sign_out_button'),
                          onPressed: isBusy
                              ? null
                              : () {
                                  unawaited(
                                    ref
                                        .read(
                                          authPrivacyControllerProvider.notifier,
                                        )
                                        .signOut(),
                                  );
                                },
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text(
                            'Sair da sessão (manter dados no aparelho)',
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          key: const Key('delete_account_button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.destructiveAction,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: isBusy
                              ? null
                              : () => _confirmDeleteAccount(context, ref),
                          icon: const Icon(Icons.delete_forever_rounded),
                          label: const Text(
                            'Apagar minha conta e todos os dados',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  const _KeyValueRow({
    required this.label,
    required this.value,
    this.signalColor,
    this.tabular = false,
  });

  final String label;
  final String value;
  final Color? signalColor;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (signalColor != null) ...[
                  SignalLamp(color: signalColor!),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style:
                        (tabular
                                ? AppTextStyles.condensedHeader(
                                    context,
                                    fontSize: 13,
                                    letterSpacing: 0.4,
                                  )
                                : Theme.of(context).textTheme.bodySmall)
                            ?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: signalColor ?? colorScheme.onSurface,
                            ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
