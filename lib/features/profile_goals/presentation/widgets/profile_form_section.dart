import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/profile_goals/domain/biometric_profile.dart';
import 'package:nutrihub/features/profile_goals/domain/profile_validation.dart';
import 'package:nutrihub/features/profile_goals/presentation/profile_goals_editing_model.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Formulario do perfil fisiologico (nascimento, sexo, altura, peso,
/// gordura opcional, atividade e objetivo) ligado ao [ProfileGoalsEditingModel].
class ProfileFormSection extends StatefulWidget {
  const ProfileFormSection({
    required this.model,
    super.key,
    this.enabled = true,
  });

  final ProfileGoalsEditingModel model;
  final bool enabled;

  @override
  State<ProfileFormSection> createState() => _ProfileFormSectionState();
}

class _ProfileFormSectionState extends State<ProfileFormSection> {
  late final TextEditingController _birthController;
  late final TextEditingController _heightController;
  late final TextEditingController _weightController;
  late final TextEditingController _bodyFatController;

  /// Campos ja tocados exibem erro; os demais esperam o usuario digitar.
  final Set<ProfileField> _touched = <ProfileField>{};

  @override
  void initState() {
    super.initState();
    final draft = widget.model.draft;
    _birthController = TextEditingController(
      text: draft.birthDate == null
          ? ''
          : formatBrazilianDate(draft.birthDate!),
    );
    _heightController = TextEditingController(
      text: _formatNumber(draft.heightCm),
    );
    _weightController = TextEditingController(
      text: _formatNumber(draft.weightKg),
    );
    _bodyFatController = TextEditingController(
      text: _formatNumber(draft.bodyFatPercent),
    );
    if (draft.birthDate != null) {
      _touched.addAll(ProfileField.values);
    }
  }

  @override
  void dispose() {
    _birthController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    _bodyFatController.dispose();
    super.dispose();
  }

  static String _formatNumber(double? value) {
    if (value == null) {
      return '';
    }
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return formatDecimalPtBr(value);
  }

  void _pushDraft({
    BiologicalSex? sex,
    ActivityLevel? activityLevel,
    GoalType? goal,
  }) {
    final current = widget.model.draft;
    widget.model.updateDraft(
      ProfileDraft(
        birthDate: parseBrazilianDate(_birthController.text),
        sex: sex ?? current.sex,
        heightCm: parseDecimalPtBr(_heightController.text),
        weightKg: parseDecimalPtBr(_weightController.text),
        bodyFatPercent: parseDecimalPtBr(_bodyFatController.text),
        activityLevel: activityLevel ?? current.activityLevel,
        goal: goal ?? current.goal,
      ),
    );
  }

  void _onFieldChanged(ProfileField field) {
    setState(() => _touched.add(field));
    _pushDraft();
  }

  String? _errorFor(ProfileField field, Map<ProfileField, String> errors) {
    if (!_touched.contains(field)) {
      return null;
    }
    if (field == ProfileField.birthDate &&
        _birthController.text.length < 10 &&
        _birthController.text.isNotEmpty) {
      return null;
    }
    return errors[field];
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);

