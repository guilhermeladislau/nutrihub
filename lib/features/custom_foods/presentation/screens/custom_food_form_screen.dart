import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/custom_foods/domain/custom_food_draft.dart';
import 'package:nutrihub/features/custom_foods/presentation/controllers/custom_food_providers.dart';
import 'package:nutrihub/features/food_catalog/data/food_catalog_repository.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';
import 'package:nutrihub/features/voice_logging/data/voice_recorder.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Argumentos da rota `/custom-food` (novo ou edicao).
final class CustomFoodFormArgs {
  const CustomFoodFormArgs({this.foodId, this.initialName, this.barcode});

  final String? foodId;
  final String? initialName;
  final String? barcode;
}

/// Cadastro de alimento personalizado: formulario com preenchimento por
/// frase (offline), fala ou foto do rotulo (IA). Devolve o [Food] salvo.
class CustomFoodFormScreen extends ConsumerStatefulWidget {
  const CustomFoodFormScreen({
    super.key,
    this.args = const CustomFoodFormArgs(),
  });

  final CustomFoodFormArgs args;

  @override
  ConsumerState<CustomFoodFormScreen> createState() =>
      _CustomFoodFormScreenState();
}

enum _Field {
  name('name'),
  brand('brand'),
  serving('serving'),
  kcal('kcal'),
  carbs('carbs'),
  protein('protein'),
  fat('fat'),
  saturated('saturated'),
  fiber('fiber'),
  sodium('sodium');

  const _Field(this.key);

  final String key;
}

class _CustomFoodFormScreenState extends ConsumerState<CustomFoodFormScreen> {
  final _controllers = {
    for (final field in _Field.values) field: TextEditingController(),
  };
  final _phrase = TextEditingController();

  ServingUnit _unit = ServingUnit.porcao;
  bool _liquid = false;
  String? _barcode;

  Map<String, String> _errors = const {};
  bool _saving = false;
  bool _loading = false;

  String? _busyLabel;
  AppException? _aiError;
  bool? _filledByAi;

  VoiceRecorder? _recorder;
  Timer? _recordLimit;

  bool get _editing => widget.args.foodId != null;

