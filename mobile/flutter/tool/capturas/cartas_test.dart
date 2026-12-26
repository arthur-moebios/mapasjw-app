// Capturas do módulo Cartas (dados fictícios): lista, mapa, condomínio,
// assistente, citações e designações.
import 'package:cartas/location/my_location.dart';
import 'package:cartas/location/ui/map_placeholder.dart';
import 'package:cartas/models/mobile_models.dart';
import 'package:cartas/screens/designations_screen.dart';
import 'package:cartas/screens/letters_map_screen.dart';
import 'package:cartas/screens/letters_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'capturar.dart';

Map<String, dynamic> _cond(
  int id,
  String code,
  String name,
  String address, {
  int total = 240,
  int delivered = 0,
  int? pct,
  bool blocked = false,
  bool located = true,
  bool approx = false,
  String? status,
  int blocks = 4,
  int floors = 12,
}) => {
  'id': id,
  'code': code,
  'name': name,
  'address': address,
  'apartments_count': total,
  'delivered_count': delivered,
  'worked_count': delivered,
  'progress_percent': pct ?? (total == 0 ? 0 : (delivered * 100 ~/ total)),
  'blocked': blocked,
  'campaign_name': 'Normal - 2027',
  'blocks_count': blocks,
  'floors_count': floors,
  if (located) 'latitude': -22.43 + id * .004,
  if (located) 'longitude': -43.13 + id * .003,
  'location_approximate': approx,
  if (status != null) 'status': {'key': status, 'label': status},
};

final _condos = [
  _cond(
    1,
    '12.001',
    'Residencial Ipê',
    'Rua A, 10 - Centro',
    status: 'nao_iniciado',
  ),
  _cond(
    2,
    '12.007',
    'Residencial Jardim das Flores e Clube',
    'Rua das Flores, 120 - Centro',
    delivered: 120,
    status: 'em_andamento',
    blocks: 6,
    floors: 8,
  ),
  _cond(
    3,
    '12.010',
    'Vila Nova Park',
    'Rua A, 45',
    total: 65,
    delivered: 65,
    pct: 100,
    status: 'concluido',
    blocks: 2,
    floors: 6,
  ),
  _cond(
    4,
    '12.015',
    'Torres do Sol',
    'Av. Central, 900',
    blocked: true,
    status: 'bloqueado',
  ),
  _cond(
    5,
    '12.020',
    'Edifício Aurora',
    'Rua B, 7',
    located: false,
    status: 'nao_iniciado',
  ),
  _cond(
    6,
    '12.021',
    'Condomínio Horizonte',
    'Rua C, 88',
    approx: true,
    delivered: 10,
    status: 'em_andamento',
  ),
].map(CondominiumSummary.fromJson).toList();

class _Fake extends MobileAppController {
  @override
  Future<MobileAppState> build() async => MobileAppState(
    selectedCongregationId: 1,
    canViewLetters: true,
    isMapsConfigured: true,
    condominiums: _condos,
  );

  @override
  Future<void> refreshCondominiums({bool force = false}) async {}

  @override
  Future<CondominiumDetail> loadCondominium(
    int condominiumId, {
    int? campaignId,
  }) async => CondominiumDetail.fromJson(_detailJson());

  @override
  Future<MobileDesignationsData> loadNativeDesignations() async =>
      MobileDesignationsData.fromJson({
        'summary': {'people': 3, 'condominiums': 2},
        'assignments': [
          for (final (i, p) in [
            (1, 'Ana Lima'),
            (2, 'Bruno Reis'),
            (3, 'Clara Souza'),
            (1, 'Ana Lima'),
          ].indexed)
            {
              'id': i,
              'person_id': p.$1,
              'person': p.$2,
              'condominium_id': i % 2 + 1,
              'condominium': i % 2 == 0 ? 'Residencial Ipê' : 'Vila Nova Park',
              'place': 'Bloco ${i + 1}',
              'level': 'Bloco',
              'since': '2026-1$i-0${i + 1}',
            },
        ],
      });
}

class _FakeLocation extends MyLocation {
  @override
  MyLocationState build() => const MyLocationState(
    position: LatLng(-22.425, -43.125),
    permitted: true,
  );
}

Map<String, dynamic> _apt(
  int id,
  String n,
  String block,
  int floor,
  String status,
  String label,
  String color, {
  String? by,
}) => {
  'id': id,
  'block_name': block,
  'block_number': block == 'Bloco A' ? 1 : 2,
  'floor_number': floor,
  'apartment_number': n,
  'apartment_number_value': n,
  'status': status,
  'status_label': label,
  'status_color': color,
  'can_update': true,
  'written_by': by,
};

