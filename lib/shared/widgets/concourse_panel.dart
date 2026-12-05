import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/core/theme/theme_mode_controller.dart';

/// Painel estrutural com borda fina de 1px sem sombra difusa.
class ConcoursePanel extends StatelessWidget {
  const ConcoursePanel({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(16),
    this.backgroundColor,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    return Material(
      color: backgroundColor ?? tokens.panelSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: borderColor ?? tokens.ruleColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}

/// Cabecalho pautado interno de painel com tipografia condensada em caixa alta.
class ConcourseSectionHeader extends StatelessWidget {
  const ConcourseSectionHeader({
    required this.title,
    super.key,
    this.trailing,
    this.subtitle,
  });

  final String title;
  final Widget? trailing;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tokens = ConcourseThemeTokens.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title.toUpperCase(),
                style: AppTextStyles.condensedHeader(
                  context,
                  fontSize: 17,
                  letterSpacing: 0.9,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Divider(height: 1, thickness: 1, color: tokens.ruleColor),
      ],
    );
  }
}

/// Indicador luminoso quadrado estilo painel de estacao.
class SignalLamp extends StatelessWidget {
  const SignalLamp({
    required this.color,
    super.key,
    this.size = 8,
  });

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Botao compacto (48x48dp) para alternar entre Concourse Slate e Daylight Aluminium.
class ConcourseThemeToggleButton extends ConsumerWidget {
  const ConcourseThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final tokens = ConcourseThemeTokens.of(context);

    return Tooltip(
      message: isDark ? 'Mudar para modo claro' : 'Mudar para modo escuro',
      child: Material(
        color: tokens.recessedCell,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: tokens.ruleColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('theme_toggle_button'),
          onTap: () {
            ref.read(themeModeProvider.notifier).toggleLightDark(brightness);
          },
          child: Container(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 19,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
