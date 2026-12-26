// Capturas da Casa em casa (dados fictícios).
// fl.sh test tool/capturas/casa_test.dart --dart-define=CAPTURAS=<pasta>
import 'package:cartas/location/current_position.dart';
import 'package:cartas/location/my_location.dart';
import 'package:cartas/location/location_access.dart';
import 'package:cartas/models/field_locations.dart';
import 'package:cartas/models/follow_up.dart';
import 'package:cartas/screens/casa_shared.dart';
import 'package:cartas/screens/follow_up_screen.dart';
import 'package:cartas/screens/location_point_picker.dart';
import 'package:cartas/screens/map_point_sheets.dart';
import 'package:cartas/screens/street_card_detail_screen.dart';
import 'package:latlong2/latlong.dart';
import 'package:cartas/models/mobile_models.dart';
import 'package:cartas/screens/casa_map_screen.dart';
import 'package:cartas/screens/field_locations_screen.dart';
import 'package:cartas/screens/street_cards_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import '../../test/support/fake_geolocator.dart';
import 'capturar.dart';

Map<String, dynamic> _card(
  int id,
  String code,
  String nome,
  String status,
  String label, {
  String? ultimo,
  int? metros,
  double dx = 0,
}) => {
  'id': id,
  'code': code,
  'name': nome,
  'neighborhood': 'Vila Nova',
  'group': 'Grupo ${id % 3 + 1}',
  'streets_count': 3,
  'entrances_count': 0,
  'street_names': ['Rua das Flores', 'Rua A'],
  'street_lines': [
    {
      'name': 'Rua das Flores',
      'coordinates': [
        [-43.13 + dx, -22.43],
        [-43.129 + dx, -22.4295],
        [-43.128 + dx, -22.4305],
      ],
    },
    {
      'name': 'Rua A',
      'coordinates': [
        [-43.1295 + dx, -22.4298],
        [-43.1285 + dx, -22.4292],
      ],
    },
  ],
  'status': {'key': status, 'label': label},
  'meters': metros,
  'last_worked_at': ultimo,
};

final _cartoes = [
  StreetCardSummary.fromJson(
    _card(
      1,
      '1.001',
      'Vila Nova, Rua das Flores e Rua A',
      'concluido',
      'Concluído',
      ultimo: '2026-12-23',
      metros: 1600,
    ),
  ),
  StreetCardSummary.fromJson(
    _card(
      2,
      '1.002',
      'Centro',
      'em_andamento',
      'Em andamento',
      ultimo: '2026-12-20',
      metros: 2300,
      dx: .003,
    ),
  ),
  StreetCardSummary.fromJson(
    _card(
      3,
      '1.003',
      'Rua A e travessas',
      'pendente',
      'Não trabalhado',
      metros: 900,
      dx: .006,
    ),
  ),
];

class _Fake extends MobileAppController {
  _Fake(this.initial);
  final MobileAppState initial;

