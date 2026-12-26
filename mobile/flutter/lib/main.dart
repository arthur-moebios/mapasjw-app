import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/login_screen.dart';
import 'screens/my_cart_day_screen.dart';
import 'screens/pending_account_screen.dart';
import 'services/route_tracking_service.dart';
import 'state/mobile_app_controller.dart';
import 'shell/app_shell.dart';
import 'ui/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureRouteBackgroundService();
  runApp(const ProviderScope(child: MapasJwApp()));
}

class MapasJwApp extends StatelessWidget {
  const MapasJwApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mapas JW',
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: MediaQuery.textScalerOf(context)
              .clamp(maxScaleFactor: 1.3),
        ),
        child: AppSystemBars(child: child!),
      ),
      home: const _AppGate(),
    );
  }
}

class _AppGate extends ConsumerWidget {
  const _AppGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(mobileAppControllerProvider);

    return app.when(
      loading: () => const EntryFrame(
        icon: AppIcons.mapa,
        title: 'Mapas JW',
        children: [AppSkeleton.lines(count: 3)],
      ),
      error: (error, stackTrace) => Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: AppErrorState(
            message: 'Não foi possível abrir o Mapas JW.',
            onRetry: () => ref.invalidate(mobileAppControllerProvider),
          ),
        ),
      ),
      data: (state) {
        if (state.isAccountPending) {
          return PendingAccountScreen(state: state);
        }
        // Sem conta, mas com o token do acesso por telefone: só "Meu dia".
        if (state.isCartDayOnly && !state.isAuthenticated) {
          return const MyCartDayScreen(restricted: true);
        }
        // Sem rede e sem dados salvos: a sessão fica, só falta a conexão.
        if (state.isConnectionLost) return ConnectionLostScreen(state: state);
        if (!state.isAuthenticated) return LoginScreen(state: state);
        return const AppShell();
      },
    );
  }
}
