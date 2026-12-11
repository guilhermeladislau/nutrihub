import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/core/theme/rank_tiers.dart';
import 'package:nutrihub/features/gamification/application/gamification_engine.dart';
import 'package:nutrihub/features/gamification/domain/gamification_models.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';
import 'package:nutrihub/shared/widgets/rank_badge.dart';
import 'package:nutrihub/shared/widgets/split_flap_metric_board.dart';

/// Barra de XP que anima de [from] ate [to] (0..1).
class XpProgressBar extends StatelessWidget {
  const XpProgressBar({
    required this.to,
    this.from,
    this.height = 8,
    super.key,
  });

  final double? from;
  final double to;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: from ?? to, end: to),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: LinearProgressIndicator(
          value: value.clamp(0.0, 1.0),
          minHeight: height,
          backgroundColor: tokens.recessedCell,
          color: colorScheme.primary,
        ),
      ),
    );
  }
}

/// Faixa "+N XP" sobre a barra de navegacao. Tambem dispara as comemoracoes
/// de nivel e de rank. So existe uma por vez (shell).
class XpGainBanner extends ConsumerStatefulWidget {
  const XpGainBanner({super.key});

  static const visibleFor = Duration(milliseconds: 3800);

  @override
  ConsumerState<XpGainBanner> createState() => _XpGainBannerState();
}

class _XpGainBannerState extends ConsumerState<XpGainBanner> {
  GamificationUpdate? _update;
  Timer? _hideTimer;
  final _celebrations = <GamificationUpdate>[];
  bool _celebrating = false;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _show(GamificationUpdate update) {
    if (update.xpGained > 0) {
      unawaited(HapticFeedback.lightImpact());
      setState(() => _update = update);
      _hideTimer?.cancel();
      _hideTimer = Timer(XpGainBanner.visibleFor, () {
        if (mounted) {
          setState(() => _update = null);
        }
      });
    }
    if (update.leveledUp || update.rankedUp) {
      _celebrations.add(update);
      unawaited(_drainCelebrations());
    }
  }

  Future<void> _drainCelebrations() async {
    if (_celebrating) {
      return;
    }
    _celebrating = true;
    while (_celebrations.isNotEmpty && mounted) {
      final update = _celebrations.removeAt(0);
      unawaited(HapticFeedback.heavyImpact());
      if (update.leveledUp && mounted) {
        await showDialog<void>(
          context: context,
          useRootNavigator: true,
          builder: (_) => LevelUpDialog(level: update.levelAfter),
        );
      }
      if (update.rankedUp && mounted) {
        await showDialog<void>(
          context: context,
          useRootNavigator: true,
          builder: (_) => RankUpDialog(rank: update.rankAfter),
        );
      }
    }
    _celebrating = false;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(gamificationUpdatesProvider, (_, next) {
      final update = next.value;
      if (update != null) {
        _show(update);
      }
    });
    final update = _update;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedSize(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: Alignment.bottomCenter,
      child: update == null
          ? const SizedBox(width: double.infinity)
          : _BannerBody(update: update),
    );
  }
}

class _BannerBody extends StatelessWidget {
  const _BannerBody({required this.update});

  final GamificationUpdate update;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final quests = update.questsCompleted;
    final label = quests.isNotEmpty
        ? quests.first.label
        : update.awards.first.label;
    final from = update.leveledUp ? 0.0 : LevelCurve.progress(update.xpBefore);
    return Material(
      color: tokens.panelSurface,
      child: InkWell(
        key: const Key('xp_gain_banner'),
        onTap: () => unawaited(context.push('/progress')),
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: tokens.ruleColor)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SignalLamp(color: tokens.signalEmerald, size: 8),
                  const SizedBox(width: 8),
                  Text(
                    '+${update.xpGained} XP',
                    key: const Key('xp_gain_amount'),
                    style: AppTextStyles.tabularNumber(
                      context,
                      fontSize: 16,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      key: const Key('xp_gain_label'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'NÍV. ${update.levelAfter}',
                    style: AppTextStyles.condensedHeader(
                      context,
                      fontSize: 13,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              XpProgressBar(
                key: const Key('xp_gain_bar'),
                from: from,
                to: LevelCurve.progress(update.xpAfter),
                height: 6,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Entrada com escala, sem animacao quando o sistema pede menos movimento.
class _CelebrationScale extends StatelessWidget {
  const _CelebrationScale({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1 : 0.7, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: child,
    );
  }
}

class LevelUpDialog extends StatelessWidget {
  const LevelUpDialog({required this.level, super.key});

  final int level;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Dialog(
      key: const Key('level_up_dialog'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'SUBIU DE NÍVEL',
              style: AppTextStyles.condensedHeader(
                context,
                fontSize: 15,
                letterSpacing: 1.4,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            _CelebrationScale(
              child: SplitFlapCell(
                key: const Key('level_up_value'),
                valueText: '$level',
                unitText: 'nível',
                fontSize: 40,
                accentColor: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Constância gera nível: continue registrando do seu jeito.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('level_up_continue'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Continuar'),
            ),
          ],
        ),
      ),
    );
  }
}

class RankUpDialog extends StatelessWidget {
  const RankUpDialog({required this.rank, super.key});

  final RankPosition rank;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Dialog(
      key: const Key('rank_up_dialog'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'NOVO RANK DE CONSTÂNCIA',
              textAlign: TextAlign.center,
              style: AppTextStyles.condensedHeader(
                context,
                fontSize: 15,
                letterSpacing: 1.2,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            _CelebrationScale(
              child: RankBadge(
                tier: rank.tier,
                subdivision: rank.subdivision,
                score: rank.score,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              rank.displayLabel,
              key: const Key('rank_up_label'),
              style: AppTextStyles.condensedHeader(context, fontSize: 24),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('rank_up_continue'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Continuar'),
            ),
          ],
        ),
      ),
    );
  }
}
