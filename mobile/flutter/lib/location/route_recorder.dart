import 'dart:async';

import '../data/pending_route_store.dart';
import 'route_point_filter.dart';
import 'route_uploader.dart';

/// Dados de um trajeto em registro (nunca inclui o token).
class RouteSession {
  const RouteSession({
    required this.userId,
    required this.congregationId,
    required this.startedAt,
    this.territoryId,
    this.streetCardId,
    this.automaticMatching = false,
    this.testMode = false,
  });

  final int userId;
  final int congregationId;
  final int? territoryId;
  final int? streetCardId;
  final bool automaticMatching;
  final bool testMode;
  final DateTime startedAt;

  RouteScope get scope => RouteScope(
    congregationId: congregationId,
    territoryId: territoryId ?? 0,
    streetCardId: streetCardId,
    isTest: testMode,
  );

  Map<String, Object?> toJson() => {
    'user_id': userId,
    'congregation_id': congregationId,
    'territory_id': territoryId,
    'street_card_id': streetCardId,
    'automatic_matching': automaticMatching,
    'test_mode': testMode,
    'started_at': startedAt.millisecondsSinceEpoch,
  };

  static RouteSession? fromJson(Map<String, Object?>? json) {
    if (json == null) return null;
    final userId = (json['user_id'] as num?)?.toInt();
    final congregationId = (json['congregation_id'] as num?)?.toInt();
    if (userId == null || congregationId == null) return null;
    return RouteSession(
      userId: userId,
      congregationId: congregationId,
      territoryId: (json['territory_id'] as num?)?.toInt(),
      streetCardId: (json['street_card_id'] as num?)?.toInt(),
      automaticMatching: json['automatic_matching'] == true,
      testMode: json['test_mode'] == true,
      startedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['started_at'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}

enum RouteStatus { idle, active, paused }

enum RouteStopReason { user, unauthorized, forbidden, conflict, gpsError }

/// Retrato do que o gravador sabe agora. Atravessa o isolado do Android como
/// mapa simples.
class RouteSnapshot {
  const RouteSnapshot({
    this.status = RouteStatus.idle,
    this.session,
    this.meters = 0,
    this.activeSeconds = 0,
    this.activeSince,
    this.points = 0,
    this.pending = 0,
    this.weakSignal = false,
    this.offline = false,
    this.latitude,
    this.longitude,
    this.accuracy,
    this.message,
    this.stopReason,
    this.discarded = 0,
    this.gpsLost = false,
  });

  final RouteStatus status;
  final RouteSession? session;
  final double meters;

  /// Segundos de gravação até [activeSince] (sem contar as pausas).
  final int activeSeconds;

  /// Preenchido só quando está gravando: a tela soma o tempo desde aqui.
  final DateTime? activeSince;
  final int points;
  final int pending;
  final bool weakSignal;
  final bool offline;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final String? message;
  final RouteStopReason? stopReason;
  final int discarded;

  /// O GPS ou a permissão caiu no meio do trajeto: ficou em pausa esperando
  /// a pessoa resolver e continuar.
  final bool gpsLost;

  bool get isRunning => status != RouteStatus.idle;
  bool get isPaused => status == RouteStatus.paused;

  Map<String, Object?> toJson() => {
    'status': status.name,
    'session': session?.toJson(),
    'meters': meters,
    'active_seconds': activeSeconds,
    'active_since': activeSince?.millisecondsSinceEpoch,
    'points': points,
    'pending': pending,
    'weak': weakSignal,
    'offline': offline,
    'latitude': latitude,
    'longitude': longitude,
    'accuracy': accuracy,
    'message': message,
    'stop_reason': stopReason?.name,
    'discarded': discarded,
    'gps_lost': gpsLost,
  };

  static RouteSnapshot fromJson(Map<String, dynamic> json) {
    final sessionJson = json['session'];
    final since = (json['active_since'] as num?)?.toInt();
    return RouteSnapshot(
      status: RouteStatus.values.firstWhere(
        (value) => value.name == json['status'],
        orElse: () => RouteStatus.idle,
      ),
      session: sessionJson is Map
          ? RouteSession.fromJson(Map<String, Object?>.from(sessionJson))
          : null,
      meters: (json['meters'] as num?)?.toDouble() ?? 0,
      activeSeconds: (json['active_seconds'] as num?)?.toInt() ?? 0,
      activeSince: since == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(since),
      points: (json['points'] as num?)?.toInt() ?? 0,
      pending: (json['pending'] as num?)?.toInt() ?? 0,
      weakSignal: json['weak'] == true,
      offline: json['offline'] == true,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      accuracy: (json['accuracy'] as num?)?.toDouble(),
      message: json['message'] as String?,
      stopReason: RouteStopReason.values
          .where((value) => value.name == json['stop_reason'])
          .firstOrNull,
      discarded: (json['discarded'] as num?)?.toInt() ?? 0,
      gpsLost: json['gps_lost'] == true,
    );
  }
}

/// Motor único de gravação do trajeto. Não conhece plugin: recebe o fluxo de
/// posições, o banco, o envio e o relógio. Roda no isolado principal (iOS) e
/// no serviço em segundo plano (Android).
class RouteRecorder {
  RouteRecorder({
    required this.positions,
    required this.store,
    required this.uploader,
    DateTime Function()? now,
    RoutePointFilter? filter,
    this.autoTimers = true,
    this.tickEvery = const Duration(seconds: 5),
    this.flushEvery = const Duration(seconds: 30),
    this.flushEveryPoints = 25,
    this.backoff = const [
      Duration(seconds: 30),
      Duration(seconds: 60),
      Duration(seconds: 120),
      Duration(seconds: 300),
    ],
    this.stopFlushLimit = const Duration(seconds: 10),
    this.gpsErrorMessage,
  }) : _now = now ?? DateTime.now,
       _filter = filter ?? RoutePointFilter();

  final Stream<GpsFix> Function() positions;
  final RouteStore store;
  final RouteUploader uploader;
  final bool autoTimers;
  final Duration tickEvery;
  final Duration flushEvery;
  final int flushEveryPoints;
  final List<Duration> backoff;
  final Duration stopFlushLimit;

  /// Texto para a pessoa quando o fluxo de posições dá erro.
  final String Function(Object error)? gpsErrorMessage;
  final DateTime Function() _now;
  final RoutePointFilter _filter;

  final StreamController<RouteSnapshot> _snapshots =
      StreamController<RouteSnapshot>.broadcast();
  Future<void> _queue = Future<void>.value();

  RouteSession? _session;
  RouteStatus _status = RouteStatus.idle;
  StreamSubscription<GpsFix>? _subscription;
  Timer? _timer;
  int _activeMs = 0;
  DateTime? _resumedAt;
  int _points = 0;
  int _pending = 0;
  int _sinceFlush = 0;
  int _backoffIndex = 0;
  DateTime? _nextAttempt;
  DateTime? _lastFlushAt;
  bool _offline = false;
  bool _flushing = false;
  bool _stopping = false;
  bool _lastWeak = false;
  GpsFix? _lastFix;
  String? _notice;
  String? _gpsNotice;
  bool _gpsLost = false;
  int _discarded = 0;

  Stream<RouteSnapshot> get snapshots => _snapshots.stream;
  RouteSession? get session => _session;
  RouteStatus get status => _status;
  bool get isRunning => _status != RouteStatus.idle;

  /// Espera o que já chegou do GPS terminar de ser processado.
  Future<void> idle() => _queue;

  RouteSnapshot get snapshot => RouteSnapshot(
    status: _status,
    session: _session,
    meters: _filter.meters,
    activeSeconds: _activeMs ~/ 1000,
    activeSince: _status == RouteStatus.active ? _resumedAt : null,
    points: _points,
    pending: _pending,
    weakSignal: _filter.isWeak,
    offline: _offline,
    latitude: _lastFix?.latitude,
    longitude: _lastFix?.longitude,
    accuracy: _lastFix?.accuracy,
    message: _gpsNotice ?? _notice,
    discarded: _discarded,
    gpsLost: _gpsLost,
  );

  /// Trilha desta sessão, para desenhar no mapa.
  Future<List<List<double>>> trail() => store.loadTrail();

  /// Começa a gravar. Com [resumeSaved] retoma números, trilha e estado
  /// (gravando ou pausado) guardados no banco; sem ele, começa do zero.
  Future<void> start(RouteSession session, {bool resumeSaved = false}) async {
    if (isRunning) return;
    final now = _now();
    _session = session;
    _points = 0;
    _activeMs = 0;
    _sinceFlush = 0;
    _backoffIndex = 0;
    _nextAttempt = null;
    _offline = false;
    _notice = null;
    _gpsNotice = null;
    _gpsLost = false;
    _discarded = 0;
    _lastFix = null;
    var startPaused = false;
    var meters = 0.0;

    final saved = resumeSaved ? await store.loadSession() : null;
    if (saved != null) {
      meters = (saved['meters'] as num?)?.toDouble() ?? 0;
      _points = (saved['points'] as num?)?.toInt() ?? 0;
      _activeMs = (saved['active_ms'] as num?)?.toInt() ?? 0;
      startPaused = saved['state'] == 'paused';
    } else {
      await store.clearTrail();
    }

    _filter.seed(meters: meters, now: now);
    _pending = await store.count(userId: session.userId);
    _lastFlushAt = now;
    _status = startPaused ? RouteStatus.paused : RouteStatus.active;
    _resumedAt = startPaused ? null : now;
    await _persist();
    if (!startPaused) _listen();
    if (autoTimers) {
      _timer = Timer.periodic(tickEvery, (_) => unawaited(tick()));
    }
    _emit();
  }

  Future<void> pause() async {
    if (_status != RouteStatus.active) return;
    await _queue;
    _accumulate();
    _status = RouteStatus.paused;
    await _cancelListening();
    await _persist();
    _emit();
    await _flushQuietly();
  }

  Future<void> resume() async {
    if (_status != RouteStatus.paused) return;
    final now = _now();
    _gpsNotice = null;
    _gpsLost = false;
    _status = RouteStatus.active;
    _resumedAt = now;
    _filter.breakLine(now);
    await _persist();
    _listen();
    _emit();
  }

  /// Encerra. Com [flush], tenta enviar a fila (até [stopFlushLimit]); o que
  /// não for enviado continua guardado no aparelho.
  Future<void> stop({
    bool flush = true,
    String? message,
    RouteStopReason reason = RouteStopReason.user,
  }) async {
    if (!isRunning || _stopping) return;
    _stopping = true;
    try {
      await _cancelListening();
      await _queue;
      _accumulate();
      _timer?.cancel();
      _timer = null;
      if (flush) await _flushQuietly();
      final finalSnapshot = RouteSnapshot(
        status: RouteStatus.idle,
        session: _session,
        meters: _filter.meters,
        activeSeconds: _activeMs ~/ 1000,
        points: _points,
        pending: _pending,
        offline: _offline,
        message: message ?? _notice ?? 'Trajeto encerrado.',
        stopReason: reason,
        discarded: _discarded,
      );
      _status = RouteStatus.idle;
      _session = null;
      _resumedAt = null;
      await store.clearSession();
      await store.clearTrail();
      if (!_snapshots.isClosed) _snapshots.add(finalSnapshot);
    } finally {
      _stopping = false;
    }
  }

  /// Chamado por um relógio: aviso de GPS fraco e envio quando vence o prazo.
  Future<void> tick() async {
    if (!isRunning) return;
    final now = _now();
    var changed = false;
    if (_status == RouteStatus.active && _filter.tick(now)) changed = true;
    if (_lastWeak != _filter.isWeak) {
      _lastWeak = _filter.isWeak;
      changed = true;
    }
    if (changed) _emit();
    final last = _lastFlushAt;
    if (_pending > 0 && (last == null || now.difference(last) >= flushEvery)) {
      await flush();
    }
  }

  /// Envia agora, sem esperar o prazo da espera crescente (voltou o sinal,
  /// o app foi aberto).
  Future<void> nudge() async {
    _backoffIndex = 0;
    _nextAttempt = null;
    await flush(force: true);
  }

  /// Envia a fila do usuário. Sem [force], respeita a espera crescente.
  Future<void> flush({bool force = false}) async {
    final session = _session;
    if (session == null || _flushing) return;
    final now = _now();
    if (!force && _nextAttempt != null && now.isBefore(_nextAttempt!)) return;
    _flushing = true;
    try {
      final report = await uploader.run(userId: session.userId);
      _lastFlushAt = _now();
      _pending = await store.count(userId: session.userId);
      _discarded += report.discarded;
      if (report.ok) {
        _backoffIndex = 0;
        _nextAttempt = null;
        _offline = false;
        _sinceFlush = 0;
        _notice = null;
        _emit();
        return;
      }
      await _handleFailures(report, session);
    } on Object {
      _scheduleRetry();
      _emit();
    } finally {
      _flushing = false;
    }
  }

  Future<void> dispose() async {
    _timer?.cancel();
    await _cancelListening();
    await _snapshots.close();
  }

  // --- internos ---

  Future<void> _handleFailures(
    UploadReport report,
    RouteSession session,
  ) async {
    if (report.unauthorized) {
      _notice = 'Sua sessão expirou. Entre de novo.';
      _emit();
      if (!_stopping) {
        _flushing = false;
        await stop(
          flush: false,
          message: _notice,
          reason: RouteStopReason.unauthorized,
        );
      }
      return;
    }
    for (final failure in report.failures) {
      final permanent =
          failure.kind == UploadFailureKind.forbidden ||
          failure.kind == UploadFailureKind.conflict;
      if (!permanent) continue;
      final message =
          '${failure.message} Os pontos recusados foram descartados.';
      if (failure.scope == session.scope && !_stopping) {
        _flushing = false;
        await stop(
          flush: false,
          message: message,
          reason: failure.kind == UploadFailureKind.forbidden
              ? RouteStopReason.forbidden
              : RouteStopReason.conflict,
        );
        return;
      }
      _notice = message;
    }
    if (report.retryable) {
      _offline = report.offline || _offline;
      _scheduleRetry();
    }
    _emit();
  }

  void _scheduleRetry() {
    final wait =
        backoff[_backoffIndex < backoff.length
            ? _backoffIndex
            : backoff.length - 1];
    _nextAttempt = _now().add(wait);
    if (_backoffIndex < backoff.length - 1) _backoffIndex++;
    _lastFlushAt = _now();
  }

  Future<void> _flushQuietly() async {
    try {
      await flush(force: true).timeout(stopFlushLimit);
    } on Object {
      // O que não foi enviado continua na fila do aparelho.
    }
  }

  void _listen() {
    _subscription = positions().listen(
      (fix) => _queue = _queue.then((_) => _onFix(fix)),
      onError: (Object error) {
        if (_status != RouteStatus.active) return;
        unawaited(_pauseForGpsLoss(error));
      },
    );
  }

  /// GPS ou permissão caiu: não encerra. Pausa, avisa e espera a pessoa.
  Future<void> _pauseForGpsLoss(Object error) async {
    _gpsNotice =
        gpsErrorMessage?.call(error) ??
        'A localização foi desligada. Ligue para continuar.';
    _gpsLost = true;
    await pause();
  }

  Future<void> _cancelListening() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }

  Future<void> _onFix(GpsFix fix) async {
    final session = _session;
    if (session == null || _status != RouteStatus.active) return;
    _lastFix = fix;
    final now = _now();
    final verdict = _filter.evaluate(fix, now);
    if (verdict.accepted) {
      await store.insert({
        'client_id': RouteUploader.newClientId(),
        'user_id': session.userId,
        'congregation_id': session.congregationId,
        'territory_id': session.territoryId ?? 0,
        'street_card_id': session.streetCardId,
        'latitude': fix.latitude,
        'longitude': fix.longitude,
        'accuracy': fix.accuracy,
        'recorded_at': fix.timestamp.toUtc().millisecondsSinceEpoch ~/ 1000,
        'is_test': session.testMode ? 1 : 0,
      });
      await store.appendTrail(
        fix.latitude,
        fix.longitude,
        fix.timestamp.toUtc().millisecondsSinceEpoch ~/ 1000,
      );
      _points++;
      _pending++;
      _sinceFlush++;
      _accumulateRunning();
      await _persist();
      _emit();
      if (_sinceFlush >= flushEveryPoints) unawaited(flush());
      return;
    }
    if (_lastWeak != _filter.isWeak) {
      _lastWeak = _filter.isWeak;
      _emit();
    }
  }

  /// Soma o tempo corrido ao acumulado (usado ao pausar e encerrar).
  void _accumulate() {
    final resumedAt = _resumedAt;
    if (resumedAt != null) {
      _activeMs += _now().difference(resumedAt).inMilliseconds;
      _resumedAt = null;
    }
  }

  /// Mantém o acumulado em dia sem parar de contar (para o banco).
  void _accumulateRunning() {
    final resumedAt = _resumedAt;
    if (resumedAt != null) {
      final now = _now();
      _activeMs += now.difference(resumedAt).inMilliseconds;
      _resumedAt = now;
    }
  }

  Future<void> _persist() async {
    final session = _session;
    if (session == null) return;
    await store.saveSession({
      ...session.toJson(),
      'state': _status == RouteStatus.paused ? 'paused' : 'active',
      'meters': _filter.meters,
      'points': _points,
      'active_ms': _activeMs,
      'updated_at': _now().millisecondsSinceEpoch,
    });
  }

  void _emit() {
    if (!_snapshots.isClosed) _snapshots.add(snapshot);
  }
}
