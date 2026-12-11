import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fecha os modais de comemoracao (nivel/rank) do Modulo 6, se abertos.
/// Devolve quantos foram fechados.
Future<int> dismissCelebrations(WidgetTester tester) async {
  var closed = 0;
  for (var i = 0; i < 4; i++) {
    final level = find.byKey(const Key('level_up_continue'));
    final rank = find.byKey(const Key('rank_up_continue'));
    final target = level.evaluate().isNotEmpty
        ? level
        : rank.evaluate().isNotEmpty
        ? rank
        : null;
    if (target == null) {
      break;
    }
    await tester.tap(target);
    await tester.pumpAndSettle();
    closed++;
  }
  return closed;
}
