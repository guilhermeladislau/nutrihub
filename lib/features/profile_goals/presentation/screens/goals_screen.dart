import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';
import 'package:nutrihub/features/profile_goals/domain/profile_validation.dart';
import 'package:nutrihub/features/profile_goals/presentation/controllers/profile_goals_controller.dart';
import 'package:nutrihub/features/profile_goals/presentation/profile_goals_editing_model.dart';
import 'package:nutrihub/features/profile_goals/presentation/widgets/profile_form_section.dart';
import 'package:nutrihub/features/profile_goals/presentation/widgets/targets_editor.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Aba "Metas": edita perfil e metas criando novas vigencias no historico.
class GoalsScreen extends ConsumerStatefulWidget {
  const GoalsScreen({super.key});

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  ProfileGoalsEditingModel? _model;
  String? _modelUserId;

  @override
  void dispose() {
    _model?.dispose();
    super.dispose();
  }

  ProfileGoalsEditingModel? _ensureModel(
    BiometricProfile? profile,
    NutritionTargetsRecord? active,
  ) {
    if (profile == null || active == null) {
      return _model;
    }
    if (_model != null && _modelUserId == profile.userId) {
      return _model;
    }
    final previous = _model;
    if (previous != null) {
      // Descarta apos o frame para os filhos removerem seus listeners antes.
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    _modelUserId = profile.userId;
    _model = ProfileGoalsEditingModel(
      initialDraft: ProfileDraft.fromProfile(profile),
      initialTargets: active.targets,
      initialSource: active.source,
    );
    return _model;
  }

  Future<void> _save(ProfileGoalsEditingModel model) async {
    final targets = model.targets;
    if (targets == null) {
      return;
    }
    FocusScope.of(context).unfocus();
    final ok = await ref
        .read(profileGoalsControllerProvider.notifier)
        .save(draft: model.draft, targets: targets, source: model.source);
    if (!mounted) {
      return;
    }
    if (ok) {
      model.markSaved();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Metas salvas. Nova vigência a partir de agora.'),
        ),
      );
    } else {
      final message = ref.read(profileGoalsControllerProvider).errorMessage;
      if (message != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider).value;
    final active = ref.watch(activeTargetsProvider).value;
    final history = ref.watch(targetsHistoryProvider).value ?? const [];
    final saveState = ref.watch(profileGoalsControllerProvider);
    final model = _ensureModel(profile, active);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Perfil e metas'),
        actions: [
          if (MediaQuery.sizeOf(context).width < 720)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: ConcourseThemeToggleButton(),
            ),
        ],
      ),
      body: model == null || active == null
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 900;
                final activePanel = _ActiveTargetsPanel(record: active);
                final historyPanel = _TargetsHistoryPanel(history: history);
                final saveButton = ListenableBuilder(
                  listenable: model,
                  builder: (context, _) {
                    return FilledButton.icon(
                      key: const Key('goals_save_button'),
                      onPressed:
                          model.isDirty && model.canSave && !saveState.isSaving
                          ? () => _save(model)
                          : null,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Salvar nova vigência'),
                    );
                  },
                );
                final profileForm = ProfileFormSection(
                  model: model,
                  enabled: !saveState.isSaving,
                );
                final targetsEditor = TargetsEditor(
                  model: model,
                  enabled: !saveState.isSaving,
                );

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
                      child: isWide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      activePanel,
                                      const SizedBox(height: 12),
                                      profileForm,
                                      const SizedBox(height: 12),
                                      historyPanel,
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  flex: 6,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      targetsEditor,
                                      const SizedBox(height: 12),
                                      saveButton,
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                activePanel,
                                const SizedBox(height: 12),
                                targetsEditor,
                                const SizedBox(height: 12),
                                saveButton,
                                const SizedBox(height: 12),
                                profileForm,
                                const SizedBox(height: 12),
                                historyPanel,
                              ],
                            ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _ActiveTargetsPanel extends StatelessWidget {
  const _ActiveTargetsPanel({required this.record});

  final NutritionTargetsRecord record;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final t = record.targets;

    return ConcoursePanel(
      key: const Key('goals_active_panel'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConcourseSectionHeader(
            title: 'Meta vigente',
            subtitle:
                'Desde ${_formatDateTime(record.validFrom)} · '
                '${record.source.labelPtBr} · ${record.goal.labelPtBr}',
            trailing: SignalLamp(color: tokens.signalEmerald),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              _InlineMetric(
                label: 'ENERGIA',
                value: '${formatThousandsPtBr(t.kcal)} kcal',
                color: colorScheme.primary,
              ),
              _InlineMetric(label: 'PROTEÍNA', value: '${t.proteinG} g'),
              _InlineMetric(label: 'CARBO', value: '${t.carbsG} g'),
              _InlineMetric(label: 'GORDURA', value: '${t.fatG} g'),
              _InlineMetric(label: 'FIBRAS', value: '${t.fiberG} g'),
              _InlineMetric(
                label: 'ÁGUA',
                value: '${formatThousandsPtBr(t.waterMl)} ml',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InlineMetric extends StatelessWidget {
  const _InlineMetric({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppTextStyles.condensedHeader(
            context,
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTextStyles.tabularNumber(
            context,
            fontSize: 19,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _TargetsHistoryPanel extends StatelessWidget {
  const _TargetsHistoryPanel({required this.history});

  final List<NutritionTargetsRecord> history;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    return ConcoursePanel(
      key: const Key('goals_history_panel'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(
            title: 'Histórico de metas',
            subtitle: 'Cada mudança abre uma nova vigência; dias passados mantêm a meta da época.',
          ),
          for (var i = 0; i < history.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  SignalLamp(
                    color: i == 0
                        ? tokens.signalEmerald
                        : tokens.strongRuleColor,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _formatDateTime(history[i].validFrom),
                          style: AppTextStyles.tabularNumber(
                            context,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${history[i].source.labelPtBr} · '
                          'P ${history[i].targets.proteinG} · '
                          'C ${history[i].targets.carbsG} · '
                          'G ${history[i].targets.fatG} g',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${formatThousandsPtBr(history[i].targets.kcal)} kcal',
                    style: AppTextStyles.condensedHeader(
                      context,
                      fontSize: 15,
                      color: i == 0
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (i < history.length - 1)
              Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          ],
        ],
      ),
    );
  }
}

String _formatDateTime(DateTime utc) {
  final local = utc.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '${formatBrazilianDate(local)} $hh:$mm';
}
