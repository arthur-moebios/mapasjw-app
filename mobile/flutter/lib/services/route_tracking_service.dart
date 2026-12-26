import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../data/mobile_api.dart';
import '../data/pending_route_store.dart';
import '../location/current_position.dart';
import '../location/location_access.dart';
import '../location/position_hub.dart';
import '../location/route_point_filter.dart';
import '../location/route_recorder.dart';
import '../location/route_service_worker.dart';
import '../location/route_uploader.dart';

/// Chave do token de acesso no armazenamento seguro (a mesma do controlador).
const String accessTokenStorageKey = 'mapasjw_access_token';

Future<String?> readStoredAccessToken() async {
  try {
    return await const FlutterSecureStorage().read(key: accessTokenStorageKey);
  } on Object {
    return null;
  }
}

class RouteTrackingEvent {
  const RouteTrackingEvent({
    this.active,
    this.latitude,
    this.longitude,
    this.accuracy,
    this.pendingCount,
    this.message,
    this.territoryId,
    this.streetCardId,
    this.isTest,
    this.snapshot,
    this.interrupted,
  });

  final bool? active;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final int? pendingCount;
  final String? message;
  final int? territoryId;
  final int? streetCardId;
  final bool? isTest;

  /// Retrato completo do gravador (distância, tempo, pausa, GPS fraco…).
  final RouteSnapshot? snapshot;

  /// `true`: achou um trajeto interrompido; `false`: ele foi resolvido.
  final bool? interrupted;
}

Future<void> configureRouteBackgroundService() async {
  await FlutterBackgroundService().configure(
    iosConfiguration: IosConfiguration(autoStart: false),
    androidConfiguration: AndroidConfiguration(
      onStart: androidRouteServiceEntrypoint,
      autoStart: false,
      autoStartOnBoot: false,
      isForegroundMode: true,
      initialNotificationTitle: 'Mapas JW',
      initialNotificationContent: 'Trajeto em registro',
      foregroundServiceNotificationId: 8642,
      foregroundServiceTypes: [AndroidForegroundType.location],
    ),
  );
}

/// Texto para a pessoa quando o GPS cai no meio do trajeto.
String gpsLossMessage(Object error) => error is PermissionDeniedException
    ? 'A permissão de localização foi retirada. Libere para continuar.'
    : 'A localização foi desligada. Ligue para continuar.';

/// Posições do GPS já no formato do gravador. Passa pelo [PositionHub] para a
/// configuração de segundo plano valer mesmo com um mapa aberto.
Stream<GpsFix> gpsFixes({required bool apple, PositionHub? hub}) =>
    (hub ?? PositionHub.instance)
        .recording(
          apple
              ? AppleSettings(
                  accuracy: LocationAccuracy.best,
                  activityType: ActivityType.fitness,
                  distanceFilter: 8,
                  pauseLocationUpdatesAutomatically: false,
                  showBackgroundLocationIndicator: true,
                  allowBackgroundLocationUpdates: true,
                )
              : AndroidSettings(
                  accuracy: LocationAccuracy.best,
                  distanceFilter: 8,
                  intervalDuration: const Duration(seconds: 5),
                ),
        )
        .map(
          (position) => GpsFix(
            latitude: position.latitude,
            longitude: position.longitude,
            accuracy: position.accuracy,
            timestamp: position.timestamp,
          ),
        );

@pragma('vm:entry-point')
void androidRouteServiceEntrypoint(ServiceInstance service) {
  DartPluginRegistrant.ensureInitialized();
  final store = PendingRouteStore.instance;
  String? tokenOverride;
  Future<String?> readToken() async =>
      await readStoredAccessToken() ?? tokenOverride;
  final recorder = RouteRecorder(
    positions: () => gpsFixes(apple: false),
    gpsErrorMessage: gpsLossMessage,
    store: store,
    uploader: RouteUploader(
      api: MobileApi(),
      store: store,
      readToken: readToken,
    ),
  );
  final instance = service;
  RouteServiceWorker(
    on: service.on,
    invoke: service.invoke,
    store: store,
    recorder: recorder,
    stopSelf: service.stopSelf,
    tokenSink: (token) => tokenOverride = token,
    setNotification: instance is AndroidServiceInstance
        ? (title, content) => instance.setForegroundNotificationInfo(
            title: title,
            content: content,
          )
        : null,
  ).attach();
}

