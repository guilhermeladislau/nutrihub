import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/meal_diary/domain/nutrition_summary.dart';
import 'package:nutrihub/shared/formatting/number_format.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Cor neutra/positiva do saldo: nunca vermelho (oscilacao de 10% e normal).
Color energyStatusColor(BuildContext context, EnergyBalanceStatus status) {
  final tokens = ConcourseThemeTokens.of(context);
  return switch (status) {
    EnergyBalanceStatus.open => tokens.strongRuleColor,
    EnergyBalanceStatus.underway => tokens.signalCyan,
    EnergyBalanceStatus.balanced => tokens.signalEmerald,
    EnergyBalanceStatus.above => tokens.signalAmber,
  };
}

/// Anel central: consumido x meta x restante.
class CalorieRingPanel extends StatelessWidget {
  const CalorieRingPanel({
    required this.consumedKcal,
    required this.targetKcal,
    required this.isReferenceTarget,
    super.key,
  });

  final double consumedKcal;
  final int targetKcal;
  final bool isReferenceTarget;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final status = EnergyBalanceStatus.classify(
      consumedKcal: consumedKcal,
      targetKcal: targetKcal.toDouble(),
    );
    final color = energyStatusColor(context, status);
    final consumed = consumedKcal.round();
    final remaining = targetKcal - consumed;
    final progress = targetKcal <= 0 ? 0.0 : consumedKcal / targetKcal;

    final centerValue = remaining >= 0
        ? formatThousandsPtBr(remaining)
        : '+${formatThousandsPtBr(-remaining)}';
    final centerLabel = remaining >= 0 ? 'RESTANTES' : 'ACIMA DA META';

    return ConcoursePanel(
      key: const Key('calorie_ring_panel'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConcourseSectionHeader(
            title: 'Saldo do Dia',
            subtitle: isReferenceTarget
                ? 'Meta de referência até o perfil carregar'
                : 'Consumido, meta e quanto ainda cabe hoje',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SignalLamp(color: color),
                const SizedBox(width: 6),
                Text(
                  status.label,
                  key: const Key('energy_status_label'),
                  style: AppTextStyles.condensedHeader(
                    context,
                    fontSize: 12,
                    color: color == tokens.strongRuleColor
                        ? colorScheme.onSurfaceVariant
                        : color,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: SizedBox.square(
              dimension: 196,
              child: Semantics(
                label:
                    'Consumido ${formatThousandsPtBr(consumed)} de '
                    '${formatThousandsPtBr(targetKcal)} quilocalorias',
                child: CustomPaint(
                  painter: _RingPainter(
                    progress: progress,
                    trackColor: tokens.recessedCell,
                    ruleColor: tokens.ruleColor,
                    color: color,
                    overflowColor: tokens.signalAmber,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          centerValue,
                          key: const Key('ring_remaining_value'),
                          style: AppTextStyles.tabularNumber(
                            context,
                            fontSize: 40,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          centerLabel,
                          style: AppTextStyles.condensedHeader(
                            context,
                            fontSize: 12,
                            letterSpacing: 1,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          'KCAL',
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
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _RingFigure(
                  label: 'Consumido',
                  value: formatThousandsPtBr(consumed),
                  valueKey: const Key('ring_consumed_value'),
                ),
              ),
              Container(width: 1, height: 36, color: tokens.ruleColor),
              Expanded(
                child: _RingFigure(
                  label: isReferenceTarget ? 'Referência' : 'Meta',
                  value: formatThousandsPtBr(targetKcal),
                  valueKey: const Key('ring_target_value'),
                ),
              ),
            ],
          ),
          if (status == EnergyBalanceStatus.above) ...[
            const SizedBox(height: 10),
            Text(
              'Dias acima da meta fazem parte. O que conta é a média da semana.',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RingFigure extends StatelessWidget {
  const _RingFigure({
    required this.label,
    required this.value,
    required this.valueKey,
  });

  final String label;
  final String value;
  final Key valueKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          key: valueKey,
          style: AppTextStyles.tabularNumber(context, fontSize: 22),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.ruleColor,
    required this.color,
    required this.overflowColor,
  });

  final double progress;
  final Color trackColor;
  final Color ruleColor;
  final Color color;
  final Color overflowColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 16.0;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - stroke / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);
    const start = -math.pi / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    canvas.drawCircle(
      center,
      radius + stroke / 2 + 2,
      Paint()
        ..color = ruleColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    final main = progress.clamp(0.0, 1.0);
    if (main > 0) {
      canvas.drawArc(
        rect,
        start,
        2 * math.pi * main,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.butt,
      );
    }

    // Excedente como segunda volta fina, em ambar (nunca vermelho).
    final extra = (progress - 1).clamp(0.0, 1.0);
    if (extra > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius - stroke / 2 - 5),
        start,
        2 * math.pi * extra,
        false,
        Paint()
          ..color = overflowColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) {
    return old.progress != progress ||
        old.color != color ||
        old.trackColor != trackColor;
  }
}
