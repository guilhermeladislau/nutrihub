import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/features/custom_foods/presentation/screens/custom_food_form_screen.dart';
import 'package:nutrihub/features/custom_foods/presentation/widgets/custom_food_list.dart';
import 'package:nutrihub/features/food_catalog/domain/food.dart';

/// "Meus alimentos": lista, edicao e exclusao dos alimentos personalizados.
class MyFoodsScreen extends ConsumerWidget {
  const MyFoodsScreen({super.key});

  Future<void> _open(BuildContext context, CustomFoodFormArgs args) async {
    final saved = await context.push<Food>('/custom-food', extra: args);
    if (saved != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${saved.displayName} salvo na busca e na voz'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Meus alimentos')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                CustomFoodList(
                  onCreate: () =>
                      unawaited(_open(context, const CustomFoodFormArgs())),
                  onOpen: (food) => unawaited(
                    _open(context, CustomFoodFormArgs(foodId: food.id)),
                  ),
                  trailingFor: (_) => const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
