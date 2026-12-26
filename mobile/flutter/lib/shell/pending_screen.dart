/// Pendências: contagem, filtro por módulo e lista com ícone e tom do servidor.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/ui.dart';
import 'shell_data.dart';
import 'shell_widgets.dart';

class PendingScreen extends ConsumerStatefulWidget {
  const PendingScreen({this.root = false, super.key});

  /// Raiz de aba (sem voltar).
  final bool root;

  @override
  ConsumerState<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends ConsumerState<PendingScreen> {
  String _module = '';

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(pendingProvider);
    final value = data.value;
    return AppPage(
      title: 'Pendências',
      showBack: !widget.root,
      subtitle: value == null
          ? null
          : value.total == 0
          ? null
          : '${value.total} ${value.total == 1 ? 'coisa precisa' : 'coisas precisam'} de você',
      body: RefreshIndicator(
        onRefresh: () => ref.read(pendingProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(0, 4, 0, 24),
          children: [
            if (value == null && data.isLoading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: AppSkeleton.list(count: 4),
              )
            else if (value == null)
              AppErrorState(
                message: 'Não consegui carregar as pendências.',
                onRetry: () => ref.invalidate(pendingProvider),
              )
            else ...[
              if (value.modules.length > 1)
                AppFilterBar<String>(
                  options: [
                    AppFilterOption('', 'Todas', count: value.total),
                    for (final m in value.modules)
                      AppFilterOption(m.key, m.label, count: m.count),
                  ],
                  selected: _module,
                  onChanged: (v) => setState(() => _module = v),
                ),
              Builder(
                builder: (context) {
                  final items = [
                    for (final i in value.items)
                      if (_module.isEmpty || i.moduleKey == _module) i,
                  ];
                  if (items.isEmpty) {
                    return const AppEmpty(message: 'Tudo em dia por aqui.');
                  }
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: AppListCard(
                      children: [
                        for (final i in items)
                          PendingRow(
                            i,
                            onTap: () =>
                                openItem(context, i.route, i.params, i.url),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
