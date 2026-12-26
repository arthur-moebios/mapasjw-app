import 'dart:async';

import 'package:cartas/features/photo_qr/photo_qr_channel.dart';
import 'package:cartas/features/qr/scan_and_open_qr.dart';
import 'package:cartas/screens/by_id_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/feature_harness.dart';

class _Host extends ConsumerWidget {
  const _Host();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: TextButton(
        key: const ValueKey('ler'),
        onPressed: () => scanAndOpenQr(context, ref),
        child: const Text('Ler QR'),
      ),
    ),
  );
}

Future<void> _open(
  WidgetTester tester,
  FakeServer server,
  FakePhotoQr photo, {
  bool settle = true,
}) async {
  await tester.pumpWidget(
    featureApp(
      server,
      const _Host(),
      overrides: [photoQrProvider.overrideWithValue(photo)],
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('ler')));
  settle ? await tester.pumpAndSettle() : await tester.pump();
}

void main() {
  test('resposta do servidor vira destino', () {
    expect(
      QrTarget.fromJson({'type': 'street_card', 'id': 12}),
      isA<QrStreetCard>(),
    );
    expect(
      (QrTarget.fromJson({
        'type': 'url',
        'url': 'https://mapasjw.com.br/x',
      }) as QrUrl).url.path,
      '/x',
    );
    expect(QrTarget.fromJson({'type': 'outro'}), isNull);
  });

  testWidgets('QR de cartão manda o texto lido e abre o cartão de rua', (
    tester,
  ) async {
    final server = FakeServer((r) => (200, {'type': 'street_card', 'id': 12}));
    await _open(
      tester,
      server,
      FakePhotoQr(qr: 'https://mapasjw.com.br/tr/abc'),
    );
    final post = server.seen.single;
    expect(post.path, '/mobile/qr');
    expect((post.body! as Map)['text'], 'https://mapasjw.com.br/tr/abc');
    expect(find.byType(StreetCardByIdScreen), findsOneWidget);
  });

  testWidgets('QR de outro lugar mostra o aviso do servidor', (tester) async {
    final server = FakeServer(
      (r) => (422, {'message': 'Esse QR não é do Mapas JW.'}),
    );
    await _open(tester, server, FakePhotoQr(qr: 'https://exemplo.test/x'));
    expect(find.text('Esse QR não é do Mapas JW.'), findsOneWidget);
    expect(find.byType(StreetCardByIdScreen), findsNothing);
  });

  testWidgets('fechar o leitor sem ler não chama o servidor', (tester) async {
    final server = FakeServer((r) => (200, <String, Object?>{}));
    await _open(tester, server, FakePhotoQr());
    expect(server.seen, isEmpty);
  });

  testWidgets('leitor demorando: mostra a espera e lê quando fica pronto', (
    tester,
  ) async {
    final server = FakeServer((r) => (200, {'type': 'street_card', 'id': 12}));
    final ready = Completer<bool>();
    final photo = FakePhotoQr(
      qr: 'https://mapasjw.com.br/tr/abc',
      ready: ready.future,
    );
    await _open(tester, server, photo, settle: false);
    expect(find.text('Preparando o leitor'), findsNothing);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Preparando o leitor'), findsOneWidget);
    expect(photo.calls, isEmpty);

    ready.complete(true);
    await tester.pumpAndSettle();
    expect(photo.calls, ['scan']);
    expect(find.byType(StreetCardByIdScreen), findsOneWidget);
  });

  testWidgets('leitor demorando: cancelar para tudo, sem fechar a tela', (
    tester,
  ) async {
    final server = FakeServer((r) => (200, <String, Object?>{}));
    final ready = Completer<bool>();
    final photo = FakePhotoQr(qr: 'x', ready: ready.future);
    await _open(tester, server, photo, settle: false);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Cancelar'));
    await tester.pump(const Duration(milliseconds: 20));
    // Fica pronto bem na hora em que o aviso está saindo.
    ready.complete(true);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ler')), findsOneWidget);
    expect(photo.calls, isEmpty);
  });

  testWidgets('leitor demorando: dá para usar a câmera do celular', (
    tester,
  ) async {
    final server = FakeServer((r) => (200, <String, Object?>{}));
    final photo = FakePhotoQr(ready: Completer<bool>().future);
    await _open(tester, server, photo, settle: false);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Usar a câmera'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir câmera'));
    await tester.pumpAndSettle();
    expect(photo.calls, ['camera']);
  });

  testWidgets('leitor que não abre cai na câmera do aparelho', (tester) async {
    final server = FakeServer((r) => (200, <String, Object?>{}));
    final photo = FakePhotoQr(
      error: const PhotoQrException('scanner_unavailable', 'Não abriu.'),
    );
    await _open(tester, server, photo);
    expect(find.text('Abrir câmera'), findsOneWidget);
  });

  testWidgets('sem leitor no aparelho: explica e abre a câmera', (
    tester,
  ) async {
    final server = FakeServer((r) => (200, <String, Object?>{}));
    final photo = FakePhotoQr(ready: Future.value(false));
    await _open(tester, server, photo);
    expect(find.textContaining('toque no link que aparecer'), findsOneWidget);
    await tester.tap(find.text('Agora não'));
    await tester.pumpAndSettle();
    expect(photo.calls, isEmpty);

    await tester.tap(find.byKey(const ValueKey('ler')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir câmera'));
    await tester.pumpAndSettle();
    expect(photo.calls, ['camera']);
    expect(server.seen, isEmpty);
  });

  testWidgets('câmera negada explica e oferece abrir os ajustes', (
    tester,
  ) async {
    final server = FakeServer((r) => (200, <String, Object?>{}));
    final photo = FakePhotoQr(
      error: const PhotoQrException(
        'camera_denied',
        'Libere a câmera nos Ajustes.',
      ),
    );
    await _open(tester, server, photo);
    expect(find.text('Câmera desligada'), findsOneWidget);
    expect(find.text('Libere a câmera nos Ajustes.'), findsOneWidget);
    await tester.tap(find.text('Abrir ajustes'));
    await tester.pumpAndSettle();
    expect(photo.settingsOpened, 1);
  });
}
