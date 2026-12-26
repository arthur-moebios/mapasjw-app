/// Contratos entre a casca do app (barra de baixo, módulos) e as telas.
///
/// As telas não conhecem a casca: pedem para abrir uma rota do site (a casca
/// decide se há tela nativa ou se abre no navegador) e leem em que módulo estão.
library;

import 'package:flutter/widgets.dart';

/// Abas da barra de baixo.
enum ShellTab { home, modules, slot, account }

abstract interface class ShellNavigator {
  /// Abre uma rota do site pelo nome (`cartas.cec.mapa`), com os parâmetros da
  /// query. Sem tela nativa, abre [url] no navegador do aparelho.
  void openRoute(
    String route, {
    Map<String, String> params = const {},
    String? url,
  });

  void openTab(ShellTab tab);

  void openPending();
}

/// Fica acima dos navegadores das abas: toda tela do app enxerga.
class ShellScope extends InheritedWidget {
  const ShellScope({
    required this.navigator,
    required super.child,
    this.pendingCount,
    super.key,
  });

  final ShellNavigator navigator;

  /// null = a conta não tem pendências (sem sino); 0 = sino sem contador.
  final int? pendingCount;

  static ShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>();

  @override
  bool updateShouldNotify(ShellScope oldWidget) =>
      pendingCount != oldWidget.pendingCount ||
      navigator != oldWidget.navigator;
}

/// Envolve a tela de uma seção: diz o módulo, a seção e como trocar de seção.
/// Telas de detalhe (abertas por cima) não têm este escopo e mostram só o
/// próprio título com voltar.
class ModuleHost extends InheritedWidget {
  const ModuleHost({
    required this.moduleLabel,
    required this.sectionLabel,
    required super.child,
    this.onOpenSections,
    super.key,
  });

  final String moduleLabel;
  final String sectionLabel;

  /// Abre a folha de seções; null quando o módulo só tem uma.
  final VoidCallback? onOpenSections;

  static ModuleHost? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ModuleHost>();

  @override
  bool updateShouldNotify(ModuleHost oldWidget) =>
      moduleLabel != oldWidget.moduleLabel ||
      sectionLabel != oldWidget.sectionLabel ||
      onOpenSections != oldWidget.onOpenSections;
}
