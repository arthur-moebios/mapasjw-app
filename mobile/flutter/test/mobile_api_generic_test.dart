import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cartas/data/mobile_api.dart';
import 'package:cartas/location/route_uploader.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Recorder implements HttpClientAdapter {
  final List<RequestOptions> seen = [];
  int status = 200;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    return ResponseBody.fromString(
      jsonEncode(
        status == 422
            ? {
                'message': 'Dados inválidos.',
                'errors': {
                  'phone': ['Telefone inválido.', 'outro'],
                },
              }
            : {'ok': true},
      ),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'getJson, sendJson and uploadFile send auth headers and parse maps',
    () async {
      final adapter = _Recorder();
      final api = MobileApi(
        dio: Dio(BaseOptions(baseUrl: 'https://example.test/api'))
          ..httpClientAdapter = adapter,
      );

      final got = await api.getJson(
        '/mobile/profile',
        token: 'abc',
        congregationId: 3,
        query: {'group': 4},
      );
      expect(got['ok'], isTrue);
      expect(adapter.seen.last.queryParameters, {'group': 4});
      expect(adapter.seen.last.headers['Authorization'], 'Bearer abc');
      expect(adapter.seen.last.headers['X-Congregation-ID'], '3');

      await api.sendJson('delete', '/mobile/profile/photo', token: 'abc');
      expect(adapter.seen.last.method, 'DELETE');
      await api.sendJson(
        'POST',
        '/mobile/profile',
        token: 'abc',
        body: {'name': 'Ana Lima'},
      );
      expect(adapter.seen.last.data, {'name': 'Ana Lima'});

      await api.uploadFile(
        '/mobile/profile/photo',
        token: 'abc',
        field: 'photo',
        bytes: [1, 2, 3],
        fileName: 'foto.jpg',
      );
      final form = adapter.seen.last.data as FormData;
      expect(form.files.single.key, 'photo');
      expect(form.files.single.value.filename, 'foto.jpg');

      adapter.status = 422;
      try {
        await api.sendJson('POST', '/mobile/profile', token: 'abc', body: {});
        fail('devia falhar');
      } on DioException catch (error) {
        expect(MobileApi.fieldErrors(error), {'phone': 'Telefone inválido.'});
      }
    },
  );

  test(
    'withAccount fails in Portuguese without session or congregation',
    () async {
      final container = ProviderContainer(
        overrides: [appLinksProvider.overrideWithValue(null)],
      );
      addTearDown(container.dispose);
      TestWidgetsFlutterBinding.ensureInitialized();
      final notifier = container.read(mobileAppControllerProvider.notifier);
      expect(
        () => notifier.withAccount((api, token, id) async => 1),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'm',
            contains('Entre de novo'),
          ),
        ),
      );
      expect(RouteUploader.apiPoint({'accuracy': -1.0})['accuracy'], isNull);
    },
  );
}
