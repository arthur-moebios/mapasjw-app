/// Permissão de localização em passos claros: uma folha por problema, com UM
/// botão que resolve. Ao voltar dos ajustes confere de novo e segue sozinho.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ui/ui.dart';
import '../location_access.dart';
import '../my_location.dart';

/// Quanto esperar a pessoa voltar dos ajustes antes de conferir mesmo assim.
Duration settingsReturnTimeout = const Duration(minutes: 10);

class _Help {
  const _Help(this.icon, this.title, this.text, this.action);

  final String icon;
  final String title;
  final String text;
  final String action;
}

_Help _helpFor(LocationIssue issue) => switch (issue) {
  LocationIssue.serviceOff => const _Help(
    AppIcons.localizacao,
    'Ligue a localização',
    'O GPS do aparelho está desligado. Ligue-o e volte para o Mapas JW.',
    'Ligar a localização',
  ),
  LocationIssue.deniedForever => const _Help(
    AppIcons.alerta,
    'Localização bloqueada',
    'O acesso foi negado antes. Nos ajustes, toque em Localização e escolha “Durante o uso”.',
    'Abrir ajustes',
  ),
  LocationIssue.approximate => const _Help(
    AppIcons.pino,
    'Precisamos da localização precisa',
    'Com a localização aproximada o app não consegue desenhar o caminho certo.',
    'Permitir precisa',
  ),
  _ => const _Help(
    AppIcons.pino,
    'Permitir a localização',
    'O Mapas JW usa a sua posição para mostrar onde você está e registrar o trajeto, só enquanto o app estiver em uso.',
    'Permitir',
  ),
};

/// Mostra a folha do problema [issue]. Se a pessoa tocar no botão, faz o que
/// resolve (pedir, abrir ajustes…), espera ela voltar e confere de novo.
/// Devolve `true` se a localização ficou liberada.
Future<bool> showLocationHelp(
  BuildContext context,
  LocationIssue issue, {
  bool precise = false,
  LocationAccess? access,
}) async {
  if (issue == LocationIssue.none) return true;
  final location =
      access ??
      ProviderScope.containerOf(
        context,
        listen: false,
      ).read(locationAccessProvider);
  final help = _helpFor(issue);

  final accepted = await showAppSheet<bool>(
    context,
    builder: (ctx) => Padding(
      key: const ValueKey('localizacao-ajuda'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: issue == LocationIssue.deniedForever
                    ? AppColors.amberSoft
                    : AppColors.primarySoft,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: AppIcon(
                help.icon,
                size: 28,
                color: issue == LocationIssue.deniedForever
                    ? AppColors.amber
                    : AppColors.primary,
                strokeWidth: 2,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            help.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            help.text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14.5,
              height: 1.4,
              color: AppColors.inkMid,
            ),
          ),
          const SizedBox(height: 18),
          AppButton.primary(
            key: const ValueKey('localizacao-ajuda-acao'),
            label: help.action,
            expand: true,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
          const SizedBox(height: 4),
          AppButton.quiet(
            key: const ValueKey('localizacao-ajuda-depois'),
            label: 'Agora não',
            expand: true,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ],
      ),
    ),
  );
  if (accepted != true) return false;
  return _resolve(location!, issue, precise: precise);
}

/// Faz a ação que resolve [issue] e confere de novo.
Future<bool> _resolve(
  LocationAccess access,
  LocationIssue issue, {
  required bool precise,
}) async {
  switch (issue) {
    case LocationIssue.denied:
      return _isOk(await access.ensure(precise: precise), precise);
    case LocationIssue.approximate:
      final again = await access.ensure(precise: true);
      if (again != LocationIssue.approximate) return _isOk(again, precise);
      return _viaSettings(access, issue, precise);
    case LocationIssue.serviceOff:
    case LocationIssue.deniedForever:
    case LocationIssue.none:
      return _viaSettings(access, issue, precise);
  }
}

Future<bool> _viaSettings(
  LocationAccess access,
  LocationIssue issue,
  bool precise,
) async {
  final returned = _nextResume();
  final opened = await access.openSettings(issue);
  if (!opened) return false;
  await returned.timeout(settingsReturnTimeout, onTimeout: () {});
  // Confere de novo; se já deu certo, a ação da pessoa continua sozinha.
  return _isOk(await access.check(), precise);
}

bool _isOk(LocationIssue issue, bool precise) =>
    issue == LocationIssue.none ||
    (!precise && issue == LocationIssue.approximate);

/// Completa na próxima vez que o app voltar para a tela.
Future<void> _nextResume() {
  final done = Completer<void>();
  final observer = _ResumeWatcher(done);
  WidgetsBinding.instance.addObserver(observer);
  return done.future.whenComplete(
    () => WidgetsBinding.instance.removeObserver(observer),
  );
}

class _ResumeWatcher with WidgetsBindingObserver {
  _ResumeWatcher(this.done);

  final Completer<void> done;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !done.isCompleted) {
      done.complete();
    }
  }
}

/// Qualquer tela chama isto antes de usar a posição. Se já está tudo certo,
/// devolve `true` sem mostrar nada; senão abre a folha do problema e, depois
/// de resolvido, devolve `true` para a tela continuar o que a pessoa pediu.
Future<bool> ensureLocation(
  BuildContext context,
  WidgetRef ref, {
  bool precise = false,
}) async {
  final access = ref.read(locationAccessProvider);
  final issue = await access.check();
  if (_isOk(issue, precise)) return true;
  if (!context.mounted) return false;
  return showLocationHelp(context, issue, precise: precise, access: access);
}