  @override
  Future<MobileAppState> build() async => initial;
  @override
  Future<void> ensureMapsConfigured() async {}
  @override
  Future<void> refreshStreetCards({
    bool force = false,
    bool includeGeometry = false,
  }) async {}
  @override
  Future<void> refreshTerritories({bool force = false}) async {}
  @override
  Future<void> refreshMapPoints({bool force = false}) async {}
  @override
  Future<StreetCardDetail> loadStreetCard(int id) async =>
      StreetCardDetail.fromJson({
        'street_card': {
          ..._card(
            id,
            '1.00$id',
            'Vila Nova, Rua das Flores e Rua A',
            id == 1 ? 'concluido' : 'em_andamento',
            id == 1 ? 'Concluído' : 'Em andamento',
            ultimo: '2026-12-23',
            metros: 1600,
          ),
          'description': 'Começa na praça e segue até o fim da Rua A.',
          'can_test_route': id == 2,
          'route_recording': {'permitido': true, 'motivo': ''},
          'streets': _card(id, '', '', 'x', 'x')['street_lines'],
          'entrances': [],
          'recorded_routes': [],
          'recorded_route_users': [],
        },
      });
  @override
  Future<List<StreetRecordedRoute>> loadStreetCardRoutes({
    required int streetCardId,
    String? routeDate,
    int? routeUserId,
  }) async => const [];
  @override
  Future<CoverageData> loadCoverage({int? year}) async =>
      CoverageData.fromJson(_cobertura);
  @override
  Future<List<OpenCard>> loadOpenCards() async => [
    OpenCard.fromJson({
      'id': 2,
      'code': '1.002',
      'name': 'Centro',
      'neighborhood': 'Vila Nova',
      'state': 'em_andamento',
      'weekend': false,
      'km': 2.3,
      'days_worked': 2,
      'started_at': '2026-12-10',
      'last_work_at': '2026-12-20',
      'streets': ['Rua das Flores', 'Rua A', 'Rua B'],
      'worked_streets': ['Rua das Flores'],
    }),
    OpenCard.fromJson({
      'id': 3,
      'code': '1.003',
      'name': 'Rua A e travessas',
      'state': 'nao_trabalhado',
      'weekend': true,
      'km': .9,
      'streets': ['Rua A'],
      'worked_streets': <String>[],
    }),
  ];
  @override
  Future<S13Sheet> loadS13({int? year}) async => S13Sheet.fromJson({
    'year': 2027,
    'years': [2027, 2026],
    'rows': [
      {
        'number': '1.001',
        'place': 'Vila Nova, Rua das Flores',
        'continuation': false,
        'last_completion': '2026-04-26',
        'assignments': [
          {
            'publisher': 'ANA LIMA',
            'assigned_at': '2026-09-14',
            'completed_at': '2026-09-27',
          },
          {
            'publisher': 'BRUNO REIS',
            'assigned_at': '2026-11-02',
            'completed_at': null,
          },
        ],
      },
      {
        'number': '1.002',
        'place': 'Centro',
        'continuation': false,
        'assignments': [],
      },
    ],
  });
  @override
  Future<LeadersAvailabilityData> loadLeadersAvailability() async =>
      LeadersAvailabilityData.fromJson({
        'enabled': true,
        'weekdays': [
          'domingo',
          'segunda',
          'terça',
          'quarta',
          'quinta',
          'sexta',
          'sábado',
        ],
        'periods': ['manha', 'tarde', 'noite'],
        'leaders': [
          {
            'id': 1,
            'name': 'Ana Lima',
            'slots': ['0:manha', '6:tarde', '3:noite'],
          },
          {'id': 2, 'name': 'Bruno Reis', 'slots': <String>[]},
        ],
      });
  @override
  Future<FieldLocationsPage> loadFieldLocations() async =>
      FieldLocationsPage.fromJson({
        'permissions': {'can_manage': true},
        'locations': [
          {
            'id': 1,
            'name': 'Salão do Reino',
            'address': 'Rua das Flores, 10 - Vila Nova',
            'reference': 'Em frente à padaria',
            'lat': -22.43,
            'lng': -43.13,
            'maps_url': 'https://maps.example/p',
            'active': true,
          },
          {
            'id': 2,
            'name': 'Casa de Clara Souza',
            'address': 'Rua A, 55',
            'active': true,
          },
          {'id': 3, 'name': 'Reunião online', 'virtual': true, 'active': true},
        ],
      });
}

Map<String, dynamic> _bq(String c, String st) => {
  'cartao_id': 1,
  'codigo': c,
  'nome': 'Vila Nova — Rua A',
  'estado': st,
  'km': 1.5,
  'referencia': '2026-11-10',
  'dias_sem_atividade': 40,
  'dias_trabalhados': 2,
  'iniciado_em': '2026-11-08',
};
final _cobertura = {
  'ano_servico': 2027,
  'current_year': 2027,
  'total_cartoes': 110,
  'por_estado': {
    'concluido': {'cartoes': 48, 'km': 80.5, 'pct_km': 40.2},
    'em_andamento': {'cartoes': 14, 'km': 20.0, 'pct_km': 10.0},
    'nao_trabalhado': {'cartoes': 48, 'km': 100.0, 'pct_km': 49.8},
  },
  'km': {'total': 200.5, 'restante': 120.0},
  'ritmo': {'cartoes_por_semana': 1.5},
  'previsao': {'data': '2027-03-01'},
  'quadro': {
    'meio_semana': [
      _bq('1.001', 'em_andamento'),
      _bq('1.004', 'nao_trabalhado'),
    ],
    'fim_de_semana': [_bq('9.001', 'nao_trabalhado')],
    'mais_antigos': [_bq('2.001', 'nao_trabalhado')],
    'fechamento': [_bq('3.001', 'em_andamento')],
    'limite_dias_sem_atividade': 30,
  },
  'por_grupo': [
    {
      'rotulo': 'Grupo 1',
      'total': 49,
      'concluido': 18,
      'pct_concluido': 36.7,
      'km_restante': 55.1,
    },
  ],
  'cartoes': [],
  'alertas': ['3 cartões sem atividade há mais de 30 dias'],
};

