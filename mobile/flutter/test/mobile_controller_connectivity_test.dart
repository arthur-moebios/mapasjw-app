import 'dart:async';
import 'dart:convert';

import 'package:cartas/data/mobile_api.dart';
import 'package:cartas/location/location_access.dart';
import 'package:cartas/location/route_point_filter.dart';
import 'package:cartas/models/mobile_models.dart';
import 'package:cartas/services/route_tracking_service.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'support/fake_geolocator.dart';
import 'support/fake_route_api.dart';
import 'support/memory_route_store.dart';

const _secureChannel = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);
const _mapsChannel = MethodChannel('br.com.mapasjw.cartas/google_maps');

class _FakeApi extends FakeRouteApi {
  bool online = true;
  int bootstraps = 0;
  int mapsKeyCalls = 0;
  int revoked = 0;
  Object? bootstrapError;
  Map<String, dynamic> bootstrapBody = _bootstrap();

  @override
  Future<Map<String, dynamic>> bootstrap(String token) async {
    bootstraps++;
    if (bootstrapError != null) throw bootstrapError!;
    if (!online) throw noNetwork();
    return bootstrapBody;
  }

  @override
  Future<String?> mapsApiKey({
    required String token,
    required int congregationId,
  }) async {
    mapsKeyCalls++;
    return 'chave-de-teste';
  }

  @override
  Future<void> revokeSession(String token) async => revoked++;

  /// Pedidos de listas, na ordem. [gate] segura as respostas.
  final List<String> lists = [];
  Completer<void>? gate;

  @override
  Future<List<StreetCardSummary>> streetCards({
    required String token,
    required int congregationId,
    bool includeGeometry = false,
  }) async {
    lists.add(includeGeometry ? 'cartões+traçado' : 'cartões');
    await gate?.future;
    return [
      StreetCardSummary.fromJson({
        'id': 11,
        'code': '1.001',
        'name': 'Rua das Flores',
        if (includeGeometry)
          'street_lines': [
            {
              'coordinates': [
                [-15.79, -47.89],
                [-15.79, -47.88],
              ],
            },
          ],
      }),
    ];
  }

  @override
  Future<List<CondominiumSummary>> condominiums({
    required String token,
    required int congregationId,
  }) async {
    lists.add('condomínios');
    await gate?.future;
    return [
      CondominiumSummary.fromJson({'id': 21, 'code': 'C1', 'name': 'Ipê'}),
    ];
  }
}

Map<String, dynamic> _bootstrap({
  bool letters = false,
  bool record = true,
  bool streets = false,
}) => {
  'user': {'id': 1, 'name': 'Ana Lima', 'email': 'ana@example.test'},
  'congregations': [
    {'id': 3, 'name': 'Vila Nova'},
  ],
  'selected_congregation_id': 3,
  'can_view_letters': letters,
  'can_view_street_cards': streets,
  'can_record_routes': record,
};

