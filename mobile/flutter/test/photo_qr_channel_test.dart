import 'package:cartas/features/photo_qr/photo_qr_channel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('br.com.mapasjw.cartas/photo_qr');
  final calls = <String>[];

  void mock(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) {
          calls.add(call.method);
          return handler(call);
        });
  }

  tearDown(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'pickPhoto e takePhoto devolvem os bytes; cancelar devolve null',
    () async {
      mock(
        (call) async => {
          'fileName': 'foto.jpg',
          'bytes': Uint8List.fromList([1, 2, 3]),
        },
      );
      final photo = await MethodChannelPhotoQr().pickPhoto();
      expect(photo!.bytes, [1, 2, 3]);
      expect(photo.fileName, 'foto.jpg');
      expect((await MethodChannelPhotoQr().takePhoto())!.bytes, hasLength(3));
      expect(calls, ['pickPhoto', 'takePhoto']);

      mock((call) async => null);
      expect(await MethodChannelPhotoQr().pickPhoto(), isNull);
    },
  );

  test('scanQr devolve o texto sem espaços, ou null quando fecha', () async {
    mock((call) async => ' https://mapasjw.com.br/tr/abc ');
    expect(
      await MethodChannelPhotoQr().scanQr(),
      'https://mapasjw.com.br/tr/abc',
    );
    mock((call) async => '');
    expect(await MethodChannelPhotoQr().scanQr(), isNull);
  });

  test('só o iPhone lê o QR dentro do app', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(MethodChannelPhotoQr().readsQrInApp, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(MethodChannelPhotoQr().readsQrInApp, isFalse);
  });

  test('erro nativo vira PhotoQrException com a mensagem; câmera negada é reconhecida', () async {
    mock(
      (call) async => throw PlatformException(
        code: 'camera_denied',
        message: 'Libere a câmera.',
      ),
    );
    try {
      await MethodChannelPhotoQr().takePhoto();
      fail('devia falhar');
    } on PhotoQrException catch (e) {
      expect(e.cameraDenied, isTrue);
      expect(e.message, 'Libere a câmera.');
    }
  });

  test('sem o canal (testes, outras plataformas) a falha é clara', () async {
    await expectLater(
      MethodChannelPhotoQr().scanQr(),
      throwsA(isA<PhotoQrException>()),
    );
  });

  test('openSettings não derruba quando o canal não existe', () async {
    await MethodChannelPhotoQr().openSettings();
  });
}
