// Capturas da área "grupo": Meu grupo, trecho, Onde foi trabalhado e Meu perfil.
// Dados fictícios. Rode: fl.sh test tool/capturas/grupo_test.dart --dart-define=CAPTURAS=<pasta>
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cartas/features/my_group/my_group_screen.dart';
import 'package:cartas/features/photo_qr/photo_qr_channel.dart';
import 'package:cartas/features/profile/photo_crop.dart';
import 'package:cartas/features/profile/profile_screen.dart';
import 'package:cartas/features/street_segment/segment_math.dart';
import 'package:cartas/features/street_segment/street_segment_screen.dart';
import 'package:cartas/location/current_position.dart';
import 'package:cartas/location/location_access.dart';
import 'package:cartas/location/my_location.dart';
import 'package:cartas/location/ui/app_map.dart';
import 'package:cartas/location/ui/map_placeholder.dart';
import 'package:cartas/models/outing_work.dart';
import 'package:cartas/screens/outing_work_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../test/support/feature_harness.dart';
import '../../test/support/memory_route_store.dart';
import 'capturar.dart';

const _ruas = <String, List<List<double>>>{
  'Rua das Flores': [
    [-22.4300, -43.1300],
    [-22.4300, -43.1230],
  ],
  'Rua do Sol': [
    [-22.4300, -43.1230],
    [-22.4340, -43.1230],
  ],
  'Rua A': [
    [-22.4340, -43.1230],
    [-22.4340, -43.1290],
  ],
  'Avenida Central': [
    [-22.4340, -43.1290],
    [-22.4300, -43.1300],
  ],
  'Travessa da Paz': [
    [-22.4320, -43.1260],
    [-22.4320, -43.1230],
  ],
  'Rua dos Ipês': [
    [-22.4280, -43.1280],
    [-22.4300, -43.1280],
  ],
};

Map<String, dynamic> _street(
  String name, {
  String state = 'none',
  String? date,
  bool locked = false,
  bool partial = false,
  List<Map<String, dynamic>> segments = const [],
}) => {
  'name': name,
  'key': name.toLowerCase(),
  'lines': [_ruas[name]],
  'state': state,
  'date': date,
  'locked': locked,
  'partial': partial,
  'segments': segments,
};

Map<String, dynamic> _grupo() => {
  'groups': [
    {'id': 4, 'name': 'Grupo Vila'},
    {'id': 5, 'name': 'Grupo Sul'},
  ],
  'group': {'id': 4, 'name': 'Grupo Vila'},
  'options': [
    {
      'value': 's:12',
      'date': '2026-12-20',
      'label': 'Domingo, 20/12',
      'detail': '09:00 · Praça da Vila',
      'by_outing': true,
    },
    {
      'value': 's:11',
      'date': '2026-12-13',
      'label': 'Domingo, 13/12',
      'detail': '09:00 · Rua das Flores, 120',
      'by_outing': true,
    },
    {
      'value': 'd:2026-12-06',
      'date': '2026-12-06',
      'label': 'Domingo, 06/12',
      'detail': null,
      'by_outing': false,
    },
  ],
  'selected': 's:12',
  'summary': {
    'streets': 6,
    'here': 1,
    'done': 3,
    'cards': 2,
    'completed': 0,
    'percent': 50,
  },
  'cards': [
    {
      'id': 7,
      'code': '1.001',
      'name': 'Praça da Vila — Rua das Flores',
      'completed': false,
      'locked': false,
      'missing': 2,
      'note': null,
      'streets': [
        _street('Rua das Flores', state: 'here'),
        _street('Rua A', state: 'before', date: '07/12'),
        _street(
          'Rua do Sol',
          partial: true,
          segments: [
            {
              'lines': [
                [
                  [-22.4300, -43.1230],
                  [-22.4318, -43.1230],
                ],
              ],
              'meters': 200,
              'a': [-22.4300, -43.1230],
              'b': [-22.4318, -43.1230],
              'date': '10/12',
              'here': false,
            },
          ],
        ),
      ],
    },
    {
      'id': 8,
      'code': '1.002',
      'name': 'Avenida Central',
      'completed': true,
      'locked': true,
      'missing': 0,
      'note': null,
      'streets': [
        _street(
          'Avenida Central',
          state: 'before',
          date: '01/12',
          locked: true,
        ),
        _street(
          'Travessa da Paz',
          state: 'before',
          date: '01/12',
          locked: true,
        ),
        _street('Rua dos Ipês', locked: true),
      ],
    },
  ],
};

