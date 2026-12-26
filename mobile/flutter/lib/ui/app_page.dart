/// Página do app. Toda tela usa esta peça no lugar de `Scaffold` + `AppBar`.
///
/// Dentro de um módulo (há [ModuleHost]): barra de topo com voltar, nome do
/// módulo e sino; abaixo, o nome da seção com o chevron que troca de seção.
/// Tela de detalhe (sem [ModuleHost]): barra de topo com voltar e [title].
///
/// Uso: `AppPage(title: 'Cartões de rua', subtitle: '110 cartões', body: ...)`.
library;

import 'package:flutter/material.dart';

import '../shell/shell_scope.dart';
import '../theme/app_colors.dart';
import 'app_top_bar.dart';
import 'section_title.dart';

class AppPage extends StatelessWidget {
  const AppPage({
    required this.title,
    required this.body,
    this.subtitle,
    this.actions = const <Widget>[],
    this.trailing,
    this.footer,
    this.showBack = true,
    this.showBell = false,
    this.resizeToAvoidBottomInset = true,
    super.key,
  });

  /// Título de quando a tela é aberta por cima de outra (detalhe). Dentro de um
  /// módulo vale o nome da seção.
  final String title;
  final Widget body;

  /// Uma linha curta sob o título ("110 cartões"); no detalhe, sob a barra.
  final String? subtitle;

  /// Ícones da barra de topo.
  final List<Widget> actions;

  /// Botão ao lado do título da seção ("PDF", "Designar").
  final Widget? trailing;

  /// Barra fixa embaixo (salvar, enviar). Já respeita a área segura.
  final Widget? footer;

  /// Raiz de aba não tem voltar.
  final bool showBack;

  /// Sino também fora de um módulo (raiz das abas).
  final bool showBell;
  final bool resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    final host = ModuleHost.maybeOf(context);
    final shell = ShellScope.maybeOf(context);
    final bell = host != null || showBell;

    return Scaffold(
      backgroundColor: AppColors.background,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      appBar: AppTopBar(
        title: host?.moduleLabel ?? title,
        showBack: showBack && (Navigator.maybeOf(context)?.canPop() ?? false),
        bellCount: bell ? shell?.pendingCount : null,
        onBell: shell?.navigator.openPending,
        actions: actions,
      ),
      body: SafeArea(
        top: false,
        bottom: footer == null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (host != null)
              SectionTitle(
                key: const ValueKey('titulo-secao'),
                host.sectionLabel,
                onTap: host.onOpenSections,
                subtitle: subtitle,
                trailing: trailing,
              )
            else if (subtitle != null || trailing != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        subtitle ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.inkMid,
                        ),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ),
            Expanded(child: body),
          ],
        ),
      ),
      bottomNavigationBar: footer == null
          ? null
          : DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: footer,
                ),
              ),
            ),
    );
  }
}
