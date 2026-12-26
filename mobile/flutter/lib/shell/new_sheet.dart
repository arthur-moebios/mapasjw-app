/// Folha "Novo": ações do servidor, com o grupo "Em campo" no topo.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../screens/map_point_sheets.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'native_routes.dart';
import 'shell_models.dart';

typedef OpenRoute = void Function(
  String route, {
  Map<String, String> params,
  String? url,
});

Future<void> showNewSheet(
  BuildContext context,
  WidgetRef ref,
  ShellData? shell, {
  required OpenRoute openRoute,
}) async {
  final app = ref.read(mobileAppControllerProvider).value;
  final canRoute = app != null && app.canRecordRoutes;
  final canPoint = app != null && app.canManageMapPoints;
  List<Widget> field(BuildContext ctx) => [
    if (canRoute)
      AppSheetItem(
        key: const ValueKey('novo-trajeto'),
        label: 'Registrar trajeto',
        icon: AppIcons.rota,
        arrow: true,
        onTap: () => Navigator.of(ctx).pop('trajeto'),
      ),
    if (canPoint)
      AppSheetItem(
        key: const ValueKey('novo-ponto'),
        label: 'Marcar ponto no mapa',
        icon: AppIcons.pino,
        arrow: true,
        onTap: () => Navigator.of(ctx).pop('ponto'),
      ),
  ];
  final picked = await showAppSheet<Object>(
    context,
    title: 'Novo',
    builder: (ctx) => Column(
      children: [
        if (canRoute || canPoint)
          AppSheetGroup(label: 'Em campo', children: field(ctx)),
        for (final g in shell?.actions ?? const <ShellActionGroup>[])
          if (g.items.isNotEmpty)
            AppSheetGroup(
              label: g.label,
              children: [
                for (final a in g.items)
                  AppSheetItem(
                    key: ValueKey('novo-${a.route}'),
                    label: a.label,
                    arrow: hasNativeScreen(a.route, a.params),
                    external: !hasNativeScreen(a.route, a.params),
                    onTap: () => Navigator.of(ctx).pop(a),
                  ),
              ],
            ),
        if (!canRoute && !canPoint && (shell?.actions.isEmpty ?? true))
          const AppEmpty(message: 'Nada para criar por aqui.', compact: true),
      ],
    ),
  );
  if (!context.mounted || picked == null) return;
  if (picked == 'trajeto') {
    openRoute('app.trajeto');
  } else if (picked == 'ponto') {
    await addMapPointAtCurrentLocation(context, ref);
  } else if (picked is ShellLink) {
    openRoute(picked.route, params: picked.params, url: picked.url);
  }
}