Map<String, dynamic> _candidatos() => {
  'outing': {
    'id': 12,
    'date': '2026-12-20',
    'location': {
      'id': 3,
      'name': 'Praça da Vila',
      'lat': -22.4315,
      'lng': -43.126,
    },
  },
  'no_record_needed': false,
  'candidates': [
    {
      'card_id': 7,
      'code': '1.001',
      'name': 'Praça da Vila',
      'neighborhood': 'Centro',
      'group': 'Grupo Vila',
      'distance_km': 0.2,
      'at_card': false,
      'likely': true,
      'coverage_state': 'em_andamento',
      'where_worked': ['07/12: Ruas: Rua A'],
      'streets': [
        {
          'name': 'Rua das Flores',
          'meters': 540,
          'lines': [_ruas['Rua das Flores']],
        },
        {
          'name': 'Rua A',
          'meters': 410,
          'worked': true,
          'lines': [_ruas['Rua A']],
        },
        {
          'name': 'Rua do Sol',
          'meters': 360,
          'partial': true,
          'lines': [_ruas['Rua do Sol']],
          'segments': [
            {
              'lines': [
                [
                  [-22.4300, -43.1230],
                  [-22.4318, -43.1230],
                ],
              ],
              'meters': 200,
              'a': [-22.4300, -43.1230],
              'b': [-22.4318, -43.1230],
              'date': '10/12',
              'here': false,
            },
          ],
        },
      ],
    },
    {
      'card_id': 8,
      'code': '1.002',
      'name': 'Avenida Central',
      'neighborhood': 'Centro',
      'distance_km': 0.6,
      'likely': false,
      'coverage_state': 'pendente',
      'streets': [
        {
          'name': 'Avenida Central',
          'meters': 800,
          'lines': [_ruas['Avenida Central']],
        },
        {
          'name': 'Travessa da Paz',
          'meters': 300,
          'lines': [_ruas['Travessa da Paz']],
        },
      ],
    },
  ],
};

Map<String, Object?> _perfil({String? foto}) => {
  'name': 'Ana Lima',
  'email': 'ana.lima@exemplo.test',
  'phone': '(21) 99999-8888',
  'photo_url': foto,
  'has_password': true,
  'google_linked': true,
  'profile': 'Dirigente',
  'congregation': 'Vila Nova',
};

FakeServer _servidor() => FakeServer((r) {
  if (r.path.contains('my-group')) return (200, _grupo());
  if (r.path.contains('profile')) return (200, _perfil());
  return (200, <String, Object?>{});
});

class _Aqui extends CurrentPosition {
  _Aqui(this.at) : super(access: LocationAccess());
  final LatLng at;

