import 'dart:async';

import '../data/pending_route_store.dart';
import 'distance.dart';
import 'route_recorder.dart';

/// Lado do serviço em segundo plano (Android). Vive no isolado do serviço,
/// lê a sessão do banco ao nascer (por isso o serviço reiniciado pelo sistema
/// retoma sozinho) e conversa com a tela por mensagens simples.
///
/// Mensagens que recebe: `start_tracking` (token de reforço), `stop_tracking`,
/// `pause_tracking`, `resume_tracking`, `flush_now`, `route_status_request`.
/// Mensagem que envia: `route_snapshot`.
class RouteServiceWorker {
  RouteServiceWorker({
    required this.on,
    required this.invoke,
    required this.store,
    required this.recorder,
    required this.stopSelf,
    this.setNotification,
    DateTime Function()? now,
    this.idleGrace = const Duration(seconds: 20),
    this.notificationEvery = const Duration(seconds: 30),
    this.tokenSink,
  }) : _now = now ?? DateTime.now;

  final Stream<Map<String, dynamic>?> Function(String method) on;
  final void Function(String method, Map<String, dynamic>? args) invoke;
  final RouteStore store;
  final RouteRecorder recorder;
  final Future<void> Function() stopSelf;
  final void Function(String title, String content)? setNotification;
  final void Function(String token)? tokenSink;
  final Duration idleGrace;
  final Duration notificationEvery;
  final DateTime Function() _now;

  final List<StreamSubscription<Object?>> _subscriptions = [];
  Timer? _idleTimer;
  Future<void>? _starting;
  DateTime? _notifiedAt;
  RouteStatus? _notifiedStatus;

  void attach() {
    _subscriptions
      ..add(recorder.snapshots.listen(_onSnapshot))
      ..add(
        on('start_tracking').listen((data) {
          final token = data?['token'];
          if (token is String && token.isNotEmpty) tokenSink?.call(token);
          unawaited(_ensureStarted(fallback: data?['session']));
        }),
      )
      ..add(
        on('stop_tracking').listen((data) {
          unawaited(
            recorder.stop(
              flush: data?['flush_pending'] != false,
              message: data?['message'] as String?,
            ),
          );
        }),
      )
      ..add(on('pause_tracking').listen((_) => unawaited(recorder.pause())))
      ..add(on('resume_tracking').listen((_) => unawaited(recorder.resume())))
      ..add(on('flush_now').listen((_) => unawaited(recorder.nudge())))
      ..add(
        on('route_status_request').listen((_) => _publish(recorder.snapshot)),
      );
    _idleTimer = Timer(idleGrace, () {
      if (!recorder.isRunning) unawaited(stopSelf());
    });
    unawaited(_ensureStarted());
  }

  Future<void> dispose() async {
    _idleTimer?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
  }

  Future<void> _ensureStarted({Object? fallback}) {
    return _starting ??= _start(fallback).whenComplete(() => _starting = null);
  }

  Future<void> _start(Object? fallback) async {
    if (recorder.isRunning) {
      _publish(recorder.snapshot);
      return;
    }
    var session = RouteSession.fromJson(await store.loadSession());
    var resume = true;
    if (session == null && fallback is Map) {
      session = RouteSession.fromJson(Map<String, Object?>.from(fallback));
      resume = false;
    }
    if (session == null) return;
    _idleTimer?.cancel();
    await recorder.start(session, resumeSaved: resume);
  }

  void _onSnapshot(RouteSnapshot snapshot) {
    _publish(snapshot);
    if (snapshot.status == RouteStatus.idle) {
      unawaited(stopSelf());
      return;
    }
    final now = _now();
    final last = _notifiedAt;
    final changed = _notifiedStatus != snapshot.status;
    if (last == null || changed || now.difference(last) >= notificationEvery) {
      _notifiedAt = now;
      _notifiedStatus = snapshot.status;
      setNotification?.call(
        'Mapas JW',
        '${snapshot.isPaused ? 'Trajeto pausado' : 'Trajeto em registro'} · ${formatDistance(snapshot.meters)}',
      );
    }
  }

  void _publish(RouteSnapshot snapshot) =>
      invoke('route_snapshot', snapshot.toJson());
}
