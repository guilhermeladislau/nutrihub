import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/router/app_router.dart';
import 'package:nutrihub/core/sync/sync_engine.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/core/theme/theme_mode_controller.dart';

/// Widget raiz do NutriHub com tema claro/escuro, roteamento e SyncEngine ativos.
class NutriHubApp extends ConsumerWidget {
  const NutriHubApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Mantem o SyncEngine inicializado para escutar transicoes de rede.
    ref.watch(syncEngineProvider);
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'NutriHub',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
      // Componentes do Material (calendario, dicas, botoes padrao) em pt-BR.
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}
