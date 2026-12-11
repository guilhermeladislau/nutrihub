import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/profile_goals/domain/nutrition_targets.dart';
import 'package:nutrihub/features/profile_goals/presentation/profile_goals_editing_model.dart';
import 'package:nutrihub/features/profile_goals/presentation/widgets/guardrail_notice_list.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

enum _TargetField { kcal, protein, carbs, fat, fiber, water }

/// Editor das metas diarias com recalculo automatico de energia (`4/4/9`).
///
/// - Editar proteina, carboidrato ou gordura recalcula as calorias.
/// - Editar as calorias mantem proteina/gordura e ajusta os carboidratos.
/// - Os guardrails aparecem ao vivo logo abaixo dos campos.
class TargetsEditor extends StatefulWidget {
  const TargetsEditor({required this.model, super.key, this.enabled = true});

  final ProfileGoalsEditingModel model;
  final bool enabled;

  @override
  State<TargetsEditor> createState() => _TargetsEditorState();
}

class _TargetsEditorState extends State<TargetsEditor> {
  final Map<_TargetField, TextEditingController> _controllers = {
    for (final field in _TargetField.values) field: TextEditingController(),
  };
  final Map<_TargetField, FocusNode> _focusNodes = {
    for (final field in _TargetField.values) field: FocusNode(),
  };

