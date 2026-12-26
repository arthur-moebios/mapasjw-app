import 'package:cartas/location/current_position.dart';
import 'package:cartas/location/location_access.dart';
import 'package:cartas/location/my_location.dart';
import 'package:cartas/location/route_recorder.dart';
import 'package:cartas/location/ui/app_map.dart';
import 'package:cartas/location/ui/directions.dart';
import 'package:cartas/location/ui/location_help.dart';
import 'package:cartas/location/ui/map_placeholder.dart';
import 'package:cartas/location/ui/route_widgets.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:cartas/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'support/fake_geolocator.dart';
import 'support/memory_route_store.dart';

class _FakeController extends MobileAppController {
  _FakeController(this.initial);

  final MobileAppState initial;
  final List<String> calls = [];
  LocationOutcome startOutcome = const LocationOutcome();

  @override
  Future<MobileAppState> build() async => initial;

  void put(MobileAppState Function(MobileAppState) change) =>
      state = AsyncData(change(state.requireValue));

  final List<bool> streetRequests = [];

  @override
  Future<void> refreshStreetCards({
    bool force = false,
    bool includeGeometry = false,
  }) async => streetRequests.add(includeGeometry);

  @override
  Future<LocationOutcome> beginAutomaticRoute() async {
    calls.add('iniciar');
    if (startOutcome.ok) {
      put(
        (s) => s.copyWith(
          isTracking: true,
          routeStartedAt: DateTime.now(),
          routeActiveSince: DateTime.now(),
        ),
      );
    }
    return startOutcome;
  }

  @override
  Future<LocationOutcome> beginStreetCardRoute(
    int streetCardId, {
    bool testMode = false,
  }) async {
    calls.add('cartao-$streetCardId-${testMode ? 'teste' : 'real'}');
    put((s) => s.copyWith(isTracking: true, isTestTracking: testMode));
    return const LocationOutcome();
  }

  @override
  Future<void> pauseRoute() async {
    calls.add('pausar');
    put((s) => s.copyWith(isRoutePaused: true, clearRouteActiveSince: true));
  }

  @override
  Future<void> resumeRoute() async {
    calls.add('continuar');
    put(
      (s) => s.copyWith(
        isRoutePaused: false,
        routeGpsLost: false,
        routeActiveSince: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> stopRoute() async {
    calls.add('encerrar');
    put(
      (s) => s.copyWith(
        isTracking: false,
        pendingRoutePoints: 2,
        clearRoute: true,
      ),
    );
  }

  @override
  Future<List<LatLng>> routeTrack() async => const [
    LatLng(-22.0, -43.0),
    LatLng(-22.001, -43.0),
    LatLng(-22.002, -43.001),
  ];
}

class _Harness {
  _Harness({MobileAppState? state})
    : controller = _FakeController(
        state ?? const MobileAppState(isAuthenticated: true),
      );

  final geo = FakeGeolocator();
  final store = MemoryRouteStore();
  final _FakeController controller;
  bool ios = false;

  LocationAccess get access => LocationAccess(
    geolocator: geo,
    isIOS: ios,
    isAndroid: false,
    checkTimeout: const Duration(milliseconds: 80),
    requestTimeout: const Duration(milliseconds: 150),
  );

  Widget app(Widget home) => ProviderScope(
    overrides: [
      mobileAppControllerProvider.overrideWith(() => controller),
      routeStoreProvider.overrideWithValue(store),
      locationAccessProvider.overrideWithValue(access),
      currentPositionProvider.overrideWithValue(
        CurrentPosition(access: access, geolocator: geo),
      ),
    ],
    child: MaterialApp(home: home),
  );
}

class _Opener extends ConsumerWidget {
  const _Opener(this.onPressed);

  final Future<void> Function(BuildContext context, WidgetRef ref) onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => onPressed(context, ref),
        child: const Text('abrir'),
      ),
    ),
  );
}

