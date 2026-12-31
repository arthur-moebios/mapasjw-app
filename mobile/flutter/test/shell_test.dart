import 'dart:convert';

import 'package:cartas/features/profile/profile_models.dart';
import 'package:cartas/location/route_recorder.dart';
import 'package:cartas/location/ui/map_placeholder.dart';
import 'package:cartas/screens/login_screen.dart';
import 'package:cartas/shell/account_tab.dart';
import 'package:cartas/models/follow_up.dart';
import 'package:cartas/models/mobile_models.dart';
import 'package:cartas/shell/app_shell.dart';
import 'package:cartas/shell/module_page.dart';
import 'package:cartas/shell/shell_data.dart';
import 'package:cartas/shell/shell_models.dart';
import 'package:cartas/shell/shell_scope.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:cartas/ui/ui.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/link.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _Launcher extends UrlLauncherPlatform {
  final launched = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }
}

class _Repo implements ShellRepository {
  _Repo(this.responses);

  final Map<String, Object?> responses;
  final calls = <String>[];

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, Object?>? query,
  }) async {
    calls.add(query == null ? path : '$path?q=${query['q']}');
    final r = responses[path];
    if (r is Exception) throw r;
    if (r == null) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        response: Response<Object>(
          requestOptions: RequestOptions(path: path),
          statusCode: 404,
        ),
      );
    }
    return Map<String, dynamic>.from(r as Map);
  }
}

class _Cache implements ShellCache {
  _Cache([Map<String, String>? initial]) : data = initial ?? {};

  final Map<String, String> data;

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

class _Fake extends MobileAppController {
  _Fake(this.initial, {this.remaining = 0});

  final MobileAppState initial;
  final int remaining;
  final signOuts = <bool>[];
  var retries = 0;

  @override
  Future<MobileAppState> build() async => initial;

  @override
  Future<int> signOut({bool force = false}) async {
    signOuts.add(force);
    return force ? 0 : remaining;
  }

  @override
  Future<void> retryConnection() async => retries++;

  @override
  Future<List<OpenCard>> loadOpenCards() async => const [];

  @override
  Future<CoverageData> loadCoverage({int? year}) async =>
      throw Exception('sem rede');

