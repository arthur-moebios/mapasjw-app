import 'dart:async';

import 'package:geolocator/geolocator.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Plataforma de localização falsa. Cada resposta pode ser trocada pelo teste;
/// um `Completer` que nunca completa simula o Future pendurado.
class FakeGeolocator extends GeolocatorPlatform
    with MockPlatformInterfaceMixin {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission? permissionAfterRequest;
  LocationAccuracyStatus accuracy = LocationAccuracyStatus.precise;
  LocationAccuracyStatus? accuracyAfterTemporary;
  Position? lastKnown;
  Completer<LocationPermission>? hangRequest;
  Completer<LocationPermission>? hangCheck;
  StreamController<Position>? positions;

  int requests = 0;
  int temporaryRequests = 0;
  String? temporaryKey;
  final List<String> opened = [];

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() =>
      hangCheck?.future ?? Future.value(permission);

  @override
  Future<LocationPermission> requestPermission() {
    requests++;
    final hang = hangRequest;
    if (hang != null) return hang.future;
    permission = permissionAfterRequest ?? permission;
    return Future.value(permission);
  }

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async => accuracy;

  @override
  Future<LocationAccuracyStatus> requestTemporaryFullAccuracy({
    required String purposeKey,
  }) async {
    temporaryRequests++;
    temporaryKey = purposeKey;
    accuracy = accuracyAfterTemporary ?? accuracy;
    return accuracy;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => lastKnown;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      (positions ??= StreamController<Position>.broadcast()).stream;

  @override
  Future<bool> openAppSettings() async {
    opened.add('app');
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    opened.add('location');
    return true;
  }
}

Position fakePosition({
  double lat = -22.0,
  double lng = -43.0,
  double accuracy = 10,
  DateTime? at,
}) => Position(
  longitude: lng,
  latitude: lat,
  timestamp: at ?? DateTime.now(),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);