/// Ponto único da tela para o trajeto. No Android o gravador roda no serviço
/// em primeiro plano; no iPhone, no isolado principal. O motor é o mesmo.
class RouteTrackingService {
  RouteTrackingService({
    MobileApi? api,
    RouteStore? store,
    this.background,
    LocationAccess? access,
    CurrentPosition? currentPosition,
    Future<String?> Function()? readToken,
    this.positions,
    DateTime Function()? now,
    bool? isAndroid,
    this.startConfirmTimeout = const Duration(seconds: 12),
    this.startPollEvery = const Duration(seconds: 1),
  }) : _api = api ?? MobileApi(),
       _store = store ?? PendingRouteStore.instance,
       _access = access ?? LocationAccess(),
       _readTokenOverride = readToken,
       _now = now ?? DateTime.now,
       _isAndroid = isAndroid ?? Platform.isAndroid {
    _currentPosition = currentPosition ?? CurrentPosition(access: _access);
    if (_isAndroid) _listenToService();
  }

  final MobileApi _api;
  final RouteStore _store;
  final FlutterBackgroundService? background;
  final LocationAccess _access;
  final Future<String?> Function()? _readTokenOverride;
  final Stream<GpsFix> Function()? positions;
  final DateTime Function() _now;
  final bool _isAndroid;
  final Duration startConfirmTimeout;
  final Duration startPollEvery;
  late final CurrentPosition _currentPosition;

  final StreamController<RouteTrackingEvent> _events =
      StreamController<RouteTrackingEvent>.broadcast();
  final StreamController<RouteSnapshot> _serviceSnapshots =
      StreamController<RouteSnapshot>.broadcast(sync: true);
  final List<StreamSubscription<Object?>> _serviceSubscriptions = [];

  RouteRecorder? _recorder;
  StreamSubscription<RouteSnapshot>? _recorderSubscription;
  String? _memoryToken;
  RouteSnapshot _snapshot = const RouteSnapshot();
  bool _starting = false;

  FlutterBackgroundService get _service =>
      background ?? FlutterBackgroundService();

  Stream<RouteTrackingEvent> get events => _events.stream;
  RouteSnapshot get snapshot => _snapshot;
  LocationAccess get access => _access;

  Future<void> dispose() async {
    for (final subscription in _serviceSubscriptions) {
      await subscription.cancel();
    }
    await _recorderSubscription?.cancel();
    await _recorder?.dispose();
    await _serviceSnapshots.close();
    await _events.close();
  }

  // --- localização ---

  /// Posição atual (rápida e boa). Falha com [LocationFailure], que traz o
  /// problema que a tela pode resolver.
  Future<Position> getCurrentPosition() => _currentPosition.get();

  /// Pede o que falta para gravar. Devolve o problema (ou `none`).
  Future<LocationIssue> ensureAccess({bool precise = true}) =>
      _access.ensure(precise: precise);

  /// Compatível com a tela antiga: texto do problema, ou `null` se está tudo certo.
  Future<String?> requestPermissions() async {
    final issue = await ensureAccess();
    return issue == LocationIssue.none ? null : issue.message;
  }

  // --- gravação ---

  Future<void> start({
    required String token,
    required int userId,
    required int congregationId,
    int? territoryId,
    int? streetCardId,
    bool automaticMatching = false,
    bool testMode = false,
  }) async {
    if (automaticMatching && (territoryId != null || streetCardId != null)) {
      throw ArgumentError(
        'Percursos automáticos não devem receber cartão prévio.',
      );
    }
    if (!automaticMatching && territoryId == null && streetCardId == null) {
      throw ArgumentError(
        'Informe um cartão ou habilite a associação automática.',
      );
    }
    if (_starting) throw StateError('O trajeto já está sendo preparado.');
    _starting = true;
    try {
      final session = RouteSession(
        userId: userId,
        congregationId: congregationId,
        territoryId: territoryId,
        streetCardId: streetCardId,
        automaticMatching: automaticMatching,
        testMode: testMode,
        startedAt: _now(),
      );
      _memoryToken = token;
      if (_isAndroid) {
        await _startAndroid(session, token, resume: false);
      } else {
        await _startApple(session, resume: false);
      }
    } finally {
      _starting = false;
    }
  }

  Future<void> stop({bool flushPending = true, String? message}) async {
    if (_isAndroid) {
      if (await _isServiceRunning()) {
        _service.invoke('stop_tracking', {
          'flush_pending': flushPending,
          ...?(message == null ? null : {'message': message}),
        });
      } else if (_snapshot.isRunning) {
        _apply(
          RouteSnapshot(
            message: message ?? 'Trajeto encerrado.',
            session: _snapshot.session,
          ),
        );
      }
      return;
    }
    final recorder = _recorder;
    if (recorder != null && recorder.isRunning) {
      await recorder.stop(flush: flushPending, message: message);
    }
    _memoryToken = null;
  }

