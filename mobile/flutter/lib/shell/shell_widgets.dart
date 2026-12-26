/// Peças pequenas compartilhadas pelas telas da casca.
library;

import 'package:flutter/material.dart';

import '../ui/ui.dart';
import 'shell_models.dart';
import 'shell_scope.dart';

AppStatusTone toneOf(String tone) => switch (tone) {
  'red' || 'vermelho' => AppStatusTone.red,
  'blue' || 'azul' => AppStatusTone.blue,
  'green' || 'verde' => AppStatusTone.green,
  _ => AppStatusTone.amber,
};

/// Linha de pendência: ícone e tom do servidor, módulo em chip, seta.
class PendingRow extends StatelessWidget {
  const PendingRow(this.item, {required this.onTap, super.key});

  final PendingItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppListRow(
    icon: item.icon.isEmpty ? AppIcons.alerta : item.icon,
    iconTone: toneOf(item.tone),
    title: item.title,
    subtitle: item.detail.isEmpty ? null : item.detail,
    onTap: onTap,
  );
}

void openItem(
  BuildContext context,
  String route,
  Map<String, String> params,
  String url,
) =>
    ShellScope.maybeOf(context)?.navigator
        .openRoute(route, params: params, url: url);

/// Rótulo de grupo em caixa alta.
class GroupLabel extends StatelessWidget {
  const GroupLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 16, 8),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        color: AppColors.inkWeak,
      ),
    ),
  );
}

/// Botão de busca da barra de topo.
class SearchAction extends StatelessWidget {
  const SearchAction({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('acao-busca'),
    tooltip: 'Buscar',
    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    onPressed: () =>
        ShellScope.maybeOf(context)?.navigator.openRoute('app.busca'),
    icon: const AppIcon(AppIcons.busca, size: 22, color: AppColors.ink),
  );
}
