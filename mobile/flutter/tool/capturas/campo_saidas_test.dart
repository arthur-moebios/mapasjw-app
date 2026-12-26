// Capturas das telas de saídas de campo (dados fictícios).
// fl.sh test tool/capturas/campo_saidas_test.dart --dart-define=CAPTURAS=<pasta>
import 'package:cartas/location/current_position.dart';
import 'package:cartas/location/location_access.dart';
import 'package:cartas/location/my_location.dart';
import 'package:cartas/location/ui/map_placeholder.dart';
import 'package:cartas/models/field_public_view.dart';
import 'package:cartas/models/mobile_models.dart';
import 'package:cartas/screens/field_outings_screen.dart';
import 'package:cartas/screens/field_public_view_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import '../../test/support/fake_geolocator.dart';
import 'capturar.dart';

final _hoje = DateTime(2026, 12, 26);

Map<String, dynamic> _saida(
  int id,
  String hora,
  String local,
  String situacao, {
  String leader = 'Ana Lima',
  bool online = false,
  bool ponto = true,
}) => {
  'id': id,
  'date': '2026-12-26',
  'time': hora,
  'leader': leader,
  'notes': id == 1 ? 'Levar revistas e água.' : '',
  'all_groups': id == 2,
  'groups': id == 2
      ? []
      : [
          {'id': 3, 'name': 'Grupo 3', 'color': '#34745A'},
          {'id': 4, 'name': 'Grupo 4', 'color': '#2563EB'},
        ],
  'location': {
    'id': id,
    'name': local,
    'address': 'Rua das Flores, 100 - Centro',
    'reference': id == 1 ? 'Em frente à padaria' : '',
    'lat': ponto ? -22.43 : null,
    'lng': ponto ? -43.13 : null,
    'maps_url': 'https://maps.example/p',
    'online': online,
  },
  'situation': {
    'slug': situacao,
    'label': {
      'pendente': 'Pendente',
      'concluida': 'Concluída',
      'cancelada': 'Não houve',
    }[situacao],
  },
  'territory_cards': id == 1
      ? [
          {'id': 14, 'code': '1.014', 'name': 'Vila Nova'},
          {'id': 15, 'code': '1.015', 'name': 'Rua A'},
        ]
      : [],
  'street_points': [],
};

FieldCalendarData _calendario({
  bool manage = true,
}) => FieldCalendarData.fromJson({
  'month': '2026-12',
  'outings': [
    _saida(1, '08:30', 'Salão do Reino', 'pendente'),
    _saida(2, '09:30', 'Praça Central', 'concluida', leader: 'Bruno Reis'),
    _saida(3, '16:00', 'Casa de Clara Souza', 'cancelada'),
    {..._saida(4, '09:00', 'Praça Central', 'pendente'), 'date': '2026-12-27'},
    {..._saida(5, '09:00', 'Praça Central', 'pendente'), 'date': '2026-12-20'},
  ],
  'patterns': [
    {
      'id': 1,
      'name': 'Sábado de manhã',
      'weekdays': [6],
      'time': '09:00',
      'leader': 'Ana Lima',
      'notes': '',
      'all_groups': true,
      'groups': [],
      'is_active': true,
      'description': 'Sáb · 09:00',
      'location': {'id': 1, 'name': 'Salão do Reino'},
    },
    {
      'id': 2,
      'name': '',
      'weekdays': [3],
      'time': '19:30',
      'leader': '',
      'notes': '',
      'all_groups': false,
      'groups': [
        {'id': 3, 'name': 'Grupo 3', 'color': '#34745A'},
      ],
      'is_active': false,
      'description': 'Qua · 19:30',
    },
  ],
  'locations': [
    {'id': 1, 'name': 'Salão do Reino', 'address': 'Rua A, 10'},
  ],
  'groups': [
    {'id': 3, 'name': 'Grupo 3', 'color': '#34745A'},
    {'id': 4, 'name': 'Grupo 4', 'color': '#2563EB'},
  ],
  'leaders': ['Ana Lima', 'Bruno Reis'],
  'permissions': {'can_manage': manage, 'can_manage_locations': manage},
});

class _Fake extends MobileAppController {
  _Fake(this.initial, {this.publico});