  Future<void> pause() async {
    if (_isAndroid) {
      _service.invoke('pause_tracking');
    } else {
      await _recorder?.pause();
    }
  }

  Future<void> resume() async {
    if (_isAndroid) {
      _service.invoke('resume_tracking');
    } else {
      await _recorder?.resume();
    }
  }

  /// Trilha da sessão para desenhar no mapa.
  Future<List<LatLng>> track() async => [
    for (final point in await _store.loadTrail()) LatLng(point[0], point[1]),
  ];

  Future<int> pendingCount(int userId) => _store.count(userId: userId);

  /// Pede o retrato atual (o serviço do Android responde por mensagem).
  Future<void> requestCurrentStatus() async {
    if (_isAndroid && await _isServiceRunning()) {
      _service.invoke('route_status_request');
    }
  }

  /// Procura um trajeto que ficou pela metade (app fechado, serviço morto).
  /// Se achar, avisa por evento `interrupted: true` e devolve o retrato.
  Future<RouteSnapshot?> restore({required int userId}) async {
    if (_snapshot.isRunning || (_recorder?.isRunning ?? false)) return null;
    if (_isAndroid && await _isServiceRunning()) {
      _service.invoke('route_status_request');
      return null;
    }
    final saved = await _store.loadSession();
    final session = RouteSession.fromJson(saved);
    if (saved == null || session == null) return null;
    if (session.userId != userId) {
      // Sessão de outra conta: some, mas os pontos ficam na fila dela.
      await _store.clearSession();
      await _store.clearTrail();
      return null;
    }
    final interrupted = RouteSnapshot(
      session: session,
      meters: (saved['meters'] as num?)?.toDouble() ?? 0,
      activeSeconds: ((saved['active_ms'] as num?)?.toInt() ?? 0) ~/ 1000,
      points: (saved['points'] as num?)?.toInt() ?? 0,
      pending: await _store.count(userId: userId),
      message: 'O trajeto foi interrompido. Quer continuar de onde parou?',
    );
    _snapshot = interrupted;
    _emit(interrupted: true);
    return interrupted;
  }

  Future<void> continueInterrupted({required String token}) async {
    final saved = await _store.loadSession();
    final session = RouteSession.fromJson(saved);
    if (session == null) throw StateError('Não há trajeto para continuar.');
    _memoryToken = token;
    if (_isAndroid) {
      await _startAndroid(session, token, resume: true);
    } else {
      await _startApple(session, resume: true);
    }
  }

  /// Encerra o trajeto interrompido: tenta enviar os pontos e limpa a sessão.
  Future<void> finishInterrupted({String? token}) async {
    final session = RouteSession.fromJson(await _store.loadSession());
    if (session != null) {
      await flushPending(userId: session.userId, token: token);
    }
    await _store.clearSession();
    await _store.clearTrail();
    _snapshot = const RouteSnapshot(message: 'Trajeto encerrado.');
    _emit(interrupted: false);
  }

  /// Envia a fila inteira do usuário (todos os cartões e trajetos antigos),
  /// com tempo máximo. O que não for enviado continua guardado.
  Future<UploadReport> flushPending({
    required int userId,
    String? token,
    Duration limit = const Duration(seconds: 10),
  }) async {
    final uploader = RouteUploader(
      api: _api,
      store: _store,
      readToken: () async => token ?? await _readToken(),
    );
    try {
      return await uploader.run(userId: userId).timeout(limit);
    } on TimeoutException {
      return UploadReport()
        ..failures.add(
          const UploadFailure(
            UploadFailureKind.network,
            'Sem conexão. Os pontos continuam guardados no aparelho.',
          ),
        );
    }
  }

  /// Chamado quando o app volta para a tela ou a conexão pode ter voltado.
  Future<void> nudge() async {
    if (_isAndroid) {
      if (await _isServiceRunning()) _service.invoke('flush_now');
    } else {
      await _recorder?.nudge();
    }
  }

  // --- internos: Android ---

  Future<bool> _isServiceRunning() async {
    try {
      return await _service.isRunning().timeout(const Duration(seconds: 3));
    } on Object {
      return false;
    }
  }

