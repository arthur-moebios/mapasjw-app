// Galeria de todas as peças de lib/ui em PNG (ver capturar.dart).
import 'package:cartas/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'capturar.dart';

List<AppBottomBarItem> _itens({int pend = 2}) => [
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
];

Widget _barra({
  String selecionado = 'modulos',
  int pend = 2,
  AppBarCenter centro = AppBarCenter.novo,
}) => AppBottomBar(
  items: _itens(pend: pend),
  selected: selecionado,
  center: centro,
  onSelect: (_) {},
  onCenter: () {},
);

class _Inicio extends StatelessWidget {
  const _Inicio();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppTopBar(title: 'Início', bellCount: 1),
    bottomNavigationBar: _barra(selecionado: 'inicio', pend: 1),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Boa tarde, Ana',
          style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        const Text(
          'Sexta-feira, 25/12 · 1 coisa precisa de você',
          style: TextStyle(fontSize: 15, color: AppColors.inkMid),
        ),
        const SizedBox(height: 16),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCardHeader(
                'Precisa de você',
                linkLabel: 'Ver todas (1)',
                onLink: () {},
              ),
              AppListRow(
                icon: AppIcons.carrinho,
                iconTone: AppStatusTone.blue,
                title: 'Pedido de acesso · Bruno Reis',
                subtitle: 'Aguardando decisão desde 06/12',
                onTap: () {},
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppCardHeader('Hoje', divider: false),
              AppListRow(
                leading: const Text(
                  '09:00',
                  style: TextStyle(fontSize: 14, color: AppColors.inkMid),
                ),
                title: 'Saída de campo · Rua das Flores, 494',
                subtitle: 'Dirigente: Clara Souza',
                onTap: () {},
              ),
              const Divider(height: 1),
              AppListRow(
                leading: const Text(
                  '11:00',
                  style: TextStyle(fontSize: 14, color: AppColors.inkMid),
                ),
                title: 'Vila Nova · 11:00–13:00',
                subtitle: 'Ana Lima + Bruno Reis',
                chip: const AppStatusChip('Carrinho', AppStatusTone.blue),
                onTap: () {},
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Modulo extends StatelessWidget {
  const _Modulo();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppTopBar(
      title: 'Casa em casa',
      showBack: true,
      bellCount: 2,
      onBell: () {},
    ),
    bottomNavigationBar: _barra(),
    body: ListView(
      children: [
        SectionTitle(
          'Cartões de rua',
          onTap: () {},
          subtitle: '110 cartões',
          trailing: AppButton.secondary(label: 'PDF', onPressed: () {}),
        ),
        AppFilterBar<String>(
          options: const [
            AppFilterOption('todos', 'Todos', count: 105),
            AppFilterOption('nt', 'Não trabalhado', count: 47),
            AppFilterOption('em', 'Em andamento', count: 12),
            AppFilterOption('ok', 'Concluído', count: 46),
          ],
          selected: 'todos',
          onChanged: (_) {},
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: AppListCard(
            children: [
              AppListRow(
                leading: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppColors.graySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                title: '1.001 · Salão do Reino até a Fazenda',
                subtitle: 'Vila Nova · 1,6 km · 3 ruas',
                chip: const AppStatusChip(
                  'Concluído',
                  AppStatusTone.green,
                  dot: true,
                ),
                onTap: () {},
              ),
              AppListRow(
                leading: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppColors.graySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                title: '1.002 · Rua A, Rua das Flores e Rua B com um nome muito comprido',
                subtitle: 'Vila Nova · 3,0 km · 12 ruas',
                chip: const AppStatusChip(
                  'Em andamento',
                  AppStatusTone.amber,
                  dot: true,
                ),
                onTap: () {},
              ),
              AppListRow(
                icon: AppIcons.mapa,
                title: 'Desabilitada',
                subtitle: 'Sem permissão',
                enabled: false,
                onTap: () {},
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Botoes extends StatelessWidget {
  const _Botoes();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppTopBar(title: 'Botões e chips'),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppButton.primary(
          label: 'Salvar',
          icon: AppIcons.check,
          expand: true,
          onPressed: () {},
        ),
        const SizedBox(height: 10),
        AppButton.primary(
          label: 'Salvando',
          loading: true,
          expand: true,
          onPressed: () {},
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          label: 'Como chegar',
          icon: AppIcons.rota,
          expand: true,
          onPressed: () {},
        ),
        const SizedBox(height: 10),
        AppButton.danger(
          label: 'Apagar cartão',
          icon: AppIcons.lixeira,
          expand: true,
          onPressed: () {},
        ),
        const SizedBox(height: 10),
        AppButton.quiet(label: 'Agora não', expand: true, onPressed: () {}),
        const SizedBox(height: 10),
        const AppButton.primary(label: 'Desabilitado', onPressed: null),
        const SizedBox(height: 20),
        const Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppStatusChip('Verde', AppStatusTone.green, dot: true),
            AppStatusChip('Âmbar', AppStatusTone.amber, dot: true),
            AppStatusChip('Vermelho', AppStatusTone.red),
            AppStatusChip('Azul', AppStatusTone.blue),
            AppStatusChip('Cinza', AppStatusTone.gray),
            AppStatusChip('Marca', AppStatusTone.brand),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            const AppAvatar(name: 'Ana Lima', size: 48),
            const SizedBox(width: 12),
            const AppAvatar(name: 'Bruno', size: 32),
            const SizedBox(width: 12),
            const AppCountBadge(3),
            const SizedBox(width: 8),
            const AppCountBadge(120),
          ],
        ),
        const SizedBox(height: 20),
        const AppOfflineBanner(),
      ],
    ),
  );
}

class _Estados extends StatelessWidget {
  const _Estados();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppTopBar(title: 'Estados', showBack: true),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const AppOfflineBanner(),
        const AppEmpty(
          message: 'Nada na agenda de hoje.',
          icon: AppIcons.calendario,
          actionLabel: 'Ver agenda',
          onAction: _nop,
        ),
        AppErrorState(
          message: 'Não deu para carregar. Confira a internet e tente de novo.',
          onRetry: () {},
        ),
        const AppSkeleton.list(count: 3),
        const SizedBox(height: 12),
        const AppSkeleton.cards(count: 1),
      ],
    ),
  );
}

void _nop() {}

class _Icones extends StatelessWidget {
  const _Icones();
  static const _todos = <String, String>{
    'inicio': AppIcons.inicio,
    'modulos': AppIcons.modulos,
    'mapa': AppIcons.mapa,
    'sino': AppIcons.sino,
    'pessoa': AppIcons.pessoa,
    'carrinho': AppIcons.carrinho,
    'cartas': AppIcons.cartas,
    'busca': AppIcons.busca,
    'voltar': AppIcons.voltar,
    'direita': AppIcons.chevronDireita,
    'baixo': AppIcons.chevronBaixo,
    'cima': AppIcons.chevronCima,
    'mais': AppIcons.mais,
    'fechar': AppIcons.fechar,
    'check': AppIcons.check,
    'calendario': AppIcons.calendario,
    'externo': AppIcons.linkExterno,
    'lixeira': AppIcons.lixeira,
    'lapis': AppIcons.lapis,
    'camera': AppIcons.camera,
    'local': AppIcons.localizacao,
    'rota': AppIcons.rota,
    'pino': AppIcons.pino,
    'pausa': AppIcons.pausa,
    'play': AppIcons.play,
    'parar': AppIcons.parar,
    'alerta': AppIcons.alerta,
    'nuvem': AppIcons.nuvemCortada,
    'qr': AppIcons.qr,
    'telefone': AppIcons.telefone,
    'whatsapp': AppIcons.whatsapp,
    'pessoas': AppIcons.pessoas,
  };
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppTopBar(title: 'Ícones'),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in _todos.entries)
            SizedBox(
              width: 70,
              child: Column(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: AppIcon(e.value, size: 24, color: AppColors.primary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    e.key,
                    style: const TextStyle(fontSize: 10.5),
                    maxLines: 1,
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _AbreFolha extends StatelessWidget {
  const _AbreFolha(this.abrir);
  final void Function(BuildContext) abrir;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppTopBar(
      title: 'Casa em casa',
      showBack: true,
      bellCount: 2,
      onBell: () {},
    ),
    bottomNavigationBar: _barra(),
    body: Builder(
      builder: (c) => Center(
        child: AppButton.primary(label: 'Abrir', onPressed: () => abrir(c)),
      ),
    ),
  );
}

Future<void> _toca(WidgetTester t) async {
  await t.tap(find.text('Abrir'));
}

void main() {
  testWidgets('capturas do kit', (tester) async {
    await capturar(tester, 'inicio', const _Inicio());
    await capturar(
      tester,
      'inicio-360-escala13',
      const _Inicio(),
      size: const Size(360, 780),
      textScale: 1.3,
    );
    await capturar(tester, 'modulo', const _Modulo());
    await capturar(
      tester,
      'modulo-320',
      const _Modulo(),
      size: const Size(320, 640),
    );
    await capturar(tester, 'modulo-escala13', const _Modulo(), textScale: 1.3);
    await capturar(tester, 'botoes', const _Botoes());
    await capturar(tester, 'estados', const _Estados());
    await capturar(tester, 'icones', const _Icones());

    await capturar(
      tester,
      'folha-secoes',
      _AbreFolha(
        (c) => showAppSheet<void>(
          c,
          title: 'Casa em casa',
          builder: (ctx) => Column(
            children: [
              AppSheetGroup(
                label: 'Visão geral',
                children: [
                  AppSheetItem(label: 'Em aberto', onTap: () {}),
                  AppSheetItem(label: 'Conciliação', onTap: () {}),
                ],
              ),
              AppSheetGroup(
                label: 'Operação',
                children: [
                  AppSheetItem(label: 'Cartões', selected: true, onTap: () {}),
                  AppSheetItem(label: 'Mapa', onTap: () {}),
                ],
              ),
              AppSheetGroup(
                label: 'Planejamento',
                children: [
                  AppSheetItem(label: 'Calendário', onTap: () {}),
                  AppSheetItem(label: 'Saídas', onTap: () {}),
                  AppSheetItem(label: 'Grupos', onTap: () {}),
                ],
              ),
              AppSheetGroup(
                label: 'Relatórios',
                children: [
                  AppSheetItem(label: 'S-13-T', onTap: () {}),
                  AppSheetItem(
                    label: 'Exportar programação',
                    external: true,
                    onTap: () {},
                  ),
                  AppSheetItem(label: 'Estatísticas', onTap: () {}),
                ],
              ),
            ],
          ),
        ),
      ),
      antes: _toca,
    );

    await capturar(
      tester,
      'folha-novo',
      _AbreFolha(
        (c) => showAppSheet<void>(
          c,
          title: 'Novo',
          builder: (ctx) => Column(
            children: [
              AppSheetGroup(
                label: 'Casa em casa',
                children: [
                  AppSheetItem(
                    label: 'Nova saída de campo',
                    icon: AppIcons.pino,
                    arrow: true,
                    onTap: () {},
                  ),
                  AppSheetItem(
                    label: 'Novo cartão',
                    icon: AppIcons.mapa,
                    arrow: true,
                    onTap: () {},
                  ),
                ],
              ),
              AppSheetGroup(
                label: 'Carrinho',
                children: [
                  AppSheetItem(
                    label: 'Novo turno',
                    icon: AppIcons.carrinho,
                    arrow: true,
                    onTap: () {},
                  ),
                  AppSheetItem(
                    label: 'Apagar tudo',
                    icon: AppIcons.lixeira,
                    destructive: true,
                    onTap: () {},
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      antes: _toca,
    );

    await capturar(
      tester,
      'dialogo-confirmar',
      _AbreFolha(
        (c) => AppDialog.confirm(
          c,
          title: 'Apagar o cartão 1.001?',
          message: 'Isso não pode ser desfeito. As saídas já feitas continuam no histórico.',
          confirmLabel: 'Apagar',
          destructive: true,
        ),
      ),
      antes: _toca,
    );
    await capturar(
      tester,
      'dialogo-confirmar-escala13-320',
      _AbreFolha(
        (c) => AppDialog.confirm(
          c,
          title: 'Sair da conta?',
          message: 'Você precisará entrar de novo.',
          confirmLabel: 'Sair',
        ),
      ),
      size: const Size(320, 640),
      textScale: 1.3,
      antes: _toca,
    );
    await capturar(
      tester,
      'dialogo-texto',
      _AbreFolha(
        (c) => AppDialog.askText(
          c,
          title: 'Nome do grupo',
          label: 'Nome',
          initial: 'Grupo 4',
        ),
      ),
      antes: _toca,
    );
    await capturar(
      tester,
      'dialogo-aviso',
      _AbreFolha(
        (c) => AppDialog.notice(
          c,
          title: 'GPS fraco',
          message:
              'Alguns pontos foram descartados porque o sinal estava ruim.',
        ),
      ),
      antes: _toca,
    );
    await capturar(
      tester,
      'toast',
      _AbreFolha(
        (c) => showAppToast(
          c,
          'Cartão marcado como concluído.',
          tone: AppStatusTone.green,
          action: AppToastAction('Desfazer', () {}),
        ),
      ),
      antes: _toca,
    );

    await capturar(
      tester,
      'barra-mapa-99',
      Scaffold(
        backgroundColor: AppColors.background,
        bottomNavigationBar: _barra(
          selecionado: 'pend',
          pend: 120,
          centro: AppBarCenter.mapa,
        ),
      ),
      size: const Size(360, 400),
      textScale: 1.3,
    );
    await capturar(
      tester,
      'barra-vazio',
      Scaffold(
        backgroundColor: AppColors.background,
        bottomNavigationBar: _barra(
          selecionado: 'conta',
          centro: AppBarCenter.vazio,
        ),
      ),
      size: const Size(320, 400),
    );
  });
}
