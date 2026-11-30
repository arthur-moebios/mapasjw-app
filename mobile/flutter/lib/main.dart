import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/login_screen.dart';
import 'screens/map_screen.dart';
import 'screens/my_cart_day_screen.dart';
import 'screens/pending_account_screen.dart';
import 'services/route_tracking_service.dart';
import 'state/mobile_app_controller.dart';
import 'theme/app_colors.dart';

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
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, stackTrace) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 42),
                const SizedBox(height: 14),
                const Text('Não foi possível abrir o Mapas JW.'),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () => ref.invalidate(mobileAppControllerProvider),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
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
        if (!state.isAuthenticated) return LoginScreen(state: state);
        return const MapScreen();
      },
    );
  }
}