  @override
  Future<List<MobilePerson>> loadNativePeople() async => const [];
}

const _house =
    '<path d="m3 10 9-7 9 7v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z"></path>';

Map<String, Object> _link(String label, String route, [String? url]) => {
  'label': label,
  'route': route,
  'params': <String, Object>{},
  'url': url ?? 'https://exemplo.test/$route',
};

Map<String, Object> _module(
  String key,
  String label,
  String route,
  List<Map<String, Object>> sections,
) => {
  'key': key,
  'label': label,
  'description': 'Descrição de $label',
  'icon': _house,
  'route': route,
  'params': <String, Object>{},
  'url': 'https://exemplo.test/$key',
  'groups': [
    {'title': 'Seções', 'sections': sections},
  ],
};

Map<String, Object> _shell({
  required List<Map<String, Object>> modules,
  String center = 'vazio',
  String? slot,
  bool hasPending = false,
  List<Map<String, Object>> actions = const [],
}) => {
  'version': 1,
  'profile': 'Superadministrador',
  'blocks': [
    {'key': 'modulos', 'label': 'Módulos', 'modules': modules},
  ],
  'actions': actions,
  'bar': {'center': center, 'slot': slot},
  'has_pending': hasPending,
  'links': {'panel': 'https://exemplo.test/painel', 'whatsapp': null},
};

final _casa = _module('casa', 'Casa em casa', 'cartas.cec.aberto', [
  _link('Em aberto', 'cartas.cec.aberto'),
  _link('Cobertura', 'cartas.cobertura.cec'),
  _link('Conciliação', 'cartas.cec.conciliacao', 'https://exemplo.test/conc'),
]);
final _pessoas = _module('pessoas', 'Pessoas', 'cartas.pessoas.index', [
  _link('Pessoas', 'cartas.pessoas.index'),
]);

Map<String, Object?> _home({int pending = 3}) => {
  'greeting': 'Boa tarde',
  'first_name': 'Ana',
  'date_label': 'Sexta-feira, 25/12',
  'manager': true,
  'pending': {
    'total': pending,
    'items': [
      {
        'source': 'pedido_acesso',
        'module': 'Pessoas',
        'module_key': 'pessoas',
        'tone': 'blue',
        'title': 'Pedido de acesso · Bruno Reis',
        'detail': 'Aguardando decisão',
        'route': 'cartas.pessoas.index',
        'params': <String, Object>{},
        'url': 'https://exemplo.test/pessoas',
        'icon': _house,
      },
    ],
  },
  'today': [
    {
      'time': '09:00',
      'title': 'Saída de campo · Rua das Flores',
      'detail': 'Dirigente: Clara Souza',
      'type': 'Campo',
      'past': false,
      'empty': false,
      'route': 'cartas.cec.saidas.index',
      'params': <String, Object>{},
      'url': 'https://exemplo.test/saidas',
    },
  ],
  'cards': [
    {
      'key': 'casa',
      'module': 'Casa em casa',
      'number': '50',
      'caption': 'cartões em aberto',
      'route': 'cartas.cec.aberto',
      'params': <String, Object>{},
      'url': 'https://exemplo.test/aberto',
    },
  ],
  'my_groups': <Object>[],
  'my_day': null,
};

Map<String, Object> _pending({int total = 3}) => {
  'total': total,
  'modules': [
    {'key': 'pessoas', 'label': 'Pessoas', 'count': total},
  ],
  'items': (_home()['pending']! as Map)['items']! as List,
};

const _manager = MobileAppState(
  isAuthenticated: true,
  isSuperAdmin: true,
  canRecordRoutes: true,
  canManageMapPoints: true,
  canViewStreetCards: true,
  selectedCongregationId: 17,
  userName: 'Ana Lima',
  userEmail: 'ana@exemplo.test',
  congregations: [
    Congregation(id: 17, name: 'Vila Nova', slug: 'vila-nova'),
    Congregation(id: 18, name: 'Rio Claro', slug: 'rio-claro'),
  ],
);

late _Launcher _launcher;
final _exits = <int>[];

Future<_Fake> _pump(
  WidgetTester tester, {
  MobileAppState state = _manager,
  Map<String, Object>? shell,
  Map<String, Object?>? home,
  Map<String, Object>? pending,
  Map<String, Object?> extra = const {},
  _Repo? repo,
  _Cache? cache,
  int remaining = 0,
  double width = 390,
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 844);
  addTearDown(tester.view.reset);
  final fake = _Fake(state, remaining: remaining);
  final repository =
      repo ??
      _Repo({
        '/mobile/shell': ?shell,
        '/mobile/home': home ?? _home(),
        '/mobile/pending': pending ?? _pending(),
        '/mobile/profile': {
          'name': 'Ana Lima',
          'email': 'ana@exemplo.test',
          'photo_url': null,
          'profile': 'Superadministrador',
          'congregation': 'Vila Nova',
        },
        ...extra,
      });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mobileAppControllerProvider.overrideWith(() => fake),
        shellRepositoryProvider.overrideWithValue(repository),
        shellCacheProvider.overrideWithValue(cache ?? _Cache()),
      ],
      child: MaterialApp(
        theme: buildAppTheme(),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: w!,
        ),
        home: const AppShell(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return fake;
}

Future<void> _go(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  test('rota principal do servidor que não é a da seção abre a seção', () {
    ShellModule mod(
      String key,
      String route,
      Map<String, String> params,
      List<ShellLink> secs,
    ) => ShellModule.fromJson({
      'key': key,
      'label': key,
      'route': route,
      'params': params,
      'url': 'https://exemplo.test/$key',
      'groups': [
        {
          'title': 'G',
          'sections': [
            for (final x in secs)
              {
                'label': x.label,
                'route': x.route,
                'params': x.params,
                'url': 'https://exemplo.test/x',
              },
          ],
        },
      ],
    });
    ShellLink l(
      String label,
      String route, [
      Map<String, String> p = const {},
    ]) => ShellLink(
      label: label,
      route: route,
      params: p,
      url: 'https://exemplo.test/x',
    );

    final casa = mod('casa', 'cartas.cec.cartoes.index', {}, [
      l('Em aberto', 'cartas.cec.aberto'),
      l('Cartões', 'cartas.cec.ruas.index'),
    ]);
    expect(entrySection(casa)?.label, 'Cartões');
    final pessoas = mod('pessoas', 'cartas.users.index', {}, [
      l('Pessoas', 'cartas.pessoas.index'),
    ]);
    expect(entrySection(pessoas)?.label, 'Pessoas');
    final reunioes = mod('reunioes', 'cartas.prog.index', {}, [
      l('Cronômetros', 'cartas.prog.index', {'tipo': 'cronometro'}),
      l('Reuniões', 'cartas.prog.index', {'tipo': 'reunioes'}),
    ]);
    expect(entrySection(reunioes)?.label, 'Reuniões');
    expect(findSection(casa, 'cartas.cec.cartoes.index', {})?.label, 'Cartões');
  });

  setUp(() {
    _launcher = _Launcher();
    UrlLauncherPlatform.instance = _launcher;
    _exits.clear();
  });

  testWidgets('gestor: casca montada pelo /shell, barra, contador e Início', (
    tester,
  ) async {
    await _pump(
      tester,
      shell: _shell(
        modules: [_casa, _pessoas],
        center: 'novo',
        slot: 'pendencias',
        hasPending: true,
      ),
    );
    for (final k in [
      'aba-inicio',
      'aba-modulos',
      'aba-centro',
      'aba-vaga',
      'aba-conta',
    ]) {
      expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
    }
    expect(find.text('Pendências'), findsOneWidget);
    expect(find.text('Novo'), findsOneWidget);
    // Contador na barra e no sino.
    expect(find.text('3'), findsWidgets);
    expect(find.text('Boa tarde, Ana'), findsOneWidget);
    expect(find.text('Precisa de você'), findsOneWidget);
    expect(find.text('Ver todas (3)'), findsOneWidget);
    expect(find.text('Saída de campo · Rua das Flores'), findsOneWidget);
    expect(find.text('50'), findsOneWidget);
    expect(find.text('Registrar trajeto'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Início: Registrar trajeto em destaque abaixo de Hoje, com a '
      'saída de quem dirige', (tester) async {
    final home = {
      ..._home(),
      'today': [
        {
          'time': '09:00',
          'title': 'Sua saída · Av Exemplo, 100',
          'detail': 'Dirigente: Ana Lima',
          'type': 'Campo',
          'past': false,
          'empty': false,
          'mine': true,
          'route': 'cartas.campo',
          'params': <String, Object>{},
          'url': 'https://exemplo.test/campo',
        },
      ],
      'my_outing': {
        'id': 5,
        'time': '09:00',
        'place': 'Av Exemplo, 100',
        'route': 'cartas.campo',
        'params': <String, Object>{},
        'url': 'https://exemplo.test/campo',
      },
    };
    await _pump(
      tester,
      shell: _shell(modules: [_casa], center: 'novo', slot: 'pendencias'),
      home: home,
    );
    expect(find.byKey(const ValueKey('atalho-trajeto')), findsOneWidget);
    expect(find.text('Registrar trajeto'), findsOneWidget);
    expect(find.text('Sua saída das 09:00 · Av Exemplo, 100'), findsOneWidget);
    expect(find.text('Sua saída · Av Exemplo, 100'), findsOneWidget);
    expect(find.text('Você'), findsOneWidget);
    // Logo abaixo do cartão Hoje e antes dos cartões de módulo.
    final hoje = tester.getTopLeft(find.byKey(const ValueKey('cartao-hoje')));
    final atalho = tester.getTopLeft(
      find.byKey(const ValueKey('atalho-trajeto')),
    );
    final modulo = tester.getTopLeft(find.byKey(const ValueKey('cartao-casa')));
    expect(atalho.dy, greaterThan(hoje.dy));
    expect(modulo.dy, greaterThan(atalho.dy));
  });

  testWidgets('Início: sem saída própria o atalho explica o que o trajeto faz, '
      'e a saída de outro não ganha crachá', (tester) async {
    await _pump(
      tester,
      shell: _shell(modules: [_casa], center: 'novo', slot: 'pendencias'),
    );
    expect(
      find.text('Grava o caminho e reconhece os cartões'),
      findsOneWidget,
    );
    expect(find.text('Você'), findsNothing);
  });

  testWidgets('Início: trajeto em andamento mostra distância e tempo; '
      'pausado, avisa', (tester) async {
    await _pump(
      tester,
      state: _manager.copyWith(
        isTracking: true,
        routeMeters: 1234,
        routeActiveSeconds: 600,
      ),
      shell: _shell(modules: [_casa], center: 'novo', slot: 'pendencias'),
    );
    expect(find.text('Trajeto em andamento'), findsWidgets);
    expect(find.text('1,2 km · 10 min'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      state: _manager.copyWith(isTracking: true, isRoutePaused: true),
      shell: _shell(modules: [_casa], center: 'novo', slot: 'pendencias'),
    );
    expect(find.text('Trajeto pausado'), findsWidgets);
    expect(find.text('Toque para ver o mapa'), findsOneWidget);
  });

  testWidgets('Início: com trajeto interrompido só o cartão do topo age', (
    tester,
  ) async {
    await _pump(
      tester,
      state: _manager.copyWith(
        interruptedRoute: RouteSnapshot(
          meters: 800,
          activeSeconds: 600,
          points: 20,
          pending: 4,
        ),
      ),
      shell: _shell(modules: [_casa], center: 'novo', slot: 'pendencias'),
    );
    expect(find.byKey(const ValueKey('trajeto-interrompido')), findsOneWidget);
    expect(find.byKey(const ValueKey('atalho-trajeto')), findsNothing);
  });

  test('servidor antigo sem mine nem my_outing continua valendo', () {
    final antigo = HomeData.fromJson(_home());
    expect(antigo.today.single.mine, isFalse);
    expect(antigo.myOuting, isNull);
    final novo = HomeData.fromJson({
      ..._home(),
      'my_outing': {'id': 3, 'time': '', 'place': ''},
    });
    expect(novo.myOuting!.subtitle, 'Sua saída');
  });

  testWidgets('contador 99+ e sem sino quando não há fonte de pendência', (
    tester,
  ) async {
    await _pump(
      tester,
      shell: _shell(modules: [_casa], slot: 'pendencias', hasPending: true),
      pending: _pending(total: 150),
    );
    expect(find.text('99+'), findsWidgets);

    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      shell: _shell(modules: [_casa], slot: 'cartas'),
      home: _home(pending: 0),
      pending: _pending(total: 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cartas'), findsOneWidget);
    final ctx = tester.element(find.byType(AppBottomBar));
    expect(ShellScope.maybeOf(ctx)?.pendingCount, isNull);
  });

  testWidgets('publicador só com Cartas: sem centro, vaga é Cartas', (
    tester,
  ) async {
    await _pump(
      tester,
      state: const MobileAppState(
        isAuthenticated: true,
        canViewLetters: true,
        selectedCongregationId: 17,
        userName: 'Bruno Reis',
      ),
      shell: _shell(
        modules: [
          _module('territorios', 'Cartas', 'cartas.index', [
            _link('Condomínios', 'cartas.index'),
          ]),
        ],
        slot: 'cartas',
      ),
      home: {
        ..._home(),
        'first_name': 'Bruno',
        'cards': <Object>[],
        'today': <Object>[],
      },
    );
    expect(find.byKey(const ValueKey('aba-centro')), findsNothing);
    expect(find.text('Cartas'), findsOneWidget);
    expect(find.text('Registrar trajeto'), findsNothing);
    expect(find.text('Nada na agenda de hoje.'), findsOneWidget);
    await _go(tester, 'aba-modulos');
    expect(find.byKey(const ValueKey('modulo-territorios')), findsOneWidget);
    expect(find.byKey(const ValueKey('modulo-casa')), findsNothing);
  });

  testWidgets('publicador: Abrir o mapa e o trabalho do grupo no topo, como no '
      'site', (tester) async {
    await _pump(
      tester,
      state: const MobileAppState(
        isAuthenticated: true,
        canViewLetters: true,
        selectedCongregationId: 17,
        userName: 'Bruno Reis',
      ),
      shell: _shell(
        modules: [
          _module('territorios', 'Cartas', 'cartas.index', [
            _link('Condomínios', 'cartas.index'),
            _link('Mapa', 'cartas.map'),
          ]),
        ],
        slot: 'cartas',
      ),
      home: {
        ..._home(),
        'manager': false,
        'my_groups': [
          {'id': 1, 'name': 'Grupo 1'},
        ],
      },
    );
    final mapa = find.byKey(const ValueKey('atalho-mapa'));
    final grupo = find.byKey(const ValueKey('atalho-grupo'));
    expect(mapa, findsOneWidget);
    expect(
      find.descendant(
        of: grupo,
        matching: find.text('Grupo 1 · marque as ruas trabalhadas'),
      ),
      findsOneWidget,
    );
    expect(tester.getTopLeft(mapa).dy, lessThan(tester.getTopLeft(grupo).dy));
    expect(
      tester.getTopLeft(grupo).dy,
      lessThan(tester.getTopLeft(find.text('Hoje')).dy),
    );
  });

  testWidgets('a faixa do trajeto some na tela do trajeto e volta nas outras', (
    tester,
  ) async {
    appMapPlaceholder = true;
    addTearDown(() => appMapPlaceholder = false);
    await _pump(
      tester,
      state: const MobileAppState(
        isAuthenticated: true,
        canViewStreetCards: true,
        canRecordRoutes: true,
        isTracking: true,
        selectedCongregationId: 17,
        userName: 'Ana Lima',
      ),
      shell: _shell(modules: [_casa], center: 'novo'),
    );
    final faixa = find.byKey(const ValueKey('trajeto-faixa'));
    expect(faixa, findsOneWidget);
    await tester.tap(faixa);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('trajeto-encerrar')), findsOneWidget);
    expect(faixa, findsNothing);
    await _go(tester, 'aba-modulos');
    await tester.pump(const Duration(milliseconds: 100));
    expect(faixa, findsOneWidget);
  });

  testWidgets('só Campo: três abas e nenhum módulo além de Campo', (
    tester,
  ) async {
    await _pump(
      tester,
      state: const MobileAppState(
        isAuthenticated: true,
        canViewFieldView: true,
        selectedCongregationId: 17,
        userName: 'Clara Souza',
      ),
      shell: _shell(
        modules: [
          _module('campo', 'Campo', 'cartas.campo', [
            _link('Campo', 'cartas.campo'),
          ]),
        ],
      ),
    );
    expect(find.byKey(const ValueKey('aba-vaga')), findsNothing);
    expect(find.byKey(const ValueKey('aba-centro')), findsNothing);
    expect(find.byKey(const ValueKey('aba-conta')), findsOneWidget);
    await _go(tester, 'aba-modulos');
    expect(find.byKey(const ValueKey('modulo-campo')), findsOneWidget);
  });

  testWidgets('módulo abre na seção, folha troca de seção no lugar', (
    tester,
  ) async {
    await _pump(
      tester,
      shell: _shell(
        modules: [_casa, _pessoas],
        slot: 'pendencias',
        center: 'novo',
      ),
    );
    await _go(tester, 'aba-modulos');
    await tester.tap(find.byKey(const ValueKey('modulo-casa')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('titulo-secao')), findsOneWidget);
    expect(find.text('Em aberto'), findsWidgets);
    expect(find.byKey(const ValueKey('aba-modulos')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('titulo-secao')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('secao-cartas.cec.aberto')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('secao-cartas.cobertura.cec')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('secao-cartas.cec.conciliacao')),
      findsOneWidget,
    );
    // Seção que só existe no site: ícone de link externo.
    final conc = find.byKey(const ValueKey('secao-cartas.cec.conciliacao'));
    expect(
      find.descendant(
        of: conc,
        matching: find.byWidgetPredicate(
          (w) => w is AppIcon && w.svg == AppIcons.linkExterno,
        ),
      ),
      findsOneWidget,
    );
    // Trocar de seção: conteúdo muda e a pilha não cresce.
    final nav = Navigator.of(
      tester.element(find.byKey(const ValueKey('titulo-secao'))),
    );
    await tester.tap(find.byKey(const ValueKey('secao-cartas.cobertura.cec')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('titulo-secao')),
        matching: find.text('Cobertura'),
      ),
      findsOneWidget,
    );
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('modulo-casa')), findsOneWidget);
    expect(_launcher.launched, isEmpty);
  });

  testWidgets('seção sem tela nativa abre o navegador', (tester) async {
    await _pump(
      tester,
      shell: _shell(modules: [_casa], slot: 'pendencias', center: 'novo'),
    );
    await _go(tester, 'aba-modulos');
    await tester.tap(find.byKey(const ValueKey('modulo-casa')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('titulo-secao')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('secao-cartas.cec.conciliacao')),
    );
    await tester.pumpAndSettle();
    expect(_launcher.launched, ['https://exemplo.test/conc']);
    // A seção atual continua a mesma.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('titulo-secao')),
        matching: find.text('Em aberto'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('voltar do Android: pilha, depois Início, depois sai', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') _exits.add(1);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _pump(
      tester,
      shell: _shell(modules: [_casa], slot: 'pendencias', center: 'novo'),
    );
    await _go(tester, 'aba-modulos');
    await tester.tap(find.byKey(const ValueKey('modulo-casa')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('titulo-secao')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('modulo-casa')), findsOneWidget);
    expect(_exits, isEmpty);

    await tester.binding.handlePopRoute(); // raiz de Módulos -> Início
    await tester.pumpAndSettle();
    expect(find.text('Boa tarde, Ana'), findsOneWidget);
    expect(_exits, isEmpty);

    await tester.binding.handlePopRoute(); // Início -> sai
    await tester.pumpAndSettle();
    expect(_exits, [1]);
  });

  testWidgets('tocar na aba ativa volta à raiz dela', (tester) async {
    await _pump(
      tester,
      shell: _shell(modules: [_casa], slot: 'pendencias', center: 'novo'),
    );
    await _go(tester, 'aba-modulos');
    await tester.tap(find.byKey(const ValueKey('modulo-casa')));
    await tester.pumpAndSettle();
    await _go(tester, 'aba-modulos');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('modulo-casa')), findsOneWidget);
  });

