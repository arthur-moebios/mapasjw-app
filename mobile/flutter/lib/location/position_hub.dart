import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Ponto único de leitura do GPS.
///
/// O plugin mantém UMA leitura por vez: quem pede a segunda recebe a primeira,
/// com a configuração dela. Sem isto, abrir um mapa e depois gravar faria o
/// gravador herdar a leitura do mapa, que para quando a tela bloqueia.
///
/// Aqui o gravador manda: enquanto ele ouve, a leitura do aparelho usa a
/// configuração dele (segundo plano) e os mapas recebem as mesmas posições.
/// Quando ele sai, a leitura volta à dos mapas, ou desliga.
class PositionHub {
  PositionHub({GeolocatorPlatform Function()? platform})
    : _platform = platform ?? (() => GeolocatorPlatform.instance);

  /// Um por isolado: o serviço do Android tem o seu.
  static final PositionHub instance = PositionHub();

  /// No Android o padrão do plugin é uma leitura a cada 5 s: o ponto azul
  /// andaria aos saltos.
  static final LocationSettings foregroundSettings =
      defaultTargetPlatform == TargetPlatform.android
      ? AndroidSettings(
          accuracy: LocationAccuracy.best,
          intervalDuration: const Duration(seconds: 2),
        )
      : const LocationSettings(accuracy: LocationAccuracy.best);

  final GeolocatorPlatform Function() _platform;
  final Set<StreamController<Position>> _maps = {};
  StreamController<Position>? _recorder;
  LocationSettings? _recorderSettings;
  StreamSubscription<Position>? _native;
  LocationSettings? _active;
  Position? _latest;
  DateTime? _latestAt;
  Future<void> _queue = Future<void>.value();

  /// A posição que vale agora, se houver leitura em curso. Numa leitura com
  /// filtro de distância o silêncio quer dizer "não saiu do lugar": a última
  /// continua valendo; nas outras ela vence em [maxAge].
  Position? current({Duration maxAge = const Duration(seconds: 10)}) {
    final latest = _latest;
    final at = _latestAt;
    if (_native == null || latest == null || at == null) return null;
    if ((_active?.distanceFilter ?? 0) > 0) return latest;
    return DateTime.now().difference(at) <= maxAge ? latest : null;
  }

  /// Leitura para mapas e "onde estou" (só com o app à vista).
  Stream<Position> foreground() {
    late final StreamController<Position> controller;
    controller = StreamController<Position>(
      onListen: () {
        _maps.add(controller);
        unawaited(_sync());
      },
      onCancel: () {
        _maps.remove(controller);
        unawaited(_sync());
      },
    );
    return controller.stream;
  }

  /// Leitura do gravador de trajeto, com a configuração de segundo plano.
  Stream<Position> recording(LocationSettings settings) {
    late final StreamController<Position> controller;
    controller = StreamController<Position>(
      onListen: () {
        _recorder = controller;
        _recorderSettings = settings;
        unawaited(_sync());
      },
      onCancel: () {
        if (!identical(_recorder, controller)) return;
        _recorder = null;
        _recorderSettings = null;
        unawaited(_sync());
      },
    );
    return controller.stream;
  }

  LocationSettings? get _wanted => _recorder != null
      ? _recorderSettings
      : _maps.isNotEmpty
      ? foregroundSettings
      : null;

  /// Deixa a leitura do aparelho igual ao que está sendo pedido agora. Em
  /// fila: a leitura antiga é encerrada antes de a nova começar.
  Future<void> _sync() => _queue = _queue.then((_) async {
    if (_native != null && identical(_wanted, _active)) return;
    final old = _native;
    _native = null;
    _active = null;
    _latest = null;
    if (old != null) await old.cancel();
    final settings = _wanted;
    if (settings == null) return;
    _active = settings;
    try {
      _native = _platform()
          .getPositionStream(locationSettings: settings)
          .listen(_onPosition, onError: _onError, onDone: _onDone);
    } on Object catch (error, stack) {
      _onError(error, stack);
    }
  });

  Iterable<StreamController<Position>> get _listeners => [?_recorder, ..._maps];

  void _onPosition(Position position) {
    _latest = position;
    _latestAt = DateTime.now();
    for (final listener in _listeners) {
      listener.add(position);
    }
  }

  /// GPS desligado ou permissão retirada: todos ficam sabendo e decidem.
  void _onError(Object error, StackTrace stack) {
    final ended = _native;
    _native = null;
    _active = null;
    if (ended != null) unawaited(ended.cancel());
    for (final listener in _listeners.toList()) {
      listener.addError(error, stack);
    }
  }

  void _onDone() {
    _native = null;
    _active = null;
  }
}
