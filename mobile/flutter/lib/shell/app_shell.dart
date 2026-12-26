/// Casca do app: quatro abas (Início, Módulos, vaga, Conta), cada uma com o
/// próprio Navigator, o botão central e a barra de baixo.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../location/ui/route_widgets.dart';
import '../screens/letters_map_screen.dart';
import '../screens/my_cart_day_screen.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'account_tab.dart';
import 'home_tab.dart';
import 'modules_tab.dart';
import 'module_page.dart';
import 'native_routes.dart';
import 'new_sheet.dart';
import 'pending_screen.dart';
import 'search_screen.dart';
import 'shell_data.dart';
import 'shell_models.dart';
import 'shell_scope.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver
    implements ShellNavigator {
  final _keys = {
    for (final t in ShellTab.values) t: GlobalKey<NavigatorState>(),
  };
  final _visited = <ShellTab>{ShellTab.home};
  // Rota do mapa aberta em cada aba (para o botão Mapa não empilhar outro).
  final _mapas = <ShellTab, Route<dynamic>>{};
  ShellTab _tab = ShellTab.home;
  DateTime _lastRefresh = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        DateTime.now().difference(_lastRefresh) > const Duration(seconds: 60)) {
      _lastRefresh = DateTime.now();
      refreshShellData(ref);
    }
  }

  NavigatorState? get _nav => _keys[_tab]?.currentState;

  // ---- ShellNavigator -----------------------------------------------------

  @override
  void openTab(ShellTab tab) {
    final shell = ref.read(shellProvider).value;
    if (tab == ShellTab.slot && shell?.slot == null) tab = ShellTab.modules;
    if (tab == _tab) {
      _keys[tab]?.currentState?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() {
      _tab = tab;
      _visited.add(tab);
    });
  }

  @override
  void openPending() {
    final shell = ref.read(shellProvider).value;
    if (shell?.slot == 'pendencias') {
      openTab(ShellTab.slot);
      return;
    }
    _nav?.push(MaterialPageRoute<void>(builder: (_) => const PendingScreen()));
  }

  @override
  void openRoute(
    String route, {
    Map<String, String> params = const {},
    String? url,
  }) {
    switch (route) {
      case 'novo.pendencias':
        return openPending();
      case 'novo.inicio':
        return openTab(ShellTab.home);
      case 'novo.modulos':
        return openTab(ShellTab.modules);
      case 'novo.conta':
        return openTab(ShellTab.account);
      case 'app.trajeto':
        _nav?.push(
          MaterialPageRoute<void>(builder: (_) => const RouteScreen()),
        );
        return;
      case 'app.busca':
        _nav?.push(
          MaterialPageRoute<void>(builder: (_) => const SearchScreen()),
        );
        return;
    }
    final nav = _nav;
    final shell = ref.read(shellProvider).value;
    if (_isMap(route)) {
      final slot = shell?.slot;
      if (slot != null &&
          !const {'pendencias', 'meu_dia', 'cartas'}.contains(slot)) {
        return openTab(ShellTab.slot);
      }
      final aberto = _mapas[_tab];
      if (aberto != null && aberto.isActive && nav != null) {
        nav.popUntil((r) => r == aberto);
        return;
      }
    }
    if (shell != null && nav != null) {
      for (final m in shell.modules) {
        final s = findSection(m, route, params);
        if (s != null && hasNativeScreen(s.route, {...s.params, ...params})) {
          nav.push(_modulePage(m, s, params));
          return;
        }
      }
    }
    final screen = nativeScreen(route, params);
    if (screen != null && nav != null) {
      nav.push(
        MaterialPageRoute<void>(
          settings: RouteSettings(name: _isMap(route) ? 'mapa' : null),
          builder: (_) => screen,
        ),
      );
      return;
    }
    _launch(url);
  }

  static bool _isMap(String route) =>
      route == 'cartas.map' || route == 'cartas.cec.mapa';

  Route<void> _modulePage(
    ShellModule module,
    ShellLink section, [
    Map<String, String> extra = const {},
  ]) => MaterialPageRoute<void>(
    settings: RouteSettings(name: _isMap(section.route) ? 'mapa' : null),
    builder: (_) => ModulePage(
      module: module,
      section: section,
      extraParams: extra,
      onOpenExternal: _launch,
    ),
  );

  void openModule(ShellModule module) {
    final section = entrySection(module);
    if (section == null) {
      _launch(module.url);
      return;
    }
    _nav?.push(_modulePage(module, section));
  }

  Future<void> _launch(String? url) async {
    if (url == null || url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      if (mounted) {
        showAppToast(
          context,
          'Não consegui abrir o navegador.',
          tone: AppStatusTone.red,
        );
      }
    }
  }

  // ---- Telas das abas ------------------------------------------------------

  String _mapRoute(ShellData? shell) {
    final casa = shell?.module('casa');
    if (casa != null &&
        casa.sections.any((s) => s.route == 'cartas.cec.mapa')) {
      return 'cartas.cec.mapa';
    }
    return 'cartas.map';
  }

  Widget _rootFor(ShellTab tab, ShellData? shell) => switch (tab) {
    ShellTab.home => HomeTab(openModule: openModule),
    ShellTab.modules => ModulesTab(
      openModule: openModule,
      mapRoute: _mapRoute(shell),
    ),
    ShellTab.account => const AccountTab(),
    ShellTab.slot => switch (shell?.slot) {
      'pendencias' => const PendingScreen(root: true),
      'meu_dia' => const MyCartDayScreen(),
      'cartas' => nativeScreen('cartas.index', const {}) ?? const SizedBox(),
      _ => nativeScreen(_mapRoute(shell), const {}) ?? const LettersMapScreen(),
    },
  };

  void _tapTab(ShellTab tab) => openTab(tab);

  Future<void> _onCenter(ShellData? shell) async {
    if (shell?.center == 'mapa') {
      openRoute(_mapRoute(shell));
      return;
    }
    await showNewSheet(context, ref, shell, openRoute: openRoute);
  }

  void _handleBack() {
    final nav = _nav;
    if (nav != null && nav.canPop()) {
      nav.pop();
      return;
    }
    if (_tab != ShellTab.home) {
      setState(() => _tab = ShellTab.home);
      return;
    }
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final shell = ref.watch(shellProvider).value;
    final app = ref.watch(mobileAppControllerProvider).value;
    final pending = ref.watch(pendingProvider).value;
    final home = ref.watch(homeProvider).value;
    final offline = app?.isOffline ?? false;

    ref.listen(
      mobileAppControllerProvider.select(
        (a) => a.value?.selectedCongregationId,
      ),
      (before, next) {
        if (before == null || before == next) return;
        for (final k in _keys.values) {
          k.currentState?.popUntil((r) => r.isFirst);
        }
        setState(() => _tab = ShellTab.home);
        _lastRefresh = DateTime.now();
      },
    );

    // A aba da vaga some se o servidor deixou de mandar (troca de congregação).
    if (_tab == ShellTab.slot && shell?.slot == null) _tab = ShellTab.modules;

    final pendingTotal = pending?.total ?? home?.pendingTotal ?? 0;
    final slot = shell?.slot;
    final items = [
      const AppBottomBarItem(
        keyName: 'inicio',
        label: 'Início',
        icon: AppIcons.inicio,
      ),
      const AppBottomBarItem(
        keyName: 'modulos',
        label: 'Módulos',
        icon: AppIcons.modulos,
      ),
      if (slot != null)
        AppBottomBarItem(
          keyName: 'vaga',
          label: switch (slot) {
            'pendencias' => 'Pendências',
            'meu_dia' => 'Meu dia',
            'cartas' => 'Cartas',
            _ => 'Mapa',
          },
          icon: switch (slot) {
            'pendencias' => AppIcons.sino,
            'meu_dia' => AppIcons.carrinho,
            'cartas' => AppIcons.cartas,
            _ => AppIcons.mapa,
          },
          badge: slot == 'pendencias' ? pendingTotal : null,
        ),
      const AppBottomBarItem(
        keyName: 'conta',
        label: 'Conta',
        icon: AppIcons.pessoa,
      ),
    ];
    final selected = switch (_tab) {
      ShellTab.home => 'inicio',
      ShellTab.modules => 'modulos',
      ShellTab.slot => 'vaga',
      ShellTab.account => 'conta',
    };
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final center = switch (shell?.center) {
      'novo' => AppBarCenter.novo,
      'mapa' => AppBarCenter.mapa,
      _ => AppBarCenter.vazio,
    };

    Widget navigator(ShellTab tab) => Navigator(
      key: _keys[tab],
      observers: [_MapaObserver(tab, _mapas)],
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => _rootFor(tab, shell),
      ),
    );

    final content = MediaQuery.removePadding(
      context: context,
      removeTop: offline,
      removeBottom: !keyboard,
      child: IndexedStack(
        index: _tab.index,
        children: [
          for (final t in ShellTab.values)
            _visited.contains(t) || t == _tab
                ? TickerMode(enabled: t == _tab, child: navigator(t))
                : const SizedBox.shrink(),
        ],
      ),
    );
    if (!_visited.contains(_tab)) _visited.add(_tab);

    return ShellScope(
      navigator: this,
      pendingCount: (shell?.hasPending ?? false) ? pendingTotal : null,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _handleBack();
        },
        child: Scaffold(
          backgroundColor: AppColors.background,
          resizeToAvoidBottomInset: false,
          body: Column(
            children: [
              if (offline)
                ColoredBox(
                  color: AppColors.amberSoft,
                  child: SafeArea(
                    bottom: false,
                    child: const AppOfflineBanner(),
                  ),
                ),
              Expanded(child: content),
            ],
          ),
          // No lugar próprio do Scaffold, os avisos sobem acima da barra.
          bottomNavigationBar: keyboard
              ? null
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!ref.watch(routeScreenVisibleProvider) &&
                        ((app?.isTracking ?? false) ||
                            ((app?.routeInterrupted ?? false) &&
                                _tab != ShellTab.home)))
                      RouteBanner(onTap: () => openRoute('app.trajeto')),
                    AppBottomBar(
                      items: items,
                      selected: selected,
                      center: center,
                      onSelect: (k) => _tapTab(switch (k) {
                        'inicio' => ShellTab.home,
                        'modulos' => ShellTab.modules,
                        'vaga' => ShellTab.slot,
                        _ => ShellTab.account,
                      }),
                      onCenter: () => _onCenter(shell),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Guarda a rota do mapa aberta na aba.
class _MapaObserver extends NavigatorObserver {
  _MapaObserver(this.tab, this.mapas);

  final ShellTab tab;
  final Map<ShellTab, Route<dynamic>> mapas;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route.settings.name == 'mapa') {
      mapas[tab] = route;
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (mapas[tab] == route) mapas.remove(tab);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (mapas[tab] == route) mapas.remove(tab);
  }
}
