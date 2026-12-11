import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/gamification/presentation/widgets/xp_celebration.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

/// Shell adaptativo com barra inferior (<720px) e rail lateral (>=720px).
class AppShellScreen extends StatelessWidget {
  const AppShellScreen({
    required this.navigationShell,
    super.key,
  });

  final StatefulNavigationShell navigationShell;

  void _onSelect(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 720;
        final extendedRail = constraints.maxWidth >= 1040;

        if (useRail) {
          return Scaffold(
            body: Row(
              children: [
                SafeArea(
                  right: false,
                  child: Container(
                    color: tokens.railSurface,
                    child: NavigationRail(
                      selectedIndex: navigationShell.currentIndex,
                      onDestinationSelected: _onSelect,
                      extended: extendedRail,
                      minWidth: 80,
                      minExtendedWidth: 216,
                      leading: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 14, 12, 18),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: tokens.panelSurface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              child: Icon(
                                Icons.eco_rounded,
                                size: 20,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            if (extendedRail) ...[
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'NUTRIHUB',
                                    style: AppTextStyles.condensedHeader(
                                      context,
                                      fontSize: 18,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      SignalLamp(
                                        color: tokens.signalEmerald,
                                        size: 6,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'OFFLINE-FIRST',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                              fontSize: 11,
                                            ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      trailing: const Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: EdgeInsets.only(bottom: 16),
                            child: ConcourseThemeToggleButton(),
                          ),
                        ),
                      ),
                      destinations: const [
                        NavigationRailDestination(
                          icon: Icon(Icons.grid_view_outlined),
                          selectedIcon: Icon(Icons.grid_view_rounded),
                          label: Text('Hoje'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.restaurant_menu_outlined),
                          selectedIcon: Icon(Icons.restaurant_menu_rounded),
                          label: Text('Diário'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.flag_outlined),
                          selectedIcon: Icon(Icons.flag_rounded),
                          label: Text('Metas'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.monitor_weight_outlined),
                          selectedIcon: Icon(Icons.monitor_weight_rounded),
                          label: Text('Corpo'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.shield_outlined),
                          selectedIcon: Icon(Icons.shield_rounded),
                          label: Text('Privacidade'),
                        ),
                      ],
                    ),
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: tokens.ruleColor,
                ),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(child: navigationShell),
                      // Ganho de XP (Modulo 6) no rodape do conteudo.
                      const XpGainBanner(),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          body: navigationShell,
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Ganho de XP (Modulo 6) logo acima da barra.
              const XpGainBanner(),
              Container(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: tokens.ruleColor)),
                ),
                child: NavigationBar(
                  selectedIndex: navigationShell.currentIndex,
                  onDestinationSelected: _onSelect,
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.grid_view_outlined),
                      selectedIcon: Icon(Icons.grid_view_rounded),
                      label: 'Hoje',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.restaurant_menu_outlined),
                      selectedIcon: Icon(Icons.restaurant_menu_rounded),
                      label: 'Diário',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.flag_outlined),
                      selectedIcon: Icon(Icons.flag_rounded),
                      label: 'Metas',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.monitor_weight_outlined),
                      selectedIcon: Icon(Icons.monitor_weight_rounded),
                      label: 'Corpo',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.shield_outlined),
                      selectedIcon: Icon(Icons.shield_rounded),
                      label: 'Privacidade',
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