  testWidgets('Novo: Em campo no topo, ações do servidor e navegador', (
    tester,
  ) async {
    await _pump(
      tester,
      shell: _shell(
        modules: [_casa],
        center: 'novo',
        slot: 'pendencias',
        actions: [
          {
            'module': 'casa',
            'label': 'Casa em casa',
            'items': [
              _link(
                'Novo cartão de rua',
                'cartas.cec.ruas.create',
                'https://exemplo.test/novo-cartao',
              ),
            ],
          },
        ],
      ),
    );
    await tester.tap(find.byKey(const ValueKey('aba-centro')));
    await tester.pumpAndSettle();
    expect(find.text('EM CAMPO'), findsOneWidget);
    expect(find.text('Registrar trajeto'), findsWidgets);
    expect(find.text('Marcar ponto no mapa'), findsOneWidget);
    expect(find.text('CASA EM CASA'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('novo-cartas.cec.ruas.create')));
    await tester.pumpAndSettle();
    expect(_launcher.launched, ['https://exemplo.test/novo-cartao']);
  });

  testWidgets('pendências: lista, filtro e abertura', (tester) async {
    await _pump(
      tester,
      shell: _shell(
        modules: [_casa, _pessoas],
        slot: 'pendencias',
        hasPending: true,
      ),
    );
    await _go(tester, 'aba-vaga');
    expect(find.text('Pedido de acesso · Bruno Reis'), findsOneWidget);
    expect(find.text('Aguardando decisão'), findsOneWidget);
  });

