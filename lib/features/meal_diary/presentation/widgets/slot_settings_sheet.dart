import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/meal_diary/domain/meal_models.dart';
import 'package:nutrihub/features/meal_diary/presentation/controllers/diary_providers.dart';

Future<void> showSlotSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const SlotSettingsSheet(),
  );
}

/// Personaliza as refeicoes do dia: renomear e mostrar/ocultar.
class SlotSettingsSheet extends ConsumerWidget {
  const SlotSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slots = ref.watch(mealSlotsProvider).value ?? const <MealSlot>[];
    final enabledCount = slots.where((s) => s.isEnabled).length;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Refeições do dia',
              style: AppTextStyles.condensedHeader(context, fontSize: 22),
            ),
            const SizedBox(height: 4),
            Text(
              'Renomeie ou oculte refeições. Registros antigos não são apagados.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            for (final slot in slots)
              _SlotRow(
                key: ValueKey(slot.id),
                slot: slot,
                canDisable: !slot.isEnabled || enabledCount > 1,
              ),
          ],
        ),
      ),
    );
  }
}

class _SlotRow extends ConsumerStatefulWidget {
  const _SlotRow({required this.slot, required this.canDisable, super.key});

  final MealSlot slot;
  final bool canDisable;

  @override
  ConsumerState<_SlotRow> createState() => _SlotRowState();
}

class _SlotRowState extends ConsumerState<_SlotRow> {
  late final TextEditingController _name = TextEditingController(
    text: widget.slot.name,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _update(MealSlot slot) async {
    try {
      await ref.read(diaryActionsProvider).updateSlot(slot);
    } on AppException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final slot = widget.slot;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: Key('slot_name_field_${slot.key}'),
              controller: _name,
              enabled: slot.isEnabled,
              maxLength: 60,
              decoration: const InputDecoration(counterText: ''),
              onSubmitted: (value) =>
                  unawaited(_update(slot.copyWith(name: value))),
              onTapOutside: (_) {
                if (_name.text.trim() != slot.name) {
                  unawaited(_update(slot.copyWith(name: _name.text)));
                }
              },
            ),
          ),
          const SizedBox(width: 8),
          Switch(
            key: Key('slot_enabled_switch_${slot.key}'),
            value: slot.isEnabled,
            onChanged: widget.canDisable
                ? (value) => unawaited(_update(slot.copyWith(isEnabled: value)))
                : null,
          ),
        ],
      ),
    );
  }
}
