import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'current_position.dart';
import 'distance.dart';
import 'location_access.dart';
import 'position_hub.dart';

final locationAccessProvider = Provider<LocationAccess>(
  (ref) => LocationAccess(),
);

final currentPositionProvider = Provider<CurrentPosition>(
  (ref) => CurrentPosition(access: ref.watch(locationAccessProvider)),
);

/// Posição da pessoa para os mapas (ponto azul, círculo de precisão, seguir).
class MyLocationState {
  const MyLocationState({
    this.position,
    this.accuracy,
    this.following = false,
    this.issue = LocationIssue.none,
    this.loading = false,
    this.weakSignal = false,
    this.permitted = false,
  });

  final LatLng? position;
  final double? accuracy;

  /// A câmera acompanha a pessoa.
  final bool following;
  final LocationIssue issue;
  final bool loading;
  final bool weakSignal;

  /// A permissão de localização já foi concedida (o ponto azul pode aparecer).
  final bool permitted;

  MyLocationState copyWith({
    LatLng? position,
    double? accuracy,
    bool? following,
    LocationIssue? issue,
    bool? loading,
    bool? weakSignal,
    bool? permitted,
  }) => MyLocationState(
    position: position ?? this.position,
    accuracy: accuracy ?? this.accuracy,
    following: following ?? this.following,
    issue: issue ?? this.issue,
    loading: loading ?? this.loading,
    weakSignal: weakSignal ?? this.weakSignal,
    permitted: permitted ?? this.permitted,
  );
}

/// Leitura do GPS (trocável nos testes).
final positionHubProvider = Provider<PositionHub>((_) => PositionHub.instance);

final myLocationProvider = NotifierProvider<MyLocation, MyLocationState>(
  MyLocation.new,
);

/// Cada mapa aberto chama [start] e, ao fechar, [stop]; o GPS só fica ligado
/// enquanto há mapa aberto e o app está em primeiro plano.
class MyLocation extends Notifier<MyLocationState> with WidgetsBindingObserver {
  int _mapsOpen = 0;
  bool _foreground = true;
  bool _observing = false;
  StreamSubscription<Position>? _subscription;

  @override
  MyLocationState build() {
    ref.onDispose(() {
      _subscription?.cancel();
      if (_observing) WidgetsBinding.instance.removeObserver(this);
    });
    return const MyLocationState();
  }

  bool get isRunning => _subscription != null;

  Future<void> start() async {
    _mapsOpen++;
    if (!_observing) {
      _observing = true;
      WidgetsBinding.instance.addObserver(this);
    }
    if (_mapsOpen == 1) await _listen();
  }

  void stop() {
    if (_mapsOpen > 0) _mapsOpen--;
    if (_mapsOpen == 0) {
      _cancel();
      state = state.copyWith(following: false);
    }
  }

  /// Botão "onde estou": pede o que faltar, centraliza e passa a seguir.
  Future<LocationIssue> locate() async {
    state = state.copyWith(
      loading: true,
      issue: LocationIssue.none,
      weakSignal: false,
    );
    try {
      final position = await ref.read(currentPositionProvider).get();
      state = state.copyWith(
        position: LatLng(position.latitude, position.longitude),
        accuracy: position.accuracy,
        following: true,
        loading: false,
        permitted: true,
        issue: LocationIssue.none,
      );
      if (_mapsOpen > 0 && _subscription == null && _foreground) {
        unawaited(_listen());
      }
      return LocationIssue.none;
    } on LocationFailure catch (failure) {
      state = state.copyWith(
        loading: false,
        issue: failure.issue,
        weakSignal: failure.weakSignal,
      );
      return failure.issue;
    } on Object {
      state = state.copyWith(loading: false, weakSignal: true);
      return LocationIssue.none;
    }
  }

  /// O gesto de arrastar o mapa solta a câmera; o botão volta a seguir.
  void setFollowing(bool value) {
    if (state.following != value) state = state.copyWith(following: value);
  }

  Future<void> openSettings() =>
      ref.read(locationAccessProvider).openSettings(state.issue);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _cancel();
    } else if (_mapsOpen > 0 && _subscription == null) {
      unawaited(_listen());
    }
  }

  Future<void> _listen() async {
    if (_subscription != null || !_foreground) return;
    final issue = await ref.read(locationAccessProvider).check();
    if (_mapsOpen == 0 || _subscription != null) return;
    if (issue != LocationIssue.none && issue != LocationIssue.approximate) {
      // Sem permissão ainda: o ponto azul só aparece depois do botão.
      state = state.copyWith(issue: issue, permitted: false);
      return;
    }
    state = state.copyWith(issue: LocationIssue.none, permitted: true);
    _subscription = ref
        .read(positionHubProvider)
        .foreground()
        .listen(
          _onPosition,
          onError: (Object _) {
            _cancel();
          },
        );
  }

  /// O GPS manda uma leitura por segundo: a tela só redesenha quando muda algo
  /// que se vê (andou 3 m ou a precisão melhorou).
  void _onPosition(Position position) {
    if (position.accuracy < 0) return;
    final next = LatLng(position.latitude, position.longitude);
    final before = state.position;
    final accuracy = state.accuracy;
    if (before != null &&
        accuracy != null &&
        distanceBetween(before, next) < 3 &&
        position.accuracy > accuracy * .8) {
      return;
    }
    state = state.copyWith(
      position: next,
      accuracy: position.accuracy,
      weakSignal: false,
    );
  }

  void _cancel() {
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
  }
}
