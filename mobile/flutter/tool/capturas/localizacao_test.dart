// Capturas das telas de localização (mapa, permissão, como chegar, trajeto).
// Rode: fl.sh test tool/capturas/localizacao_test.dart --dart-define=CAPTURAS=<pasta>
import 'package:cartas/location/location_access.dart';
import 'package:cartas/location/my_location.dart';
import 'package:cartas/location/route_recorder.dart';
import 'package:cartas/location/ui/app_map.dart';
import 'package:cartas/location/ui/directions.dart';
import 'package:cartas/location/ui/location_help.dart';
import 'package:cartas/location/ui/map_placeholder.dart';
import 'package:cartas/location/ui/route_widgets.dart';
import 'package:cartas/models/mobile_models.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:cartas/ui/ui.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart'
    show Marker, MarkerId, Polyline, PolylineId;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../test/support/memory_route_store.dart';
import 'capturar.dart';

class _Controller extends MobileAppController {
  _Controller(this.initial);

  final MobileAppState initial;

  @override
  Future<MobileAppState> build() async => initial;

  @override
  Future<List<LatLng>> routeTrack() async => _trilha;
}

class _Eu extends MyLocation {
  _Eu(this.initial);

  final MyLocationState initial;

  @override
  MyLocationState build() => initial;
}

const _centro = LatLng(-22.9035, -43.2096);

final List<LatLng> _trilha = [
  for (var i = 0; i < 36; i++)
    LatLng(
      -22.9035 + i * 0.00012 + (i % 5) * 0.00001,
      -43.2096 + (i < 18 ? i * 0.00008 : 18 * 0.00008 + (i - 18) * 0.00002),
    ),
];

final List<StreetCardSummary> _cartoes = [
  StreetCardSummary(
    id: 7,
    code: '07',
    name: 'Cartão 07',
    neighborhood: 'Vila Nova',
    group: 'Grupo 4',
    streetsCount: 3,
    entrancesCount: 0,
    streetLines: [
      StreetLine(
        name: 'Rua das Flores',
        coordinates: [
          for (var i = 0; i < 6; i++)
            LatLng(-22.9040 + i * 0.0009, -43.2108 + i * 0.00005),
        ],
        startAddress: '',
        endAddress: '',
      ),
      StreetLine(
        name: 'Rua A',
        coordinates: [
          for (var i = 0; i < 6; i++)
            LatLng(-22.9020 + i * 0.00008, -43.2125 + i * 0.0005),
        ],
        startAddress: '',
        endAddress: '',
      ),
      StreetLine(
        name: 'Rua B',
        coordinates: [
          for (var i = 0; i < 6; i++)
            LatLng(-22.9010 + i * 0.00008, -43.2125 + i * 0.0005),
        ],
        startAddress: '',
        endAddress: '',
      ),
    ],
  ),
];

Widget _tela(
  Widget child, {
  MobileAppState state = const MobileAppState(isAuthenticated: true),
  MyLocationState eu = const MyLocationState(),
}) => ProviderScope(
  overrides: [
    mobileAppControllerProvider.overrideWith(() => _Controller(state)),
    routeStoreProvider.overrideWithValue(MemoryRouteStore()),
    myLocationProvider.overrideWith(() => _Eu(eu)),
  ],
  child: child,
);

MobileAppState _gravando({
  bool pausado = false,
  bool fraco = false,
  bool offline = false,
  bool gpsCaiu = false,
}) => MobileAppState(
  isAuthenticated: true,
  isTracking: true,
  isRoutePaused: pausado || gpsCaiu,
  routeGpsLost: gpsCaiu,
  routeWeakSignal: fraco,
  isOffline: offline,
  routeMeters: 1234,
  routeActiveSeconds: 845,
  routeActiveSince: pausado || gpsCaiu ? null : DateTime.now(),
  routePoints: 58,
  pendingRoutePoints: offline ? 58 : 3,
  streetCards: _cartoes,
  trackingMessage: gpsCaiu
      ? 'A localização foi desligada. Ligue para continuar.'
      : 'Trajeto em registro.',
);

const _eu = MyLocationState(
  position: LatLng(-22.9026, -43.2090),
  accuracy: 12,
  permitted: true,
);

class _Abrir extends StatelessWidget {
  const _Abrir({required this.aoTocar});

  final void Function(BuildContext context) aoTocar;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      children: [
        const AppMap(initialTarget: _centro),
        Center(
          child: TextButton(
            onPressed: () => aoTocar(context),
            child: const Text('abrir'),
          ),
        ),
      ],
    ),
  );
}