Map<String, dynamic> _detailJson() => {
  'condominium': {
    'id': 2,
    'code': '12.007',
    'name': 'Residencial Jardim das Flores e Clube',
    'address': 'Rua das Flores, 120 - Centro',
    'observations': 'Falar com a portaria antes de entrar.',
  },
  'campaign': {'id': 8, 'name': 'Normal - 2027', 'is_open': true},
  'campaigns': [
    {'id': 8, 'name': 'Normal - 2027', 'is_open': true},
    {'id': 7, 'name': 'Especial - 2026', 'is_open': false},
  ],
  'can_choose_campaign': true,
  'can_update_status': true,
  'is_manager': true,
  'publisher_name': 'Ana Lima',
  'congregation_people': ['Ana Lima', 'Bruno Reis'],
  'status_flow': {
    'empty': 'no',
    'written': 'pending',
    'enveloped': 'envelopada',
    'delivered': 'ok',
  },
  'letter_statuses': [
    {'slug': 'no', 'label': 'Não registrada', 'color': '#6B7785'},
    {'slug': 'pending', 'label': 'Escrita', 'color': '#D98A00'},
    {'slug': 'envelopada', 'label': 'Envelopada', 'color': '#2563EB'},
    {
      'slug': 'ok',
      'label': 'Entregue',
      'color': '#196B24',
      'counts_as_delivered': true,
    },
  ],
  'publications': [
    {
      'codigo': 'lmd',
      'titulo': 'Ame as Pessoas',
      'topicos': ['Bondade'],
    },
  ],
  'apartments': [
    for (final (i, f) in [1, 1, 1, 2, 2, 3, 3].indexed)
      _apt(
        10 + i,
        '${f}0${i % 4 + 1}',
        'Bloco A',
        f,
        ['no', 'pending', 'ok', 'envelopada', 'no', 'ok', 'no'][i],
        [
          'Não registrada',
          'Escrita',
          'Entregue',
          'Envelopada',
          'Não registrada',
          'Entregue',
          'Não registrada',
        ][i],
        [
          '#6B7785',
          '#D98A00',
          '#196B24',
          '#2563EB',
          '#6B7785',
          '#196B24',
          '#6B7785',
        ][i],
        by: i == 1 ? 'Bruno Reis' : null,
      ),
    _apt(40, '201', 'Bloco B', 2, 'ok', 'Entregue', '#196B24'),
    _apt(41, '202', 'Bloco B', 2, 'no', 'Não registrada', '#6B7785'),
  ],
};

Future<Widget> _app(Widget child, {bool location = false}) async {
  final container = ProviderContainer(
    overrides: [
      mobileAppControllerProvider.overrideWith(_Fake.new),
      if (location) myLocationProvider.overrideWith(_FakeLocation.new),
    ],
  );
  addTearDown(container.dispose);
  await container.read(mobileAppControllerProvider.future);
  return UncontrolledProviderScope(container: container, child: child);
}

void main() {
  testWidgets('lista', (tester) async {
    await capturar(
      tester,
      'cartas_lista_390',
      await _app(const LettersScreen()),
    );
    await capturar(
      tester,
      'cartas_lista_perto_390',
      await _app(const LettersScreen(), location: true),
    );
    await capturar(
      tester,
      'cartas_lista_320',
      await _app(const LettersScreen()),
      size: const Size(320, 640),
    );
    await capturar(
      tester,
      'cartas_lista_escala13',
      await _app(const LettersScreen(), location: true),
      textScale: 1.3,
    );
    await capturar(
      tester,
      'cartas_lista_ordenar',
      await _app(const LettersScreen()),
      antes: (t) async {
        await t.tap(find.byKey(const ValueKey('ordenar-condominios')));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
  });

  testWidgets('mapa', (tester) async {
    appMapPlaceholder = true;
    addTearDown(() => appMapPlaceholder = false);
    await capturar(
      tester,
      'cartas_mapa_390',
      await _app(const LettersMapScreen(), location: true),
    );
    await capturar(
      tester,
      'cartas_mapa_perto_aberto',
      await _app(const LettersMapScreen(), location: true),
      antes: (t) async {
        await t.drag(find.text('Perto de você'), const Offset(0, -400));
        await t.pump(const Duration(milliseconds: 600));
      },
    );
    await capturar(
      tester,
      'cartas_mapa_perto_meia',
      await _app(const LettersMapScreen(), location: true),
      antes: (t) async {
        await t.drag(find.text('Perto de você'), const Offset(0, -220));
        await t.pump(const Duration(milliseconds: 600));
      },
    );
    await capturar(
      tester,
      'cartas_mapa_marcador',
      await _app(const LettersMapScreen(), location: true),
      antes: (t) async {
        await t.drag(find.text('Perto de você'), const Offset(0, -400));
        await t.pump(const Duration(milliseconds: 600));
        await t.tap(find.text('Residencial Ipê').first);
        await t.pump(const Duration(milliseconds: 400));
      },
    );
    await capturar(
      tester,
      'cartas_mapa_sem_localizacao',
      await _app(const LettersMapScreen()),
      antes: (t) async {
        await t.tap(find.byKey(const ValueKey('sem-localizacao')));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
    await capturar(
      tester,
      'cartas_mapa_filtro',
      await _app(const LettersMapScreen()),
      antes: (t) async {
        await t.tap(find.byKey(const ValueKey('filtro-mapa')));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
  });

  testWidgets('condominio', (tester) async {
    final w = CondominiumLettersScreen(condominium: _condos[1]);
    await capturar(
      tester,
      'cartas_condominio_390',
      await _app(w, location: true),
    );
    await capturar(
      tester,
      'cartas_condominio_320',
      await _app(w),
      size: const Size(320, 700),
    );
    await capturar(
      tester,
      'cartas_condominio_escala13',
      await _app(w),
      textScale: 1.3,
    );
    await capturar(
      tester,
      'cartas_condominio_campanha',
      await _app(w),
      antes: (t) async {
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.text('Campanha · toque para trocar'));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
    await capturar(
      tester,
      'cartas_assistente',
      await _app(w),
      antes: (t) async {
        await t.pump(const Duration(milliseconds: 300));
        await t.ensureVisible(find.text('102').first);
        await t.pump();
        await t.tap(find.text('102').first);
        await t.pump(const Duration(milliseconds: 600));
      },
    );
  });

  testWidgets('designacoes', (tester) async {
    await capturar(
      tester,
      'cartas_designacoes_390',
      await _app(const DesignationsScreen()),
    );
    await capturar(
      tester,
      'cartas_designacoes_320',
      await _app(const DesignationsScreen()),
      size: const Size(320, 640),
    );
  });
}
