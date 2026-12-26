import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'location_access.dart';
import 'position_hub.dart';

/// Falha ao obter a posição, com o problema que a tela pode resolver.
class LocationFailure implements Exception {
  const LocationFailure(this.issue, this.message, {this.weakSignal = false});

  final LocationIssue issue;
  final String message;

  /// Há permissão, mas o GPS não achou posição boa a tempo.
  final bool weakSignal;

  @override
  String toString() => message;
}

/// Posição atual rápida e boa: usa a da leitura em curso ou a última conhecida,
/// se for de agora e precisa; senão espera a melhor leitura em até [maxWait],
/// parando antes se chegar a [goodEnoughMeters]. Sem leitura nova, aceita uma
/// de até [maxFallbackAge].
class CurrentPosition {
  CurrentPosition({
    LocationAccess? access,
    this.geolocator,
    PositionHub? hub,
    DateTime Function()? now,
    this.maxCachedAge = const Duration(seconds: 10),
    this.maxFallbackAge = const Duration(seconds: 60),
    this.maxCachedAccuracy = 50,
    this.maxWait = const Duration(seconds: 12),
    this.goodEnoughMeters = 25,
  }) : _access = access ?? LocationAccess(),
       _hub =
           hub ??
           (geolocator == null
               ? PositionHub.instance
               : PositionHub(platform: () => geolocator)),
       _now = now ?? DateTime.now;

  final LocationAccess _access;
  final PositionHub _hub;
  final GeolocatorPlatform? geolocator;
  final DateTime Function() _now;
  final Duration maxCachedAge;
  final Duration maxFallbackAge;
  final double maxCachedAccuracy;
  final Duration maxWait;
  final double goodEnoughMeters;

  GeolocatorPlatform get _platform => geolocator ?? GeolocatorPlatform.instance;

  bool _precise(Position position) =>
      position.accuracy >= 0 && position.accuracy <= maxCachedAccuracy;

  Future<Position> get() async {
    final issue = await _access.ensure();
    if (issue != LocationIssue.none) {
      throw LocationFailure(issue, issue.message);
    }

    final live = _hub.current(maxAge: maxCachedAge);
    if (live != null && _precise(live)) return live;

    // Quem anda faz uns 80 m por minuto: uma posição "recente" de verdade tem
    // poucos segundos. A mais velha só serve se o GPS não responder.
    Position? fallback;
    try {
      final cached = await _platform.getLastKnownPosition().timeout(
        const Duration(seconds: 3),
      );
      if (cached != null && _precise(cached)) {
        final age = _now().difference(cached.timestamp);
        if (age < maxCachedAge) return cached;
        if (age < maxFallbackAge) fallback = cached;
      }
    } on Object {
      // Sem posição guardada: segue para a leitura nova.
    }

    final completer = Completer<Position>();
    Position? best;
    StreamSubscription<Position>? subscription;
    Timer? timer;

    void finish() {
      if (completer.isCompleted) return;
      final chosen = best ?? fallback;
      if (chosen != null) {
        completer.complete(chosen);
      } else {
        completer.completeError(
          const LocationFailure(
            LocationIssue.none,
            'Sinal de GPS fraco. Vá para um local aberto e tente de novo.',
            weakSignal: true,
          ),
        );
      }
    }

    try {
      subscription = _hub.foreground().listen(
        (position) {
          if (position.accuracy < 0) return;
          final current = best;
          if (current == null || position.accuracy < current.accuracy) {
            best = position;
          }
          if (position.accuracy <= goodEnoughMeters) finish();
        },
        onError: (Object error) {
          if (completer.isCompleted) return;
          if (best != null) {
            finish();
          } else if (error is PermissionDeniedException) {
            completer.completeError(
              LocationFailure(
                LocationIssue.denied,
                LocationIssue.denied.message,
              ),
            );
          } else if (error is LocationServiceDisabledException) {
            completer.completeError(
              LocationFailure(
                LocationIssue.serviceOff,
                LocationIssue.serviceOff.message,
              ),
            );
          } else {
            finish();
          }
        },
        onDone: finish,
      );
      timer = Timer(maxWait, finish);
      return await completer.future;
    } finally {
      timer?.cancel();
      await subscription?.cancel();
    }
  }
}
