import 'package:cartas/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _host(
  WidgetTester tester,
  Widget child, {
  double width = 320,
  double height = 640,
  double scale = 1.0,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: c!,
      ),
      home: child,
    ),
  );
}

Rect _b(String d) => parseSvgIcon('<path d="$d"></path>').getBounds();

void main() {
  testWidgets('faixas do sistema na cor do app, com e sem barra de título', (
    tester,
  ) async {
    Future<SystemUiOverlayStyle?> style(Widget screen) async {
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: ThemeData(platform: TargetPlatform.android),
          builder: (_, child) => AppSystemBars(child: child!),
          home: screen,
        ),
      );
      await tester.pumpAndSettle();
      return SystemChrome.latestStyle;
    }

    // Entrada (sem título), telas com título e folha aberta por cima.
    for (final screen in const <Widget>[
      Scaffold(body: Text('Entrar')),
      Scaffold(
        appBar: AppTopBar(title: 'Casa em casa'),
        body: SizedBox(),
      ),
    ]) {
      final s = await style(screen);
      expect(s?.statusBarColor, Colors.transparent);
      expect(s?.statusBarIconBrightness, Brightness.dark);
      expect(s?.systemNavigationBarColor, Colors.white);
      expect(s?.systemNavigationBarIconBrightness, Brightness.dark);
    }
  });

  group('AppIcon: leitor de SVG', () {
    test('M L H V Z absolutos e relativos', () {
      expect(_b('M3 3h4v4H3z'), const Rect.fromLTRB(3, 3, 7, 7));
      expect(_b('M1 1L5 1 5 4V8H1Z'), const Rect.fromLTRB(1, 1, 5, 8));
      expect(_b('m2 2 l3 0 l0 3'), const Rect.fromLTRB(2, 2, 5, 5));
    });

    test('curvas C S Q T', () {
      expect(_b('M0 0C0 10 10 10 10 0').width, closeTo(10, .001));
      final s = _b('M0 0c0 4 4 4 4 0s4-4 4 0');
      expect(s.right, closeTo(8, .001));
      expect(_b('M0 0Q5 10 10 0').bottom, greaterThan(4.9));
      expect(_b('M0 0Q5 10 10 0T20 0').right, closeTo(20, .001));
    });

    test('arco a/A, inclusive com marcas coladas', () {
      final a = _b('M0 10a5 5 0 0 1 10 0');
      expect(a.width, closeTo(10, .01));
      expect(a.top, closeTo(5, .01));
      final c = _b('M0 10a5 5 0 0110 0');
      expect(c.top, closeTo(5, .01));
      final abs = _b('M0 10A5 5 0 0 0 10 10');
      expect(abs.bottom, closeTo(15, .01));
    });

    test('caminho real do site (engrenagem) cabe no viewBox', () {
      const gear =
          '<circle cx="12" cy="12" r="3"></circle><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06A1.65 1.65 0 0 0 4.6 15a1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06A1.65 1.65 0 0 0 9 4.6a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06A1.65 1.65 0 0 0 19.4 9v0a1.65 1.65 0 0 0 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1Z"></path>';
      final b = parseSvgIcon(gear).getBounds();
      expect(b.left, greaterThan(0));
      expect(b.right, lessThan(24));
      expect(b.top, greaterThan(0));
      expect(b.bottom, lessThan(24));
      expect(b.width, greaterThan(17));
    });

    test('circle, rect com rx, line, polyline e polygon', () {
      expect(
        parseSvgIcon('<circle cx="9" cy="7" r="4"></circle>').getBounds(),
        const Rect.fromLTRB(5, 3, 13, 11),
      );
      final r = parseSvgIcon(
        '<rect x="3" y="4" width="18" height="18" rx="2"></rect>',
      );
      expect(r.getBounds(), const Rect.fromLTRB(3, 4, 21, 22));
      expect(r.contains(const Offset(3.1, 4.1)), isFalse); // canto arredondado
      expect(r.contains(const Offset(12, 13)), isTrue);
      expect(
        parseSvgIcon('<line x1="2" y1="12" x2="5" y2="12"></line>').getBounds(),
        const Rect.fromLTRB(2, 12, 5, 12),
      );
      expect(
        parseSvgIcon('<polyline points="4 4 8 10 12 4"></polyline>')
            .getBounds(),
        const Rect.fromLTRB(4, 4, 12, 10),
      );
      final g = parseSvgIcon('<polygon points="6 3 20 12 6 21 6 3"></polygon>');
      expect(g.getBounds(), const Rect.fromLTRB(6, 3, 20, 21));
    });

    test('todos os ícones da barra têm traço dentro do viewBox', () {
      for (final svg in [
        AppIcons.inicio,
        AppIcons.modulos,
        AppIcons.mapa,
        AppIcons.sino,
        AppIcons.pessoa,
        AppIcons.carrinho,
        AppIcons.busca,
        AppIcons.localizacao,
        AppIcons.rota,
        AppIcons.camera,
        AppIcons.alerta,
        AppIcons.qr,
        AppIcons.telefone,
        AppIcons.lixeira,
        AppIcons.lapis,
      ]) {
        final b = parseSvgIcon(svg).getBounds();
        expect(b.isEmpty, isFalse, reason: svg);
        expect(b.left, greaterThanOrEqualTo(-2), reason: svg);
        expect(b.top, greaterThanOrEqualTo(-2), reason: svg);
        expect(b.right, lessThanOrEqualTo(25), reason: svg);
        expect(b.bottom, lessThanOrEqualTo(25), reason: svg);
      }
    });

    test('dado malformado não derruba', () {
      expect(() => parseSvgIcon('<path d="M1 1 L x"></path>'), returnsNormally);
      expect(() => parseSvgIcon(''), returnsNormally);
    });
  });

  testWidgets('AppFilterBar quebra em linhas e nunca rola de lado', (
    tester,
  ) async {
    String? escolhido;
    await _host(
      tester,
      Scaffold(
        body: AppFilterBar<String>(
          options: const [
            AppFilterOption('a', 'Todos', count: 105),
            AppFilterOption('b', 'Não trabalhado', count: 47),
            AppFilterOption('c', 'Em andamento', count: 12),
            AppFilterOption('d', 'Concluído', count: 46),
          ],
          selected: 'a',
          onChanged: (v) => escolhido = v,
        ),
      ),
    );
    final ys = {
      for (final t in ['Todos', 'Não trabalhado', 'Em andamento', 'Concluído'])
        t: tester.getTopLeft(find.text(t)).dy,
    };
    expect(ys.values.toSet().length, greaterThan(1));
    expect(find.byType(Scrollable), findsNothing);
    await tester.tap(find.text('Concluído'));
    expect(escolhido, 'd');
    expect(tester.takeException(), isNull);
  });

  group('folha e diálogos', () {
    Widget abre(void Function(BuildContext) f) => Scaffold(
      body: Builder(
        builder: (c) => Center(
          child: TextButton(onPressed: () => f(c), child: const Text('Abrir')),
        ),
      ),
    );

    testWidgets('showAppSheet mostra itens, devolve valor e fecha arrastando', (
      tester,
    ) async {
      String? valor;
      await _host(
        tester,
        abre((c) async {
          valor = await showAppSheet<String>(
            c,
            title: 'Casa em casa',
            builder: (ctx) => AppSheetGroup(
              label: 'Operação',
              children: [
                AppSheetItem(
                  label: 'Cartões',
                  selected: true,
                  onTap: () => Navigator.pop(ctx, 'cartoes'),
                ),
                AppSheetItem(
                  label: 'Mapa',
                  external: true,
                  onTap: () => Navigator.pop(ctx, 'mapa'),
                ),
              ],
            ),
          );
        }),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Casa em casa'), findsOneWidget);
      expect(find.text('OPERAÇÃO'), findsOneWidget);
      expect(find.text('Cartões'), findsOneWidget);
      await tester.tap(find.text('Mapa'));
      await tester.pumpAndSettle();
      expect(valor, 'mapa');
      expect(find.text('Cartões'), findsNothing);

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.drag(find.text('Casa em casa'), const Offset(0, 500));
      await tester.pumpAndSettle();
      expect(find.text('Cartões'), findsNothing);
      expect(valor, isNull);
    });

    testWidgets('AppDialog.confirm: confirmar e cancelar', (tester) async {
      bool? r;
      await _host(
        tester,
        abre((c) async {
          r = await AppDialog.confirm(
            c,
            title: 'Apagar?',
            message: 'Sem volta.',
            confirmLabel: 'Apagar',
            destructive: true,
          );
        }),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Apagar?'), findsOneWidget);
      await tester.tap(find.text('Apagar'));
      await tester.pumpAndSettle();
      expect(r, isTrue);

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(r, isFalse);
    });

    testWidgets('AppDialog.askText e notice', (tester) async {
      String? texto = 'x';
      await _host(
        tester,
        abre((c) async {
          texto = await AppDialog.askText(c, title: 'Nome', initial: 'Ana');
        }),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '  Bruno Reis ');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(texto, 'Bruno Reis');

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(texto, isNull);

      await _host(
        tester,
        abre((c) => AppDialog.notice(c, title: 'Aviso', message: 'Oi')),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Aviso'), findsOneWidget);
      await tester.tap(find.text('Entendi'));
      await tester.pumpAndSettle();
      expect(find.text('Aviso'), findsNothing);
    });

    testWidgets('diálogo com texto grande empilha os botões sem quebrar', (
      tester,
    ) async {
      await _host(
        tester,
        abre(
          (c) => AppDialog.confirm(c, title: 'Sair da conta?', message: 'Sim.'),
        ),
        scale: 1.3,
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      final a = tester.getTopLeft(find.text('Confirmar')).dy;
      final b = tester.getTopLeft(find.text('Cancelar')).dy;
      expect(a, lessThan(b));
      expect(tester.takeException(), isNull);
    });
  });

  group('AppBottomBar', () {
    Widget bar({
      String selected = 'inicio',
      int pend = 0,
      AppBarCenter center = AppBarCenter.novo,
      void Function(String)? onSelect,
      VoidCallback? onCenter,
    }) => Scaffold(
      bottomNavigationBar: AppBottomBar(
        items: [
          const AppBottomBarItem(
            keyName: 'inicio',
            label: 'Início',
            icon: AppIcons.inicio,
          ),
          const AppBottomBarItem(
            keyName: 'modulos',
            label: 'Módulos',
            icon: AppIcons.modulos,
          ),
          AppBottomBarItem(
            keyName: 'pend',
            label: 'Pendências',
            icon: AppIcons.sino,
            badge: pend,
          ),
          const AppBottomBarItem(
            keyName: 'conta',
            label: 'Conta',
            icon: AppIcons.pessoa,
          ),
        ],
        selected: selected,
        center: center,
        onSelect: onSelect ?? (_) {},
        onCenter: onCenter,
      ),
    );

    testWidgets('selecionado é pílula verde com texto branco', (tester) async {
      await _host(tester, bar(selected: 'modulos'));
      final texto = tester.widget<Text>(find.text('Módulos'));
      expect(texto.style!.color, Colors.white);
      final outro = tester.widget<Text>(find.text('Início'));
      expect(outro.style!.color, AppColors.inkMid);
      final pilula = tester
          .widgetList<DecoratedBox>(
            find.ancestor(
              of: find.text('Módulos'),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((d) => d.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.color == AppColors.primary);
      expect(pilula.borderRadius, BorderRadius.circular(14));
    });

    testWidgets('contador e 99+', (tester) async {
      await _host(tester, bar(pend: 3));
      expect(find.text('3'), findsOneWidget);
      await _host(tester, bar(pend: 150));
      expect(find.text('99+'), findsOneWidget);
      await _host(tester, bar(pend: 0));
      expect(find.byType(AppCountBadge), findsNothing);
    });

    testWidgets('item central: novo, mapa e vazio; callbacks', (tester) async {
      var centro = 0;
      String? tocado;
      await _host(
        tester,
        bar(onCenter: () => centro++, onSelect: (k) => tocado = k),
      );
      expect(find.text('Novo'), findsOneWidget);
      await tester.tap(find.text('Novo'));
      expect(centro, 1);
      await tester.tap(find.text('Conta'));
      expect(tocado, 'conta');

      await _host(tester, bar(center: AppBarCenter.mapa));
      expect(find.text('Mapa'), findsOneWidget);
      await _host(tester, bar(center: AppBarCenter.vazio));
      expect(find.text('Novo'), findsNothing);
      expect(find.text('Mapa'), findsNothing);
      expect(find.text('Conta'), findsOneWidget);
    });

    testWidgets('sem overflow em 320/360/390 com texto 1,3x', (tester) async {
      for (final w in [320.0, 360.0, 390.0]) {
        await _host(
          tester,
          bar(selected: 'pend', pend: 120),
          width: w,
          scale: 1.3,
        );
        expect(tester.takeException(), isNull, reason: 'largura $w');
        for (final t in ['Início', 'Módulos', 'Pendências', 'Conta', 'Novo']) {
          final r = tester.getRect(find.text(t));
          expect(r.left, greaterThanOrEqualTo(0), reason: '$t em $w');
          expect(r.right, lessThanOrEqualTo(w), reason: '$t em $w');
        }
      }
    });
  });

  testWidgets('peças sem overflow em 320 px e texto 1,3x', (tester) async {
    Widget tela() => Scaffold(
      appBar: AppTopBar(
        title: 'Um nome de módulo bem comprido para testar',
        showBack: true,
        bellCount: 120,
        onBell: () {},
      ),
      body: ListView(
        children: [
          SectionTitle(
            'Cartões de rua com título comprido',
            onTap: () {},
            subtitle: '110 cartões em aberto agora',
            trailing: AppButton.secondary(
              label: 'Selecionar',
              onPressed: () {},
            ),
          ),
          AppFilterBar<int>(
            options: const [
              AppFilterOption(1, 'Todos', count: 105),
              AppFilterOption(2, 'Não trabalhado', count: 47),
              AppFilterOption(3, 'Em andamento nas últimas semanas', count: 12),
            ],
            selected: 1,
            onChanged: (_) {},
          ),
          AppCard(
            child: Column(
              children: [
                AppCardHeader(
                  'Precisa de você',
                  linkLabel: 'Ver todas (12)',
                  onLink: () {},
                ),
                AppListRow(
                  icon: AppIcons.carrinho,
                  title: 'Pedido de acesso de uma pessoa com nome muito longo',
                  subtitle: 'Aguardando decisão desde 06/12 por bastante tempo',
                  chip: const AppStatusChip(
                    'Em andamento',
                    AppStatusTone.amber,
                    dot: true,
                  ),
                  onTap: () {},
                ),
              ],
            ),
          ),
          AppListCard(
            children: [
              AppListRow(
                leading: const SizedBox(width: 64, height: 64),
                title: '1.001 · Salão do Reino até a Fazenda',
                chip: const AppStatusChip('Concluído', AppStatusTone.green),
                onTap: () {},
              ),
            ],
          ),
          const AppOfflineBanner(),
          const AppEmpty(
            message: 'Nada na agenda de hoje.',
            actionLabel: 'Ver agenda',
            onAction: _nada,
          ),
          AppErrorState(message: 'Não deu para carregar.', onRetry: () {}),
          AppButton.primary(
            label: 'Salvar alterações do cartão',
            onPressed: () {},
            loading: true,
            expand: true,
          ),
          const AppSkeleton.cards(count: 1),
        ],
      ),
      bottomNavigationBar: AppBottomBar(
        items: const [
          AppBottomBarItem(
            keyName: 'a',
            label: 'Início',
            icon: AppIcons.inicio,
          ),
          AppBottomBarItem(
            keyName: 'b',
            label: 'Módulos',
            icon: AppIcons.modulos,
          ),
          AppBottomBarItem(
            keyName: 'c',
            label: 'Pendências',
            icon: AppIcons.sino,
            badge: 5,
          ),
          AppBottomBarItem(keyName: 'd', label: 'Conta', icon: AppIcons.pessoa),
        ],
        selected: 'a',
        center: AppBarCenter.novo,
        onSelect: (_) {},
      ),
    );
    for (final scale in [1.0, 1.3]) {
      await _host(tester, tela(), scale: scale);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull, reason: 'escala $scale');
    }
  });

  testWidgets('botão não muda de largura ao carregar', (tester) async {
    await _host(
      tester,
      Scaffold(
        body: Center(
          child: AppButton.primary(label: 'Salvar', onPressed: () {}),
        ),
      ),
    );
    final antes = tester.getSize(find.byType(FilledButton)).width;
    await _host(
      tester,
      Scaffold(
        body: Center(
          child: AppButton.primary(
            label: 'Salvar',
            onPressed: () {},
            loading: true,
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(FilledButton)).width, antes);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  test('AppAvatar tira as iniciais', () {
    expect(AppAvatar.initialsOf('Ana Lima'), 'AL');
    expect(AppAvatar.initialsOf('clara'), 'C');
    expect(AppAvatar.initialsOf('  '), '?');
  });
}

void _nada() {}