  testWidgets('busca: espera 250 ms, telas primeiro e abre o resultado', (
    tester,
  ) async {
    final repo = _Repo({
      '/mobile/shell': _shell(modules: [_pessoas], slot: 'pendencias'),
      '/mobile/home': _home(),
      '/mobile/pending': _pending(),
      '/mobile/search': {
        'results': [
          {
            'type': 'person',
            'id': null,
            'title': 'Bruno Reis',
            'detail': '',
            'route': 'cartas.pessoas.index',
            'params': {'chave': 'x'},
            'url': 'https://exemplo.test/p',
          },
          {
            'type': 'screen',
            'id': null,
            'title': 'Pessoas',
            'detail': 'Congregação',
            'route': 'cartas.pessoas.index',
            'params': <String, Object>{},
            'url': 'https://exemplo.test/pessoas',
          },
        ],
      },
    });
    await _pump(tester, repo: repo);
    await tester.tap(find.byKey(const ValueKey('acao-busca')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('campo-texto-busca')),
      'pes',
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(repo.calls.where((c) => c.startsWith('/mobile/search')), isEmpty);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(repo.calls, contains('/mobile/search?q=pes'));
    expect(find.text('TELAS'), findsOneWidget);
    expect(find.text('PESSOAS'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('TELAS')).dy,
      lessThan(tester.getTopLeft(find.text('PESSOAS')).dy),
    );
    await tester.tap(find.text('Bruno Reis'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('campo-texto-busca')), findsNothing);
  });

  testWidgets('cache: abre na hora com o último conteúdo e avisa sem conexão', (
    tester,
  ) async {
    final cache = _Cache({
      'casca:shell:null:17': _jsonOf(
        _shell(modules: [_casa], slot: 'pendencias', center: 'novo'),
      ),
      'casca:home:null:17': _jsonOf(_home()),
    });
    final repo = _Repo({
      '/mobile/shell': Exception('sem rede'),
      '/mobile/home': Exception('sem rede'),
      '/mobile/pending': Exception('sem rede'),
    });
    await _pump(
      tester,
      state: _manager.copyWith(isOffline: true),
      repo: repo,
      cache: cache,
    );
    await tester.pumpAndSettle();
    expect(find.text('Boa tarde, Ana'), findsOneWidget);
    expect(
      find.text('Sem conexão. Mostrando o que estava salvo.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('aba-centro')), findsOneWidget);
  });

  testWidgets('sem cache e sem rede: erro com Tentar de novo', (tester) async {
    final repo = _Repo({
      '/mobile/shell': Exception('sem rede'),
      '/mobile/home': Exception('sem rede'),
      '/mobile/pending': Exception('sem rede'),
    });
    await _pump(tester, repo: repo);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Tentar de novo'), findsOneWidget);
  });

  testWidgets('servidor sem /shell: casca mínima pelas permissões', (
    tester,
  ) async {
    await _pump(
      tester,
      state: const MobileAppState(
        isAuthenticated: true,
        canViewLetters: true,
        canViewStreetCards: true,
        canViewCart: true,
        canViewPeople: true,
        selectedCongregationId: 17,
        userName: 'Ana Lima',
      ),
      repo: _Repo({}),
    );
    await _go(tester, 'aba-modulos');
    expect(find.byKey(const ValueKey('modulo-territorios')), findsOneWidget);
    expect(find.byKey(const ValueKey('modulo-casa')), findsOneWidget);
    expect(find.byKey(const ValueKey('modulo-carrinho')), findsOneWidget);
    expect(find.byKey(const ValueKey('modulo-pessoas')), findsOneWidget);
    expect(find.byKey(const ValueKey('modulo-reunioes')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Conta: perfil, troca de congregação e sair com pontos', (
    tester,
  ) async {
    final fake = await _pump(
      tester,
      shell: _shell(modules: [_casa], slot: 'pendencias', center: 'novo'),
      remaining: 3,
    );
    await _go(tester, 'aba-conta');
    expect(find.text('Ana Lima'), findsOneWidget);
    expect(find.text('Vila Nova'), findsOneWidget);
    expect(find.text('Trocar'), findsOneWidget);
    expect(find.byKey(const ValueKey('conta-circuito')), findsOneWidget);
    expect(find.byKey(const ValueKey('conta-painel')), findsOneWidget);
    expect(find.byKey(const ValueKey('conta-whatsapp')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('conta-versao')),
      200,
    );
    expect(find.byKey(const ValueKey('conta-versao')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('conta-sair')));
    await tester.tap(find.byKey(const ValueKey('conta-sair')));
    await tester.pumpAndSettle();
    expect(find.text('Sair da conta?'), findsOneWidget);
    await tester.tap(find.text('Sair'));
    await tester.pumpAndSettle();
    expect(fake.signOuts, [false]);
    expect(find.text('Há pontos sem enviar'), findsOneWidget);
    expect(find.textContaining('3 pontos do trajeto'), findsOneWidget);
    await tester.tap(find.text('Sair mesmo assim'));
    await tester.pumpAndSettle();
    expect(fake.signOuts, [false, true]);
  });

  testWidgets('botão central Mapa não empilha o mapa se ele já está aberto', (
    tester,
  ) async {
    appMapPlaceholder = true;
    addTearDown(() => appMapPlaceholder = false);
    await _pump(
      tester,
      shell: _shell(
        modules: [
          _module('territorios', 'Cartas', 'cartas.index', [
            _link('Mapa', 'cartas.map'),
          ]),
        ],
        center: 'mapa',
        slot: 'pendencias',
      ),
    );
    await _go(tester, 'aba-centro');
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('titulo-secao')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('aba-centro')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('titulo-secao')), findsOneWidget);
    expect(find.byType(ModulePage, skipOffstage: false), findsOneWidget);
  });

  testWidgets('atalho Ler QR do cartão em Módulos e Conta só com cartões', (
    tester,
  ) async {
    await _pump(
      tester,
      shell: _shell(modules: [_casa], slot: 'pendencias', center: 'novo'),
    );
    await _go(tester, 'aba-modulos');
    expect(find.byKey(const ValueKey('atalho-qr')), findsOneWidget);
    await _go(tester, 'aba-conta');
    expect(find.byKey(const ValueKey('conta-qr')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      state: const MobileAppState(
        isAuthenticated: true,
        canViewLetters: true,
        selectedCongregationId: 17,
        userName: 'Bruno Reis',
      ),
      shell: _shell(
        modules: [
          _module('territorios', 'Cartas', 'cartas.index', [
            _link('Condomínios', 'cartas.index'),
          ]),
        ],
        slot: 'cartas',
      ),
    );
    await _go(tester, 'aba-modulos');
    expect(find.byKey(const ValueKey('atalho-qr')), findsNothing);
    await _go(tester, 'aba-conta');
    expect(find.byKey(const ValueKey('conta-qr')), findsNothing);
  });

  testWidgets('foto do perfil na Conta acompanha a troca de foto', (
    tester,
  ) async {
    await _pump(
      tester,
      shell: _shell(modules: [_casa], slot: 'pendencias', center: 'novo'),
    );
    await _go(tester, 'aba-conta');
    final ctx = tester.element(find.byType(AccountTab));
    ProviderScope.containerOf(ctx)
        .read(profilePhotoProvider.notifier)
        .set('https://exemplo.test/foto.png');
    await tester.pump();
    final avatar = tester.widget<AppAvatar>(find.byType(AppAvatar).first);
    expect(avatar.url, 'https://exemplo.test/foto.png');
  });

  testWidgets('sessão expirada: entrada mostra o aviso', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mobileAppControllerProvider.overrideWith(
            () => _Fake(
              const MobileAppState(errorMessage: sessionExpiredMessage),
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const LoginScreen(
            state: MobileAppState(errorMessage: sessionExpiredMessage),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text(sessionExpiredMessage), findsOneWidget);
    expect(find.text('Entrar com Google'), findsOneWidget);
  });

  testWidgets('sem conexão: Tentar de novo refaz a conexão', (tester) async {
    final fake = _Fake(const MobileAppState(isConnectionLost: true));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mobileAppControllerProvider.overrideWith(() => fake)],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const ConnectionLostScreen(
            state: MobileAppState(isConnectionLost: true),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tentar-de-novo')));
    await tester.pump();
    expect(fake.retries, 1);
  });

  testWidgets('sem overflow em 320 px e texto 1,3x', (tester) async {
    await _pump(
      tester,
      shell: _shell(
        modules: [_casa, _pessoas],
        slot: 'pendencias',
        center: 'novo',
        hasPending: true,
      ),
      width: 320,
      scale: 1.3,
    );
    expect(tester.takeException(), isNull);
    for (final k in ['aba-modulos', 'aba-vaga', 'aba-conta', 'aba-inicio']) {
      await _go(tester, k);
      expect(tester.takeException(), isNull, reason: k);
    }
  });
}

String _jsonOf(Map<String, Object?> m) => jsonEncode(m);
