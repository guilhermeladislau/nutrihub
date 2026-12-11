import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/body_tracking/domain/body_models.dart';
import 'package:nutrihub/features/body_tracking/presentation/controllers/body_providers.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/time/local_day.dart';

/// "80,4" ou "80.4" -> 80.4.
double? parseDecimalPtBr(String text) {
  final cleaned = text.trim().replaceAll(',', '.');
  if (cleaned.isEmpty) {
    return null;
  }
  return double.tryParse(cleaned);
}

final _decimalFormatter = FilteringTextInputFormatter.allow(
  RegExp(r'^\d{0,3}([.,]\d{0,2})?$'),
);

/// Seletor de dia: hoje e os 6 anteriores.
class _DayChips extends StatelessWidget {
  const _DayChips({
    required this.today,
    required this.selected,
    required this.onSelected,
  });

  final DateTime today;
  final DateTime selected;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    // Sao so 7 chips: Row (e nao lista preguicosa) para todos existirem.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Padding(
              padding: EdgeInsets.only(right: i == 6 ? 0 : 6),
              child: ChoiceChip(
                key: Key('body_day_chip_$i'),
                label: Text(
                  LocalDay.relativeLabel(
                    LocalDay.addDays(today, -i),
                    today: today,
                  ),
                ),
                selected: LocalDay.isSameDay(
                  LocalDay.addDays(today, -i),
                  selected,
                ),
                onSelected: (_) => onSelected(LocalDay.addDays(today, -i)),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> showWeightEntrySheet(BuildContext context, {double? lastWeight}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (_) => WeightEntrySheet(lastWeight: lastWeight),
  );
}

class WeightEntrySheet extends ConsumerStatefulWidget {
  const WeightEntrySheet({this.lastWeight, super.key});

  final double? lastWeight;

  @override
  ConsumerState<WeightEntrySheet> createState() => _WeightEntrySheetState();
}

class _WeightEntrySheetState extends ConsumerState<WeightEntrySheet> {
  late final _weight = TextEditingController(
    text: widget.lastWeight == null
        ? ''
        : formatDecimalPtBr(widget.lastWeight!, fractionDigits: 1),
  );
  final _fat = TextEditingController();
  late DateTime _day = ref.read(bodyActionsProvider).today;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _weight.dispose();
    _fat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final weight = parseDecimalPtBr(_weight.text);
    if (weight == null) {
      setState(() => _error = 'Informe o peso em kg.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final point = await ref
          .read(bodyActionsProvider)
          .logWeight(
            day: _day,
            weightKg: weight,
            bodyFatPercent: parseDecimalPtBr(_fat.text),
          );
      if (!mounted) {
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Pesagem salva · tendência '
              '${formatDecimalPtBr(point.trendKg, fractionDigits: 1)} kg',
            ),
          ),
        );
    } on AppException catch (error) {
      setState(() {
        _saving = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.read(bodyActionsProvider).today;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        key: const Key('weight_entry_sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Registrar peso',
            style: AppTextStyles.condensedHeader(context, fontSize: 22),
          ),
          const SizedBox(height: 4),
          Text(
            'Pese-se de manhã, depois do banheiro e antes de comer. Variações '
            'de 1–2 kg entre dias são água; a tendência mostra o real.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          _DayChips(
            today: today,
            selected: _day,
            onSelected: (day) => setState(() => _day = day),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  key: const Key('weight_field'),
                  controller: _weight,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [_decimalFormatter],
                  style: AppTextStyles.tabularNumber(context, fontSize: 28),
                  decoration: InputDecoration(
                    labelText: 'Peso',
                    suffixText: 'kg',
                    errorText: _error,
                  ),
                  onSubmitted: (_) => unawaited(_save()),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextField(
                  key: const Key('body_fat_field'),
                  controller: _fat,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [_decimalFormatter],
                  decoration: const InputDecoration(
                    labelText: '% gordura',
                    hintText: 'opcional',
                    suffixText: '%',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('weight_save_button'),
            onPressed: _saving ? null : () => unawaited(_save()),
            icon: const Icon(Icons.check_rounded),
            label: const Text('Salvar pesagem'),
          ),
        ],
      ),
    );
  }
}

Future<void> showMeasurementsSheet(
  BuildContext context, {
  Map<BodySite, double> previous = const {},
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (_) => MeasurementsSheet(previous: previous),
  );
}

class MeasurementsSheet extends ConsumerStatefulWidget {
  const MeasurementsSheet({this.previous = const {}, super.key});

  /// Ultimos valores, mostrados como dica.
  final Map<BodySite, double> previous;

  @override
  ConsumerState<MeasurementsSheet> createState() => _MeasurementsSheetState();
}

class _MeasurementsSheetState extends ConsumerState<MeasurementsSheet> {
  final _fields = {
    for (final site in BodySite.values) site: TextEditingController(),
  };
  late DateTime _day = ref.read(bodyActionsProvider).today;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final values = <BodySite, double>{};
    for (final MapEntry(key: site, value: controller) in _fields.entries) {
      final value = parseDecimalPtBr(controller.text);
      if (value != null) {
        values[site] = value;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(bodyActionsProvider).logMeasurements(_day, values);
      if (!mounted) {
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${values.length} medidas salvas')),
        );
    } on AppException catch (error) {
      setState(() {
        _saving = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.read(bodyActionsProvider).today;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          key: const Key('measurements_sheet'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Registrar medidas',
              style: AppTextStyles.condensedHeader(context, fontSize: 22),
            ),
            const SizedBox(height: 4),
            Text(
              'Fita métrica justa sem apertar, sempre no mesmo ponto e lado. '
              'Preencha só o que mediu.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            _DayChips(
              today: today,
              selected: _day,
              onSelected: (day) => setState(() => _day = day),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  for (final site in BodySite.values)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: TextField(
                        key: Key('measure_field_${site.key}'),
                        controller: _fields[site],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [_decimalFormatter],
                        decoration: InputDecoration(
                          labelText: site.label,
                          suffixText: 'cm',
                          isDense: true,
                          helperText: widget.previous[site] == null
                              ? null
                              : 'Última: ${formatDecimalPtBr(widget.previous[site]!, fractionDigits: 1)} cm',
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: FilledButton.icon(
                key: const Key('measurements_save_button'),
                onPressed: _saving ? null : () => unawaited(_save()),
                icon: const Icon(Icons.check_rounded),
                label: const Text('Salvar medidas'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
