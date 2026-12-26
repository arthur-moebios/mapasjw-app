// Capturas da casca do app (Início, Módulos, folhas, Pendências, Conta, Busca,
// entrada e espera). Saída em $CAPTURAS/casca (ver capturar.dart).
import 'dart:convert';

import 'package:cartas/location/route_recorder.dart';
import 'package:cartas/models/follow_up.dart';
import 'package:cartas/models/mobile_models.dart';
import 'package:cartas/screens/login_screen.dart';
import 'package:cartas/screens/pending_account_screen.dart';
import 'package:cartas/shell/app_shell.dart';
import 'package:cartas/shell/shell_data.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'capturar.dart';

const _icone =
    '<path d="m3 10 9-7 9 7v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z"></path>';

Map<String, Object> _l(String label, String route, [Map<String, String>? p]) =>
    {
      'label': label,
      'route': route,
      'params': p ?? <String, String>{},
      'url': 'https://exemplo.test/$route',
    };

Map<String, Object> _m(
  String key,
  String label,
  String desc,
  String route,
  List<Map<String, Object>> secoes,
) => {
  'key': key,
  'label': label,
  'description': desc,
  'icon': _icone,
  'route': route,
  'params': <String, String>{},
  'url': 'https://exemplo.test/$key',
  'groups': [
    {'title': 'Seções', 'sections': secoes},
  ],
};

final _modulos = [
  _m(
    'territorios',
    'Cartas',
    'Territórios, mapa e designações',
    'cartas.index',
    [
      _l('Condomínios', 'cartas.index'),
      _l('Mapa', 'cartas.map'),
      _l('Designações', 'cartas.designacoes.index'),
    ],
  ),
  _m(
    'casa',
    'Casa em casa',
    'Cartões de rua e saídas',
    'cartas.cec.cartoes.index',
    [
      _l('Cartões', 'cartas.cec.ruas.index'),
      _l('Em aberto', 'cartas.cec.aberto'),
      _l('Conciliação', 'cartas.cec.conciliacao'),
    ],
  ),
  _m('carrinho', 'Carrinho', 'Turnos e pontos', 'cartas.tpl.index', [
    _l('Carrinho', 'cartas.tpl.index'),
  ]),
  _m('reunioes', 'Reuniões', 'Programação e assistência', 'cartas.prog.index', [
    _l('Reuniões', 'cartas.prog.index', {'tipo': 'reunioes'}),
    _l('Cronômetros', 'cartas.prog.index', {'tipo': 'cronometro'}),
    _l('Assistência', 'cartas.assistencia.index'),
  ]),
  _m('pessoas', 'Pessoas', 'Cadastros e dirigentes', 'cartas.users.index', [
    _l('Pessoas', 'cartas.pessoas.index'),
    _l('Dirigentes', 'cartas.pessoas.dirigentes'),
  ]),
];

Map<String, Object?> _shell({
  List<Map<String, Object>>? modulos,
  String profile = 'Superadministrador',
  String center = 'novo',
  String? slot = 'pendencias',
  bool hasPending = true,
}) => {
  'version': 1,
  'profile': profile,
  'blocks': [
    {
      'key': 'campo',
      'label': 'Campo',
      'modules': (modulos ?? _modulos).take(3).toList(),
    },
    {
      'key': 'congregacao',
      'label': 'Congregação',
      'modules': (modulos ?? _modulos).skip(3).toList(),
    },
  ],
  'actions': [
    {
      'module': 'casa',
      'label': 'Casa em casa',
      'items': [_l('Novo cartão de rua', 'cartas.cec.ruas.create')],
    },
    {
      'module': 'territorios',
      'label': 'Cartas',
      'items': [_l('Designar territórios', 'cartas.designacoes.index')],
    },
  ],
  'bar': {'center': center, 'slot': slot},
  'has_pending': hasPending,
  'links': {'panel': 'https://exemplo.test/painel', 'whatsapp': null},
};