CardWorkDetail _trabalho(int id) => CardWorkDetail.fromJson({
  'id': id,
  'code': '1.00$id',
  'name': 'Centro',
  'group': 'Grupo 2',
  'status': id == 1
      ? {'key': 'concluido', 'label': 'Concluído'}
      : {'key': 'em_andamento', 'label': 'Em andamento'},
  'last': {
    'date': '2026-12-23',
    'days': 3,
    'by': 'Ana Lima',
    'leader': 'Bruno Reis',
    'note': 'Pouca gente em casa à tarde.',
  },
  'started_at': '2026-12-10',
  'completed_at': id == 1 ? '2026-12-23' : null,
  'completed_by': id == 1 ? 'Ana Lima' : null,
  'progress': {'done': id == 1 ? 3 : 1, 'total': 3, 'detailed': true},
  'days_in_cycle': 2,
  'partials': id == 1
      ? []
      : [
          {
            'street': 'Rua A',
            'meters': 180,
            'date': '2026-12-23',
            'text': 'Até o número 120',
          },
        ],
  'times': 2,
  'last_dates': ['2026-12-23', '2026-12-20'],
});

final _geo = FakeGeolocator();
final _access = LocationAccess(
  geolocator: _geo,
  isIOS: false,
  isAndroid: false,
  checkTimeout: const Duration(milliseconds: 80),
  requestTimeout: const Duration(milliseconds: 150),
);

Widget _app(Widget child, {bool gerencia = true}) => ProviderScope(
  overrides: [
    mobileAppControllerProvider.overrideWith(
      () => _Fake(
        MobileAppState(
          selectedCongregationId: 1,
          canViewStreetCards: true,
          canManageTerritoryCards: gerencia,
          canManageFieldLocations: gerencia,
          canManageMapPoints: gerencia,
          streetCards: _cartoes,
        ),
      ),
    ),
    cardWorkDetailProvider.overrideWith((ref, id) async => _trabalho(id)),
    locationAccessProvider.overrideWithValue(_access),
    currentPositionProvider.overrideWithValue(
      CurrentPosition(access: _access, geolocator: _geo),
    ),
  ],
  child: Consumer(
    builder: (context, ref, _) => ref
        .watch(mobileAppControllerProvider)
        .when(
          data: (_) => Navigator(
            onGenerateRoute: (_) =>
                MaterialPageRoute<void>(builder: (_) => child),
          ),
          error: (e, _) => Text('$e'),
          loading: () => const SizedBox.shrink(),
        ),
  ),
);

