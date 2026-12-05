import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/core/theme/rank_tiers.dart';

/// Placa tabular padronizada dos 9 Tiers de Rank (Madeira -> Olimpico)
/// no ecossistema NutriHub + Liftoff.
class RankBadge extends StatelessWidget {
  const RankBadge({
    required this.tier,
    super.key,
    this.subdivision,
    this.score,
    this.compact = false,
  });

  final RankTier tier;
  final RankSubdivision? subdivision;
  final int? score;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final label = subdivision == null
        ? tier.labelPtBr.toUpperCase()
        : '${tier.labelPtBr.toUpperCase()} ${subdivision!.roman}';

    final borderColor = isDark
        ? tier.accentColor.withValues(alpha: 0.65)
        : tier.primaryColor;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 10,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: tokens.recessedCell,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 18 : 22,
            height: compact ? 18 : 22,
            decoration: BoxDecoration(
              color: tier.primaryColor,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              Icons.military_tech_rounded,
              size: compact ? 13 : 15,
              color: Colors.white,
            ),
          ),
          SizedBox(width: compact ? 6 : 8),
          Text(
            label,
            style: AppTextStyles.condensedHeader(
              context,
              fontSize: compact ? 13 : 15,
              letterSpacing: 0.6,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          if (score != null) ...[
            SizedBox(width: compact ? 6 : 8),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 5 : 6,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: tokens.panelSurface,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: tokens.ruleColor),
              ),
              child: Text(
                '$score',
                style: AppTextStyles.tabularNumber(
                  context,
                  fontSize: compact ? 12 : 14,
                  color: isDark ? tier.accentColor : tier.primaryColor,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