Map<String, Object?> _pend(
  String titulo,
  String detalhe,
  String tom,
  String modulo,
) => {
  'source': 'x',
  'module': modulo,
  'module_key': modulo.toLowerCase(),
  'tone': tom,
  'title': titulo,
  'detail': detalhe,
  'route': 'cartas.pessoas.index',
  'params': <String, String>{},
  'url': 'https://exemplo.test/p',
  'icon': _icone,
};

Map<String, Object?> _home({bool gestor = true}) => {
  'greeting': 'Boa tarde',
  'first_name': 'Ana',
  'date_label': 'Sexta-feira, 25/12',
  'manager': gestor,
  'pending': gestor
      ? {
          'total': 3,
          'items': [
            _pend(
              'Pedido de acesso · Bruno Reis',
              'Aguardando decisão',
              'blue',
              'Pessoas',
            ),
            _pend(
              'Cartão sem responsável · Rua das Flores',
              'Parado há 12 dias',
              'amber',
              'Casa em casa',
            ),
          ],
        }
      : {'total': 0, 'items': <Object>[]},
  'today': [
    {
      'time': '09:00',
      'title': 'Saída de campo · Rua das Flores',
      'detail': 'Dirigente: Clara Souza',
      'type': 'Campo',
      'past': true,
      'empty': false,
      'route': 'cartas.cec.saidas.index',
      'params': <String, String>{},
      'url': 'https://exemplo.test/s',
    },
    {
      'time': '19:30',
      'title': 'Reunião de meio de semana',
      'detail': 'Presidente: Bruno Reis',
      'type': 'Reunião',
      'past': false,
      'empty': false,
      'route': 'cartas.prog.index',
      'params': <String, String>{'tipo': 'reunioes'},
      'url': 'https://exemplo.test/r',
    },
  ],
  'cards': [
    {
      'key': 'casa',
      'module': 'Casa em casa',
      'number': '50',
      'caption': 'cartões em aberto',
      'route': 'cartas.cec.aberto',
      'params': <String, String>{},
      'url': 'https://exemplo.test/a',
    },
    {
      'key': 'territorios',
      'module': 'Cartas',
      'number': '12',
      'caption': 'territórios designados',
      'route': 'cartas.designacoes.index',
      'params': <String, String>{},
      'url': 'https://exemplo.test/d',
    },
  ],
  'my_groups': <Object>[],
  'my_day': null,
};

Map<String, Object?> _pendencias({bool vazia = false}) => {
  'total': vazia ? 0 : 5,
  'modules': vazia
      ? <Object>[]
      : [
          {'key': 'pessoas', 'label': 'Pessoas', 'count': 2},
          {'key': 'casa', 'label': 'Casa em casa', 'count': 3},
        ],
  'items': vazia
      ? <Object>[]
      : [
          _pend(
            'Pedido de acesso · Bruno Reis',
            'Aguardando decisão',
            'blue',
            'Pessoas',
          ),
          _pend(
            'Pedido de acesso · Clara Souza',
            'Aguardando decisão',
            'blue',
            'Pessoas',
          ),
          _pend(
            'Cartão sem responsável · Rua das Flores',
            'Parado há 12 dias',
            'amber',
            'Casa em casa',
          ),
          _pend(
            'Cartão sem responsável · Rua A',
            'Parado há 5 dias',
            'amber',
            'Casa em casa',
          ),
          _pend('Mapa sem revisão · Rua B', 'Pendente', 'red', 'Casa em casa'),
        ],
};

class _Repo implements ShellRepository {
  _Repo(this.r);
  final Map<String, Object?> r;
  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, Object?>? query,
  }) async {
    final v = r[path];
    if (v == null) throw Exception('sem rede');
    return Map<String, dynamic>.from(jsonDecode(jsonEncode(v)) as Map);
  }
}