    return ListenableBuilder(
      listenable: widget.model,
      builder: (context, _) {
        final draft = widget.model.draft;
        final errors = widget.model.profileErrors;
        final enabled = widget.enabled;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConcoursePanel(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ConcourseSectionHeader(
                    title: 'Seu corpo',
                    subtitle: 'Usado apenas para estimar seu gasto de energia. Fica no aparelho.',
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const Key('profile_birth_date_field'),
                    controller: _birthController,
                    enabled: enabled,
                    keyboardType: TextInputType.number,
                    inputFormatters: [_BrazilianDateInputFormatter()],
                    onChanged: (_) => _onFieldChanged(ProfileField.birthDate),
                    decoration: InputDecoration(
                      labelText: 'Data de nascimento',
                      hintText: 'DD/MM/AAAA',
                      errorText: _errorFor(ProfileField.birthDate, errors),
                      errorMaxLines: 3,
                      prefixIcon: const Icon(Icons.cake_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Sexo biológico',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Muda a constante da fórmula de metabolismo basal.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<BiologicalSex>(
                    key: const Key('profile_sex_selector'),
                    emptySelectionAllowed: true,
                    showSelectedIcon: false,
                    segments: [
                      for (final sex in BiologicalSex.values)
                        ButtonSegment<BiologicalSex>(
                          value: sex,
                          label: Text(sex.labelPtBr),
                        ),
                    ],
                    selected: {?draft.sex},
                    onSelectionChanged: enabled
                        ? (selection) {
                            if (selection.isNotEmpty) {
                              _pushDraft(sex: selection.first);
                            }
                          }
                        : null,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('profile_height_field'),
                          controller: _heightController,
                          enabled: enabled,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) =>
                              _onFieldChanged(ProfileField.heightCm),
                          decoration: InputDecoration(
                            labelText: 'Altura',
                            suffixText: 'cm',
                            errorText: _errorFor(ProfileField.heightCm, errors),
                            errorMaxLines: 2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          key: const Key('profile_weight_field'),
                          controller: _weightController,
                          enabled: enabled,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) =>
                              _onFieldChanged(ProfileField.weightKg),
                          decoration: InputDecoration(
                            labelText: 'Peso atual',
                            suffixText: 'kg',
                            errorText: _errorFor(ProfileField.weightKg, errors),
                            errorMaxLines: 2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const Key('profile_body_fat_field'),
                    controller: _bodyFatController,
                    enabled: enabled,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) =>
                        _onFieldChanged(ProfileField.bodyFatPercent),
                    decoration: InputDecoration(
                      labelText: '% de gordura corporal (opcional)',
                      helperText: draft.bodyFatPercent == null
                          ? 'Se souber (bioimpedância ou dobras), usamos Katch-McArdle.'
                          : 'Usando Katch-McArdle a partir da sua massa magra.',
                      helperMaxLines: 2,
                      suffixText: '%',
                      errorText: _errorFor(ProfileField.bodyFatPercent, errors),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ConcoursePanel(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ConcourseSectionHeader(
                    title: 'Rotina e objetivo',
                    subtitle:
                        'Fator de atividade e direção da meta de energia.',
                  ),
                  const SizedBox(height: 6),
                  for (var i = 0; i < ActivityLevel.values.length; i++) ...[
                    _ActivityLevelTile(
                      level: ActivityLevel.values[i],
                      selected: draft.activityLevel == ActivityLevel.values[i],
                      onTap: enabled
                          ? () => _pushDraft(
                              activityLevel: ActivityLevel.values[i],
                            )
                          : null,
                    ),
                    if (i < ActivityLevel.values.length - 1)
                      Divider(height: 1, thickness: 1, color: tokens.ruleColor),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Objetivo',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<GoalType>(
                    key: const Key('profile_goal_selector'),
                    showSelectedIcon: false,
                    segments: [
                      for (final goal in GoalType.values)
                        ButtonSegment<GoalType>(
                          value: goal,
                          label: Text(goal.labelPtBr),
                        ),
                    ],
                    selected: {draft.goal ?? GoalType.maintain},
                    onSelectionChanged: enabled
                        ? (selection) => _pushDraft(goal: selection.first)
                        : null,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _goalExplanation(draft.goal ?? GoalType.maintain),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static String _goalExplanation(GoalType goal) {
    return switch (goal) {
      GoalType.cut =>
        'Déficit de até 20% do gasto (máx. 500 kcal/dia), proteína em 2,0 g/kg '
            'para preservar massa magra.',
      GoalType.maintain =>
        'Energia igual ao gasto estimado, proteína em 1,6 g/kg.',
      GoalType.bulk =>
        'Superávit de até 10% do gasto (máx. 300 kcal/dia), proteína em '
            '1,8 g/kg.',
    };
  }
}

class _ActivityLevelTile extends StatelessWidget {
  const _ActivityLevelTile({
    required this.level,
    required this.selected,
    required this.onTap,
  });

  final ActivityLevel level;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);

    return ListTile(
      key: Key('activity_level_${level.key}'),
      onTap: onTap,
      selected: selected,
      contentPadding: const EdgeInsets.symmetric(horizontal: 2),
      minLeadingWidth: 24,
      leading: Icon(
        selected
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_unchecked_rounded,
        color: selected ? colorScheme.primary : tokens.strongRuleColor,
      ),
      title: Text(
        level.labelPtBr,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        level.descriptionPtBr,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: colorScheme.onSurfaceVariant),
      ),
      trailing: Text(
        '×${formatCompactDecimalPtBr(level.multiplier)}',
        style: AppTextStyles.condensedHeader(
          context,
          fontSize: 15,
          color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Mascara `DD/MM/AAAA` que aceita apenas digitos e insere as barras.
class _BrazilianDateInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final limited = digits.length > 8 ? digits.substring(0, 8) : digits;
    final buffer = StringBuffer();
    for (var i = 0; i < limited.length; i++) {
      if (i == 2 || i == 4) {
        buffer.write('/');
      }
      buffer.write(limited[i]);
    }
    final text = buffer.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