  @override
  void initState() {
    super.initState();
    _barcode = widget.args.barcode;
    final name = widget.args.initialName?.trim();
    if (name != null && name.isNotEmpty) {
      _controllers[_Field.name]!.text =
          name[0].toUpperCase() + name.substring(1);
    }
    for (final controller in _controllers.values) {
      controller.addListener(_onChanged);
    }
    if (_editing) {
      unawaited(_loadExisting());
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _phrase.dispose();
    _recordLimit?.cancel();
    unawaited(_recorder?.dispose());
    super.dispose();
  }

  void _onChanged() => setState(() {});

  Future<void> _loadExisting() async {
    setState(() => _loading = true);
    final food = await ref
        .read(foodCatalogRepositoryProvider)
        .getFood(widget.args.foodId!);
    if (!mounted) {
      return;
    }
    setState(() => _loading = false);
    if (food != null) {
      _fill(CustomFoodDraft.fromFood(food), replace: true);
    }
  }

  CustomFoodDraft get _draft {
    double? read(_Field field) => parseDecimalPtBr(_controllers[field]!.text);
    final brand = _controllers[_Field.brand]!.text.trim();
    return CustomFoodDraft(
      name: _controllers[_Field.name]!.text.trim(),
      brand: brand.isEmpty ? null : brand,
      barcode: _barcode,
      servingUnit: _unit,
      servingGrams: read(_Field.serving),
      isLiquid: _liquid,
      kcal: read(_Field.kcal),
      carbsG: read(_Field.carbs),
      proteinG: read(_Field.protein),
      fatG: read(_Field.fat),
      saturatedFatG: read(_Field.saturated),
      fiberG: read(_Field.fiber),
      sodiumMg: read(_Field.sodium),
    );
  }

  static String _fmt(double? value) => value == null
      ? ''
      : formatCompactDecimalPtBr(value, maxFractionDigits: 1);

  void _fill(CustomFoodDraft incoming, {bool replace = false}) {
    final next = replace ? incoming : _draft.mergeFrom(incoming);
    _controllers[_Field.name]!.text = next.name;
    _controllers[_Field.brand]!.text = next.brand ?? '';
    _controllers[_Field.serving]!.text = _fmt(next.servingGrams);
    _controllers[_Field.kcal]!.text = _fmt(next.kcal);
    _controllers[_Field.carbs]!.text = _fmt(next.carbsG);
    _controllers[_Field.protein]!.text = _fmt(next.proteinG);
    _controllers[_Field.fat]!.text = _fmt(next.fatG);
    _controllers[_Field.saturated]!.text = _fmt(next.saturatedFatG);
    _controllers[_Field.fiber]!.text = _fmt(next.fiberG);
    _controllers[_Field.sodium]!.text = _fmt(next.sodiumMg);
    setState(() {
      _unit = next.servingUnit;
      _liquid = next.isLiquid;
      _barcode = next.barcode;
      if (_errors.isNotEmpty) {
        _errors = _draft.validate();
      }
    });
  }

  Future<void> _runAi(String label, Future<AiFill> Function() task) async {
    setState(() {
      _busyLabel = label;
      _aiError = null;
    });
    try {
      final result = await task();
      if (!mounted) {
        return;
      }
      _fill(result.draft);
      setState(() => _filledByAi = result.fromAi);
    } on AppException catch (error) {
      if (mounted) {
        setState(() => _aiError = error);
      }
    } finally {
      if (mounted) {
        setState(() => _busyLabel = null);
      }
    }
  }

  void _applyPhrase() {
    final text = _phrase.text.trim();
    if (text.isEmpty || _busyLabel != null) {
      return;
    }
    FocusScope.of(context).unfocus();
    unawaited(
      _runAi(
        'Lendo a frase…',
        () => ref.read(customFoodActionsProvider).fromPhrase(text),
      ),
    );
  }

  Future<void> _toggleRecording() async {
    final actions = ref.read(customFoodActionsProvider);
    final recorder = _recorder;
    if (recorder != null) {
      _recordLimit?.cancel();
      setState(() => _recorder = null);
      final wav = await recorder.stop();
      unawaited(recorder.dispose());
      if (!mounted) {
        return;
      }
      await _runAi('Entendendo a fala…', () => actions.fromAudio(wav));
      return;
    }
    final blocked = actions.aiBlocker();
    if (blocked != null) {
      setState(() => _aiError = blocked);
      return;
    }
    final next = ref.read(voiceRecorderFactoryProvider)();
    try {
      await next.start();
    } on AppException catch (error) {
      unawaited(next.dispose());
      if (mounted) {
        setState(() => _aiError = error);
      }
      return;
    }
    if (!mounted) {
      unawaited(next.cancel());
      return;
    }
    unawaited(HapticFeedback.lightImpact());
    setState(() {
      _recorder = next;
      _aiError = null;
    });
    _recordLimit = Timer(const Duration(seconds: 30), () {
      if (mounted && _recorder == next) {
        unawaited(_toggleRecording());
      }
    });
  }

  Future<void> _scanLabel() async {
    final actions = ref.read(customFoodActionsProvider);
    final blocked = actions.aiBlocker();
    if (blocked != null) {
      setState(() => _aiError = blocked);
      return;
    }
    final source = ref.read(labelPhotoSourceProvider);
    var fromCamera = false;
    if (source.supportsCamera) {
      final choice = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Enquadre só a tabela nutricional, reta e sem reflexo.',
                ),
              ),
              ListTile(
                key: const Key('label_from_camera'),
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Tirar foto'),
                onTap: () => Navigator.of(context).pop(true),
              ),
              ListTile(
                key: const Key('label_from_gallery'),
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Escolher da galeria'),
                onTap: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      );
      if (choice == null) {
        return;
      }
      fromCamera = choice;
    }
    final bytes = await source.pick(fromCamera: fromCamera);
    if (bytes == null || !mounted) {
      return;
    }
    await _runAi('Lendo a tabela nutricional…', () => actions.fromLabel(bytes));
  }

  Future<void> _grantConsent() async {
    final ok = await ref.read(customFoodActionsProvider).grantAiConsent();
    if (ok && mounted) {
      setState(() => _aiError = null);
    }
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final draft = _draft;
    final errors = draft.validate();
    setState(() => _errors = errors);
    if (errors.isNotEmpty) {
      return;
    }
    final check = draft.energyCheck;
    if (check != null && !check.isConsistent) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const Key('custom_food_energy_dialog'),
          title: const Text('As calorias não batem'),
          content: Text(
            'Pelos macros, a porção teria ${check.computedKcal.round()} kcal, '
            'mas está ${check.declaredKcal.round()} kcal. Confira os números '
            'do rótulo (kcal, não kJ).',
          ),
          actions: [
            TextButton(
              key: const Key('custom_food_energy_review'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Revisar'),
            ),
            TextButton(
              key: const Key('custom_food_energy_save_anyway'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Salvar assim'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) {
        return;
      }
    }
    setState(() => _saving = true);
    try {
      final food = await ref
          .read(customFoodActionsProvider)
          .save(draft, foodId: widget.args.foodId);
      if (mounted) {
        context.pop(food);
      }
    } on AppException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir alimento?'),
        content: const Text(
          'Ele sai da busca e da voz. Refeições já registradas continuam '
          'com os valores de quando foram salvas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            key: const Key('custom_food_delete_confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await ref.read(customFoodActionsProvider).delete(widget.args.foodId!);
    if (mounted) {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Editar alimento' : 'Novo alimento'),
        actions: [
          if (_editing)
            IconButton(
              key: const Key('custom_food_delete_button'),
              tooltip: 'Excluir alimento',
              onPressed: () => unawaited(_delete()),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
                    key: const Key('custom_food_form'),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _quickFillPanel(context),
                        const SizedBox(height: 12),
                        _identityPanel(context),
                        const SizedBox(height: 12),
                        _servingPanel(context),
                        const SizedBox(height: 12),
                        _nutrientsPanel(context),
                      ],
                    ),
                  ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            key: const Key('custom_food_save_button'),
            onPressed: _saving || _loading ? null : () => unawaited(_save()),
            icon: const Icon(Icons.check_rounded),
            label: Text(_editing ? 'Salvar alterações' : 'Salvar alimento'),
          ),
        ),
      ),
    );
  }

  Widget _quickFillPanel(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final busy = _busyLabel != null;
    final recording = _recorder != null;
    final error = _aiError;

    return ConcoursePanel(
      key: const Key('custom_food_quick_fill'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(
            title: 'Preencher rápido',
            subtitle: 'Fotografe a tabela nutricional ou fale os valores.',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('custom_food_label_button'),
                  onPressed: busy || recording
                      ? null
                      : () => unawaited(_scanLabel()),
                  icon: const Icon(Icons.document_scanner_outlined),
                  label: const Text('Foto do rótulo'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: recording
                    ? FilledButton.icon(
                        key: const Key('custom_food_record_button'),
                        onPressed: () => unawaited(_toggleRecording()),
                        icon: const Icon(Icons.stop_rounded),
                        label: const Text('Parar'),
                      )
                    : OutlinedButton.icon(
                        key: const Key('custom_food_record_button'),
                        onPressed: busy
                            ? null
                            : () => unawaited(_toggleRecording()),
                        icon: const Icon(Icons.mic_none_rounded),
                        label: const Text('Ditar'),
                      ),
              ),
            ],
          ),
          if (recording) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                SignalLamp(color: tokens.signalAmber),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Gravando: diga nome, porção, calorias e macros.',
                    style: textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const Key('custom_food_phrase_field'),
            controller: _phrase,
            minLines: 2,
            maxLines: 4,
            maxLength: 600,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _applyPhrase(),
            decoration: InputDecoration(
              labelText: 'Ou escreva a frase',
              hintText:
                  'Ex.: pão artesanal, fatia de 50 g, 130 kcal, 25 de '
                  'carboidrato, 4 de proteína e 1 de gordura',
              counterText: '',
              suffixIcon: IconButton(
                key: const Key('custom_food_phrase_apply'),
                tooltip: 'Preencher pela frase',
                onPressed: busy ? null : _applyPhrase,
                icon: const Icon(Icons.auto_fix_high_rounded),
              ),
            ),
          ),
          if (busy) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              key: const Key('custom_food_ai_progress'),
              color: colorScheme.primary,
              backgroundColor: tokens.recessedCell,
            ),
            const SizedBox(height: 6),
            Text(_busyLabel!, style: textTheme.bodySmall),
          ],
          if (error != null) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: SignalLamp(color: tokens.signalAmber),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    error.message,
                    key: const Key('custom_food_ai_error'),
                    style: textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                ),
              ],
            ),
            if (error.code == 'custom_food_ai_consent')
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('custom_food_ai_consent_button'),
                  onPressed: () => unawaited(_grantConsent()),
                  child: const Text('Autorizar IA efêmera'),
                ),
              ),
          ],
          if (_filledByAi != null && !busy && error == null) ...[
            const SizedBox(height: 10),
            Row(
              key: const Key('custom_food_ai_notice'),
              children: [
                SignalLamp(color: tokens.signalCyan),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _filledByAi!
                        ? 'Preenchido pela IA: confira com o rótulo antes de '
                              'salvar.'
                        : 'Preenchido pela frase: confira antes de salvar.',
                    style: textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _field(
    _Field field, {
    required String label,
    String? suffix,
    bool decimal = true,
    String? helper,
  }) {
    return TextField(
      key: Key('custom_food_${field.key}_field'),
      controller: _controllers[field],
      keyboardType: decimal
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      textCapitalization: decimal
          ? TextCapitalization.none
          : TextCapitalization.sentences,
      inputFormatters: decimal
          ? [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))]
          : null,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        helperText: helper,
        errorText: _errors[field.key],
        errorMaxLines: 2,
      ),
    );
  }

  Widget _identityPanel(BuildContext context) {
    return ConcoursePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(title: 'Alimento'),
          const SizedBox(height: 12),
          _field(
            _Field.name,
            label: 'Nome',
            decimal: false,
            helper: 'Como você vai falar: "pão da padaria do Zé"',
          ),
          const SizedBox(height: 12),
          _field(
            _Field.brand,
            label: 'Marca ou local (opcional)',
            decimal: false,
          ),
          if (_barcode != null) ...[
            const SizedBox(height: 8),
            Text(
              'Código de barras $_barcode',
              key: const Key('custom_food_barcode'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Widget _servingPanel(BuildContext context) {
    final measure = _liquid ? 'ml' : 'g';
    return ConcoursePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(
            title: 'Porção',
            subtitle: 'Como no rótulo: os valores abaixo são desta porção.',
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DropdownButtonFormField<ServingUnit>(
                  key: const Key('custom_food_unit_dropdown'),
                  initialValue: _unit,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Medida'),
                  items: [
                    for (final unit in ServingUnit.values)
                      DropdownMenuItem(
                        value: unit,
                        child: Text('1 ${unit.label}'),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _unit = value ?? ServingUnit.porcao),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 120,
                child: _field(_Field.serving, label: 'Pesa', suffix: measure),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            key: const Key('custom_food_liquid_switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Líquido (medido em ml)'),
            value: _liquid,
            onChanged: (value) => setState(() => _liquid = value),
          ),
        ],
      ),
    );
  }

  Widget _nutrientsPanel(BuildContext context) {
    final draft = _draft;
    return ConcoursePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ConcourseSectionHeader(title: 'Valores por porção'),
          const SizedBox(height: 12),
          _field(_Field.kcal, label: 'Energia', suffix: 'kcal'),
          const SizedBox(height: 12),
          _pair(
            _field(_Field.carbs, label: 'Carboidratos', suffix: 'g'),
            _field(_Field.protein, label: 'Proteínas', suffix: 'g'),
          ),
          const SizedBox(height: 12),
          _pair(
            _field(_Field.fat, label: 'Gorduras totais', suffix: 'g'),
            _field(_Field.saturated, label: 'Saturadas', suffix: 'g'),
          ),
          const SizedBox(height: 12),
          _pair(
            _field(_Field.fiber, label: 'Fibras', suffix: 'g'),
            _field(_Field.sodium, label: 'Sódio', suffix: 'mg'),
          ),
          const SizedBox(height: 14),
          _EnergyCheckLine(
            check: draft.energyCheck,
            onUseComputed: (kcal) =>
                _controllers[_Field.kcal]!.text = _fmt(kcal.roundToDouble()),
          ),
          _Per100Preview(draft: draft),
        ],
      ),
    );
  }

  Widget _pair(Widget a, Widget b) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ],
    );
  }
}