  void _listenToService() {
    try {
      _serviceSubscriptions.add(
        _service.on('route_snapshot').listen((data) {
          if (data == null) return;
          final next = RouteSnapshot.fromJson(data);
          _serviceSnapshots.add(next);
          _apply(next);
        }),
      );
    } on Object {
      // Plugin indisponível (ex.: testes sem serviço).
    }
  }

  Future<void> _startAndroid(
    RouteSession session,
    String token, {
    required bool resume,
  }) async {
    // Um serviço antigo ainda vivo apagaria a sessão nova ao encerrar.
    if (await _isServiceRunning()) {
      _service.invoke('stop_tracking', {'flush_pending': false});
      final deadline = _now().add(const Duration(seconds: 4));
      while (await _isServiceRunning() && _now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }

    // A sessão vai para o banco ANTES de o serviço subir: ele a lê ao nascer.
    final saved = resume ? await _store.loadSession() : null;
    final stored = resume && saved != null
        ? {...saved, 'started_at': saved['started_at']}
        : {
            ...session.toJson(),
            'state': 'active',
            'meters': 0.0,
            'points': 0,
            'active_ms': 0,
          };
    if (!resume) await _store.clearTrail();
    await _store.saveSession(stored);
    final startedAt = (stored['started_at'] as num?)?.toInt();

    final confirmed = Completer<void>();
    final subscription = _serviceSnapshots.stream.listen((snapshot) {
      if (snapshot.isRunning &&
          snapshot.session?.startedAt.millisecondsSinceEpoch == startedAt &&
          !confirmed.isCompleted) {
        confirmed.complete();
      }
    });

    Future<void> undo() async {
      await _store.clearSession();
      if (!resume) await _store.clearTrail();
      try {
        _service.invoke('stop_tracking', {'flush_pending': false});
      } on Object {
        // Serviço já fora do ar.
      }
    }

    try {
      bool started;
      try {
        started = await _service.startService().timeout(
          const Duration(seconds: 10),
        );
      } on Object {
        started = false;
      }
      if (!started) {
        await undo();
        throw StateError(
          'O Android não deixou o registro começar. Confira a permissão de localização e tente de novo.',
        );
      }

      // A mensagem pode se perder se o serviço ainda não escuta: repete até
      // ele confirmar (ou até o prazo).
      final deadline = _now().add(startConfirmTimeout);
      while (!confirmed.isCompleted && _now().isBefore(deadline)) {
        _service.invoke('start_tracking', {'token': token});
        _service.invoke('route_status_request');
        await Future.any([
          confirmed.future,
          Future<void>.delayed(startPollEvery),
        ]);
      }
      if (!confirmed.isCompleted) {
        await undo();
        throw StateError(
          'O registro do trajeto não começou. Feche e abra o aplicativo e tente de novo.',
        );
      }
    } finally {
      await subscription.cancel();
    }
  }

  // --- internos: iPhone ---

  Future<void> _startApple(RouteSession session, {required bool resume}) async {
    var recorder = _recorder;
    if (recorder == null) {
      recorder = RouteRecorder(
        positions: positions ?? () => gpsFixes(apple: true),
        gpsErrorMessage: gpsLossMessage,
        store: _store,
        uploader: RouteUploader(
          api: _api,
          store: _store,
          readToken: _readToken,
        ),
        now: _now,
      );
      _recorder = recorder;
      _recorderSubscription = recorder.snapshots.listen(_apply);
    }
    if (recorder.isRunning) {
      throw StateError('Já existe um trajeto em registro.');
    }
    if (!resume) await _store.clearTrail();
    await recorder.start(session, resumeSaved: resume);
    _snapshot = recorder.snapshot;
  }

  Future<String?> _readToken() async {
    final override = _readTokenOverride;
    if (override != null) return await override() ?? _memoryToken;
    return await readStoredAccessToken() ?? _memoryToken;
  }

  // --- eventos ---

  void _apply(RouteSnapshot next) {
    _snapshot = next;
    _emit();
  }

  void _emit({bool? interrupted}) {
    if (_events.isClosed) return;
    final snapshot = _snapshot;
    final session = snapshot.session;
    _events.add(
      RouteTrackingEvent(
        active: interrupted == true ? false : snapshot.isRunning,
        latitude: snapshot.latitude,
        longitude: snapshot.longitude,
        accuracy: snapshot.accuracy,
        pendingCount: snapshot.pending,
        message: snapshot.message,
        territoryId: session?.territoryId,
        streetCardId: session?.streetCardId,
        isTest: session?.testMode,
        snapshot: snapshot,
        interrupted: interrupted,
      ),
    );
  }
}