void main() {
  setUp(() => appMapPlaceholder = true);
  tearDown(() => appMapPlaceholder = false);

  testWidgets('mapa: botões nos três estados', (tester) async {
    Widget mapa(MyLocationState eu, {bool fit = true}) => _tela(
      Scaffold(
        body: AppMap(
          initialTarget: _centro,
          fitTo: fit ? _trilha : const [],
          polylines: {
            Polyline(
              polylineId: const PolylineId('t'),
              points: [for (final p in _trilha) toMap(p)],
              color: AppColors.primary,
              width: 6,
            ),
          },
          markers: {
            Marker(markerId: const MarkerId('a'), position: toMap(_centro)),
          },
        ),
      ),
      eu: eu,
    );
    await capturar(tester, 'mapa-localizar', mapa(_eu));
    await capturar(
      tester,
      'mapa-seguindo',
      mapa(_eu.copyWith(following: true)),
    );
    await capturar(
      tester,
      'mapa-problema',
      mapa(const MyLocationState(issue: LocationIssue.deniedForever)),
    );
  });

  testWidgets('folhas de permissão', (tester) async {
    for (final (nome, problema) in [
      ('permissao-negada', LocationIssue.denied),
      ('permissao-bloqueada', LocationIssue.deniedForever),
      ('permissao-gps-desligado', LocationIssue.serviceOff),
      ('permissao-aproximada', LocationIssue.approximate),
    ]) {
      await capturar(
        tester,
        nome,
        _tela(_Abrir(aoTocar: (c) => showLocationHelp(c, problema))),
        antes: (t) async {
          await t.tap(find.text('abrir'));
          await t.pump(const Duration(milliseconds: 400));
        },
      );
    }
  });

  testWidgets('como chegar', (tester) async {
    await capturar(
      tester,
      'como-chegar',
      _tela(
        _Abrir(
          aoTocar: (c) => showDirectionsSheet(
            c,
            destination: _centro,
            label: 'Rua das Flores, 120 · Vila Nova',
          ),
        ),
      ),
      antes: (t) async {
        debugDirectionsIOS = true;
        await t.tap(find.text('abrir'));
        await t.pump(const Duration(milliseconds: 400));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
    debugDirectionsIOS = null;
  });

  testWidgets('trajeto: estados', (tester) async {
    Future<void> tela(
      String nome,
      MobileAppState estado, {
      double escala = 1,
      Size tamanho = const Size(390, 844),
    }) => capturar(
      tester,
      nome,
      _tela(const RouteScreen(), state: estado, eu: _eu),
      textScale: escala,
      size: tamanho,
    );

    await tela(
      'trajeto-parado',
      const MobileAppState(isAuthenticated: true, streetCards: []),
    );
    await tela('trajeto-gravando', _gravando());
    await tela('trajeto-pausado', _gravando(pausado: true));
    await tela('trajeto-gps-fraco', _gravando(fraco: true));
    await tela('trajeto-sem-internet', _gravando(offline: true));
    await tela('trajeto-gps-caiu', _gravando(gpsCaiu: true));
    await tela(
      'trajeto-gravando-320',
      _gravando(),
      tamanho: const Size(320, 640),
    );
    await tela('trajeto-gravando-escala13', _gravando(), escala: 1.3);
    await tela(
      'trajeto-interrompido',
      MobileAppState(
        isAuthenticated: true,
        interruptedRoute: RouteSnapshot(
          meters: 800,
          activeSeconds: 600,
          points: 20,
          pending: 4,
        ),
      ),
    );
  });

  testWidgets('trajeto: explicação e resumo', (tester) async {
    await capturar(
      tester,
      'trajeto-explicacao',
      _tela(const RouteScreen(streetCardId: 7), eu: _eu),
      antes: (t) async {
        await t.tap(find.byKey(const ValueKey('trajeto-iniciar')));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
    await capturar(
      tester,
      'trajeto-resumo',
      _tela(
        _Abrir(
          aoTocar: (c) =>
              showRouteSummary(c, meters: 1234, seconds: 845, points: 58),
        ),
        state: const MobileAppState(
          isAuthenticated: true,
          pendingRoutePoints: 3,
        ),
      ),
      antes: (t) async {
        await t.tap(find.text('abrir'));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
  });

  testWidgets('faixa', (tester) async {
    Widget pagina(MobileAppState s) => _tela(
      Scaffold(
        appBar: const AppTopBar(title: 'Início'),
        body: const Column(
          children: [
            RouteBanner(),
            Expanded(child: Center(child: Text('Boa tarde, Ana'))),
          ],
        ),
      ),
      state: s,
    );
    await capturar(tester, 'faixa-gravando', pagina(_gravando()));
    await capturar(tester, 'faixa-pausada', pagina(_gravando(pausado: true)));
  });
}