class _Adapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{"message":"Unauthenticated."}',
    401,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, String> secure;
  late _FakeApi api;
  late MemoryRouteStore store;
  late FakeGeolocator geo;
  late StreamController<GpsFix> gps;
  late ProviderContainer container;
  late List<String> mapsConfigured;

  Future<void> signedIn() async => secure['mapasjw_access_token'] = 'token-ana';

  Future<MobileAppState> open() async {
    container = ProviderContainer(
      overrides: [
        mobileApiProvider.overrideWithValue(api),
        routeStoreProvider.overrideWithValue(store),
        appLinksProvider.overrideWithValue(null),
        routeTrackingServiceProvider.overrideWith((ref) {
          final service = RouteTrackingService(
            api: api,
            store: store,
            isAndroid: false,
            access: LocationAccess(
              geolocator: geo,
              isIOS: false,
              isAndroid: false,
              checkTimeout: const Duration(milliseconds: 80),
              requestTimeout: const Duration(milliseconds: 150),
            ),
            positions: () => gps.stream,
            readToken: () async => secure['mapasjw_access_token'],
          );
          ref.onDispose(service.dispose);
          return service;
        }),
      ],
    );
    final state = await container.read(mobileAppControllerProvider.future);
    await pumpEventQueue();
    return state;
  }

  MobileAppController notifier() =>
      container.read(mobileAppControllerProvider.notifier);
  MobileAppState current() =>
      container.read(mobileAppControllerProvider).requireValue;

  setUp(() {
    secure = {};
    api = _FakeApi();
    store = MemoryRouteStore();
    geo = FakeGeolocator();
    GeolocatorPlatform.instance = geo;
    gps = StreamController<GpsFix>.broadcast();
    mapsConfigured = [];
    debugIsIOS = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_secureChannel, (call) async {
      final args = Map<String, Object?>.from(call.arguments as Map);
      switch (call.method) {
        case 'read':
          return secure[args['key']];
        case 'write':
          secure[args['key']! as String] = args['value']! as String;
          return null;
        case 'delete':
          secure.remove(args['key']);
          return null;
        case 'containsKey':
          return secure.containsKey(args['key']);
        default:
          return null;
      }
    });
    messenger.setMockMethodCallHandler(_mapsChannel, (call) async {
      mapsConfigured.add(call.arguments as String);
      return true;
    });
  });

  tearDown(() {
    container.dispose();
    debugIsIOS = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_secureChannel, null);
    messenger.setMockMethodCallHandler(_mapsChannel, null);
  });

  group('lists', () {
    setUp(() {
      api.bootstrapBody = _bootstrap(letters: true, streets: true);
    });

    bool hasLines() =>
        current().streetCards.any((c) => c.streetLines.isNotEmpty);

    test('the app opens without waiting for them', () async {
      await signedIn();
      api.gate = Completer<void>();
      final state = await open();
      expect(state.isAuthenticated, isTrue);
      expect(api.lists, ['cartões', 'condomínios']);
      expect(current().isLoadingStreetCards, isTrue);
      expect(current().condominiums, isEmpty);

      api.gate!.complete();
      await pumpEventQueue();
      expect(current().streetCards, hasLength(1));
      expect(current().condominiums, hasLength(1));
      expect(current().isLoadingLetters, isFalse);
    });

    test('street lines asked during a load come right after it', () async {
      await signedIn();
      api.gate = Completer<void>();
      await open();
      // A tela do mapa pede o traçado com a carga simples ainda em curso.
      await notifier().refreshStreetCards(includeGeometry: true);
      expect(hasLines(), isFalse);

      api.gate!.complete();
      await pumpEventQueue();
      expect(hasLines(), isTrue);
      expect(api.lists.where((l) => l.startsWith('cartões')), [
        'cartões',
        'cartões+traçado',
      ]);
    });

    test('a simple refresh does not drop the street lines', () async {
      await signedIn();
      await open();
      await notifier().refreshStreetCards(includeGeometry: true);
      expect(hasLines(), isTrue);
      // É o que acontece ao salvar um trabalho com o mapa aberto.
      await notifier().refreshStreetCards(force: true);
      expect(hasLines(), isTrue);
    });

    test('coming back from offline loads them again', () async {
      await signedIn();
      await open();
      expect(current().condominiums, hasLength(1));
      api.lists.clear();
      await notifier().retryConnection();
      await pumpEventQueue();
      expect(api.lists, ['cartões', 'condomínios']);
      expect(current().condominiums, hasLength(1));
      expect(current().streetCards, hasLength(1));
    });
  });

  group('opening without internet', () {
    test(
      'uses the last saved bootstrap, keeps the login and retries',
      () async {
        await signedIn();
        store.cache['bootstrap'] = _encode(_bootstrap());
        api.online = false;

        final state = await open();
        expect(state.isAuthenticated, isTrue);
        expect(state.isOffline, isTrue);
        expect(state.userName, 'Ana Lima');
        expect(secure['mapasjw_access_token'], 'token-ana');

        api.online = true;
        await notifier().retryConnection();
        expect(current().isOffline, isFalse);
        expect(current().isAuthenticated, isTrue);
        expect(store.cache['bootstrap'], isNotNull);
      },
    );

    test('without cache keeps the login and shows "no connection"', () async {
      await signedIn();
      api.online = false;

      final state = await open();
      expect(state.isConnectionLost, isTrue);
      expect(state.isAuthenticated, isFalse);
      expect(state.errorMessage, contains('Sem conexão'));
      expect(secure['mapasjw_access_token'], 'token-ana');

      api.online = true;
      await notifier().retryConnection();
      expect(current().isAuthenticated, isTrue);
      expect(current().isConnectionLost, isFalse);
    });

    test('a server error also keeps the login', () async {
      await signedIn();
      api.bootstrapError = httpError(503);
      final state = await open();
      expect(state.isConnectionLost, isTrue);
      expect(secure['mapasjw_access_token'], 'token-ana');
    });

    test('a 401 on opening goes to the sign-in with a clear message', () async {
      await signedIn();
      store.cache['bootstrap'] = _encode(_bootstrap());
      api.bootstrapError = httpError(401);
      final state = await open();
      expect(state.isAuthenticated, isFalse);
      expect(state.errorMessage, 'Sua sessão expirou. Entre de novo.');
      expect(secure.containsKey('mapasjw_access_token'), isFalse);
      expect(store.cache, isEmpty);
    });
  });

  test(
    '401 on any account call signs out but keeps the route points',
    () async {
      await signedIn();
      final state = await open();
      expect(state.isAuthenticated, isTrue);
      await store.insert({
        'client_id': 'p1',
        'user_id': 1,
        'congregation_id': 3,
        'territory_id': 5,
        'street_card_id': 7,
        'latitude': -22.0,
        'longitude': -43.0,
        'accuracy': 5.0,
        'recorded_at': 1,
        'is_test': 0,
      });

      final expired = MobileApi(dio: Dio()..httpClientAdapter = _Adapter());
      await expectLater(
        expired.territories(token: 'token-ana', congregationId: 3),
        throwsA(isA<DioException>()),
      );
      await pumpEventQueue();

      expect(current().isAuthenticated, isFalse);
      expect(current().errorMessage, 'Sua sessão expirou. Entre de novo.');
      expect(secure.containsKey('mapasjw_access_token'), isFalse);
      expect(store.points, hasLength(1));
    },
  );

  group('sign out with pending points', () {
    Future<void> queue() => store.insert({
      'client_id': 'p1',
      'user_id': 1,
      'congregation_id': 3,
      'territory_id': 5,
      'street_card_id': 7,
      'latitude': -22.0,
      'longitude': -43.0,
      'accuracy': 5.0,
      'recorded_at': 1,
      'is_test': 0,
    });

    test('sends what it can and signs out', () async {
      await signedIn();
      await open();
      await queue();
      expect(await notifier().signOut(), 0);
      expect(api.requests, isNotEmpty);
      expect(store.points, isEmpty);
      expect(current().isAuthenticated, isFalse);
      expect(secure.containsKey('mapasjw_access_token'), isFalse);
      expect(api.revoked, 1);
    });

    test('returns the leftover count and waits for confirmation', () async {
      await signedIn();
      await open();
      await queue();
      api.handler = (kind, id, points) async => throw noNetwork();

      expect(await notifier().signOut(), 1);
      expect(current().isAuthenticated, isTrue);
      expect(secure['mapasjw_access_token'], 'token-ana');
      expect(store.points, hasLength(1));

      expect(await notifier().signOut(force: true), 0);
      expect(current().isAuthenticated, isFalse);
      expect(store.points, isEmpty);
    });
  });

  group('maps key on iPhone', () {
    test('any account with a selected congregation gets the key', () async {
      debugIsIOS = true;
      await signedIn();
      api.bootstrapBody = _bootstrap(letters: true);
      final state = await open();
      expect(state.canViewTerritories, isFalse);
      expect(state.canViewStreetCards, isFalse);
      expect(state.isMapsConfigured, isFalse);

      await notifier().ensureMapsConfigured();
      expect(api.mapsKeyCalls, 1);
      expect(mapsConfigured, ['chave-de-teste']);
      expect(current().isMapsConfigured, isTrue);
      expect(current().mapsConfigError, isNull);
    });
  });

  group('route with the location problems exposed', () {
    test('denied forever blocks start and exposes the issue', () async {
      await signedIn();
      await open();
      geo.permission = LocationPermission.deniedForever;
      final outcome = await notifier().beginAutomaticRoute();
      expect(outcome.ok, isFalse);
      expect(outcome.issue, LocationIssue.deniedForever);
      expect(current().locationIssue, LocationIssue.deniedForever);
      expect(current().isTracking, isFalse);
      // A assinatura antiga continua devolvendo só o texto.
      expect(await notifier().startAutomaticRoute(), isNotNull);
    });

    test(
      'approximate location blocks the start and exposes the issue',
      () async {
        await signedIn();
        await open();
        geo.accuracy = LocationAccuracyStatus.reduced;
        final outcome = await notifier().beginAutomaticRoute();
        expect(outcome.ok, isFalse);
        expect(outcome.issue, LocationIssue.approximate);
        expect(current().locationIssue, LocationIssue.approximate);
        expect(current().isTracking, isFalse);
        expect(api.requests, isEmpty);

        // Com a precisão liberada, o mesmo pedido grava.
        geo.accuracy = LocationAccuracyStatus.precise;
        expect((await notifier().beginAutomaticRoute()).ok, isTrue);
        expect(current().locationIssue, LocationIssue.none);
      },
    );

    test(
      '"while in use" is enough; pause, resume and stop update the state',
      () async {
        await signedIn();
        await open();
        geo.permission = LocationPermission.whileInUse;
        final outcome = await notifier().beginAutomaticRoute();
        expect(outcome.ok, isTrue);
        expect(current().isTracking, isTrue);
        expect(current().routeStartedAt, isNotNull);

        final start = DateTime.now();
        for (var i = 1; i <= 3; i++) {
          gps.add(
            GpsFix(
              latitude: -22.0 - 0.0001 * i,
              longitude: -43.0,
              accuracy: 6,
              timestamp: start.add(Duration(seconds: 5 * i)),
            ),
          );
          await pumpEventQueue();
        }
        expect(current().routePoints, greaterThan(0));
        expect(current().routeMeters, greaterThan(0));

        await notifier().pauseRoute();
        await pumpEventQueue();
        expect(current().isRoutePaused, isTrue);
        expect(current().routeActiveSince, isNull);
        expect((await notifier().routeTrack()), isNotEmpty);

        await notifier().resumeRoute();
        await pumpEventQueue();
        expect(current().isRoutePaused, isFalse);
        expect(current().routeActiveSince, isNotNull);

        await notifier().stopRoute();
        await pumpEventQueue();
        expect(current().isTracking, isFalse);
        expect(current().routeMeters, 0);
      },
    );

    test('an interrupted route is offered and can be finished', () async {
      await signedIn();
      store.session = {
        'user_id': 1,
        'congregation_id': 3,
        'territory_id': null,
        'street_card_id': null,
        'automatic_matching': true,
        'test_mode': false,
        'started_at': DateTime.utc(2026, 1, 1).millisecondsSinceEpoch,
        'state': 'active',
        'meters': 800.0,
        'points': 20,
        'active_ms': 900000,
      };
      await open();
      await pumpEventQueue();
      expect(current().routeInterrupted, isTrue);
      expect(current().interruptedRoute?.meters, 800);
      expect(current().isTracking, isFalse);

      expect(await notifier().finishInterruptedRoute(), isNull);
      expect(current().routeInterrupted, isFalse);
      expect(store.session, isNull);
    });
  });
}

String _encode(Map<String, dynamic> map) => jsonEncode(map);
