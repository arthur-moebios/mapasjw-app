/// Busca: campo, resultado enquanto digita (espera de 250 ms), telas primeiro.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/ui.dart';
import 'shell_data.dart';
import 'shell_models.dart';
import 'shell_scope.dart';
import 'shell_widgets.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _timer;
  String _query = '';
  List<SearchResult> _results = const [];
  bool _loading = false;
  String? _error;
  int _seq = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _timer?.cancel();
    final q = text.trim();
    setState(() {
      _query = q;
      _error = null;
      if (q.length < 2) {
        _results = const [];
        _loading = false;
      }
    });
    if (q.length < 2) return;
    _timer = Timer(const Duration(milliseconds: 250), () => _run(q));
  }

  Future<void> _run(String q) async {
    final seq = ++_seq;
    setState(() => _loading = true);
    try {
      final found = await searchShell(ref, q);
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = found;
        _loading = false;
      });
    } on Object catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        _error = shellErrorMessage(e);
      });
    }
  }

  void _open(SearchResult r) {
    final scope = ShellScope.maybeOf(context)?.navigator;
    var params = r.params;
    if (params.isEmpty && r.id != null) {
      params = switch (r.type) {
        'street_card' => {'ruaCartao': '${r.id}'},
        'territory' => {'condominium': '${r.id}'},
        _ => params,
      };
    }
    Navigator.of(context).pop();
    scope?.openRoute(r.route, params: params, url: r.url);
  }

  static const _titles = {
    'screen': 'Telas',
    'person': 'Pessoas',
    'territory': 'Territórios',
    'street_card': 'Cartões de rua',
    'spot': 'Pontos do carrinho',
  };
  static const _icons = {
    'screen': AppIcons.modulos,
    'person': AppIcons.pessoa,
    'territory': AppIcons.cartas,
    'street_card': AppIcons.mapa,
    'spot': AppIcons.carrinho,
  };

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<SearchResult>>{};
    for (final r in _results) {
      groups.putIfAbsent(r.type, () => []).add(r);
    }
    final order = [
      for (final t in _titles.keys)
        if (groups.containsKey(t)) t,
      for (final t in groups.keys)
        if (!_titles.containsKey(t)) t,
    ];
    return AppPage(
      title: 'Buscar',
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          TextField(
            key: const ValueKey('campo-texto-busca'),
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: _changed,
            decoration: const InputDecoration(
              hintText: 'Buscar telas, pessoas, cartões…',
              prefixIcon: Padding(
                padding: EdgeInsets.all(13),
                child: AppIcon(AppIcons.busca, size: 20),
              ),
            ),
          ),
          if (_error != null)
            AppErrorState(message: _error!, onRetry: () => _run(_query))
          else if (_loading && _results.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: AppSkeleton.list(count: 3),
            )
          else if (_query.length >= 2 && _results.isEmpty && !_loading)
            const AppEmpty(message: 'Nada encontrado.')
          else if (_query.length < 2) ...[
            if (ref.watch(shellProvider).value?.modules.isNotEmpty ??
                false) ...[
              const GroupLabel('Ir para'),
              AppListCard(
                margin: EdgeInsets.zero,
                children: [
                  for (final m in ref.watch(shellProvider).value!.modules)
                    AppListRow(
                      key: ValueKey('ir-para-${m.key}'),
                      icon: m.icon.isEmpty ? AppIcons.modulos : m.icon,
                      title: m.label,
                      subtitle: m.description.isEmpty ? null : m.description,
                      onTap: () {
                        final scope = ShellScope.maybeOf(context)?.navigator;
                        Navigator.of(context).pop();
                        scope?.openRoute(m.route, params: m.params, url: m.url);
                      },
                    ),
                ],
              ),
            ],
          ] else
            for (final t in order) ...[
              GroupLabel(_titles[t] ?? 'Outros'),
              AppListCard(
                margin: EdgeInsets.zero,
                children: [
                  for (final r in groups[t]!)
                    AppListRow(
                      key: ValueKey(
                        'resultado-${r.type}-${r.route}-${r.id ?? r.title}',
                      ),
                      icon: _icons[r.type] ?? AppIcons.busca,
                      title: r.title,
                      subtitle: r.detail.isEmpty ? null : r.detail,
                      onTap: () => _open(r),
                    ),
                ],
              ),
            ],
        ],
      ),
    );
  }
}