/// Simula a folha aberta sobre o mapa (o seletor raiz das capturas fica fora
/// do ProviderScope, então a folha real não abre aqui).
class _Folha extends ConsumerWidget {
  const _Folha({required this.title, required this.corpo});
  final String title;
  final Widget Function(BuildContext, WidgetRef) corpo;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Stack(
    children: [
      const CasaMapScreen(),
      const Positioned.fill(child: ColoredBox(color: Color(0x66000000))),
      Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                if (title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                Flexible(
                  child: SingleChildScrollView(child: corpo(context, ref)),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

final _ponto = MapPoint(
  id: 1,
  position: const LatLng(-22.43, -43.13),
  title: 'Casa azul',
  address: 'Rua A, 120',
  type: 'Não bater',
  color: const Color(0xFFC0392B),
  notes: 'Pediu para não voltar.',
);

/// `capturar` desliga a sombra de teste; devolve ao fim do corpo para a
/// verificação de invariantes do flutter_test não reclamar.
void _t(String nome, Future<void> Function(WidgetTester) corpo) =>
    testWidgets(nome, (tester) async {
      await corpo(tester);
      debugDisableShadows = true;
    });

void main() {
  GeolocatorPlatform.instance = _geo;

  _t('cartoes', (tester) async {
    await capturar(tester, 'cartoes_390', _app(const StreetCardsScreen()));
    await capturar(
      tester,
      'cartoes_320',
      _app(const StreetCardsScreen()),
      size: const Size(320, 700),
    );
    await capturar(
      tester,
      'cartoes_390_x13',
      _app(const StreetCardsScreen()),
      textScale: 1.3,
    );
  });

  _t('mapa', (tester) async {
    await capturar(tester, 'mapa_390', _app(const CasaMapScreen()));
  });

  _t('locais', (tester) async {
    await capturar(tester, 'locais_390', _app(const FieldLocationsScreen()));
    await capturar(
      tester,
      'locais_320_x13',
      _app(const FieldLocationsScreen()),
      size: const Size(320, 700),
      textScale: 1.3,
    );
  });

  _t('detalhe', (tester) async {
    final card = _cartoes[1];
    await capturar(
      tester,
      'detalhe_andamento_390',
      _app(StreetCardDetailScreen(card: card)),
    );
    await capturar(
      tester,
      'detalhe_andamento_320_x13',
      _app(StreetCardDetailScreen(card: card)),
      size: const Size(320, 700),
      textScale: 1.3,
    );
    await capturar(
      tester,
      'detalhe_concluido_390',
      _app(StreetCardDetailScreen(card: _cartoes[0])),
    );
    await capturar(
      tester,
      'detalhe_sem_gestao_390',
      _app(StreetCardDetailScreen(card: card), gerencia: false),
    );
  });

  _t('lista folhas', (tester) async {
    await capturar(
      tester,
      'lista_filtros_390',
      _app(const StreetCardsScreen()),
      antes: (t) async {
        await t.tap(find.byType(CasaSquareButton));
        await t.pump(const Duration(milliseconds: 500));
      },
    );
    await capturar(
      tester,
      'lista_ordem_390',
      _app(const StreetCardsScreen()),
      antes: (t) async {
        await t.tap(find.byKey(const ValueKey('cartoes-ordem')));
        await t.pump(const Duration(milliseconds: 500));
      },
    );
  });

  _t('mapa folhas', (tester) async {
    await capturar(
      tester,
      'mapa_rua_390',
      _app(
        _Folha(
          title: '1.002 · Centro',
          corpo: (context, ref) => CasaStreetSheetBody(
            card: _cartoes[1],
            canRegister: true,
            onOpenCard: (_) {},
            hostContext: context,
            ref: ref,
          ),
        ),
      ),
    );
    await capturar(
      tester,
      'mapa_ponto_390',
      _app(
        _Folha(
          title: '',
          corpo: (context, ref) => MapPointDetailsSheet(point: _ponto),
        ),
      ),
    );
    await capturar(
      tester,
      'ponto_novo_390',
      _app(
        _Folha(
          title: 'Adicionar ponto',
          corpo: (context, ref) =>
              const MapPointFormSheet(position: LatLng(-22.43, -43.13)),
        ),
      ),
    );
    await capturar(
      tester,
      'mapa_filtros_390',
      _app(const CasaMapScreen()),
      antes: (t) async {
        await t.tap(find.byKey(const ValueKey('mapa-filtros')));
        await t.pump(const Duration(milliseconds: 500));
      },
    );
  });

  _t('acompanhamento', (tester) async {
    for (final e in {
      'cobertura': FollowUpSection.coverage,
      'aberto': FollowUpSection.openCards,
      's13': FollowUpSection.s13,
      'dirigentes': FollowUpSection.leaders,
    }.entries) {
      await capturar(
        tester,
        '${e.key}_390',
        _app(FollowUpScreen(section: e.value)),
      );
    }
    await capturar(
      tester,
      's13_320_x13',
      _app(const FollowUpScreen(section: FollowUpSection.s13)),
      size: const Size(320, 700),
      textScale: 1.3,
    );
    await capturar(
      tester,
      'dirigentes_320_x13',
      _app(const FollowUpScreen(section: FollowUpSection.leaders)),
      size: const Size(320, 700),
      textScale: 1.3,
    );
  });

  _t('locais form e ponto', (tester) async {
    await capturar(
      tester,
      'local_novo_390',
      _app(const FieldLocationsScreen()),
      antes: (t) async {
        await t.tap(find.byKey(const ValueKey('local-novo')));
        await t.pump(const Duration(milliseconds: 700));
      },
    );
    await capturar(
      tester,
      'escolher_ponto_390',
      _app(
        const LocationPointPicker(
          center: LatLng(-22.43, -43.13),
          zoom: 15,
          initial: LatLng(-22.43, -43.13),
        ),
      ),
    );
  });
}