  final MobileAppState initial;
  final Map<String, dynamic>? publico;

  @override
  Future<MobileAppState> build() async => initial;

  @override
  Future<void> ensureMapsConfigured() async {}

  @override
  Future<void> refreshFieldCalendar({
    required String month,
    bool force = false,
  }) async {}

  @override
  Future<FieldPublicView> loadFieldPublicView() async =>
      FieldPublicView.fromJson(publico!);
}

final _geo = FakeGeolocator();
final _access = LocationAccess(
  geolocator: _geo,
  isIOS: false,
  isAndroid: false,
  checkTimeout: const Duration(milliseconds: 80),
  requestTimeout: const Duration(milliseconds: 150),
);

Widget _app(Widget child, _Fake fake) => ProviderScope(
  overrides: [
    mobileAppControllerProvider.overrideWith(() => fake),
    locationAccessProvider.overrideWithValue(_access),
    currentPositionProvider.overrideWithValue(
      CurrentPosition(access: _access, geolocator: _geo),
    ),
  ],
  child: Consumer(
    builder: (context, ref, _) => ref
        .watch(mobileAppControllerProvider)
        .when(
          data: (_) => child,
          error: (e, _) => Text('$e'),
          loading: () => const SizedBox.shrink(),
        ),
  ),
);

MobileAppState _estado({bool manage = true}) => MobileAppState(
  selectedCongregationId: 1,
  canViewFieldOutings: true,
  fieldCalendar: _calendario(manage: manage),
);

Map<String, dynamic> _pub(String id, String data, {bool mapa = true}) => {
  'id': int.parse(id),
  'date': data,
  'time': '09:00',
  'cancelled': false,
  'address': 'Rua das Flores, 100 - Centro',
  'reference': 'Praça Fictícia',
  'latitude': mapa ? -22.43 : null,
  'longitude': mapa ? -43.13 : null,
  'maps_link': 'https://maps.example/p',
  'leader': 'Ana Lima',
  'groups': ['Todos os grupos'],
  'note': 'Levar água',
};

void main() {
  GeolocatorPlatform.instance = _geo;
  Widget saidas({bool manage = true, int section = 0}) => _app(
    FieldOutingsScreen(now: () => _hoje, initialSection: section),
    _Fake(_estado(manage: manage)),
  );

  testWidgets('saidas', (tester) async {
    await capturar(tester, 'saidas-390', saidas());
    await capturar(tester, 'saidas-leitor-390', saidas(manage: false));
  });
  testWidgets('saidas 320 e escala', (tester) async {
    await capturar(tester, 'saidas-320', saidas(), size: const Size(320, 800));
    await capturar(tester, 'saidas-escala13', saidas(), textScale: 1.3);
  });
  testWidgets('saidas folhas', (tester) async {
    await capturar(
      tester,
      'saidas-mais',
      saidas(),
      antes: (t) async {
        await t.tap(find.byTooltip('Mais ações'));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
    await capturar(
      tester,
      'saidas-opcoes',
      saidas(),
      antes: (t) async {
        await t.tap(find.byTooltip('Opções da saída').first);
        await t.pump(const Duration(milliseconds: 400));
      },
    );
    await capturar(
      tester,
      'saidas-nova',
      saidas(),
      antes: (t) async {
        await t.tap(find.text('Nova saída'));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
  });
  testWidgets('padroes e designacoes', (tester) async {
    await capturar(tester, 'padroes-390', saidas(section: 1));
  });
  testWidgets('campo publico', (tester) async {
    appMapPlaceholder = true;
    addTearDown(() => appMapPlaceholder = false);
    final fake = _Fake(
      const MobileAppState(canViewFieldView: true, selectedCongregationId: 1),
      publico: {
        'congregation_id': 1,
        'today': '2026-12-26',
        'upcoming_notice': false,
        'featured': _pub('1', '2026-12-26'),
        'upcoming': [
          _pub('2', '2026-12-27', mapa: false),
          _pub('3', '2026-12-29'),
        ],
      },
    );
    await capturar(
      tester,
      'publico-390',
      _app(const FieldPublicViewScreen(), fake),
    );
    await capturar(
      tester,
      'publico-escala13',
      _app(const FieldPublicViewScreen(), fake),
      textScale: 1.3,
    );
  });
}
