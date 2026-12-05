import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/core/theme/rank_tiers.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';
import 'package:nutrihub/shared/widgets/rank_badge.dart';
import 'package:nutrihub/shared/widgets/split_flap_metric_board.dart';

/// Vitrine do Design System unificado dos 9 Tiers de Rank (Madeira -> Olimpico).
class RanksShowcaseScreen extends StatefulWidget {
  const RanksShowcaseScreen({super.key});

  @override
  State<RanksShowcaseScreen> createState() => _RanksShowcaseScreenState();
}

class _RanksShowcaseScreenState extends State<RanksShowcaseScreen> {
  double _previewScore = 360;

  @override
  Widget build(BuildContext context) {
    final currentPosition = RankPosition.fromScore(_previewScore.round());
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final showThemeAction = MediaQuery.sizeOf(context).width < 720;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sistema de 9 Ranks'),
        actions: [
          if (showThemeAction)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: ConcourseThemeToggleButton(),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConcoursePanel(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const ConcourseSectionHeader(
                          title: 'Escada Unificada (Dieta + Treino)',
                          subtitle:
                              'A mesma escala unificada (1–1000) acompanha sua constância nutricional e sua evolução de força e grupos musculares.',
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            RankBadge(
                              tier: currentPosition.tier,
                              subdivision: currentPosition.subdivision,
                            ),
                            SplitFlapCell(
                              valueText: '${currentPosition.score}',
                              unitText: '/ 1000',
                              fontSize: 24,
                              minWidth: 118,
                              accentColor: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? currentPosition.tier.accentColor
                                  : currentPosition.tier.primaryColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            for (final sub in RankSubdivision.values) ...[
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: sub == currentPosition.subdivision
                                        ? currentPosition.tier.primaryColor
                                            .withValues(alpha: 0.22)
                                        : tokens.recessedCell,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: sub == currentPosition.subdivision
                                          ? currentPosition.tier.primaryColor
                                          : tokens.ruleColor,
                                    ),
                                  ),
                                  child: Text(
                                    'DIVISÃO ${sub.roman}',
                                    textAlign: TextAlign.center,
                                    style: AppTextStyles.condensedHeader(
                                      context,
                                      fontSize: 12,
                                      color: sub == currentPosition.subdivision
                                          ? colorScheme.onSurface
                                          : colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                              if (sub != RankSubdivision.iii)
                                const SizedBox(width: 8),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Simular pontuação (1–1000)',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            Text(
                              '1 • 1000',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ],
                        ),
                        Slider(
                          value: _previewScore,
                          min: 1,
                          max: 1000,
                          divisions: 999,
                          label: '${currentPosition.score} pts',
                          onChanged: (value) {
                            setState(() {
                              _previewScore = value;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ConcoursePanel(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const ConcourseSectionHeader(
                          title: 'Tabela dos 9 Tiers Progressivos',
                        ),
                        for (var i = 0; i < RankTier.values.length; i++) ...[
                          _TierBoardRow(
                            index: i + 1,
                            tier: RankTier.values[i],
                            isActive: RankTier.values[i] == currentPosition.tier,
                            activeSubdivision:
                                RankTier.values[i] == currentPosition.tier
                                ? currentPosition.subdivision
                                : null,
                          ),
                          if (i < RankTier.values.length - 1)
                            Divider(
                              height: 1,
                              thickness: 1,
                              color: tokens.ruleColor,
                            ),
                        ],
                      ],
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

class _TierBoardRow extends StatelessWidget {
  const _TierBoardRow({
    required this.index,
    required this.tier,
    required this.isActive,
    this.activeSubdivision,
  });

  final int index;
  final RankTier tier;
  final bool isActive;
  final RankSubdivision? activeSubdivision;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final code = index.toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      color: isActive
          ? tier.primaryColor.withValues(alpha: 0.14)
          : Colors.transparent,
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              code,
              style: AppTextStyles.tabularNumber(
                context,
                fontSize: 15,
                color: isActive
                    ? colorScheme.onSurface
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          RankBadge(
            tier: tier,
            subdivision: activeSubdivision,
            compact: true,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isActive && activeSubdivision != null
                  ? 'Nível ativo'
                  : 'I • II • III',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isActive
                    ? colorScheme.onSurface
                    : colorScheme.onSurfaceVariant,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: tokens.recessedCell,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: isActive ? tier.primaryColor : tokens.ruleColor,
              ),
            ),
            child: Text(
              '${tier.minScore}–${tier.maxScore}',
              style: AppTextStyles.tabularNumber(
                context,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
