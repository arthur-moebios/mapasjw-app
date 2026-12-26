import 'dart:ui' as ui;

import 'package:cartas/features/photo_qr/photo_qr_channel.dart';
import 'package:cartas/features/profile/photo_crop.dart';
import 'package:cartas/features/profile/profile_models.dart';
import 'package:cartas/features/profile/profile_screen.dart';
import 'package:cartas/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/feature_harness.dart';

Map<String, Object?> _perfil({
  String name = 'Ana Lima',
  String phone = '(21) 99999-8888',
  String? photo,
  bool hasPassword = true,
  bool google = true,
}) => {
  'name': name,
  'email': 'ana.lima@exemplo.test',
  'phone': phone,
  'photo_url': photo,
  'has_password': hasPassword,
  'google_linked': google,
  'profile': 'Dirigente',
  'congregation': 'Vila Nova',
};

Future<FakeServer> _open(
  WidgetTester tester, {
  FakeHandler? onWrite,
  Map<String, Object?>? profile,
  FakePhotoQr? photo,
}) async {
  final server = FakeServer((r) async {
    if (r.method == 'GET') return (200, profile ?? _perfil());
    return onWrite == null ? (200, profile ?? _perfil()) : onWrite(r);
  });
  await tester.binding.setSurfaceSize(const Size(390, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    featureApp(
      server,
      const ProfileScreen(),
      overrides: [if (photo != null) photoQrProvider.overrideWithValue(photo)],
    ),
  );
  await tester.pumpAndSettle();
  return server;
}

void main() {
  group('máscara de celular', () {
    test('celular de 11 dígitos e fixo de 10', () {
      expect(BrPhoneFormatter.format('21999998888'), '(21) 99999-8888');
      expect(BrPhoneFormatter.format('2133334444'), '(21) 3333-4444');
      expect(BrPhoneFormatter.format('2'), '(2');
      expect(BrPhoneFormatter.format('21'), '(21');
      expect(BrPhoneFormatter.format('219'), '(21) 9');
      expect(BrPhoneFormatter.format(''), '');
    });

    test('tira o 55, letras e o que passa de 11 dígitos', () {
      expect(BrPhoneFormatter.format('+55 (21) 99999-8888'), '(21) 99999-8888');
      expect(BrPhoneFormatter.format('219999988889999'), '(21) 99999-8888');
      expect(BrPhoneFormatter.format('abc'), '');
    });
  });

  test('recorte: o visor sem zoom mostra o quadrado central', () {
    // Foto 400x200 (paisagem), visor 100: escala "cobrir" = 0,5; centrada.
    final rect = cropRectFor(
      transform: Matrix4.translationValues(-50, 0, 0),
      viewport: 100,
      base: .5,
      imageWidth: 400,
      imageHeight: 200,
    );
    expect(rect, const Rect.fromLTRB(100, 0, 300, 200));
  });

  test('recorte: com zoom 2x o quadrado fica menor e acompanha o arrasto', () {
    final m = Matrix4.identity()
      ..translateByDouble(-30, -10, 0, 1)
      ..scaleByDouble(2, 2, 1, 1);
    final rect = cropRectFor(
      transform: m,
      viewport: 100,
      base: .5,
      imageWidth: 400,
      imageHeight: 200,
    );
    expect(rect, const Rect.fromLTRB(30, 10, 130, 110));
  });

  testWidgets('mostra os dados, e-mail só leitura, chips e Google conectado', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('Ana Lima'), findsWidgets);
    expect(find.text('Vila Nova'), findsOneWidget);
    expect(find.text('Dirigente'), findsOneWidget);
    expect(find.text('Google conectado'), findsOneWidget);
    expect(find.text('Trocar senha'), findsOneWidget);
    expect(find.text('Criar senha'), findsNothing);
    expect(find.text('E-mail (é o seu login)'), findsOneWidget);
    final save = tester.widget<AppButton>(
      find.byKey(const ValueKey('perfil-salvar')),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('salvar manda nome e celular e mostra erro no campo', (
    tester,
  ) async {
    final server = await _open(
      tester,
      onWrite: (r) => (
        422,
        {
          'message': 'Dados inválidos.',
          'errors': {
            'phone': ['Informe um celular válido.'],
          },
        },
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('perfil-celular')),
      '2199',
    );
    await tester.pump();
    expect(find.text('(21) 99'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('perfil-salvar')));
    await tester.pumpAndSettle();
    final post = server.seen.lastWhere((r) => r.method == 'POST');
    expect(post.path, '/mobile/profile');
    expect(post.body, {'name': 'Ana Lima', 'phone': '(21) 99'});
    expect(find.text('Informe um celular válido.'), findsOneWidget);
  });

  testWidgets('salvar com sucesso avisa e desliga o botão', (tester) async {
    final server = await _open(
      tester,
      onWrite: (r) => (200, _perfil(name: 'Ana Souza')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('perfil-nome')),
      'Ana Souza',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('perfil-salvar')));
    await tester.pumpAndSettle();
    expect(server.seen.where((r) => r.method == 'POST'), hasLength(1));
    expect(find.text('Dados salvos.'), findsOneWidget);
    final save = tester.widget<AppButton>(
      find.byKey(const ValueKey('perfil-salvar')),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('trocar senha: erros por campo e sucesso', (tester) async {
    var attempt = 0;
    final server = await _open(
      tester,
      onWrite: (r) {
        attempt++;
        if (attempt == 1) {
          return (
            422,
            {
              'message': 'Dados inválidos.',
              'errors': {
                'current_password': ['A senha atual está incorreta.'],
                'password': ['A nova senha precisa de 8 caracteres.'],
              },
            },
          );
        }
        return (200, {'message': 'Senha alterada.'});
      },
    );
    await tester.tap(find.byKey(const ValueKey('perfil-senha')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('senha-atual')), 'errada');
    await tester.enterText(find.byKey(const ValueKey('senha-nova')), 'curta');
    await tester.enterText(
      find.byKey(const ValueKey('senha-confirmar')),
      'curta',
    );
    await tester.tap(find.byKey(const ValueKey('senha-salvar')));
    await tester.pumpAndSettle();
    expect(find.text('A senha atual está incorreta.'), findsOneWidget);
    expect(find.text('A nova senha precisa de 8 caracteres.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('senha-nova')),
      'senhaboa123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('senha-confirmar')),
      'senhaboa123',
    );
    await tester.tap(find.byKey(const ValueKey('senha-salvar')));
    await tester.pumpAndSettle();
    final post = server.seen.lastWhere(
      (r) => r.path == '/mobile/profile/password',
    );
    expect(post.body, {
      'current_password': 'errada',
      'password': 'senhaboa123',
      'password_confirmation': 'senhaboa123',
    });
    expect(find.text('Senha alterada.'), findsOneWidget);
  });

  testWidgets(
    'sem senha (só Google): "Criar senha" abre o site, não uma folha',
    (tester) async {
      final launched = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (call) async {
          launched.add('${call.arguments}');
          return true;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          null,
        ),
      );
      final server = await _open(tester, profile: _perfil(hasPassword: false));
      expect(find.text('Trocar senha'), findsNothing);
      expect(find.text('Criar senha'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('perfil-criar-senha')));
      await tester.pumpAndSettle();
      expect(server.seen.where((r) => r.method == 'POST'), isEmpty);
      expect(find.byKey(const ValueKey('senha-nova')), findsNothing);
      expect(siteProfileUri().path, '/cartas/meu-perfil');
    },
  );

  testWidgets('senha com 409 set_on_site fecha a folha e abre o site', (
    tester,
  ) async {
    final server = await _open(
      tester,
      onWrite: (r) => (
        409,
        {
          'code': 'set_on_site',
          'message':
              'Para criar sua primeira senha, abra o Meu perfil no site.',
          'url': 'https://mapasjw.com.br/cartas/meu-perfil',
        },
      ),
    );
    await tester.tap(find.byKey(const ValueKey('perfil-senha')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('senha-atual')), 'x');
    await tester.enterText(
      find.byKey(const ValueKey('senha-nova')),
      'senhaboa123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('senha-confirmar')),
      'senhaboa123',
    );
    await tester.tap(find.byKey(const ValueKey('senha-salvar')));
    await tester.pumpAndSettle();
    expect(
      server.seen.where((r) => r.path == '/mobile/profile/password'),
      hasLength(1),
    );
    expect(find.byKey(const ValueKey('senha-nova')), findsNothing);
  });

  testWidgets('remover foto pede confirmação e atualiza a foto da conta', (
    tester,
  ) async {
    final server = await _open(
      tester,
      profile: _perfil(photo: 'https://exemplo.test/ana.png'),
      onWrite: (r) => (200, _perfil()),
    );
    await tester.tap(find.byKey(const ValueKey('perfil-foto')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('foto-remover')));
    await tester.pumpAndSettle();
    expect(find.text('Remover a foto?'), findsOneWidget);
    await tester.tap(find.text('Remover').last);
    await tester.pumpAndSettle();
    final del = server.seen.lastWhere((r) => r.method == 'DELETE');
    expect(del.path, '/mobile/profile/photo');
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ProfileScreen)),
    );
    expect(container.read(profilePhotoProvider).known, isTrue);
    expect(container.read(profilePhotoProvider).url, isNull);
  });

  testWidgets(
    'foto: escolher abre o recorte e "Usar esta foto" envia o arquivo',
    (tester) async {
      late Uint8List png;
      await tester.runAsync(() async {
        final rec = ui.PictureRecorder();
        Canvas(rec).drawRect(
          const Rect.fromLTWH(0, 0, 40, 20),
          Paint()..color = const Color(0xFF123456),
        );
        final img = await rec.endRecording().toImage(40, 20);
        png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer
            .asUint8List();
      });
      final photo = FakePhotoQr(photo: PickedPhoto(png));
      final server = await _open(
        tester,
        photo: photo,
        onWrite: (r) => (200, _perfil(photo: 'https://exemplo.test/nova.png')),
      );
      await tester.tap(find.byKey(const ValueKey('perfil-foto')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('foto-escolher')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(photo.calls, ['pick']);
      expect(find.text('Ajustar a foto'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('foto-usar')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      final upload = server.seen.lastWhere(
        (r) => r.path == '/mobile/profile/photo',
      );
      expect(upload.method, 'POST');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ProfileScreen)),
      );
      expect(
        container.read(profilePhotoProvider).url,
        'https://exemplo.test/nova.png',
      );
    },
  );

  testWidgets('câmera negada ao tirar foto oferece abrir os ajustes', (
    tester,
  ) async {
    final photo = FakePhotoQr(
      error: const PhotoQrException(
        'camera_denied',
        'Libere a câmera nos Ajustes.',
      ),
    );
    await _open(tester, photo: photo);
    await tester.tap(find.byKey(const ValueKey('perfil-foto')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('foto-tirar')));
    await tester.pumpAndSettle();
    expect(find.text('Câmera desligada'), findsOneWidget);
    await tester.tap(find.text('Abrir ajustes'));
    await tester.pumpAndSettle();
    expect(photo.settingsOpened, 1);
  });
}
