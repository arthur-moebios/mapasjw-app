import 'dart:async';
import 'dart:convert';

import 'package:cartas/models/mobile_models.dart';
import 'package:cartas/screens/field_schedule_export_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:cartas/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// PNG de 1 pixel; o segundo tem um byte a mais depois do fim (outra imagem).
final _pngA = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);
final _pngB = [..._pngA, 0];

const _share = MethodChannel('br.com.mapasjw.cartas/share');

class _Pedido {
  _Pedido(this.from, this.through, this.days, this.title, this.format);
  final String from;
  final String through;
  final List<String> days;
  final String title;
  final String format;
  final resposta = Completer<Uint8List>();
}

class _Fake extends MobileAppController {
  _Fake({this.dias = const [], this.manual = false});

  List<FieldScheduleExportDay> dias;

  /// Com [manual], cada exportação espera [_Pedido.resposta].
  final bool manual;
  final diasPedidos = <(String, String)>[];
  final pedidos = <_Pedido>[];
  Object? erroNosDias;

  @override
  Future<MobileAppState> build() async => const MobileAppState(
    selectedCongregationId: 1,
    canViewFieldOutings: true,
  );

  @override
  Future<List<FieldScheduleExportDay>> fieldScheduleExportDays({
    required String from,
    required String through,
  }) async {
    diasPedidos.add((from, through));
    final erro = erroNosDias;
    if (erro != null) throw erro;
    return dias;
  }

  @override
  Future<Uint8List> exportFieldSchedule({
    required String from,
    required String through,
    required List<String> days,
    required String title,
    required String format,
  }) {
    final pedido = _Pedido(from, through, days, title, format);
    pedidos.add(pedido);
    if (!manual) pedido.resposta.complete(Uint8List.fromList(_pngA));
    return pedido.resposta.future;
  }
}

FieldScheduleExportDay _dia(DateTime data, String hora, {int saidas = 1}) =>
    FieldScheduleExportDay(date: data, outingsCount: saidas, times: [hora]);

Widget _app(_Fake fake, DateTime hoje) => ProviderScope(
  overrides: [mobileAppControllerProvider.overrideWith(() => fake)],
  child: MaterialApp(
    home: Consumer(
      builder: (context, ref, _) => ref
          .watch(mobileAppControllerProvider)
          .when(
            data: (_) => FieldScheduleExportScreen(now: () => hoje),
            error: (e, _) => Text('$e'),
            loading: () => const SizedBox.shrink(),
          ),
    ),
  ),
);

Future<void> _abrir(
  WidgetTester tester,
  _Fake fake, {
  DateTime? hoje,
  Size size = const Size(390, 1800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_app(fake, hoje ?? DateTime(2026, 12, 26)));
  await tester.pump();
  await tester.pump();
}

/// Passa o tempo da espera da prévia.
Future<void> _espera(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 800));

AppButton _botao(WidgetTester tester, String texto) => tester.widget<AppButton>(
  find.ancestor(of: find.text(texto), matching: find.byType(AppButton)),
);