class _Cache implements ShellCache {
  _Cache([Map<String, String>? d]) : data = d ?? {};
  final Map<String, String> data;
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

class _Fake extends MobileAppController {
  _Fake(this.s);
  final MobileAppState s;
  @override
  Future<MobileAppState> build() async => s;
  @override
  Future<List<OpenCard>> loadOpenCards() async => const [];
  @override
  Future<List<MobilePerson>> loadNativePeople() async => const [
    MobilePerson(
      id: 1,
      name: 'Ana Lima',
      email: 'ana@exemplo.test',
      profile: 'Superadministrador',
      isActive: true,
      isSelf: true,
    ),
    MobilePerson(
      id: 2,
      name: 'Bruno Reis',
      email: 'bruno@exemplo.test',
      profile: 'Publicador',
      isActive: true,
      isSelf: false,
    ),
    MobilePerson(
      id: 3,
      name: 'Clara Souza',
      email: 'clara@exemplo.test',
      profile: 'Dirigente',
      isActive: true,
      isSelf: false,
    ),
  ];
}

const _gestor = MobileAppState(
  isAuthenticated: true,
  isSuperAdmin: true,
  canRecordRoutes: true,
  canManageMapPoints: true,
  canViewStreetCards: true,
  canViewPeople: true,
  selectedCongregationId: 17,
  userName: 'Ana Lima',
  userEmail: 'ana@exemplo.test',
  congregations: [
    Congregation(id: 17, name: 'Vila Nova', slug: 'vila-nova'),
    Congregation(id: 18, name: 'Rio Claro', slug: 'rio-claro'),
  ],
);

const _publicador = MobileAppState(
  isAuthenticated: true,
  canViewLetters: true,
  canViewTerritories: true,
  selectedCongregationId: 17,
  userName: 'Bruno Reis',
  userEmail: 'bruno@exemplo.test',
  congregations: [Congregation(id: 17, name: 'Vila Nova', slug: 'vila-nova')],
);

Widget _app(
  MobileAppState estado, {
  Map<String, Object?>? shell,
  Map<String, Object?>? home,
  Map<String, Object?>? pend,
  _Cache? cache,
}) => ProviderScope(
  overrides: [
    mobileAppControllerProvider.overrideWith(() => _Fake(estado)),
    shellRepositoryProvider.overrideWithValue(
      _Repo({
        '/mobile/shell': shell ?? _shell(),
        '/mobile/home': home ?? _home(),
        '/mobile/pending': pend ?? _pendencias(),
        '/mobile/profile': {
          'name': estado.userName,
          'email': estado.userEmail,
          'photo_url': null,
          'profile': estado.isSuperAdmin ? 'Superadministrador' : 'Publicador',
          'congregation': 'Vila Nova',
        },
        '/mobile/search': {'screens': <Object>[], 'results': <Object>[]},
      }),
    ),
    shellCacheProvider.overrideWithValue(cache ?? _Cache()),
  ],
  child: const AppShell(),
);

Widget _solo(Widget w) => ProviderScope(
  overrides: [
    mobileAppControllerProvider.overrideWith(
      () => _Fake(const MobileAppState()),
    ),
  ],
  child: w,
);

Future<void> _espera(WidgetTester t, [int ms = 700]) async {
  await t.pump(const Duration(milliseconds: 200));
  await t.pump(Duration(milliseconds: ms));
}

Future<void> _aba(WidgetTester t, String chave) async {
  await t.tap(find.byKey(ValueKey(chave)));
  await _espera(t, 500);
}

void main() {
  testWidgets('capturas da casca', (tester) async {
    Future<void> c(
      String nome,
      Widget w, {
      Future<void> Function(WidgetTester)? antes,
      Size? tam,
      double escala = 1,
    }) async {
      await capturar(
        tester,
        'casca/$nome',
        w,
        size: tam ?? const Size(390, 844),
        textScale: escala,
        antes: (t) async {
          await _espera(t);
          if (antes != null) await antes(t);
        },
      );
      await tester.pumpWidget(const SizedBox());
    }

    await c('inicio_gestor', _app(_gestor));
    await c(
      'inicio_publicador',
      _app(
        _publicador,
        shell: _shell(
          profile: 'Publicador',
          center: 'mapa',
          slot: 'cartas',
          hasPending: false,
          modulos: [_modulos[0]],
        ),
        home: _home(gestor: false),
      ),
    );
    await c('inicio_sem_conexao', _app(_gestor.copyWith(isOffline: true)));
    await c(
      'inicio_trajeto_interrompido',
      _app(
        _gestor.copyWith(
          interruptedRoute: const RouteSnapshot(
            meters: 1350,
            activeSeconds: 1500,
          ),
        ),
      ),
    );
    await c('modulos', _app(_gestor), antes: (t) => _aba(t, 'aba-modulos'));
    await c('novo', _app(_gestor), antes: (t) => _aba(t, 'aba-centro'));
    await c(
      'modulo_pessoas',
      _app(_gestor),
      antes: (t) async {
        await _aba(t, 'aba-modulos');
        await t.ensureVisible(find.byKey(const ValueKey('modulo-pessoas')));
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.byKey(const ValueKey('modulo-pessoas')));
        await _espera(t, 800);
      },
    );
    await c(
      'secoes',
      _app(_gestor),
      antes: (t) async {
        await _aba(t, 'aba-modulos');
        await t.ensureVisible(find.byKey(const ValueKey('modulo-pessoas')));
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.byKey(const ValueKey('modulo-pessoas')));
        await _espera(t, 800);
        await t.tap(find.byKey(const ValueKey('titulo-secao')));
        await _espera(t, 600);
      },
    );
    await c(
      'pendencias_cheia',
      _app(_gestor),
      antes: (t) => _aba(t, 'aba-vaga'),
    );
    await c(
      'pendencias_vazia',
      _app(_gestor, pend: _pendencias(vazia: true)),
      antes: (t) => _aba(t, 'aba-vaga'),
    );
    await c(
      'conta_superadmin',
      _app(_gestor),
      antes: (t) => _aba(t, 'aba-conta'),
    );
    await c(
      'conta_publicador',
      _app(
        _publicador,
        shell: _shell(
          profile: 'Publicador',
          center: 'mapa',
          slot: 'cartas',
          hasPending: false,
          modulos: [_modulos[0]],
        ),
        home: _home(gestor: false),
      ),
      antes: (t) => _aba(t, 'aba-conta'),
    );
    await c(
      'busca',
      _app(_gestor),
      antes: (t) async {
        await t.tap(find.byKey(const ValueKey('acao-busca')));
        await _espera(t, 600);
      },
    );
    await c('entrada', _solo(const LoginScreen(state: MobileAppState())));
    await c(
      'espera',
      _solo(
        const PendingAccountScreen(
          state: MobileAppState(
            isAccountPending: true,
            userName: 'Ana Lima',
            userEmail: 'ana@exemplo.test',
          ),
        ),
      ),
    );
    await c(
      'sem_conexao',
      _solo(
        const ConnectionLostScreen(
          state: MobileAppState(isConnectionLost: true),
        ),
      ),
    );
    // Variantes apertadas.
    for (final v in [
      (const Size(320, 640), 1.0, '320'),
      (const Size(390, 844), 1.3, '13x'),
    ]) {
      await c('inicio_${v.$3}', _app(_gestor), tam: v.$1, escala: v.$2);
      await c(
        'modulos_${v.$3}',
        _app(_gestor),
        tam: v.$1,
        escala: v.$2,
        antes: (t) => _aba(t, 'aba-modulos'),
      );
      await c(
        'conta_${v.$3}',
        _app(_gestor),
        tam: v.$1,
        escala: v.$2,
        antes: (t) => _aba(t, 'aba-conta'),
      );
      await c(
        'pendencias_${v.$3}',
        _app(_gestor),
        tam: v.$1,
        escala: v.$2,
        antes: (t) => _aba(t, 'aba-vaga'),
      );
    }
  });
}
