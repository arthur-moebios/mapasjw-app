import 'dart:async';
import 'dart:io';

import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

/// O que impede o app de usar a localização agora.
enum LocationIssue { none, serviceOff, denied, deniedForever, approximate }

extension LocationIssueText on LocationIssue {
  /// Frase curta para a pessoa, dizendo o que houve e o que fazer.
  String get message => switch (this) {
    LocationIssue.none => '',
    LocationIssue.serviceOff =>
      'A localização do aparelho está desligada. Ligue-a para continuar.',
    LocationIssue.denied =>
      'Permita o acesso à localização durante o uso do app.',
    LocationIssue.deniedForever => 'A localização está bloqueada para o Mapas JW. Libere nos ajustes do aparelho.',
    LocationIssue.approximate => 'O app está com a localização aproximada. Ative a localização precisa para registrar o trajeto.',
  };
}

/// Chave de `NSLocationTemporaryUsageDescriptionDictionary` no Info.plist.
const String preciseLocationPurposeKey = 'TrajetoPreciso';

/// Permissão e estado da localização. Só o geolocator cuida da localização;
/// o permission_handler fica para a notificação do Android (sem bloquear).
/// Toda chamada nativa tem tempo máximo: nenhum Future fica pendurado.
class LocationAccess {
  LocationAccess({
    this.geolocator,
    Future<void> Function()? requestNotification,
    bool? isIOS,
    bool? isAndroid,
    this.checkTimeout = const Duration(seconds: 6),
    this.requestTimeout = const Duration(seconds: 45),
  }) : _requestNotification =
           requestNotification ?? _defaultRequestNotification,
       _isIOS = isIOS ?? Platform.isIOS,
       _isAndroid = isAndroid ?? Platform.isAndroid;

  final GeolocatorPlatform? geolocator;
  final Future<void> Function() _requestNotification;
  final bool _isIOS;
  final bool _isAndroid;
  final Duration checkTimeout;
  final Duration requestTimeout;
  bool _notificationAsked = false;

  GeolocatorPlatform get _platform => geolocator ?? GeolocatorPlatform.instance;

  static Future<void> _defaultRequestNotification() async {
    final status = await Permission.notification.status;
    if (status.isDenied) await Permission.notification.request();
  }

  /// Estado atual, sem abrir nenhum diálogo.
  Future<LocationIssue> check() async {
    final enabled = await _guard<bool>(
      _platform.isLocationServiceEnabled(),
      checkTimeout,
      fallback: true,
    );
    if (enabled == false) return LocationIssue.serviceOff;

    final permission = await _guard<LocationPermission>(
      _platform.checkPermission(),
      checkTimeout,
      fallback: LocationPermission.denied,
    );
    final byPermission = _issueFor(permission);
    if (byPermission != LocationIssue.none) return byPermission;

    final accuracy = await _guard<LocationAccuracyStatus>(
      _platform.getLocationAccuracy(),
      checkTimeout,
      fallback: LocationAccuracyStatus.unknown,
    );
    return accuracy == LocationAccuracyStatus.reduced
        ? LocationIssue.approximate
        : LocationIssue.none;
  }

  /// Pede o que falta (só se ainda não foi decidido). Com [precise], tenta
  /// subir a precisão no iPhone. "Durante o uso" basta: nunca exige "Sempre".
  Future<LocationIssue> ensure({bool precise = false}) async {
    var issue = await check();

    if (issue == LocationIssue.denied) {
      final permission = await _guard<LocationPermission>(
        _platform.requestPermission(),
        requestTimeout,
        fallback: LocationPermission.denied,
      );
      issue = _issueFor(permission);
      if (issue == LocationIssue.none) issue = await check();
    }

    if (issue == LocationIssue.approximate && precise && _isIOS) {
      await _guard<LocationAccuracyStatus>(
        _platform.requestTemporaryFullAccuracy(
          purposeKey: preciseLocationPurposeKey,
        ),
        requestTimeout,
        fallback: LocationAccuracyStatus.unknown,
      );
      issue = await check();
    }

    if (issue == LocationIssue.approximate && !precise) {
      issue = LocationIssue.none;
    }

    if (issue == LocationIssue.none && _isAndroid && !_notificationAsked) {
      _notificationAsked = true;
      unawaited(
        _requestNotification().timeout(requestTimeout).catchError((_) {}),
      );
    }
    return issue;
  }

  /// Leva a pessoa até onde o problema se resolve. Devolve se abriu.
  Future<bool> openSettings(LocationIssue issue) async {
    final future = switch (issue) {
      LocationIssue.serviceOff => _platform.openLocationSettings(),
      _ => _platform.openAppSettings(),
    };
    return _guard<bool>(future, checkTimeout, fallback: false);
  }

  static LocationIssue _issueFor(LocationPermission permission) =>
      switch (permission) {
        LocationPermission.denied ||
        LocationPermission.unableToDetermine => LocationIssue.denied,
        LocationPermission.deniedForever => LocationIssue.deniedForever,
        _ => LocationIssue.none,
      };

  /// Espera [future] por no máximo [limit]; erro ou tempo esgotado viram
  /// [fallback].
  Future<T> _guard<T>(
    Future<T> future,
    Duration limit, {
    required T fallback,
  }) async {
    try {
      return await future.timeout(limit);
    } on Object {
      return fallback;
    }
  }
}