  @override
  Future<Position> get() async => Position(
    latitude: at.latitude,
    longitude: at.longitude,
    timestamp: DateTime(2026, 12, 25),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

Future<void> _ver(WidgetTester t, Key key) async {
  await t.scrollUntilVisible(
    find.byKey(key),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await t.pump(const Duration(milliseconds: 100));
}

Future<void> _assentar(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

final List<StreetLine> _linhasTrecho = [
  [for (final p in _ruas['Rua das Flores']!) LatLng(p[0], p[1])],
  [for (final p in _ruas['Rua do Sol']!) LatLng(p[0], p[1])],
];

void main() {
  appMapPlaceholder = true;

  testWidgets('meu grupo', (tester) async {
    Widget tela() => featureScope(_servidor(), const MyGroupScreen());
    await capturar(
      tester,
      'meugrupo-390',
      tela(),
      size: const Size(390, 2000),
      antes: _assentar,
    );
    await capturar(tester, 'meugrupo-390-tela', tela(), antes: _assentar);
    await capturar(
      tester,
      'meugrupo-320',
      tela(),
      size: const Size(320, 1800),
      antes: _assentar,
    );
    await capturar(
      tester,
      'meugrupo-escala13',
      tela(),
      size: const Size(390, 2400),
      textScale: 1.3,
      antes: _assentar,
    );
    await capturar(
      tester,
      'meugrupo-alterado',
      tela(),
      antes: (t) async {
        await _assentar(t);
        await _ver(t, const ValueKey('grupo-rua-7-2'));
        await t.tap(find.text('Rua do Sol'));
        await _assentar(t);
      },
    );
    await capturar(
      tester,
      'meugrupo-escolher-saida',
      tela(),
      antes: (t) async {
        await _assentar(t);
        await t.tap(find.byKey(const ValueKey('grupo-dia')));
        await _assentar(t);
      },
    );
    await capturar(
      tester,
      'meugrupo-concluir',
      tela(),
      size: const Size(390, 2000),
      antes: (t) async {
        await _assentar(t);
        await _ver(t, const ValueKey('grupo-concluir-7'));
        await t.tap(find.byKey(const ValueKey('grupo-concluir-7')));
        await _assentar(t);
      },
    );
    // Sem internet ao salvar: registro guardado.
    final offline = FakeServer((r) {
      if (r.method == 'GET') return (200, _grupo());
      throw StateError('sem rede');
    });
    await capturar(
      tester,
      'meugrupo-guardado',
      featureScope(
        FakeServer((r) => (200, _grupo())),
        const MyGroupScreen(),
        store: _storeComRascunho(),
      ),
      antes: _assentar,
    );
    expect(offline.seen, isEmpty);
  });

  testWidgets('trecho', (tester) async {
    Widget tela({LatLng? eu}) => featureScope(
      _servidor(),
      StreetSegmentScreen(
        title: 'Trecho de Rua das Flores',
        lines: _linhasTrecho,
      ),
      overrides: [
        if (eu != null) currentPositionProvider.overrideWithValue(_Aqui(eu)),
      ],
    );
    void toque(WidgetTester t, LatLng p) =>
        t.widget<AppMap>(find.byType(AppMap)).onTap!(p);

    await capturar(tester, 'trecho-vazio', tela(), antes: _assentar);
    await capturar(
      tester,
      'trecho-a',
      tela(),
      antes: (t) async {
        await _assentar(t);
        toque(t, const LatLng(-22.4301, -43.1275));
        await _assentar(t);
      },
    );
    await capturar(
      tester,
      'trecho-ab',
      tela(),
      antes: (t) async {
        await _assentar(t);
        toque(t, const LatLng(-22.4301, -43.1275));
        toque(t, const LatLng(-22.4299, -43.1250));
        await _assentar(t);
      },
    );
    await capturar(
      tester,
      'trecho-ab-320',
      tela(),
      size: const Size(320, 640),
      antes: (t) async {
        await _assentar(t);
        toque(t, const LatLng(-22.4301, -43.1275));
        toque(t, const LatLng(-22.4299, -43.1250));
        await _assentar(t);
      },
    );
    await capturar(
      tester,
      'trecho-ab-escala13',
      tela(),
      textScale: 1.3,
      antes: (t) async {
        await _assentar(t);
        toque(t, const LatLng(-22.4301, -43.1275));
        toque(t, const LatLng(-22.4299, -43.1250));
        await _assentar(t);
      },
    );
    await capturar(
      tester,
      'trecho-estou-aqui',
      tela(eu: const LatLng(-22.43005, -43.1262)),
      antes: (t) async {
        await _assentar(t);
        await t.tap(find.text('Estou aqui'));
        await _assentar(t);
      },
    );
    await capturar(
      tester,
      'trecho-estou-longe',
      tela(eu: const LatLng(-22.4001, -43.1262)),
      antes: (t) async {
        await _assentar(t);
        await t.tap(find.text('Estou aqui'));
        await _assentar(t);
      },
    );
  });

  testWidgets('onde foi trabalhado', (tester) async {
    Widget saida({bool card = false}) => featureScope(
      _servidor(),
      OutingWorkScreen(
        outingId: 12,
        month: '2026-12',
        canSave: true,
        title: card ? 'Registrar trabalho' : 'Onde foi trabalhado?',
        loader: (ref) async => OutingWorkData.fromJson(
          card
              ? (_candidatos()
                  ..['candidates'] = [
                    (_candidatos()['candidates'] as List).first,
                  ])
              : _candidatos(),
        ),
      ),
    );
    await capturar(
      tester,
      'trabalho-saida-390',
      saida(),
      size: const Size(390, 1900),
      antes: _assentar,
    );
    await capturar(tester, 'trabalho-saida-tela', saida(), antes: _assentar);
    await capturar(
      tester,
      'trabalho-saida-320',
      saida(),
      size: const Size(320, 1900),
      antes: _assentar,
    );
    await capturar(
      tester,
      'trabalho-saida-escala13',
      saida(),
      size: const Size(390, 2300),
      textScale: 1.3,
      antes: _assentar,
    );
    await capturar(
      tester,
      'trabalho-saida-marcado',
      saida(),
      size: const Size(390, 1900),
      antes: (t) async {
        await _assentar(t);
        await t.tap(find.byKey(const ValueKey('trabalho-todas-8')));
        await _assentar(t);
      },
    );
    await capturar(
      tester,
      'trabalho-cartao',
      saida(card: true),
      antes: _assentar,
    );
  });

  testWidgets('perfil', (tester) async {
    Widget tela({String? foto}) => featureScope(
      FakeServer((r) => (200, _perfil(foto: foto))),
      const ProfileScreen(),
    );
    await capturar(
      tester,
      'perfil-sem-foto',
      tela(),
      size: const Size(390, 1100),
      antes: _assentar,
    );
    await capturar(
      tester,
      'perfil-com-foto',
      tela(foto: 'https://exemplo.test/ana.png'),
      size: const Size(390, 1100),
      antes: _assentar,
    );
    await capturar(
      tester,
      'perfil-320',
      tela(),
      size: const Size(320, 1200),
      antes: _assentar,
    );
    await capturar(
      tester,
      'perfil-escala13',
      tela(),
      size: const Size(390, 1300),
      textScale: 1.3,
      antes: _assentar,
    );
    await capturar(
      tester,
      'perfil-senha',
      tela(),
      antes: (t) async {
        await _assentar(t);
        await _ver(t, const ValueKey('perfil-senha'));
        await t.tap(find.byKey(const ValueKey('perfil-senha')));
        await _assentar(t);
      },
    );
    await capturar(
      tester,
      'perfil-foto-menu',
      tela(foto: 'https://exemplo.test/ana.png'),
      antes: (t) async {
        await _assentar(t);
        await t.tap(find.byKey(const ValueKey('perfil-foto')));
        await _assentar(t);
      },
    );
    late Uint8List png;
    await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.drawRect(
        const Rect.fromLTWH(0, 0, 400, 300),
        Paint()..color = const Color(0xFFB9D7D5),
      );
      c.drawCircle(
        const Offset(200, 120),
        70,
        Paint()..color = const Color(0xFFE8B98F),
      );
      c.drawRRect(
        RRect.fromRectXY(const Rect.fromLTWH(110, 200, 180, 140), 80, 80),
        Paint()..color = const Color(0xFF2F6B6A),
      );
      final img = await rec.endRecording().toImage(400, 300);
      png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer
          .asUint8List();
    });
    await capturar(
      tester,
      'perfil-recorte',
      PhotoCropScreen(bytes: png),
      antes: (t) async {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await _assentar(t);
      },
    );
    await capturar(
      tester,
      'perfil-recorte-320',
      PhotoCropScreen(bytes: png),
      size: const Size(320, 640),
      antes: (t) async {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await _assentar(t);
      },
    );
    expect(PickedPhoto(png).bytes, isNotEmpty);
  });
}

MemoryRouteStore _storeComRascunho() {
  final s = MemoryRouteStore();
  s.cache['mg_draft:1:4:s:12'] = '{"group_id":4,"view":"s:12","items":[]}';
  return s;
}
