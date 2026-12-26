import 'dart:async';

import 'package:cartas/data/pending_route_store.dart';
import 'package:cartas/location/route_point_filter.dart';
import 'package:cartas/location/route_recorder.dart';
import 'package:cartas/location/route_uploader.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_route_api.dart';
import 'support/memory_route_store.dart';

class _Harness {
  _Harness({MemoryRouteStore? store}) : store = store ?? MemoryRouteStore() {
    recorder = _build();
  }

  final MemoryRouteStore store;
  final api = FakeRouteApi();
  DateTime clock = DateTime.utc(2026, 1, 1, 12);
  StreamController<GpsFix> gps = StreamController<GpsFix>.broadcast();
  String? token = 'token-ana';
  late RouteRecorder recorder;
  double _lat = -22.0;

  RouteRecorder _build() => RouteRecorder(
    positions: () => gps.stream,
    store: store,
    uploader: RouteUploader(
      api: api,
      store: store,
      readToken: () async => token,
    ),
    now: () => clock,
    autoTimers: false,
  );

  RouteSession session({int? card = 7, bool automatic = false}) => RouteSession(
    userId: 1,
    congregationId: 3,
    territoryId: automatic ? null : 5,
    streetCardId: automatic ? null : card,
    automaticMatching: automatic,
    startedAt: clock,
  );

  /// Anda ~11 m para o norte, 5 s depois, e entrega a leitura.
  Future<void> step({double accuracy = 8, double? lat}) async {
    clock = clock.add(const Duration(seconds: 5));
    _lat = lat ?? (_lat - 0.0001);
    gps.add(
      GpsFix(
        latitude: _lat,
        longitude: -43.0,
        accuracy: accuracy,
        timestamp: clock,
      ),
    );
    await pumpEventQueue();
    await recorder.idle();
  }

  Future<void> tickAfter(Duration wait) async {
    clock = clock.add(wait);
    await recorder.tick();
  }
}

DioErrorFactory get _errors => DioErrorFactory();

class DioErrorFactory {
  Object network() => noNetwork();
  Object http(int status, [String message = 'Erro.']) =>
      httpError(status, message);
}

