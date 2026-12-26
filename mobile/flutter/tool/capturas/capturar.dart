/// Bancada de capturas: renderiza widgets/telas em PNG (390x844, pixelRatio 2,
/// área segura simulada: topo 47, base 34) com as fontes reais do SDK.
///
/// Uso num teste de `tool/capturas/`:
/// `await capturar(tester, 'nome', MeuWidget(), textScale: 1.3);`
/// Rode com `fl.sh test tool/capturas/galeria_test.dart` e a pasta de saída em
/// `--dart-define=CAPTURAS=/caminho` (sem ela, usa /tmp/capturas).
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cartas/location/ui/map_placeholder.dart';
import 'package:cartas/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const String _pasta = String.fromEnvironment(
  'CAPTURAS',
  defaultValue: '/tmp/capturas',
);

bool _fontesCarregadas = false;

String _fontesDir() {
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

/// Registra Roboto e MaterialIcons (e as famílias do iOS apontando para Roboto).
Future<void> carregarFontes(WidgetTester tester) async {
  if (_fontesCarregadas) return;
  final dir = _fontesDir();
  Future<ByteData> ler(String f) async =>
      ByteData.sublistView(await File('$dir/$f').readAsBytes());
  await tester.runAsync(() async {
    final roboto = [
      'Roboto-Light.ttf',
      'Roboto-Regular.ttf',
      'Roboto-Medium.ttf',
      'Roboto-Bold.ttf',
      'Roboto-Black.ttf',
    ];
    for (final familia in [
      'Roboto',
      '.SF UI Text',
      '.SF UI Display',
      '.SF Pro Text',
      '.SF Pro Display',
      'CupertinoSystemText',
      'CupertinoSystemDisplay',
    ]) {
      final loader = FontLoader(familia);
      for (final f in roboto) {
        loader.addFont(ler(f));
      }
      await loader.load();
    }
    final icons = FontLoader('MaterialIcons')
      ..addFont(ler('MaterialIcons-Regular.otf'));
    await icons.load();
  });
  _fontesCarregadas = true;
}

/// Renderiza [widget] e grava `$CAPTURAS/$nome.png`.
///
/// [antes] roda depois do primeiro quadro (ex.: tocar num botão que abre uma
/// folha ou diálogo); depois disso espera as animações terminarem.
Future<File> capturar(
  WidgetTester tester,
  String nome,
  Widget widget, {
  Size size = const Size(390, 844),
  double textScale = 1.0,
  EdgeInsets segura = const EdgeInsets.only(top: 47, bottom: 34),
  Future<void> Function(WidgetTester tester)? antes,
}) async {
  await carregarFontes(tester);
  // Sombra de verdade (no teste ela vira um anel cinza) e mapa de mentira.
  final sombra = debugDisableShadows;
  debugDisableShadows = false;
  appMapPlaceholder = true;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final chave = GlobalKey();
  final base = buildAppTheme();
  final tema = base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Roboto'),
  );
  await tester.pumpWidget(
    RepaintBoundary(
      key: chave,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: tema,
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              padding: segura,
              viewPadding: segura,
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          );
        },
        home: widget,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  if (antes != null) await antes(tester);
  await tester.pump(const Duration(milliseconds: 16));
  await tester.pump(const Duration(milliseconds: 600));
  final boundary =
      tester.renderObject(find.byKey(chave)) as RenderRepaintBoundary;
  final arquivo = File('$_pasta/$nome.png');
  await tester.runAsync(() async {
    final ui.Image img = await boundary.toImage(pixelRatio: 2);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    await arquivo.create(recursive: true);
    await arquivo.writeAsBytes(bytes!.buffer.asUint8List());
  });
  debugDisableShadows = sombra;
  appMapPlaceholder = false;
  return arquivo;
}
