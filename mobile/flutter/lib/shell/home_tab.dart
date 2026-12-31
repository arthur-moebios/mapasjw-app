/// Início: saudação, "Precisa de você", "Hoje", cartões de módulo e atalhos.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../location/distance.dart';
import '../location/ui/route_widgets.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'shell_data.dart';
import 'shell_models.dart';
import 'shell_scope.dart';
import 'shell_widgets.dart';

class HomeTab extends ConsumerWidget {
  const HomeTab({required this.openModule, super.key});

  final void Function(ShellModule module) openModule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(homeProvider);
    final shell = ref.watch(shellProvider).value;
    final app = ref.watch(mobileAppControllerProvider).value;
    final data = home.value;

    return AppPage(
      title: 'Início',
      showBack: false,
      showBell: true,
      actions: const [SearchAction()],
      body: RefreshIndicator(
        onRefresh: () => refreshShellData(ref),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            if (data == null && home.isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: AppSkeleton.cards(count: 3),
              )
            else if (data == null)
              AppErrorState(
                message: 'Não consegui carregar o início.',
                onRetry: () => ref.invalidate(homeProvider),
              )
            else ...[
              _Greeting(data),
              if (app != null && app.routeInterrupted) ...[
                const SizedBox(height: 16),
                const _InterruptedRoute(),
              ],
              // Mesma ordem do site: mapa (quem não administra), trabalho do
              // grupo (responsável) e só depois os cartões.
              if (!data.manager && _hasLettersMap(shell)) ...[
                const SizedBox(height: 16),
                _BrandShortcut(
                  key: const ValueKey('atalho-mapa'),
                  icon: AppIcons.mapa,
                  title: 'Abrir o mapa',
                  subtitle: 'Onde você está e os territórios em volta',
                  onTap: () => openItem(context, 'cartas.map', const {}, ''),
                ),
              ],
              if (data.myGroups.isNotEmpty) ...[
                const SizedBox(height: 16),
                _BrandShortcut(
                  key: const ValueKey('atalho-grupo'),
                  icon: AppIcons.pessoas,
                  title: 'Atualizar o trabalho do grupo',
                  subtitle:
                      '${data.myGroups.map((g) => g.name).join(' · ')} · marque as ruas trabalhadas',
                  onTap: () => openItem(
                    context,
                    'cartas.cec.meu-grupo',
                    data.myGroups.length == 1
                        ? {'group': '${data.myGroups.first.id}'}
                        : const {},
                    '',
                  ),
                ),
              ],
              if (shell?.hasPending ?? false) ...[
                const SizedBox(height: 16),
                _PendingCard(data),
              ],
              const SizedBox(height: 16),
              _TodayCard(data.today),
              // Com o trajeto interrompido, o cartão do topo já oferece
              // continuar ou encerrar: não repete a ação aqui.
              if (app != null &&
                  app.canRecordRoutes &&
                  !app.routeInterrupted) ...[
                const SizedBox(height: 16),
                _BrandShortcut(
                  key: const ValueKey('atalho-trajeto'),
                  icon: AppIcons.rota,
                  title: _routeTitle(app),
                  subtitle: _routeSubtitle(app, data.myOuting),
                  onTap: () => openItem(context, 'app.trajeto', const {}, ''),
                ),
              ],
              if (data.cards.isNotEmpty) ...[
                const SizedBox(height: 16),
                _CardsGrid(data.cards),
              ],
              ..._shortcuts(context, ref, data, app),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _shortcuts(
    BuildContext context,
    WidgetRef ref,
    HomeData data,
    MobileAppState? app,
  ) {
    final rows = <Widget>[];
    final myDay = data.myDay;
    if ((myDay?.linked ?? false) || (app?.hasMyCartDay ?? false)) {
      rows.add(
        AppListRow(
          key: const ValueKey('atalho-meu-dia'),
          icon: AppIcons.carrinho,
          iconTone: AppStatusTone.blue,
          title: 'Meu dia no carrinho',
          subtitle:
              _myDayLine(myDay) ??
              ((app?.myCartDay?.hasShiftToday ?? false)
                  ? 'Você tem turno hoje'
                  : null),
          onTap: () =>
              openItem(context, 'cartas.meu-carrinho.conta', const {}, ''),
        ),
      );
    }
    if (rows.isEmpty) return const [];
    return [const SizedBox(height: 16), AppListCard(children: rows)];
  }

  String _routeTitle(MobileAppState app) {
    if (!app.isTracking) return 'Registrar trajeto';
    return app.isRoutePaused ? 'Trajeto pausado' : 'Trajeto em andamento';
  }

  /// Em andamento: distância e tempo ao vivo; parado, a saída da pessoa
  /// (quando ela dirige uma hoje) ou a explicação do que o trajeto faz.
  String _routeSubtitle(MobileAppState app, MyOuting? outing) {
    if (app.isTracking) {
      if (app.routeMeters > 0 || app.routeActiveSeconds > 0) {
        return '${formatDistance(app.routeMeters)} · '
            '${formatMinutes(liveRouteSeconds(app))}';
      }
      return 'Toque para ver o mapa';
    }
    if (outing != null) return outing.subtitle;
    return 'Grava o caminho e reconhece os cartões';
  }

  String? _myDayLine(HomeMyDay? d) {
    if (d == null) return null;
    if (d.hasShiftToday) return 'Você tem turno hoje';
    final n = d.nextShift;
    if (n == null) return 'Sem turnos marcados';
    final date = '${n['date'] ?? ''}'.split('-');
    final label = date.length == 3 ? '${date[2]}/${date[1]}' : '';
    return 'Próximo: $label · ${n['start'] ?? ''}'
        '${'${n['spot'] ?? ''}'.isEmpty ? '' : ' · ${n['spot']}'}';
  }
}

bool _hasLettersMap(ShellData? shell) =>
    shell?.modules.any((m) => m.sections.any((s) => s.route == 'cartas.map')) ??
    false;

/// Atalho grande na cor da marca (o mesmo do Início do site).
class _BrandShortcut extends StatelessWidget {
  const _BrandShortcut({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    super.key,
  });

  final String icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      boxShadow: [
        BoxShadow(
          color: AppColors.primary.withValues(alpha: .22),
          offset: const Offset(0, 6),
          blurRadius: 18,
        ),
      ],
    ),
    child: Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: AppIcon(icon, size: 26, color: Colors.white),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.3,
                        color: Colors.white.withValues(alpha: .85),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const AppIcon(
                AppIcons.chevronDireita,
                size: 20,
                color: Colors.white,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Greeting extends StatelessWidget {
  const _Greeting(this.data);

  final HomeData data;

  @override
  Widget build(BuildContext context) {
    final name = data.firstName.isEmpty ? '' : ', ${data.firstName}';
    final n = data.pendingTotal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${data.greeting}$name',
          style: const TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w800,
            height: 1.2,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text.rich(
          TextSpan(
            style: const TextStyle(
              fontSize: 15,
              height: 1.35,
              color: AppColors.inkMid,
            ),
            children: [
              TextSpan(text: data.dateLabel),
              if (n > 0) ...[
                const TextSpan(text: ' · '),
                TextSpan(
                  text: '$n',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.amber,
                  ),
                ),
                TextSpan(
                  text: n == 1
                      ? ' coisa precisa de você'
                      : ' coisas precisam de você',
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard(this.data);

  final HomeData data;

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.maybeOf(context)?.navigator;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCardHeader(
            'Precisa de você',
            linkLabel: data.pendingTotal > 0
                ? 'Ver todas (${data.pendingTotal})'
                : null,
            onLink: shell?.openPending,
          ),
          if (data.pending.isEmpty)
            const AppEmpty(message: 'Tudo em dia por aqui.', compact: true)
          else
            for (final (i, p) in data.pending.take(3).indexed) ...[
              if (i > 0) const Divider(height: 1),
              PendingRow(
                p,
                onTap: () => openItem(context, p.route, p.params, p.url),
              ),
            ],
        ],
      ),
    );
  }
}

AppStatusTone _typeTone(String type) => switch (type) {
  'Campo' => AppStatusTone.green,
  'Reuniões' => AppStatusTone.amber,
  _ => AppStatusTone.blue,
};

class _TodayCard extends StatelessWidget {
  const _TodayCard(this.items);

  final List<TodayItem> items;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const ValueKey('cartao-hoje'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppCardHeader('Hoje', divider: false),
          if (items.isEmpty)
            const AppEmpty(
              message: 'Nada na agenda de hoje.',
              icon: AppIcons.calendario,
              compact: true,
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 16),
              child: Column(
                children: [
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _TodayRow(item),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TodayRow extends StatelessWidget {
  const _TodayRow(this.item);

  final TodayItem item;

  @override
  Widget build(BuildContext context) {
    final tone = AppToneColors.of(_typeTone(item.type));
    final tappable = item.route.isNotEmpty && !item.empty;
    final box = Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppColors.graySoft.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(10),
        border: Border(left: BorderSide(color: tone.fg, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: item.empty ? AppColors.inkWeak : AppColors.ink,
                  ),
                ),
              ),
              if (item.mine) ...[
                const SizedBox(width: 8),
                const AppStatusChip('Você', AppStatusTone.blue),
              ],
            ],
          ),
          if (item.detail.isNotEmpty)
            Text(
              item.detail,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.3,
                color: AppColors.inkMid,
              ),
            ),
        ],
      ),
    );
    return Opacity(
      opacity: item.past ? .55 : 1,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 50,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                item.time,
                style: const TextStyle(fontSize: 14, color: AppColors.inkMid),
              ),
            ),
          ),
          Expanded(
            child: tappable
                ? InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () =>
                        openItem(context, item.route, item.params, item.url),
                    child: box,
                  )
                : box,
          ),
        ],
      ),
    );
  }
}

