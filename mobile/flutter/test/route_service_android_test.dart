import 'dart:async';

import 'package:cartas/location/route_point_filter.dart';
import 'package:cartas/location/route_recorder.dart';
import 'package:cartas/location/route_service_worker.dart';
import 'package:cartas/location/route_uploader.dart';
import 'package:cartas/services/route_tracking_service.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_background_service_platform_interface/flutter_background_service_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'support/fake_route_api.dart';
import 'support/memory_route_store.dart';

class _FakeBackground extends FlutterBackgroundServicePlatform
    with MockPlatformInterfaceMixin {
  _FakeBackground(this.store);

  final MemoryRouteStore store;
  bool running = false;
  bool startResult = true;
  Map<String, Object?>? sessionWhenStarted;
  final List<(String, Map<String, dynamic>?)> sent = [];
  final Map<String, StreamController<Map<String, dynamic>?>> _streams = {};

  /// A partir de quantos pedidos de status o "serviço" passa a responder.
  /// `null`: nunca responde.
  int? answerFromRequest;
  int statusRequests = 0;

  StreamController<Map<String, dynamic>?> _stream(String name) =>
      _streams.putIfAbsent(name, StreamController.broadcast);

  @override
  Future<bool> configure({
    required IosConfiguration iosConfiguration,
    required AndroidConfiguration androidConfiguration,
  }) async => true;

  @override
  Future<bool> start() async {
    sessionWhenStarted = store.session == null
        ? null
        : Map<String, Object?>.from(store.session!);
    running = startResult;
    return startResult;
  }

  @override
  Future<bool> isServiceRunning() async => running;

  @override
  void invoke(String method, [Map<String, dynamic>? args]) {
    sent.add((method, args));
    if (method == 'stop_tracking') running = false;
    if (method == 'route_status_request') {
      statusRequests++;
      final from = answerFromRequest;
      if (from != null && statusRequests >= from) {
        final session = RouteSession.fromJson(store.session);
        _stream('route_snapshot').add(
          RouteSnapshot(status: RouteStatus.active, session: session).toJson(),
        );
      }
    }
  }

  @override
  Stream<Map<String, dynamic>?> on(String method) => _stream(method).stream;

  int count(String method) => sent.where((item) => item.$1 == method).length;
}

RouteTrackingService _service(
  _FakeBackground fake,
  MemoryRouteStore store, {
  Duration timeout = const Duration(milliseconds: 600),
}) => RouteTrackingService(
  api: FakeRouteApi(),
  store: store,
  background: FlutterBackgroundService(),
  isAndroid: true,
  startConfirmTimeout: timeout,
  startPollEvery: const Duration(milliseconds: 40),
  readToken: () async => 'token-ana',
);

Future<void> _start(RouteTrackingService service) => service.start(
  token: 'token-ana',
  userId: 1,
  congregationId: 3,
  territoryId: 5,
  streetCardId: 7,
);

