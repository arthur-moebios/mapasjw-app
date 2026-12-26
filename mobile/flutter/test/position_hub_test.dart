import 'dart:async';

import 'package:cartas/location/current_position.dart';
import 'package:cartas/location/location_access.dart';
import 'package:cartas/location/position_hub.dart';
import 'package:cartas/services/route_tracking_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'support/fake_geolocator.dart';

/// Reproduz o plugin de verdade (geolocator_apple e geolocator_android): existe
/// uma leitura por vez e quem pede a segunda recebe a primeira, com a
/// configuração dela.
class _OneStreamGeolocator extends FakeGeolocator {
  final List<LocationSettings?> readings = [];
  StreamController<Position>? _open;

  LocationSettings? get current => _open == null ? null : readings.last;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    final running = _open;
    if (running != null) return running.stream;
    readings.add(locationSettings);
    late final StreamController<Position> controller;
    controller = StreamController<Position>.broadcast(
      onCancel: () {
        if (identical(_open, controller)) _open = null;
      },
    );
    _open = controller;
    return controller.stream;
  }

  void emit(Position position) => _open?.add(position);
  void fail(Object error) => _open?.addError(error);
}

bool _background(LocationSettings? settings) =>
    settings is AppleSettings && settings.allowBackgroundLocationUpdates;

void main() {
  late _OneStreamGeolocator gps;
  late PositionHub hub;

  setUp(() {
    gps = _OneStreamGeolocator();
    hub = PositionHub(platform: () => gps);
  });

  test('controle: no plugin, a segunda leitura herda a primeira', () async {
    final map = gps
        .getPositionStream(locationSettings: PositionHub.foregroundSettings)
        .listen((_) {});
    final recorder = gps
        .getPositionStream(
          locationSettings: AppleSettings(allowBackgroundLocationUpdates: true),
        )
        .listen((_) {});
    expect(_background(gps.current), isFalse);
    await map.cancel();
    await recorder.cancel();
  });

  test('gravar com o mapa aberto liga o segundo plano e o mapa continua '
      'recebendo', () async {
    final onMap = <Position>[];
    final onRecorder = <double>[];
    final map = hub.foreground().listen(onMap.add);
    await pumpEventQueue();
    expect(_background(gps.current), isFalse);

    final recorder = gpsFixes(
      apple: true,
      hub: hub,
    ).listen((fix) => onRecorder.add(fix.latitude));
    await pumpEventQueue();
    expect(_background(gps.current), isTrue);

    gps.emit(fakePosition(lat: -10));
    await pumpEventQueue();
    expect(onMap.single.latitude, -10);
    expect(onRecorder, [-10]);

    // Fechar o mapa não mexe na gravação.
    await map.cancel();
    await pumpEventQueue();
    expect(gps.readings, hasLength(2));
    gps.emit(fakePosition(lat: -11));
    await pumpEventQueue();
    expect(onRecorder, [-10, -11]);

    await recorder.cancel();
    await pumpEventQueue();
    expect(gps.current, isNull, reason: 'ninguém ouve: GPS desligado');
  });

  test('pausar a gravação devolve a leitura simples ao mapa', () async {
    final onMap = <Position>[];
    final recorder = gpsFixes(apple: true, hub: hub).listen((_) {});
    final map = hub.foreground().listen(onMap.add);
    await pumpEventQueue();
    expect(gps.readings, hasLength(1));

    await recorder.cancel();
    await pumpEventQueue();
    expect(_background(gps.current), isFalse);
    gps.emit(fakePosition(lat: -12));
    await pumpEventQueue();
    expect(onMap.single.latitude, -12);
    await map.cancel();
  });

  test('GPS desligado avisa o gravador e os mapas', () async {
    final errors = <String>[];
    final map = hub.foreground().listen(
      (_) {},
      onError: (Object _) => errors.add('mapa'),
    );
    final recorder = gpsFixes(
      apple: true,
      hub: hub,
    ).listen((_) {}, onError: (Object _) => errors.add('gravador'));
    await pumpEventQueue();
    gps.fail(const LocationServiceDisabledException());
    await pumpEventQueue();
    expect(errors, unorderedEquals(['mapa', 'gravador']));

    // Ligou de novo: quem voltar a ouvir recebe.
    await recorder.cancel();
    final again = <double>[];
    final resumed = gpsFixes(
      apple: true,
      hub: hub,
    ).listen((fix) => again.add(fix.latitude));
    await pumpEventQueue();
    gps.emit(fakePosition(lat: -13));
    await pumpEventQueue();
    expect(again, [-13]);
    await resumed.cancel();
    await map.cancel();
  });

  test('parado gravando, a última posição continua valendo; no mapa ela '
      'vence', () async {
    final recorder = gpsFixes(apple: true, hub: hub).listen((_) {});
    await pumpEventQueue();
    expect(hub.current(), isNull);
    gps.emit(fakePosition(lat: -15.79));
    await pumpEventQueue();
    // Filtro de 8 m: silêncio é "não saiu do lugar".
    expect(hub.current(maxAge: Duration.zero)?.latitude, -15.79);

    final map = hub.foreground().listen((_) {});
    await recorder.cancel();
    await pumpEventQueue();
    // A leitura mudou para a do mapa: a posição da outra não vale mais.
    expect(hub.current(), isNull);
    gps.emit(fakePosition(lat: -15.80));
    await pumpEventQueue();
    expect(hub.current()?.latitude, -15.80);
    expect(hub.current(maxAge: const Duration(seconds: -1)), isNull);

    await map.cancel();
    await pumpEventQueue();
    expect(hub.current(), isNull);
  });

  test('"Estou aqui" parado gravando responde na hora', () async {
    final recorder = gpsFixes(apple: true, hub: hub).listen((_) {});
    await pumpEventQueue();
    gps.emit(fakePosition(lat: -15.79, accuracy: 8));
    await pumpEventQueue();
    final here = CurrentPosition(
      access: LocationAccess(geolocator: gps, isIOS: false, isAndroid: false),
      geolocator: gps,
      hub: hub,
      maxWait: const Duration(milliseconds: 50),
    );
    expect((await here.get()).latitude, -15.79);
    await recorder.cancel();
  });
}