class _CardsGrid extends StatelessWidget {
  const _CardsGrid(this.cards);

  final List<HomeCard> cards;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += 2) {
      final second = i + 1 < cards.length ? cards[i + 1] : null;
      rows.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _ModuleCard(cards[i])),
                const SizedBox(width: 12),
                Expanded(
                  child: second == null
                      ? const SizedBox.shrink()
                      : _ModuleCard(second),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard(this.card);

  final HomeCard card;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: ValueKey('cartao-${card.key}'),
      onTap: () => openItem(context, card.route, card.params, card.url),
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            card.module.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: AppColors.inkWeak,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              card.number,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w800,
                height: 1.1,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Expanded(
            child: Text(
              card.caption,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.3,
                color: AppColors.inkMid,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Abrir',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              SizedBox(width: 2),
              AppIcon(
                AppIcons.chevronDireita,
                size: 14,
                color: AppColors.primary,
                strokeWidth: 2.2,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Trajeto que ficou aberto (app fechado, serviço morto): continuar ou encerrar.
class _InterruptedRoute extends ConsumerStatefulWidget {
  const _InterruptedRoute();

  @override
  ConsumerState<_InterruptedRoute> createState() => _InterruptedRouteState();
}

class _InterruptedRouteState extends ConsumerState<_InterruptedRoute> {
  bool _busy = false;

  Future<void> _continue() async {
    setState(() => _busy = true);
    final outcome = await ref
        .read(mobileAppControllerProvider.notifier)
        .continueInterruptedRoute();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!outcome.ok) {
      showAppToast(context, outcome.message!, tone: AppStatusTone.red);
    }
  }

  Future<void> _finish() async {
    final ok = await AppDialog.confirm(
      context,
      title: 'Encerrar o trajeto?',
      message: 'Os pontos gravados serão enviados e o trajeto será fechado.',
      confirmLabel: 'Encerrar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final error = await ref
        .read(mobileAppControllerProvider.notifier)
        .finishInterruptedRoute();
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) showAppToast(context, error, tone: AppStatusTone.red);
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const ValueKey('trajeto-interrompido'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              AppIcon(AppIcons.alerta, size: 22, color: AppColors.amber),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Trajeto interrompido',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'O app fechou com um trajeto aberto. Continue de onde parou ou encerre.',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.35,
              color: AppColors.inkMid,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton.primary(
                  label: 'Continuar',
                  loading: _busy,
                  expand: true,
                  onPressed: _continue,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton.secondary(
                  label: 'Encerrar',
                  expand: true,
                  onPressed: _busy ? null : _finish,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
