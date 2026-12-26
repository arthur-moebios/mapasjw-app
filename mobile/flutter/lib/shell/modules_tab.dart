/// Módulos: busca, atalhos e a grade de módulos por bloco.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/qr/scan_and_open_qr.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'shell_data.dart';
import 'shell_models.dart';
import 'shell_widgets.dart';

class ModulesTab extends ConsumerWidget {
  const ModulesTab({
    required this.openModule,
    required this.mapRoute,
    super.key,
  });

  final void Function(ShellModule module) openModule;
  final String mapRoute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shellAsync = ref.watch(shellProvider);
    final shell = shellAsync.value;
    final app = ref.watch(mobileAppControllerProvider).value;

    final shortcuts = <Widget>[
      if (shell != null && shell.module('casa') != null ||
          (app?.canViewTerritories ?? false) ||
          (app?.canViewLetters ?? false))
        AppListRow(
          key: const ValueKey('atalho-mapa'),
          icon: AppIcons.mapa,
          title: 'Mapa',
          onTap: () => openItem(context, mapRoute, const {}, ''),
        ),
      if (app != null &&
          (app.canViewStreetCards || shell?.module('casa') != null))
        AppListRow(
          key: const ValueKey('atalho-qr'),
          icon: AppIcons.qr,
          title: 'Ler QR do cartão',
          onTap: () => scanAndOpenQr(context, ref),
        ),
      if (app != null && app.canRecordRoutes)
        AppListRow(
          key: const ValueKey('atalho-trajeto'),
          icon: AppIcons.rota,
          title: app.isTracking ? 'Trajeto em andamento' : 'Registrar trajeto',
          onTap: () => openItem(context, 'app.trajeto', const {}, ''),
        ),
      if (app != null && app.hasMyCartDay)
        AppListRow(
          key: const ValueKey('atalho-meu-dia'),
          icon: AppIcons.carrinho,
          iconTone: AppStatusTone.blue,
          title: 'Meu dia no carrinho',
          onTap: () =>
              openItem(context, 'cartas.meu-carrinho.conta', const {}, ''),
        ),
    ];

    return AppPage(
      title: 'Módulos',
      showBack: false,
      showBell: true,
      actions: const [SearchAction()],
      body: RefreshIndicator(
        onRefresh: () => ref.read(shellProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (shell == null && shellAsync.isLoading)
              const AppSkeleton.cards(count: 3)
            else if (shell == null)
              AppErrorState(
                message: 'Não consegui carregar os módulos.',
                onRetry: () => ref.invalidate(shellProvider),
              )
            else ...[
              _SearchField(
                onTap: () => openItem(context, 'app.busca', const {}, ''),
              ),
              for (final b in shell.blocks)
                if (b.modules.isNotEmpty) ...[
                  GroupLabel(b.label),
                  _Grid(b.modules, openModule),
                ],
              if (shell.modules.isEmpty)
                const AppEmpty(message: 'Nenhum módulo liberado para você.'),
              if (shortcuts.isNotEmpty) ...[
                const GroupLabel('Atalhos'),
                AppListCard(children: shortcuts),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Buscar',
    excludeSemantics: true,
    child: InkWell(
      key: const ValueKey('campo-busca'),
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.borderStrong),
        ),
        child: const Row(
          children: [
            AppIcon(AppIcons.busca, size: 18, color: AppColors.inkWeak),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Buscar telas, pessoas, cartões…',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, color: AppColors.inkWeak),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Grid extends StatelessWidget {
  const _Grid(this.modules, this.onOpen);

  final List<ShellModule> modules;
  final void Function(ShellModule) onOpen;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < modules.length; i += 2) {
      final second = i + 1 < modules.length ? modules[i + 1] : null;
      rows.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _Tile(modules[i], onOpen)),
                const SizedBox(width: 12),
                Expanded(
                  child: second == null
                      ? const SizedBox.shrink()
                      : _Tile(second, onOpen),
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

class _Tile extends StatelessWidget {
  const _Tile(this.module, this.onOpen);

  final ShellModule module;
  final void Function(ShellModule) onOpen;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: ValueKey('modulo-${module.key}'),
      onTap: () => onOpen(module),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: AppIcon(
              module.icon.isEmpty ? AppIcons.modulos : module.icon,
              size: 20,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            module.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.25,
              color: AppColors.ink,
            ),
          ),
          if (module.description.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              module.description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                height: 1.3,
                color: AppColors.inkMid,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
