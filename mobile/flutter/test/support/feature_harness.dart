import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cartas/data/mobile_api.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:cartas/features/photo_qr/photo_qr_channel.dart';

import 'memory_route_store.dart';

/// Pedido que chegou ao servidor falso.
class SeenRequest {
  SeenRequest(this.method, this.path, this.query, this.body);
  final String method;
  final String path;
  final Map<String, dynamic> query;
  final Object? body;
}

typedef FakeHandler = FutureOr<(int, Object?)> Function(SeenRequest request);

/// Servidor falso: o teste decide a resposta de cada rota.
class FakeServer implements HttpClientAdapter {
  FakeServer(this.handler);

  FakeHandler handler;
  final List<SeenRequest> seen = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final request = SeenRequest(
      options.method,
      options.path,
      Map<String, dynamic>.from(options.queryParameters),
      options.data,
    );
    seen.add(request);
    final (status, body) = await handler(request);
    return ResponseBody.fromString(
      jsonEncode(body ?? <String, Object?>{}),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}

  MobileApi get api => MobileApi(
    dio: Dio(BaseOptions(baseUrl: 'https://example.test/api'))
      ..httpClientAdapter = this,
  );
}

/// Controlador falso: logado, com mapa pronto, e `withAccount` no servidor falso.
class FeatureController extends MobileAppController {
  FeatureController(this.server);

  final FakeServer server;

  @override
  Future<MobileAppState> build() async => const MobileAppState(
    isAuthenticated: true,
    isMapsConfigured: true,
    selectedCongregationId: 1,
  );

  final refreshed = <String>[];

  @override
  Future<void> refreshStreetCards({
    bool force = false,
    bool includeGeometry = false,
  }) async => refreshed.add('street-cards');

  @override
  Future<T> withAccount<T>(
    Future<T> Function(MobileApi api, String token, int congregationId) action,
  ) => action(server.api, 'token', 1);
}

Widget featureApp(
  FakeServer server,
  Widget screen, {
  MemoryRouteStore? store,
  List<Override> overrides = const [],
}) => ProviderScope(
  key: UniqueKey(),
  overrides: [
    mobileAppControllerProvider.overrideWith(() => FeatureController(server)),
    routeStoreProvider.overrideWithValue(store ?? MemoryRouteStore()),
    ...overrides,
  ],
  child: MaterialApp(
    home: Consumer(
      builder: (context, ref, child) => ref
          .watch(mobileAppControllerProvider)
          .when(
            data: (_) => screen,
            error: (error, stackTrace) => Text('$error'),
            loading: () => const SizedBox.shrink(),
          ),
    ),
  ),
);

/// Foto e QR de mentira: o teste decide o que o canal nativo devolve.
class FakePhotoQr implements PhotoQr {
  FakePhotoQr({this.photo, this.qr, this.error, this.ready});

  PickedPhoto? photo;
  String? qr;
  PhotoQrException? error;
  int settingsOpened = 0;
  final calls = <String>[];

  @override
  Future<PickedPhoto?> pickPhoto() async {
    calls.add('pick');
    if (error != null) throw error!;
    return photo;
  }

  @override
  Future<PickedPhoto?> takePhoto() async {
    calls.add('take');
    if (error != null) throw error!;
    return photo;
  }

  /// Quando o leitor fica pronto; null = já está.
  Future<bool>? ready;

  @override
  Future<bool> prepareScanner() => ready ?? Future.value(true);

  @override
  Future<void> openCamera() async {
    calls.add('camera');
    if (error != null) throw error!;
  }

  @override
  Future<String?> scanQr() async {
    calls.add('scan');
    if (error != null) throw error!;
    return qr;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

/// Como [featureApp], mas sem `MaterialApp` (para a bancada de capturas, que já tem o seu).
Widget featureScope(
  FakeServer server,
  Widget screen, {
  MemoryRouteStore? store,
  List<Override> overrides = const [],
}) => ProviderScope(
  key: UniqueKey(),
  overrides: [
    mobileAppControllerProvider.overrideWith(() => FeatureController(server)),
    routeStoreProvider.overrideWithValue(store ?? MemoryRouteStore()),
    ...overrides,
  ],
  child: Consumer(
    builder: (context, ref, child) => ref
        .watch(mobileAppControllerProvider)
        .when(
          data: (_) => screen,
          error: (error, stackTrace) => Text('$error'),
          loading: () => const SizedBox.shrink(),
        ),
  ),
);
