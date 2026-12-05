import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Dados de uma linha do quadro tabular de embarque do dia.
final class SplitFlapMetricRowData {
  const SplitFlapMetricRowData({
    required this.label,
    required this.valueText,
    required this.unitText,
    required this.targetText,
    required this.statusLabel,
    required this.statusColor,
    required this.progress,
    this.secondaryProgress,
    this.secondaryColor,
  });

  final String label;
  final String valueText;
  final String unitText;
  final String targetText;
  final String statusLabel;
  final Color statusColor;
  final double progress;
  final double? secondaryProgress;
  final Color? secondaryColor;
}

/// Celula rebaixada estilo split-flap com duas metades tonais, dobradica e numeros tabulares.
class SplitFlapCell extends StatelessWidget {
  const SplitFlapCell({
    required this.valueText,
    super.key,
    this.unitText,
    this.fontSize = 22,
    this.minWidth = 98,
    this.accentColor,
  });

  final String valueText;
  final String? unitText;
  final double fontSize;
  final double minWidth;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final textColor = accentColor ?? Theme.of(context).colorScheme.onSurface;

    return Container(
      constraints: BoxConstraints(minWidth: minWidth, minHeight: 36),
      decoration: BoxDecoration(
        color: tokens.flapBottom,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: tokens.strongRuleColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Column(
              children: [
                Expanded(child: Container(color: tokens.flapTop)),
                Container(height: 1.5, color: tokens.hingeLine),
                Expanded(child: Container(color: tokens.flapBottom)),
              ],
            ),
          ),
          Positioned(
            left: 0,
            child: Container(
              width: 3,
              height: 6,
              color: tokens.strongRuleColor,
            ),
          ),
          Positioned(
            right: 0,
            child: Container(
              width: 3,
              height: 6,
              color: tokens.strongRuleColor,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedSwitcher(
                duration: disableMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  if (disableMotion) {
                    return FadeTransition(opacity: animation, child: child);
                  }
                  final tilt = Tween<double>(begin: 0.38, end: 0.0).animate(
                    animation,
                  );
                  return AnimatedBuilder(
                    animation: tilt,
                    child: FadeTransition(opacity: animation, child: child),
                    builder: (context, childWidget) {
                      return Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.002)
                          ..rotateX(tilt.value),
                        child: childWidget,
                      );
                    },
                  );
                },
                child: Row(
                  key: ValueKey<String>('$valueText-${unitText ?? ''}'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      valueText,
                      style: AppTextStyles.tabularNumber(
                        context,
                        fontSize: fontSize,
                        color: textColor,
                      ),
                    ),
                    if (unitText != null && unitText!.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Text(
                        unitText!,
                        style: AppTextStyles.condensedHeader(
                          context,
                          fontSize: 12,
                          letterSpacing: 0.5,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Quadro pautado principal ("Quadro do Dia") do NutriHub.
class SplitFlapMetricBoard extends StatelessWidget {
  const SplitFlapMetricBoard({
    required this.title,
    required this.subtitle,
    required this.rows,
    super.key,
    this.trailingBadge,
  });

  final String title;
  final String subtitle;
  final List<SplitFlapMetricRowData> rows;
  final Widget? trailingBadge;

  static const double _cellColumnWidth = 108;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    return ConcoursePanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConcourseSectionHeader(
            title: title,
            subtitle: subtitle,
            trailing: trailingBadge,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Text(
                    'INDICADOR',
                    style: AppTextStyles.condensedHeader(
                      context,
                      fontSize: 12,
                      letterSpacing: 0.9,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: _cellColumnWidth,
                  child: Text(
                    'REGISTRO',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.condensedHeader(
                      context,
                      fontSize: 12,
                      letterSpacing: 0.9,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: Text(
                    'REFERÊNCIA',
                    textAlign: TextAlign.right,
                    style: AppTextStyles.condensedHeader(
                      context,
                      fontSize: 12,
                      letterSpacing: 0.9,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          for (var i = 0; i < rows.length; i++) ...[
            _BoardRow(
              row: rows[i],
              cellColumnWidth: _cellColumnWidth,
            ),
            if (i < rows.length - 1)
              Divider(height: 1, thickness: 1, color: tokens.ruleColor),
          ],
        ],
      ),
    );
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({
    required this.row,
    required this.cellColumnWidth,
  });

  final SplitFlapMetricRowData row;
  final double cellColumnWidth;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.condensedHeader(
                    context,
                    fontSize: 15,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: row.progress.clamp(0.0, 1.0),
                    minHeight: row.secondaryProgress != null ? 3 : 4,
                    backgroundColor: tokens.recessedCell,
                    valueColor: AlwaysStoppedAnimation<Color>(row.statusColor),
                  ),
                ),
                if (row.secondaryProgress != null) ...[
                  const SizedBox(height: 2),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: row.secondaryProgress!.clamp(0.0, 1.0),
                      minHeight: 3,
                      backgroundColor: tokens.recessedCell,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        row.secondaryColor ?? tokens.signalCyan,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: cellColumnWidth,
            child: SplitFlapCell(
              valueText: row.valueText,
              unitText: row.unitText,
              fontSize: 21,
              minWidth: cellColumnWidth,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  row.targetText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? row.statusColor.withValues(alpha: 0.14)
                        : tokens.recessedCell,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: row.statusColor.withValues(
                        alpha: isDark ? 0.55 : 0.7,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SignalLamp(color: row.statusColor, size: 6),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          row.statusLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.condensedHeader(
                            context,
                            fontSize: 11,
                            letterSpacing: 0.6,
                            color: row.statusColor,
                          ),
                        ),
                      ),
                    ],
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