  @override
  void initState() {
    super.initState();
    _syncControllers();
    widget.model.addListener(_syncControllers);
    for (final entry in _focusNodes.entries) {
      entry.value.addListener(() {
        if (!entry.value.hasFocus) {
          _syncField(entry.key);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant TargetsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.model != widget.model) {
      oldWidget.model.removeListener(_syncControllers);
      widget.model.addListener(_syncControllers);
      _syncControllers();
    }
  }

  @override
  void dispose() {
    widget.model.removeListener(_syncControllers);
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  static int _valueOf(MacroTargets targets, _TargetField field) {
    return switch (field) {
      _TargetField.kcal => targets.kcal,
      _TargetField.protein => targets.proteinG,
      _TargetField.carbs => targets.carbsG,
      _TargetField.fat => targets.fatG,
      _TargetField.fiber => targets.fiberG,
      _TargetField.water => targets.waterMl,
    };
  }

  static MacroTargets _apply(MacroTargets targets, _TargetField field, int v) {
    return switch (field) {
      _TargetField.kcal => targets.withKcal(v),
      _TargetField.protein => targets.copyWith(proteinG: v),
      _TargetField.carbs => targets.copyWith(carbsG: v),
      _TargetField.fat => targets.copyWith(fatG: v),
      _TargetField.fiber => targets.copyWith(fiberG: v),
      _TargetField.water => targets.copyWith(waterMl: v),
    };
  }

  /// Atualiza campos sem foco para refletir o modelo (o campo em edicao
  /// nunca e sobrescrito enquanto o usuario digita).
  void _syncControllers() {
    for (final field in _TargetField.values) {
      if (!(_focusNodes[field]?.hasFocus ?? false)) {
        _syncField(field);
      }
    }
  }

  void _syncField(_TargetField field) {
    final targets = widget.model.targets;
    final controller = _controllers[field]!;
    final text = targets == null ? '' : '${_valueOf(targets, field)}';
    if (controller.text != text) {
      controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  void _onFieldChanged(_TargetField field, String raw) {
    final targets = widget.model.targets;
    final parsed = int.tryParse(raw.trim());
    if (targets == null || parsed == null) {
      return;
    }
    widget.model.editTargets(_apply(targets, field, parsed));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.model,
      builder: (context, _) {
        final model = widget.model;
        final targets = model.targets;
        final suggestion = model.suggestion;
        final metrics = model.metrics;
        final tokens = ConcourseThemeTokens.of(context);
        final colorScheme = Theme.of(context).colorScheme;

        if (targets == null || suggestion == null || metrics == null) {
          return ConcoursePanel(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ConcourseSectionHeader(title: 'Suas metas diárias'),
                const SizedBox(height: 12),
                Text(
                  'Complete o perfil para ver suas metas sugeridas.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          );
        }

        final weight = suggestion.referenceWeightKg;
        final sourceChip = Container(
          key: const Key('targets_source_chip'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: tokens.recessedCell,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: tokens.ruleColor),
          ),
          child: Text(
            model.source.labelPtBr.toUpperCase(),
            style: AppTextStyles.condensedHeader(
              context,
              fontSize: 12,
              letterSpacing: 0.7,
              color: model.source == TargetsSource.suggested
                  ? tokens.signalEmerald
                  : colorScheme.primary,
            ),
          ),
        );

        return ConcoursePanel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConcourseSectionHeader(
                title: 'Suas metas diárias',
                subtitle: 'Tudo editável. Os avisos educam, sem julgamento.',
                trailing: sourceChip,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _DerivationCell(
                      label: 'BASAL',
                      value: formatThousandsPtBr(suggestion.bmrKcal.round()),
                      unit: 'KCAL',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DerivationCell(
                      label: 'GASTO TOTAL',
                      value: formatThousandsPtBr(suggestion.tdeeKcal.round()),
                      unit: 'KCAL',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DerivationCell(
                      label: 'AJUSTE',
                      value: suggestion.energyAdjustmentKcal > 0
                          ? '+${formatThousandsPtBr(suggestion.energyAdjustmentKcal)}'
                          : formatThousandsPtBr(
                              suggestion.energyAdjustmentKcal,
                            ),
                      unit: 'KCAL',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${suggestion.formula.labelPtBr} · atividade '
                '×${formatCompactDecimalPtBr(metrics.activityLevel.multiplier)}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 14),
              _NumberField(
                fieldKey: const Key('targets_kcal_field'),
                controller: _controllers[_TargetField.kcal]!,
                focusNode: _focusNodes[_TargetField.kcal]!,
                enabled: widget.enabled,
                label: 'Energia',
                suffix: 'kcal',
                helper:
                    '4 × proteína + 4 × carboidrato + 9 × gordura. '
                    'Alterar aqui ajusta os carboidratos.',
                large: true,
                onChanged: (raw) => _onFieldChanged(_TargetField.kcal, raw),
              ),
              const SizedBox(height: 12),
              _MacroSplitBar(targets: targets),
              const SizedBox(height: 12),
              _MacroRow(
                field: _NumberField(
                  fieldKey: const Key('targets_protein_field'),
                  controller: _controllers[_TargetField.protein]!,
                  focusNode: _focusNodes[_TargetField.protein]!,
                  enabled: widget.enabled,
                  label: 'Proteína',
                  suffix: 'g',
                  onChanged: (raw) =>
                      _onFieldChanged(_TargetField.protein, raw),
                ),
                lampColor: tokens.signalEmerald,
                primaryInfo:
                    '${formatDecimalPtBr(targets.proteinG / weight)} g/kg',
                secondaryInfo:
                    '${targets.proteinEnergyPercent.round()}% da energia',
              ),
              const SizedBox(height: 10),
              _MacroRow(
                field: _NumberField(
                  fieldKey: const Key('targets_carbs_field'),
                  controller: _controllers[_TargetField.carbs]!,
                  focusNode: _focusNodes[_TargetField.carbs]!,
                  enabled: widget.enabled,
                  label: 'Carboidratos',
                  suffix: 'g',
                  onChanged: (raw) => _onFieldChanged(_TargetField.carbs, raw),
                ),
                lampColor: tokens.signalCyan,
                primaryInfo:
                    '${formatDecimalPtBr(targets.carbsG / weight)} g/kg',
                secondaryInfo:
                    '${targets.carbsEnergyPercent.round()}% da energia',
              ),
              const SizedBox(height: 10),
              _MacroRow(
                field: _NumberField(
                  fieldKey: const Key('targets_fat_field'),
                  controller: _controllers[_TargetField.fat]!,
                  focusNode: _focusNodes[_TargetField.fat]!,
                  enabled: widget.enabled,
                  label: 'Gordura',
                  suffix: 'g',
                  onChanged: (raw) => _onFieldChanged(_TargetField.fat, raw),
                ),
                lampColor: colorScheme.tertiary,
                primaryInfo: '${formatDecimalPtBr(targets.fatG / weight)} g/kg',
                secondaryInfo:
                    '${targets.fatEnergyPercent.round()}% da energia',
              ),
              const SizedBox(height: 14),
              Divider(height: 1, thickness: 1, color: tokens.ruleColor),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _NumberField(
                      fieldKey: const Key('targets_fiber_field'),
                      controller: _controllers[_TargetField.fiber]!,
                      focusNode: _focusNodes[_TargetField.fiber]!,
                      enabled: widget.enabled,
                      label: 'Fibras',
                      suffix: 'g',
                      helper: '14 g a cada 1.000 kcal',
                      onChanged: (raw) =>
                          _onFieldChanged(_TargetField.fiber, raw),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _NumberField(
                      fieldKey: const Key('targets_water_field'),
                      controller: _controllers[_TargetField.water]!,
                      focusNode: _focusNodes[_TargetField.water]!,
                      enabled: widget.enabled,
                      label: 'Água',
                      suffix: 'ml',
                      helper: '35 ml por kg',
                      onChanged: (raw) =>
                          _onFieldChanged(_TargetField.water, raw),
                    ),
                  ),
                ],
              ),
              if (model.notices.isNotEmpty) ...[
                const SizedBox(height: 14),
                GuardrailNoticeList(notices: model.notices),
              ],
              if (model.suggestionDiffers) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('targets_restore_button'),
                  onPressed: widget.enabled ? model.restoreSuggestion : null,
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: Text(
                    'Usar sugestão (${formatThousandsPtBr(suggestion.targets.kcal)} kcal)',
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _DerivationCell extends StatelessWidget {
  const _DerivationCell({
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.recessedCell,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: tokens.ruleColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.condensedHeader(
              context,
              fontSize: 11,
              letterSpacing: 0.6,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: value,
                    style: AppTextStyles.tabularNumber(context, fontSize: 20),
                  ),
                  TextSpan(
                    text: ' $unit',
                    style: AppTextStyles.condensedHeader(
                      context,
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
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

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.fieldKey,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.label,
    required this.suffix,
    required this.onChanged,
    this.helper,
    this.large = false,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final String label;
  final String suffix;
  final String? helper;
  final bool large;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey,
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(5),
      ],
      onChanged: onChanged,
      style: large
          ? AppTextStyles.tabularNumber(context, fontSize: 28)
          : AppTextStyles.tabularNumber(context, fontSize: 20),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        helperText: helper,
        helperMaxLines: 2,
      ),
    );
  }
}

class _MacroRow extends StatelessWidget {
  const _MacroRow({
    required this.field,
    required this.lampColor,
    required this.primaryInfo,
    required this.secondaryInfo,
  });

  final Widget field;
  final Color lampColor;
  final String primaryInfo;
  final String secondaryInfo;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        SignalLamp(color: lampColor),
        const SizedBox(width: 10),
        Expanded(child: field),
        const SizedBox(width: 12),
        SizedBox(
          width: 104,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                primaryInfo,
                style: AppTextStyles.condensedHeader(context, fontSize: 15),
              ),
              const SizedBox(height: 2),
              Text(
                secondaryInfo,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Barra horizontal da distribuicao de energia entre os macros.
class _MacroSplitBar extends StatelessWidget {
  const _MacroSplitBar({required this.targets});

  final MacroTargets targets;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final shares = [
      (targets.proteinEnergyPercent, tokens.signalEmerald),
      (targets.carbsEnergyPercent, tokens.signalCyan),
      (targets.fatEnergyPercent, colorScheme.tertiary),
    ];

    return Semantics(
      label:
          'Distribuição de energia: proteína ${targets.proteinEnergyPercent.round()}%, '
          'carboidratos ${targets.carbsEnergyPercent.round()}%, '
          'gordura ${targets.fatEnergyPercent.round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: SizedBox(
          height: 8,
          child: Row(
            children: [
              for (final (share, color) in shares)
                if (share > 0)
                  Expanded(
                    flex: (share * 10).round().clamp(1, 1000),
                    child: Container(
                      margin: const EdgeInsets.only(right: 2),
                      color: color,
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