/// 4 x carboidrato + 4 x proteina + 9 x gordura contra a energia informada.
class _EnergyCheckLine extends StatelessWidget {
  const _EnergyCheckLine({required this.check, required this.onUseComputed});

  final EnergyCheck? check;
  final ValueChanged<double> onUseComputed;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final check = this.check;
    if (check == null) {
      return Text(
        'Preencha energia e macros para conferir a conta 4·C + 4·P + 9·G.',
        key: const Key('custom_food_energy_check'),
        style: textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    }
    final ok = check.isConsistent;
    final computed = check.computedKcal.round();
    return Column(
      key: const Key('custom_food_energy_check'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SignalLamp(color: ok ? tokens.signalEmerald : tokens.signalAmber),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                ok
                    ? 'Pelos macros: $computed kcal. Bate com o informado.'
                    : 'Pelos macros: $computed kcal, diferença de '
                          '${check.difference.abs().round()} kcal. Confira.',
                key: Key('custom_food_energy_${ok ? 'ok' : 'warn'}'),
                style: textTheme.bodySmall,
              ),
            ),
            if (!ok)
              TextButton(
                key: const Key('custom_food_use_computed_kcal'),
                onPressed: () => onUseComputed(check.computedKcal),
                child: Text('Usar $computed'),
              ),
          ],
        ),
      ],
    );
  }
}

class _Per100Preview extends StatelessWidget {
  const _Per100Preview({required this.draft});

  final CustomFoodDraft draft;

  @override
  Widget build(BuildContext context) {
    final grams = draft.servingGrams;
    if (grams == null || grams <= 0 || draft.kcal == null) {
      return const SizedBox.shrink();
    }
    final tokens = ConcourseThemeTokens.of(context);
    double per100(double? v) => (v ?? 0) * 100 / grams;
    String g(double? v) =>
        formatCompactDecimalPtBr(per100(v), maxFractionDigits: 1);
    return Container(
      key: const Key('custom_food_per100'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.recessedCell,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.ruleColor),
      ),
      child: Text(
        'Por 100 ${draft.isLiquid ? 'ml' : 'g'}: '
        '${per100(draft.kcal).round()} kcal · C ${g(draft.carbsG)} · '
        'P ${g(draft.proteinG)} · G ${g(draft.fatG)}',
        style: AppTextStyles.tabularNumber(context, fontSize: 13),
      ),
    );
  }
}