void main() {
  test('start, record, pause, resume and stop', () async {
    final h = _Harness();
    await h.recorder.start(h.session());
    expect(h.recorder.status, RouteStatus.active);

    await h.step();
    await h.step();
    await h.step();
    var snap = h.recorder.snapshot;
    expect(snap.points, 3);
    expect(snap.meters, closeTo(22.2, 1));
    expect(snap.pending, 3);
    expect(snap.activeSeconds, greaterThan(0));
    expect(h.store.session?['state'], 'active');
    expect(h.store.trail, hasLength(3));

    await h.recorder.pause();
    expect(h.recorder.status, RouteStatus.paused);
    expect(h.gps.hasListener, isFalse, reason: 'GPS desligado na pausa');
    final activeBefore = h.recorder.snapshot.activeSeconds;
    h.clock = h.clock.add(const Duration(minutes: 10));
    expect(h.recorder.snapshot.activeSeconds, activeBefore);
    expect(h.store.session?['state'], 'paused');
    expect(h.api.requests, isNotEmpty, reason: 'pausar envia a fila');
    expect(h.store.points, isEmpty);

    await h.recorder.resume();
    expect(h.gps.hasListener, isTrue);
    await h.step(lat: -22.5);
    snap = h.recorder.snapshot;
    expect(snap.points, 4);
    expect(snap.meters, closeTo(22.2, 1), reason: 'sem salto pela pausa');

    await h.step();
    await h.recorder.stop();
    expect(h.recorder.status, RouteStatus.idle);
    expect(h.store.session, isNull);
    expect(h.store.trail, isEmpty);
    expect(h.store.points, isEmpty, reason: 'tudo enviado ao encerrar');
    await h.recorder.dispose();
  });

  test('sends in batches of 100 and every 25 points', () async {
    final h = _Harness();
    for (var i = 0; i < 250; i++) {
      await h.store.insert({
        'client_id': 'p$i',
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
    }
    await h.recorder.start(h.session());
    await h.recorder.flush(force: true);
    expect(h.api.requests.map((r) => r.points.length), [100, 100, 50]);
    expect(h.store.points, isEmpty);

    h.api.requests.clear();
    for (var i = 0; i < 25; i++) {
      await h.step();
    }
    await pumpEventQueue();
    expect(h.api.requests, hasLength(1));
    expect(h.api.requests.single.points, hasLength(25));
    await h.recorder.dispose();
  });

  test('sends pending points of other cards and automatic scope too', () async {
    final h = _Harness();
    Future<void> add(String id, int territory, int? card) => h.store.insert({
      'client_id': id,
      'user_id': 1,
      'congregation_id': 3,
      'territory_id': territory,
      'street_card_id': card,
      'latitude': -22.0,
      'longitude': -43.0,
      'accuracy': 5.0,
      'recorded_at': 1,
      'is_test': 0,
    });
    await add('a', 5, 7);
    await add('b', 5, 9);
    await add('c', 0, null);
    await add('d', 6, null);
    await h.recorder.start(h.session());
    await h.recorder.flush(force: true);
    expect(h.api.requests.map((r) => '${r.kind}:${r.id}').toSet(), {
      'card:7',
      'card:9',
      'auto:null',
      'territory:6',
    });
    expect(h.store.points, isEmpty);
    await h.recorder.dispose();
  });

  test(
    'negative accuracy is rejected live and sent as null if queued',
    () async {
      final h = _Harness();
      await h.recorder.start(h.session());
      await h.step(accuracy: -1);
      expect(h.recorder.snapshot.points, 0);

      await h.store.insert({
        'client_id': 'velho',
        'user_id': 1,
        'congregation_id': 3,
        'territory_id': 5,
        'street_card_id': 7,
        'latitude': -22.0,
        'longitude': -43.0,
        'accuracy': -1.0,
        'recorded_at': 1,
        'is_test': 0,
      });
      await h.recorder.flush(force: true);
      expect(h.api.requests.single.points.single['accuracy'], isNull);
      await h.recorder.dispose();
    },
  );

  test(
    'without network keeps points, backs off 30/60/120/300 s and recovers',
    () async {
      final h = _Harness();
      var online = false;
      h.api.handler = (kind, id, points) async {
        if (!online) throw _errors.network();
        return {
          'accepted_client_ids': [for (final p in points) p['client_id']],
        };
      };
      await h.recorder.start(h.session());
      await h.step();
      await h.step();

      await h.tickAfter(const Duration(seconds: 30));
      expect(h.api.requests, hasLength(1));
      expect(h.recorder.snapshot.offline, isTrue);
      expect(h.recorder.snapshot.pending, 2);

      await h.tickAfter(const Duration(seconds: 10));
      expect(h.api.requests, hasLength(1), reason: 'espera de 30 s ainda vale');

      // Voltou o sinal: nudge ignora a espera.
      online = true;
      await h.recorder.nudge();
      expect(h.recorder.snapshot.offline, isFalse);
      expect(h.recorder.snapshot.pending, 0);
      expect(h.store.points, isEmpty);
      await h.recorder.dispose();
    },
  );

  test('backoff grows 30, 60, 120, 300 and stays at 300', () async {
    final h = _Harness();
    h.api.handler = (kind, id, points) async => throw _errors.network();
    await h.recorder.start(h.session());
    await h.step();

    final waits = [30, 60, 120, 300, 300];
    var attempts = 0;
    await h.recorder.flush(force: true);
    attempts++;
    expect(h.api.requests, hasLength(attempts));
    for (final wait in waits) {
      await h.recorder.flush();
      expect(h.api.requests, hasLength(attempts), reason: 'dentro da espera');
      h.clock = h.clock.add(Duration(seconds: wait - 1));
      await h.recorder.flush();
      expect(h.api.requests, hasLength(attempts), reason: 'falta 1 s');
      h.clock = h.clock.add(const Duration(seconds: 1));
      await h.recorder.flush();
      attempts++;
      expect(h.api.requests, hasLength(attempts), reason: 'venceu ${wait}s');
    }
    await h.recorder.dispose();
  });

  test('401 stops recording and keeps the queue', () async {
    final h = _Harness();
    h.api.handler = (kind, id, points) async => throw _errors.http(401);
    await h.recorder.start(h.session());
    await h.step();
    final done = h.recorder.snapshots.firstWhere(
      (s) => s.status == RouteStatus.idle,
    );
    await h.recorder.flush(force: true);
    final last = await done;
    expect(last.stopReason, RouteStopReason.unauthorized);
    expect(last.message, 'Sua sessão expirou. Entre de novo.');
    expect(h.store.points, hasLength(1));
    expect(h.store.session, isNull);
    await h.recorder.dispose();
  });

  for (final status in [403, 409]) {
    test('$status stops, explains and discards only that scope', () async {
      final h = _Harness();
      await h.store.insert({
        'client_id': 'outro',
        'user_id': 1,
        'congregation_id': 3,
        'territory_id': 6,
        'street_card_id': 99,
        'latitude': -22.0,
        'longitude': -43.0,
        'accuracy': 5.0,
        'recorded_at': 1,
        'is_test': 0,
      });
      h.api.handler = (kind, id, points) async {
        if (id == 7) {
          throw _errors.http(status, 'Este cartão já foi concluído.');
        }
        return {
          'accepted_client_ids': [for (final p in points) p['client_id']],
        };
      };
      await h.recorder.start(h.session());
      await h.step();
      await h.step();
      final done = h.recorder.snapshots.firstWhere(
        (s) => s.status == RouteStatus.idle,
      );
      await h.recorder.flush(force: true);
      final last = await done;
      expect(
        last.stopReason,
        status == 403 ? RouteStopReason.forbidden : RouteStopReason.conflict,
      );
      expect(last.message, contains('Este cartão já foi concluído.'));
      expect(last.discarded, 2);
      expect(h.store.points, isEmpty, reason: 'o outro cartão foi aceito');
      await h.recorder.dispose();
    });
  }

  test('422 splits the batch and drops only the bad point', () async {
    final h = _Harness();
    for (var i = 0; i < 9; i++) {
      await h.store.insert({
        'client_id': 'p$i',
        'user_id': 1,
        'congregation_id': 3,
        'territory_id': 5,
        'street_card_id': 7,
        'latitude': i == 4 ? 999.0 : -22.0,
        'longitude': -43.0,
        'accuracy': 5.0,
        'recorded_at': 1,
        'is_test': 0,
      });
    }
    h.api.handler = (kind, id, points) async {
      if (points.any((p) => p['latitude'] == 999.0)) throw _errors.http(422);
      return {
        'accepted_client_ids': [for (final p in points) p['client_id']],
      };
    };
    await h.recorder.start(h.session());
    await h.recorder.flush(force: true);
    expect(h.store.points, isEmpty);
    expect(h.recorder.snapshot.discarded, 1);
    final accepted = h.api.requests
        .expand((r) => r.points)
        .where((p) => p['latitude'] != 999.0)
        .map((p) => p['client_id'])
        .toSet();
    expect(accepted, hasLength(8));
    expect(h.recorder.isRunning, isTrue, reason: '422 não encerra o trajeto');
    await h.recorder.dispose();
  });

  test('5xx keeps points and keeps recording', () async {
    final h = _Harness();
    h.api.handler = (kind, id, points) async => throw _errors.http(503);
    await h.recorder.start(h.session());
    await h.step();
    await h.recorder.flush(force: true);
    expect(h.store.points, hasLength(1));
    expect(h.recorder.isRunning, isTrue);
    await h.recorder.dispose();
  });

  test(
    'restart with a saved session resumes numbers, trail and pause',
    () async {
      final store = MemoryRouteStore();
      final first = _Harness(store: store);
      first.api.handler = (kind, id, points) async => throw _errors.network();
      await first.recorder.start(first.session());
      await first.step();
      await first.step();
      await first.step();
      final meters = first.recorder.snapshot.meters;
      await first.recorder.pause();
      await first.recorder.dispose();
      expect(store.session?['state'], 'paused');

      final second = _Harness(store: store);
      second.clock = first.clock.add(const Duration(hours: 1));
      await second.recorder.start(
        RouteSession.fromJson(store.session)!,
        resumeSaved: true,
      );
      expect(second.recorder.status, RouteStatus.paused);
      expect(second.recorder.snapshot.meters, closeTo(meters, 0.01));
      expect(second.recorder.snapshot.points, 3);
      expect(second.recorder.snapshot.pending, 3);
      expect(await second.recorder.trail(), hasLength(3));
      expect(second.gps.hasListener, isFalse);

      await second.recorder.resume();
      await second.step(lat: -23.0);
      expect(second.recorder.snapshot.points, 4);
      expect(second.recorder.snapshot.meters, closeTo(meters, 0.01));
      await second.recorder.dispose();
    },
  );

  test('GPS loss pauses with a notice instead of ending the route', () async {
    final h = _Harness();
    await h.recorder.start(h.session());
    await h.step();
    final paused = h.recorder.snapshots.firstWhere((s) => s.isPaused);
    h.gps.addError(StateError('gps off'));
    final snap = await paused;
    await pumpEventQueue();
    expect(snap.gpsLost, isTrue);
    expect(snap.message, 'A localização foi desligada. Ligue para continuar.');
    expect(h.recorder.isRunning, isTrue);
    expect(h.store.session?['state'], 'paused');
    expect(h.store.points, isEmpty, reason: 'a pausa enviou a fila');

    // Continuar limpa o aviso e volta a gravar.
    await h.recorder.resume();
    expect(h.recorder.snapshot.gpsLost, isFalse);
    expect(h.recorder.snapshot.message, isNull);
    await h.step(lat: -22.5);
    expect(h.recorder.snapshot.points, 2);

    // Só encerra se a pessoa mandar.
    await h.recorder.stop();
    expect(h.recorder.isRunning, isFalse);
    await h.recorder.dispose();
  });

  test('snapshot survives JSON (Android service to screen)', () async {
    final h = _Harness();
    await h.recorder.start(h.session());
    await h.step();
    final copy = RouteSnapshot.fromJson(h.recorder.snapshot.toJson());
    expect(copy.status, RouteStatus.active);
    expect(copy.points, 1);
    expect(copy.session?.streetCardId, 7);
    expect(
      copy.session?.startedAt.millisecondsSinceEpoch,
      h.recorder.session?.startedAt.millisecondsSinceEpoch,
    );
    await h.recorder.dispose();
  });

  test(
    'database schema upgrades to version 4 without losing the points table',
    () async {
      expect(RouteDatabaseSchema.version, 4);
      final fromV3 = RouteDatabaseSchema.statements(3, 4);
      expect(fromV3, hasLength(3));
      expect(fromV3.join(), contains('route_session'));
      expect(fromV3.join(), contains('route_trail'));
      expect(fromV3.join(), contains('kv_cache'));
      expect(fromV3.join(), isNot(contains('pending_route_points')));

      final fromV1 = RouteDatabaseSchema.statements(1, 4).join('\n');
      expect(fromV1, contains('ADD COLUMN is_test'));
      expect(fromV1, contains('ADD COLUMN street_card_id'));
      expect(fromV1, contains('kv_cache'));

      final fresh = <String>[];
      await RouteDatabaseSchema.migrate((sql) async => fresh.add(sql), 0, 4);
      expect(fresh.first, contains('CREATE TABLE pending_route_points'));
      expect(fresh.join(), contains('route_session'));
      expect(fresh.join(), isNot(contains('ALTER TABLE')));
    },
  );
}