void main() {
  setUp(() {
    appMapPlaceholder = true;
    settingsReturnTimeout = const Duration(seconds: 5);
  });
  tearDown(() => appMapPlaceholder = false);

  test('the first steps of a route do not glue the camera to the ground', () {
    // Dois pontos a 11 m um do outro: menor que uma quadra.
    final start = LatLngBoundsBuilder(const [
      LatLng(-15.79, -47.89),
      LatLng(-15.79, -47.8899),
    ]);
    expect(start.isPoint, isFalse);
    expect(start.isTiny, isTrue);
    expect(start.center.longitude, closeTo(-47.88995, 1e-9));
    // Uma rua de 107 m continua enquadrada inteira.
    expect(
      LatLngBoundsBuilder(const [
        LatLng(-15.79, -47.89),
        LatLng(-15.79, -47.889),
      ]).isTiny,
      isFalse,
    );
  });

  group('permission help sheets', () {
    Future<bool?> openHelp(
      WidgetTester tester,
      _Harness h,
      LocationIssue issue,
      void Function(bool) done, {
      bool precise = false,
    }) async {
      await tester.pumpWidget(
        h.app(
          _Opener(
            (context, ref) async => done(
              await showLocationHelp(
                context,
                issue,
                precise: precise,
                access: h.access,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return null;
    }

    testWidgets('each issue shows one sentence and ONE solving button', (
      tester,
    ) async {
      final labels = {
        LocationIssue.denied: 'Permitir',
        LocationIssue.deniedForever: 'Abrir ajustes',
        LocationIssue.serviceOff: 'Ligar a localização',
        LocationIssue.approximate: 'Permitir precisa',
      };
      for (final entry in labels.entries) {
        final h = _Harness();
        await openHelp(tester, h, entry.key, (_) {});
        expect(find.byKey(const ValueKey('localizacao-ajuda')), findsOneWidget);
        expect(find.text(entry.value), findsOneWidget, reason: '${entry.key}');
        expect(find.text('Agora não'), findsOneWidget);
        await tester.tap(find.text('Agora não'));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('"Agora não" does nothing and answers false', (tester) async {
      final h = _Harness()..geo.permission = LocationPermission.denied;
      bool? result;
      await openHelp(tester, h, LocationIssue.denied, (v) => result = v);
      await tester.tap(find.byKey(const ValueKey('localizacao-ajuda-depois')));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(h.geo.requests, 0);
    });

    testWidgets('denied: "Permitir" asks the system and continues', (
      tester,
    ) async {
      final h = _Harness()
        ..geo.permission = LocationPermission.denied
        ..geo.permissionAfterRequest = LocationPermission.whileInUse;
      bool? result;
      await openHelp(tester, h, LocationIssue.denied, (v) => result = v);
      await tester.tap(find.byKey(const ValueKey('localizacao-ajuda-acao')));
      await tester.pumpAndSettle();
      expect(h.geo.requests, 1);
      expect(result, isTrue);
    });

    testWidgets(
      'denied forever: opens settings, rechecks when coming back and continues',
      (tester) async {
        final h = _Harness()..geo.permission = LocationPermission.deniedForever;
        bool? result;
        await openHelp(
          tester,
          h,
          LocationIssue.deniedForever,
          (v) => result = v,
        );
        await tester.tap(find.byKey(const ValueKey('localizacao-ajuda-acao')));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
        expect(h.geo.opened, ['app']);
        expect(result, isNull, reason: 'espera a pessoa voltar');

        // A pessoa libera nos ajustes e volta para o app.
        h.geo.permission = LocationPermission.whileInUse;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(result, isTrue);
      },
    );

    testWidgets('service off opens the location settings', (tester) async {
      final h = _Harness()..geo.serviceEnabled = false;
      bool? result;
      await openHelp(tester, h, LocationIssue.serviceOff, (v) => result = v);
      await tester.tap(find.byKey(const ValueKey('localizacao-ajuda-acao')));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(h.geo.opened, ['location']);
      // Voltou, mas continua desligado: não continua a ação.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('approximate asks for precise on iPhone', (tester) async {
      final h = _Harness()
        ..ios = true
        ..geo.accuracy = LocationAccuracyStatus.reduced
        ..geo.accuracyAfterTemporary = LocationAccuracyStatus.precise;
      bool? result;
      await openHelp(
        tester,
        h,
        LocationIssue.approximate,
        (v) => result = v,
        precise: true,
      );
      await tester.tap(find.byKey(const ValueKey('localizacao-ajuda-acao')));
      await tester.pumpAndSettle();
      expect(h.geo.temporaryKey, 'TrajetoPreciso');
      expect(result, isTrue);
    });

    testWidgets('ensureLocation shows nothing when all is fine', (
      tester,
    ) async {
      final h = _Harness();
      bool? ok;
      await tester.pumpWidget(
        h.app(
          _Opener(
            (context, ref) async => ok = await ensureLocation(context, ref),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(ok, isTrue);
      expect(find.byKey(const ValueKey('localizacao-ajuda')), findsNothing);
    });

    testWidgets('ensureLocation opens the sheet for the problem', (
      tester,
    ) async {
      final h = _Harness()..geo.serviceEnabled = false;
      await tester.pumpWidget(
        h.app(_Opener((context, ref) => ensureLocation(context, ref))),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Ligar a localização'), findsOneWidget);
    });
  });

  group('Como chegar', () {
    const point = LatLng(-22.9, -43.2);

    test('links per app and mode', () {
      expect(
        directionsUri(DirectionsApp.google, point).toString(),
        'https://www.google.com/maps/dir/?api=1&destination=-22.900000,-43.200000&travelmode=driving',
      );
      expect(
        directionsUri(
          DirectionsApp.google,
          point,
          mode: DirectionsMode.walk,
        ).queryParameters['travelmode'],
        'walking',
      );
      expect(
        directionsUri(DirectionsApp.waze, point).toString(),
        'https://waze.com/ul?ll=-22.900000,-43.200000&navigate=yes',
      );
      expect(
        directionsUri(
          DirectionsApp.apple,
          point,
          mode: DirectionsMode.walk,
        ).toString(),
        'https://maps.apple.com/?daddr=-22.900000,-43.200000&dirflg=w',
      );
    });

    testWidgets('lists the apps, opens one and remembers it first', (
      tester,
    ) async {
      debugDirectionsIOS = false;
      final opened = <Uri>[];
      debugDirectionsLauncher = (uri) async {
        opened.add(uri);
        return true;
      };
      addTearDown(() {
        debugDirectionsIOS = null;
        debugDirectionsLauncher = null;
      });
      final h = _Harness();
      Future<void> open(WidgetTester t) async {
        await t.tap(find.text('abrir'));
        await t.pumpAndSettle();
      }

      await tester.pumpWidget(
        h.app(
          _Opener(
            (context, ref) => showDirectionsSheet(
              context,
              destination: point,
              label: 'Rua das Flores, 120',
            ),
          ),
        ),
      );
      await open(tester);
      expect(find.byKey(const ValueKey('como-chegar')), findsOneWidget);
      expect(find.text('Rua das Flores, 120'), findsOneWidget);
      expect(find.text('Google Maps'), findsOneWidget);
      expect(find.text('Waze'), findsOneWidget);
      expect(find.text('Mapas da Apple'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('como-chegar-a-pe')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('como-chegar-waze')));
      await tester.pumpAndSettle();
      expect(opened.single.host, 'waze.com');
      expect(h.store.cache['directions_app'], 'waze');
      expect(h.store.cache['directions_mode'], 'walk');

      // Da próxima vez, o Waze aparece primeiro.
      await open(tester);
      final waze = tester.getTopLeft(find.text('Waze')).dy;
      final google = tester.getTopLeft(find.text('Google Maps')).dy;
      expect(waze, lessThan(google));
    });

    testWidgets('iPhone also offers Apple Maps; copy coordinates', (
      tester,
    ) async {
      debugDirectionsIOS = true;
      addTearDown(() => debugDirectionsIOS = null);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final h = _Harness();
      await tester.pumpWidget(
        h.app(
          _Opener(
            (context, ref) => showDirectionsSheet(context, destination: point),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Mapas da Apple'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('como-chegar-copiar-endereco')),
        findsNothing,
        reason: 'sem endereço, só coordenadas',
      );
      await tester.tap(
        find.byKey(const ValueKey('como-chegar-copiar-coordenadas')),
      );
      await tester.pumpAndSettle();
      expect(copied, '-22.900000,-43.200000');
    });
  });

  group('DistanceLabel', () {
    testWidgets('stays empty until a position is known, never starts the GPS', (
      tester,
    ) async {
      final h = _Harness();
      await tester.pumpWidget(
        h.app(const Scaffold(body: DistanceLabel(to: LatLng(-22.001, -43)))),
      );
      expect(find.byKey(const ValueKey('distancia')), findsNothing);
      expect(h.geo.positions, isNull);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold)),
      );
      h.geo.lastKnown = fakePosition(lat: -22.0, lng: -43.0);
      await container.read(myLocationProvider.notifier).locate();
      await tester.pump();
      expect(find.text('a 110 m de você'), findsOneWidget);
    });

    testWidgets('askOnTap offers to find out the distance', (tester) async {
      final h = _Harness()
        ..geo.lastKnown = fakePosition(lat: -22.0, lng: -43.0);
      await tester.pumpWidget(
        h.app(
          const Scaffold(
            body: DistanceLabel(to: LatLng(-22.01, -43), askOnTap: true),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('distancia-pedir')));
      await tester.pumpAndSettle();
      expect(find.text('a 1,1 km de você'), findsOneWidget);
    });
  });

  group('AppMap', () {
    Widget map({List<LatLng> fit = const []}) => Scaffold(
      body: SizedBox.expand(
        child: AppMap(initialTarget: const LatLng(-22.0, -43.0), fitTo: fit),
      ),
    );

    testWidgets('placeholder draws the data and the buttons', (tester) async {
      final h = _Harness();
      await tester.pumpWidget(h.app(map()));
      await tester.pump();
      expect(find.byKey(const ValueKey('mapa-simulado')), findsOneWidget);
      expect(find.byKey(const ValueKey('mapa-localizar')), findsOneWidget);
      expect(find.byKey(const ValueKey('mapa-tipo')), findsOneWidget);
      expect(find.byKey(const ValueKey('mapa-enquadrar')), findsNothing);
      expect(
        tester.getSize(find.byKey(const ValueKey('mapa-localizar'))).width,
        48,
      );
    });

    testWidgets('fit button only with fitTo', (tester) async {
      final h = _Harness();
      await tester.pumpWidget(
        h.app(map(fit: const [LatLng(-22, -43), LatLng(-22.01, -43.01)])),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('mapa-enquadrar')), findsOneWidget);
    });

    testWidgets('first tap follows me, second tap stops following', (
      tester,
    ) async {
      final h = _Harness()
        ..geo.lastKnown = fakePosition(lat: -22.0, lng: -43.0);
      await tester.pumpWidget(h.app(map()));
      await tester.pump();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppMap)),
      );

      await tester.tap(find.byKey(const ValueKey('mapa-localizar')));
      await tester.pumpAndSettle();
      var me = container.read(myLocationProvider);
      expect(me.following, isTrue);
      expect(me.position, const LatLng(-22.0, -43.0));

      await tester.tap(find.byKey(const ValueKey('mapa-localizar')));
      await tester.pumpAndSettle();
      expect(container.read(myLocationProvider).following, isFalse);
    });

    testWidgets('a problem opens the help sheet from the locate button', (
      tester,
    ) async {
      final h = _Harness()..geo.permission = LocationPermission.deniedForever;
      await tester.pumpWidget(h.app(map()));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('mapa-localizar')));
      await tester.pumpAndSettle();
      expect(find.text('Abrir ajustes'), findsOneWidget);
    });

    testWidgets('map type is remembered on the device', (tester) async {
      final h = _Harness();
      await tester.pumpWidget(h.app(map()));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('mapa-tipo')));
      await tester.pump();
      expect(h.store.cache['map_type'], 'satellite');

      // Reabrir lembra a escolha.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(h.app(map()));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('mapa-tipo')));
      await tester.pump();
      expect(h.store.cache['map_type'], 'normal');
    });
  });

  group('RouteScreen and RouteBanner', () {
    testWidgets(
      'explains once, asks permission, then records, pauses, resumes and ends with a summary',
      (tester) async {
        final h = _Harness();
        await tester.pumpWidget(h.app(const RouteScreen()));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('trajeto-iniciar')), findsOneWidget);
        expect(find.text('Pronto para começar'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('trajeto-iniciar')));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('O Mapas JW registrará o caminho percorrido'),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('trajeto-explicacao-seguir')),
        );
        await tester.pumpAndSettle();
        expect(h.controller.calls, ['iniciar']);
        expect(h.store.cache['route_intro_seen'], '1');
        expect(find.byKey(const ValueKey('trajeto-pausar')), findsOneWidget);
        expect(find.text('Gravando'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('trajeto-pausar')));
        await tester.pumpAndSettle();
        expect(find.text('Pausado'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('trajeto-continuar')));
        await tester.pumpAndSettle();
        expect(h.controller.calls, ['iniciar', 'pausar', 'continuar']);

        h.controller.put(
          (s) => s.copyWith(
            routeMeters: 1234,
            routePoints: 40,
            routeActiveSeconds: 845,
          ),
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('trajeto-encerrar')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Encerrar').last);
        await tester.pumpAndSettle();
        expect(h.controller.calls.last, 'encerrar');
        expect(find.byKey(const ValueKey('trajeto-resumo')), findsOneWidget);
        expect(find.text('1,2 km'), findsOneWidget);
        expect(find.text('14:05'), findsOneWidget);
        expect(find.text('38'), findsOneWidget, reason: 'enviados');
        await tester.tap(find.byKey(const ValueKey('trajeto-resumo-fechar')));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('the explanation is not shown the second time', (tester) async {
      final h = _Harness();
      h.store.cache['route_intro_seen'] = '1';
      await tester.pumpWidget(h.app(const RouteScreen()));
      await tester.pumpAndSettle();
      // As ruas dos cartões entram no mapa mesmo sem ter aberto o mapa antes.
      expect(h.controller.streetRequests, [true]);
      await tester.tap(find.byKey(const ValueKey('trajeto-iniciar')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('trajeto-explicacao')), findsNothing);
      expect(h.controller.calls, ['iniciar']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a start blocked by the location asks to fix it', (
      tester,
    ) async {
      final h = _Harness();
      h.store.cache['route_intro_seen'] = '1';
      h.controller.startOutcome = const LocationOutcome(
        message: 'x',
        issue: LocationIssue.approximate,
      );
      await tester.pumpWidget(h.app(const RouteScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('trajeto-iniciar')));
      await tester.pumpAndSettle();
      expect(find.text('Permitir precisa'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('street card and test mode use the same screen', (
      tester,
    ) async {
      final h = _Harness();
      h.store.cache['route_intro_seen'] = '1';
      await tester.pumpWidget(
        h.app(const RouteScreen(streetCardId: 7, testMode: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Teste'), findsOneWidget);
      // O teste mostra a explicação mesmo já tendo visto.
      await tester.tap(find.byKey(const ValueKey('trajeto-iniciar')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('poderá ser apagado por um administrador'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('trajeto-explicacao-seguir')));
      await tester.pumpAndSettle();
      expect(h.controller.calls, ['cartao-7-teste']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'GPS lost: warns, offers to continue and resumes after fixing',
      (tester) async {
        final h = _Harness(
          state: const MobileAppState(
            isAuthenticated: true,
            isTracking: true,
            isRoutePaused: true,
            routeGpsLost: true,
            trackingMessage:
                'A localização foi desligada. Ligue para continuar.',
          ),
        );
        h.geo.serviceEnabled = false;
        await tester.pumpWidget(h.app(const RouteScreen()));
        await tester.pumpAndSettle();
        expect(find.text('Localização desligada'), findsOneWidget);
        expect(
          find.text('A localização foi desligada. Ligue para continuar.'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('trajeto-continuar')));
        await tester.pumpAndSettle();
        expect(find.text('Ligar a localização'), findsOneWidget);
        expect(h.controller.calls, isEmpty);
        await tester.tap(find.text('Agora não'));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('weak signal and no internet are shown while recording', (
      tester,
    ) async {
      final h = _Harness(
        state: const MobileAppState(
          isAuthenticated: true,
          isTracking: true,
          routeWeakSignal: true,
        ),
      );
      await tester.pumpWidget(h.app(const RouteScreen()));
      await tester.pumpAndSettle();
      expect(find.text('GPS fraco'), findsOneWidget);
      h.controller.put(
        (s) => s.copyWith(routeWeakSignal: false, isOffline: true),
      );
      await tester.pump();
      expect(find.text('Sem internet, guardando'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('interrupted route offers continue and end', (tester) async {
      final h = _Harness(
        state: MobileAppState(
          isAuthenticated: true,
          interruptedRoute: RouteSnapshot(
            meters: 800,
            activeSeconds: 600,
            points: 20,
            pending: 4,
          ),
        ),
      );
      await tester.pumpWidget(h.app(const RouteScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Trajeto interrompido'), findsOneWidget);
      expect(find.byKey(const ValueKey('trajeto-continuar')), findsOneWidget);
      expect(find.byKey(const ValueKey('trajeto-encerrar')), findsOneWidget);
      expect(find.text('800 m'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'banner: hidden without route, green recording, amber paused, opens the screen',
      (tester) async {
        final h = _Harness();
        await tester.pumpWidget(
          h.app(const Scaffold(body: Column(children: [RouteBanner()]))),
        );
        await tester.pump();
        expect(find.byKey(const ValueKey('trajeto-faixa')), findsNothing);

        h.controller.put(
          (s) => s.copyWith(
            isTracking: true,
            routeMeters: 1234,
            routeActiveSeconds: 14 * 60,
          ),
        );
        await tester.pump();
        expect(find.byKey(const ValueKey('trajeto-faixa')), findsOneWidget);
        expect(find.text('Gravando · 1,2 km · 14 min'), findsOneWidget);
        expect(
          tester
              .widget<Material>(find.byKey(const ValueKey('trajeto-faixa')))
              .color,
          AppColors.primary,
        );

        h.controller.put((s) => s.copyWith(isRoutePaused: true));
        await tester.pump();
        expect(find.text('Pausado · 1,2 km · 14 min'), findsOneWidget);
        expect(
          tester
              .widget<Material>(find.byKey(const ValueKey('trajeto-faixa')))
              .color,
          AppColors.amberSoft,
        );

        await tester.tap(find.byKey(const ValueKey('trajeto-faixa')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('trajeto-continuar')), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