void main() {
  late MemoryRouteStore store;
  late _FakeBackground fake;

  setUp(() {
    store = MemoryRouteStore();
    fake = _FakeBackground(store);
    FlutterBackgroundServicePlatform.instance = fake;
  });

  test('writes the session before the service starts, confirms late', () async {
    fake.answerFromRequest = 4; // as 3 primeiras mensagens "se perdem"
    final service = _service(fake, store);
    await _start(service);

    expect(
      fake.sessionWhenStarted,
      isNotNull,
      reason: 'a sessão estava no banco quando o serviço subiu',
    );
    expect(fake.sessionWhenStarted!.containsKey('token'), isFalse);
    expect(fake.count('start_tracking'), greaterThanOrEqualTo(4));
    expect(fake.sent.firstWhere((m) => m.$1 == 'start_tracking').$2, {
      'token': 'token-ana',
    });
    expect(service.snapshot.isRunning, isTrue);
    expect(store.session, isNotNull);
    await service.dispose();
  });

  test(
    'confirmation that never arrives undoes everything with a clear error',
    () async {
      fake.answerFromRequest = null;
      final service = _service(fake, store);
      await expectLater(
        _start(service),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('não começou'),
          ),
        ),
      );
      expect(store.session, isNull);
      expect(fake.count('stop_tracking'), greaterThanOrEqualTo(1));
      expect(service.snapshot.isRunning, isFalse);
      await service.dispose();
    },
  );

  test('startService returning false fails clearly', () async {
    fake.startResult = false;
    final service = _service(fake, store);
    await expectLater(_start(service), throwsA(isA<StateError>()));
    expect(store.session, isNull);
    await service.dispose();
  });

  test('restore reports a saved session when the service is dead', () async {
    store.session = {
      ...RouteSession(
        userId: 1,
        congregationId: 3,
        territoryId: 5,
        streetCardId: 7,
        startedAt: DateTime.utc(2026, 1, 1),
      ).toJson(),
      'state': 'active',
      'meters': 420.0,
      'points': 30,
      'active_ms': 600000,
    };
    final service = _service(fake, store);
    final events = <RouteTrackingEvent>[];
    service.events.listen(events.add);
    final restored = await service.restore(userId: 1);
    await pumpEventQueue();
    expect(restored?.meters, 420);
    expect(restored?.activeSeconds, 600);
    expect(events.single.interrupted, isTrue);

    // Sessão de outra conta não é oferecida.
    expect(await _service(fake, store).restore(userId: 2), isNull);
    expect(store.session, isNull);
    await service.dispose();
  });

  group('service worker', () {
    late StreamController<GpsFix> gps;
    late List<(String, Map<String, dynamic>?)> published;
    late Map<String, StreamController<Map<String, dynamic>?>> inbox;
    late List<(String, String)> notifications;
    late int stopped;
    late DateTime clock;

    RouteServiceWorker build({Duration grace = const Duration(seconds: 20)}) {
      gps = StreamController<GpsFix>.broadcast();
      published = [];
      inbox = {};
      notifications = [];
      stopped = 0;
      final api = FakeRouteApi();
      final recorder = RouteRecorder(
        positions: () => gps.stream,
        store: store,
        uploader: RouteUploader(
          api: api,
          store: store,
          readToken: () async => 'token-ana',
        ),
        now: () => clock,
        autoTimers: false,
      );
      return RouteServiceWorker(
        on: (name) => (inbox[name] ??= StreamController.broadcast()).stream,
        invoke: (name, args) => published.add((name, args)),
        store: store,
        recorder: recorder,
        stopSelf: () async => stopped++,
        setNotification: (title, content) =>
            notifications.add((title, content)),
        now: () => clock,
        idleGrace: grace,
      );
    }

    setUp(() => clock = DateTime.utc(2026, 1, 1, 12));

    Future<void> saveSession({String state = 'active'}) async {
      store.session = {
        ...RouteSession(
          userId: 1,
          congregationId: 3,
          territoryId: 5,
          streetCardId: 7,
          startedAt: clock,
        ).toJson(),
        'state': state,
        'meters': 100.0,
        'points': 5,
        'active_ms': 60000,
      };
    }

    test('a service restarted by the system resumes on its own', () async {
      await saveSession();
      final worker = build()..attach();
      await pumpEventQueue();
      expect(worker.recorder.status, RouteStatus.active);
      expect(worker.recorder.snapshot.meters, 100);
      expect(gps.hasListener, isTrue);
      expect(published.any((m) => m.$1 == 'route_snapshot'), isTrue);
      await worker.recorder.dispose();
      await worker.dispose();
    });

    test('a paused session stays paused after restart', () async {
      await saveSession(state: 'paused');
      final worker = build()..attach();
      await pumpEventQueue();
      expect(worker.recorder.status, RouteStatus.paused);
      expect(gps.hasListener, isFalse);
      await worker.recorder.dispose();
      await worker.dispose();
    });

    test('start_tracking is idempotent and status request answers', () async {
      await saveSession();
      final worker = build()..attach();
      await pumpEventQueue();
      for (var i = 0; i < 3; i++) {
        inbox['start_tracking']!.add({'token': 'abc'});
      }
      await pumpEventQueue();
      published.clear();
      inbox['route_status_request']!.add(null);
      await pumpEventQueue();
      expect(published.single.$1, 'route_snapshot');
      expect(published.single.$2!['status'], 'active');
      await worker.recorder.dispose();
      await worker.dispose();
    });

    test(
      'notification shows distance and updates at most every 30 s',
      () async {
        await saveSession();
        final worker = build()..attach();
        await pumpEventQueue();
        expect(notifications.first, (
          'Mapas JW',
          'Trajeto em registro · 100 m',
        ));

        for (var i = 0; i < 4; i++) {
          clock = clock.add(const Duration(seconds: 5));
          gps.add(
            GpsFix(
              latitude: -22.0 - 0.0001 * (i + 1),
              longitude: -43.0,
              accuracy: 5,
              timestamp: clock,
            ),
          );
          await pumpEventQueue();
          await worker.recorder.idle();
        }
        expect(notifications, hasLength(1), reason: 'menos de 30 s');
        clock = clock.add(const Duration(seconds: 30));
        gps.add(
          GpsFix(
            latitude: -22.01,
            longitude: -43.0,
            accuracy: 5,
            timestamp: clock,
          ),
        );
        await pumpEventQueue();
        await worker.recorder.idle();
        expect(notifications, hasLength(2));

        inbox['pause_tracking']!.add(null);
        await pumpEventQueue();
        expect(notifications.last.$2, startsWith('Trajeto pausado'));
        await worker.recorder.dispose();
        await worker.dispose();
      },
    );

    test('stops itself when there is nothing to record', () async {
      final worker = build(grace: const Duration(milliseconds: 30))..attach();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(stopped, 1);
      await worker.recorder.dispose();
      await worker.dispose();
    });

    test('stop_tracking ends the recorder and the service', () async {
      await saveSession();
      final worker = build()..attach();
      await pumpEventQueue();
      inbox['stop_tracking']!.add({'flush_pending': false});
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(worker.recorder.status, RouteStatus.idle);
      expect(stopped, greaterThanOrEqualTo(1));
      expect(store.session, isNull);
      await worker.recorder.dispose();
      await worker.dispose();
    });
  });
}
