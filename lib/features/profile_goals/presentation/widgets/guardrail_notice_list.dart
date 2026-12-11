import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/profile_goals/domain/goal_guardrails.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Lista de avisos educativos de metas, sem vermelho nem tom punitivo.
///
/// `info` usa lampada ciano; `caution` e `blocked` usam ambar. O nivel
/// `blocked` ganha moldura ambar e explica por que nao e possivel salvar.
class GuardrailNoticeList extends StatelessWidget {
  const GuardrailNoticeList({required this.notices, super.key});

  final List<GuardrailNotice> notices;

  @override
  Widget build(BuildContext context) {
    if (notices.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < notices.length; i++) ...[
          _GuardrailNoticeTile(notice: notices[i]),
          if (i < notices.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _GuardrailNoticeTile extends StatelessWidget {
  const _GuardrailNoticeTile({required this.notice});

  final GuardrailNotice notice;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final lampColor = notice.severity == GuardrailSeverity.info
        ? tokens.signalCyan
        : tokens.signalAmber;
    final isBlocked = notice.blocksSaving;

    return Semantics(
      container: true,
      liveRegion: isBlocked,
      child: Container(
        key: Key('guardrail_${notice.code}'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tokens.recessedCell,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isBlocked ? tokens.signalAmber : tokens.ruleColor,
            width: isBlocked ? 1.5 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: SignalLamp(color: lampColor),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          notice.title,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (isBlocked)
                        Text(
                          'AJUSTE PARA SALVAR',
                          style: AppTextStyles.condensedHeader(
                            context,
                            fontSize: 12,
                            color: tokens.signalAmber,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    notice.message,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
