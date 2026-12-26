/// Página de um módulo: a tela da seção atual dentro de [ModuleHost]. O título
/// da seção abre a folha com todas as seções; trocar de seção substitui o
/// conteúdo no lugar, sem empilhar.
library;

import 'package:flutter/material.dart';

import '../ui/ui.dart';
import 'native_routes.dart';
import 'shell_models.dart';
import 'shell_scope.dart';

/// Seção em que um módulo abre: a da rota principal se for nativa; senão a
/// primeira nativa. null = nenhuma tela nativa (abrir no navegador).
ShellLink? entrySection(ShellModule module) {
  final all = module.sections;
  final found = findSection(module, module.route, module.params);
  final main =
      found ??
      ShellLink(
        label: module.label,
        route: module.route,
        params: module.params,
        url: module.url,
      );
  if (hasNativeScreen(main.route, main.params)) return main;
  for (final s in all) {
    if (hasNativeScreen(s.route, s.params)) return s;
  }
  return null;
}

/// Rotas que o servidor manda no módulo mas cuja seção tem outro nome.
const _equivalentes = {
  'cartas.cec.cartoes.index': 'cartas.cec.ruas.index',
  'cartas.users.index': 'cartas.pessoas.index',
};

(String, Map<String, String>) _canon(String route, Map<String, String> p) {
  final r = _equivalentes[route] ?? route;
  if (r == 'cartas.prog.index' && !p.containsKey('tipo')) {
    return (r, {...p, 'tipo': 'reunioes'});
  }
  return (r, p);
}

/// A seção do módulo que corresponde a [route] (com as equivalências acima).
ShellLink? findSection(
  ShellModule module,
  String route,
  Map<String, String> params,
) {
  final want = _canon(route, params);
  for (final s in module.sections) {
    final have = _canon(s.route, s.params);
    if (have.$1 == want.$1 && _sameParams(have.$2, want.$2)) return s;
  }
  // Parâmetros extras do pedido (ex.: dia): vale a seção da mesma rota.
  for (final s in module.sections) {
    final have = _canon(s.route, s.params);
    if (have.$1 == want.$1 &&
        have.$2.entries.every((e) => want.$2[e.key] == e.value)) {
      return s;
    }
  }
  return null;
}

/// `secao-<rota>`; com parâmetros, `secao-<rota>?a=1&b=2` (rotas repetidas).
String _sectionKey(ShellLink s) {
  if (s.params.isEmpty) return 'secao-${s.route}';
  final keys = s.params.keys.toList()..sort();
  return 'secao-${s.route}?${keys.map((k) => '$k=${s.params[k]}').join('&')}';
}

bool _sameParams(Map<String, String> a, Map<String, String> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

class ModulePage extends StatefulWidget {
  const ModulePage({
    required this.module,
    required this.section,
    required this.onOpenExternal,
    this.extraParams = const {},
    super.key,
  });

  /// Parâmetros do pedido (ex.: `dia`) que valem só para a primeira tela.
  final Map<String, String> extraParams;

  final ShellModule module;
  final ShellLink section;

  /// Abre no navegador do aparelho.
  final void Function(String url) onOpenExternal;

  @override
  State<ModulePage> createState() => _ModulePageState();
}

class _ModulePageState extends State<ModulePage> {
  late ShellLink _current = widget.section;
  late Map<String, String> _extra = widget.extraParams;

  Future<void> _sheet() async {
    final picked = await showAppSheet<ShellLink>(
      context,
      title: widget.module.label,
      builder: (ctx) => Column(
        children: [
          for (final g in widget.module.groups)
            AppSheetGroup(
              label: g.title,
              children: [
                for (final s in g.sections)
                  AppSheetItem(
                    key: ValueKey(_sectionKey(s)),
                    label: s.label,
                    selected:
                        s.route == _current.route &&
                        _sameParams(s.params, _current.params),
                    external: !hasNativeScreen(s.route, s.params),
                    onTap: () => Navigator.of(ctx).pop(s),
                  ),
              ],
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    if (!hasNativeScreen(picked.route, picked.params)) {
      widget.onOpenExternal(picked.url);
      return;
    }
    setState(() {
      _current = picked;
      _extra = const {};
    });
  }

  @override
  Widget build(BuildContext context) {
    final child =
        nativeScreen(_current.route, {..._current.params, ..._extra}) ??
        const SizedBox();
    return ModuleHost(
      moduleLabel: widget.module.label,
      sectionLabel: _current.label,
      onOpenSections: widget.module.sections.length > 1 ? _sheet : null,
      child: KeyedSubtree(
        key: ValueKey('${_current.route}|${_current.params}'),
        child: child,
      ),
    );
  }
}
