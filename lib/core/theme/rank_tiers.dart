import 'package:material_ui/material_ui.dart';

/// Os 9 Tiers progressivos unificados do ecossistema NutriHub + Liftoff.
///
/// No MVP nutricional (Modulo 6), vestem o Rank de Constancia Nutricional.
/// Na Fase 3 (Modulo 13), vestem os Ranks de Forca e Grupos Musculares (1-1000).
enum RankTier {
  wood(
    labelPtBr: 'Madeira',
    primaryColor: Color(0xFF8B5E3C),
    accentColor: Color(0xFFC2956E),
    minScore: 1,
    maxScore: 99,
  ),
  bronze(
    labelPtBr: 'Bronze',
    primaryColor: Color(0xFFB45309),
    accentColor: Color(0xFFF59E0B),
    minScore: 100,
    maxScore: 199,
  ),
  silver(
    labelPtBr: 'Prata',
    primaryColor: Color(0xFF64748B),
    accentColor: Color(0xFFCBD5E1),
    minScore: 200,
    maxScore: 299,
  ),
  gold(
    labelPtBr: 'Ouro',
    primaryColor: Color(0xFFD97706),
    accentColor: Color(0xFFFACC15),
    minScore: 300,
    maxScore: 449,
  ),
  platinum(
    labelPtBr: 'Platina',
    primaryColor: Color(0xFF0D9488),
    accentColor: Color(0xFF5EEAD4),
    minScore: 450,
    maxScore: 599,
  ),
  diamond(
    labelPtBr: 'Diamante',
    primaryColor: Color(0xFF2563EB),
    accentColor: Color(0xFF93C5FD),
    minScore: 600,
    maxScore: 749,
  ),
  champion(
    labelPtBr: 'Campeão',
    primaryColor: Color(0xFF7C3AED),
    accentColor: Color(0xFFC4B5FD),
    minScore: 750,
    maxScore: 849,
  ),
  titan(
    labelPtBr: 'Titã',
    primaryColor: Color(0xFFDB2777),
    accentColor: Color(0xFFF9A8D4),
    minScore: 850,
    maxScore: 949,
  ),
  olympic(
    labelPtBr: 'Olímpico',
    primaryColor: Color(0xFF15803D),
    accentColor: Color(0xFFFDE047),
    minScore: 950,
    maxScore: 1000,
  );

  const RankTier({
    required this.labelPtBr,
    required this.primaryColor,
    required this.accentColor,
    required this.minScore,
    required this.maxScore,
  });

  final String labelPtBr;
  final Color primaryColor;
  final Color accentColor;
  final int minScore;
  final int maxScore;

  int get span => (maxScore - minScore) + 1;
}

/// Sub-divisao progressiva dentro de cada Tier (I -> II -> III).
enum RankSubdivision {
  i('I'),
  ii('II'),
  iii('III');

  const RankSubdivision(this.roman);

  final String roman;
}

/// Posicao completa de Rank calculada a partir de uma pontuacao `1-1000`.
final class RankPosition {
  const RankPosition({
    required this.score,
    required this.tier,
    required this.subdivision,
    required this.progressInTier,
  });

  /// Converte qualquer pontuacao padronizada para a escala unificada `1-1000`.
  factory RankPosition.fromScore(int rawScore) {
    final score = rawScore.clamp(1, 1000);
    final tier = RankTier.values.firstWhere(
      (candidate) => score >= candidate.minScore && score <= candidate.maxScore,
      orElse: () => RankTier.wood,
    );

    final offset = score - tier.minScore;
    final ratio = tier.span <= 1 ? 1.0 : offset / (tier.span - 1);

    final subdivision = switch (ratio) {
      < 1 / 3 => RankSubdivision.i,
      < 2 / 3 => RankSubdivision.ii,
      _ => RankSubdivision.iii,
    };

    return RankPosition(
      score: score,
      tier: tier,
      subdivision: subdivision,
      progressInTier: ratio.clamp(0.0, 1.0),
    );
  }

  final int score;
  final RankTier tier;
  final RankSubdivision subdivision;
  final double progressInTier;

  String get displayLabel => '${tier.labelPtBr} ${subdivision.roman}';
}