void main() {
  final compartilhados = <MethodCall>[];

  setUp(() {
    compartilhados.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_share, (call) async {
          compartilhados.add(call);
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_share, null),
  );

  final domingo = DateTime(2026, 12, 27);
  _Fake comDias() => _Fake(
    dias: [
      _dia(domingo, '09:00'),
      _dia(domingo.add(const Duration(days: 2)), '14:00'),
    ],
  );

  group('período padrão', () {
    for (final (nome, hoje, de, ate) in [
      ('sábado', DateTime(2026, 12, 26), '2026-12-27', '2027-01-02'),
      ('domingo', DateTime(2026, 12, 27), '2027-01-03', '2027-01-09'),
      ('quarta', DateTime(2026, 12, 30), '2027-01-03', '2027-01-09'),
    ]) {
      testWidgets('com hoje $nome', (tester) async {
        final fake = comDias();
        await _abrir(tester, fake, hoje: hoje);
        expect(fake.diasPedidos.single, (de, ate));
      });
    }
  });

  testWidgets('mostra os dias marcados e a prévia', (tester) async {
    final fake = comDias();
    await _abrir(tester, fake);
    expect(find.text('Dias na programação'.toUpperCase()), findsOneWidget);
    expect(find.text('Domingo, 27 de dezembro'), findsOneWidget);
    expect(find.textContaining('1 saída · 09:00'), findsOneWidget);
    expect(find.text('27 de dezembro de 2026'), findsOneWidget);
    expect(find.text('2 de janeiro de 2027'), findsOneWidget);
    expect(fake.pedidos.single.format, 'image');
    expect(fake.pedidos.single.days, ['2026-12-27', '2026-12-29']);
    expect(find.byKey(const ValueKey('previa-imagem')), findsOneWidget);
  });

  testWidgets('mais de uma saída no dia vai no plural', (tester) async {
    await _abrir(tester, _Fake(dias: [_dia(domingo, '09:00', saidas: 2)]));
    expect(find.text('2 saídas · 09:00'), findsOneWidget);
  });

  /// Escolhe o dia no calendário do sistema, avançando [meses].
  Future<void> escolher(
    WidgetTester tester,
    String campo,
    String dia, {
    int meses = 0,
  }) async {
    await tester.tap(find.text(campo));
    await tester.pumpAndSettle();
    for (var i = 0; i < meses; i++) {
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
    }
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text(dia)),
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  testWidgets('mudar "De" dentro do período só recarrega os dias', (
    tester,
  ) async {
    final fake = comDias();
    await _abrir(tester, fake);
    await escolher(tester, 'De', '30');
    expect(fake.diasPedidos.last, ('2026-12-30', '2027-01-02'));
  });

  testWidgets('"De" depois de "Até" leva o período junto, com 7 dias', (
    tester,
  ) async {
    final fake = comDias();
    await _abrir(tester, fake);
    await escolher(tester, 'De', '3', meses: 1);
    expect(fake.diasPedidos.last, ('2027-01-03', '2027-01-09'));
    expect(find.text('9 de janeiro de 2027'), findsOneWidget);
  });

  testWidgets('puxar para baixo recarrega os dias', (tester) async {
    final fake = comDias();
    await _abrir(tester, fake);
    fake.dias = [_dia(domingo, '10:00')];
    await tester.fling(find.text('PERÍODO'), const Offset(0, 1200), 1000);
    await tester.pumpAndSettle();
    expect(fake.diasPedidos, hasLength(2));
    expect(find.text('1 saída · 10:00'), findsOneWidget);
  });

  testWidgets('desmarcar um dia muda o pedido da prévia', (tester) async {
    final fake = comDias();
    await _abrir(tester, fake);
    await tester.tap(find.textContaining('1 saída · 14:00'));
    await tester.pump();
    expect(fake.pedidos, hasLength(1));
    await _espera(tester);
    expect(fake.pedidos, hasLength(2));
    expect(fake.pedidos.last.days, ['2026-12-27']);
  });

  testWidgets('o título entra no pedido depois da espera', (tester) async {
    final fake = comDias();
    await _abrir(tester, fake);
    await tester.enterText(find.byType(TextField), 'Arranjo de dezembro');
    await tester.pump(const Duration(milliseconds: 300));
    expect(fake.pedidos, hasLength(1));
    await _espera(tester);
    expect(fake.pedidos.last.title, 'Arranjo de dezembro');
  });

  testWidgets('sem dia marcado os botões ficam desativados', (tester) async {
    final fake = comDias();
    await _abrir(tester, fake);
    expect(_botao(tester, 'Compartilhar imagem').onPressed, isNotNull);
    await tester.tap(find.text('Desmarcar'));
    await tester.pump();
    expect(_botao(tester, 'Compartilhar imagem').onPressed, isNull);
    expect(_botao(tester, 'Compartilhar PDF').onPressed, isNull);
    await _espera(tester);
    expect(fake.pedidos, hasLength(1), reason: 'sem dia não pede prévia');
    await tester.tap(find.text('Marcar todos'));
    await tester.pump();
    expect(_botao(tester, 'Compartilhar PDF').onPressed, isNotNull);
  });

  testWidgets('período sem saída mostra o aviso e esconde o resto', (
    tester,
  ) async {
    await _abrir(tester, _Fake());
    expect(find.text('Nenhuma saída de campo neste período.'), findsOneWidget);
    expect(find.text('Compartilhar imagem'), findsNothing);
    expect(find.text('Marcar todos'), findsNothing);
  });

  testWidgets('erro nos dias oferece tentar de novo', (tester) async {
    final fake = comDias()..erroNosDias = StateError('Sem conexão.');
    await _abrir(tester, fake);
    expect(find.text('Sem conexão.'), findsOneWidget);
    fake.erroNosDias = null;
    await tester.tap(find.text('Tentar de novo'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Compartilhar imagem'), findsOneWidget);
    expect(fake.diasPedidos, hasLength(2));
  });

  testWidgets('a imagem compartilhada reaproveita a prévia', (tester) async {
    final fake = comDias();
    await _abrir(tester, fake);
    await tester.tap(find.text('Compartilhar imagem'));
    await tester.pump();
    await tester.pump();
    expect(fake.pedidos, hasLength(1));
    expect(compartilhados.single.method, 'shareFile');
    final args = compartilhados.single.arguments as Map;
    expect(args['mimeType'], 'image/png');
    expect(args['fileName'], 'programacao-campo-2026-12-27-a-2027-01-02.png');
    expect(args['title'], contains('27 de dezembro de 2026'));
  });

  testWidgets('imagem com a prévia vencida pede de novo', (tester) async {
    final fake = comDias();
    await _abrir(tester, fake);
    await tester.tap(find.textContaining('1 saída · 14:00'));
    await tester.pump();
    await tester.tap(find.text('Compartilhar imagem'));
    await tester.pump();
    await tester.pump();
    expect(fake.pedidos, hasLength(2));
    expect(fake.pedidos.last.days, ['2026-12-27']);
    expect(compartilhados, hasLength(1));
    await _espera(tester);
  });

  testWidgets('PDF sai com o mime e o nome certos', (tester) async {
    final fake = comDias();
    await _abrir(tester, fake);
    await tester.tap(find.text('Compartilhar PDF'));
    await tester.pump();
    await tester.pump();
    expect(fake.pedidos.last.format, 'pdf');
    final args = compartilhados.single.arguments as Map;
    expect(args['mimeType'], 'application/pdf');
    expect(args['fileName'], 'programacao-campo-2026-12-27-a-2027-01-02.pdf');
  });

  testWidgets('a espera aparece no botão tocado e trava o outro', (
    tester,
  ) async {
    final fake = _Fake(dias: [_dia(domingo, '09:00')], manual: true);
    await _abrir(tester, fake);
    fake.pedidos.single.resposta.complete(Uint8List.fromList(_pngA));
    await tester.pump();
    await tester.tap(find.text('Compartilhar PDF'));
    await tester.pump();
    expect(_botao(tester, 'Compartilhar PDF').loading, isTrue);
    expect(_botao(tester, 'Compartilhar imagem').loading, isFalse);
    expect(_botao(tester, 'Compartilhar imagem').onPressed, isNull);
    fake.pedidos.last.resposta.complete(Uint8List.fromList([1]));
    await tester.pump();
    await tester.pump();
    expect(_botao(tester, 'Compartilhar PDF').loading, isFalse);
    expect(compartilhados, hasLength(1));
  });

  testWidgets('falha do compartilhamento mostra aviso com "celular"', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_share, (call) async {
          throw PlatformException(code: 'x', message: 'sem espaço');
        });
    await _abrir(tester, comDias());
    await tester.tap(find.text('Compartilhar PDF'));
    await tester.pump();
    await tester.pump();
    expect(
      find.text('O celular não conseguiu compartilhar: sem espaço'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('falha na prévia não impede compartilhar', (tester) async {
    final fake = _Fake(dias: [_dia(domingo, '09:00')], manual: true);
    await _abrir(tester, fake);
    fake.pedidos.single.resposta.completeError(StateError('falhou'));
    await tester.pump();
    await tester.pump();
    expect(
      find.text(
        'Não foi possível montar a prévia. Você ainda pode compartilhar.',
      ),
      findsOneWidget,
    );
    expect(_botao(tester, 'Compartilhar PDF').onPressed, isNotNull);
  });

  testWidgets('se a prévia nova falha, a antiga some da tela', (tester) async {
    final fake = _Fake(dias: [_dia(domingo, '09:00')], manual: true);
    await _abrir(tester, fake);
    fake.pedidos.single.resposta.complete(Uint8List.fromList(_pngA));
    await tester.pump();
    expect(find.byKey(const ValueKey('previa-imagem')), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Outro título');
    await _espera(tester);
    fake.pedidos.last.resposta.completeError(StateError('falhou'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('previa-imagem')), findsNothing);
  });

  testWidgets('resposta atrasada de um pedido velho é descartada', (
    tester,
  ) async {
    final fake = _Fake(dias: [_dia(domingo, '09:00')], manual: true);
    await _abrir(tester, fake);
    await tester.enterText(find.byType(TextField), 'Novo título');
    await _espera(tester);
    expect(fake.pedidos, hasLength(2));
    // O pedido novo responde primeiro; o velho chega depois e não vale.
    fake.pedidos[1].resposta.complete(Uint8List.fromList(_pngB));
    await tester.pump();
    fake.pedidos[0].resposta.complete(Uint8List.fromList(_pngA));
    await tester.pump();
    final imagem = tester.widget<Image>(
      find.byKey(const ValueKey('previa-imagem')),
    );
    expect((imagem.image as MemoryImage).bytes, _pngB);
  });

  for (final largura in [320.0, 390.0]) {
    testWidgets('sem estouro em $largura px com texto 1.3', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _abrir(tester, comDias(), size: Size(largura, 1800));
      await tester.enterText(
        find.byType(TextField),
        'Arranjo para o serviço de campo de fim de ano',
      );
      await _espera(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Compartilhar imagem'), findsOneWidget);
    });
  }
}
