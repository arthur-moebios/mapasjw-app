import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'my_cart_identify_screen.dart';

/// Moldura das telas de entrada e de espera (login, conta em espera, sem
/// conexão): logo, título, texto curto e as ações.
class EntryFrame extends StatelessWidget {
  const EntryFrame({
    required this.icon,
    required this.title,
    required this.children,
    this.subtitle,
    super.key,
  });

  final String icon;
  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      alignment: Alignment.center,
                      child: AppIcon(icon, size: 32, color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                      color: AppColors.ink,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.4,
                        color: AppColors.inkMid,
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Aviso em cartão (erro em vermelho, informação em cinza).
class EntryNote extends StatelessWidget {
  const EntryNote(this.message, {this.error = false, this.icon, super.key});

  final String message;
  final bool error;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final tone = AppToneColors.of(
      error ? AppStatusTone.red : AppStatusTone.gray,
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(
            icon ?? (error ? AppIcons.alerta : AppIcons.pino),
            size: 20,
            color: tone.fg,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 14, height: 1.4, color: tone.fg),
            ),
          ),
        ],
      ),
    );
  }
}

class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key, required this.state});

  final MobileAppState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return EntryFrame(
      icon: AppIcons.mapa,
      title: 'Mapas JW',
      subtitle: 'Territórios e trajetos, com você no campo.',
      children: [
        AppButton.primary(
          key: const ValueKey('entrar-google'),
          label: state.isSigningIn
              ? 'Aguardando o Google…'
              : 'Entrar com Google',
          icon: AppIcons.pessoa,
          loading: state.isSigningIn,
          expand: true,
          onPressed: () =>
              ref.read(mobileAppControllerProvider.notifier).signInWithGoogle(),
        ),
        const SizedBox(height: 12),
        AppButton.secondary(
          key: const ValueKey('entrar-carrinho'),
          label: 'Sou do carrinho (TPE)',
          icon: AppIcons.carrinho,
          expand: true,
          onPressed: state.isSigningIn
              ? null
              : () => openMyCartIdentify(context, MyCartIdentifyMode.access),
        ),
        if (state.errorMessage != null) ...[
          const SizedBox(height: 18),
          EntryNote(state.errorMessage!, error: true),
        ],
        const SizedBox(height: 28),
        const EntryNote(
          'A localização será solicitada somente quando você tocar em “Minha localização” ou iniciar um trajeto. O acesso em segundo plano é pedido apenas para manter um trajeto ativo com a tela bloqueada.',
        ),
        const SizedBox(height: 16),
        const Text(
          'Seu acesso é confirmado pela sua congregação.',
          style: TextStyle(
            fontSize: 13,
            height: 1.45,
            color: AppColors.inkWeak,
          ),
        ),
      ],
    );
  }
}

/// Sem conexão e sem dados salvos: o login fica, só falta a rede.
class ConnectionLostScreen extends ConsumerStatefulWidget {
  const ConnectionLostScreen({required this.state, super.key});

  final MobileAppState state;

  @override
  ConsumerState<ConnectionLostScreen> createState() =>
      _ConnectionLostScreenState();
}

class _ConnectionLostScreenState extends ConsumerState<ConnectionLostScreen> {
  bool _busy = false;

  Future<void> _retry() async {
    setState(() => _busy = true);
    try {
      await ref.read(mobileAppControllerProvider.notifier).retryConnection();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => EntryFrame(
    icon: AppIcons.nuvemCortada,
    title: 'Sem conexão',
    subtitle:
        widget.state.errorMessage ??
        'Verifique a internet e toque em tentar de novo.',
    children: [
      AppButton.primary(
        key: const ValueKey('tentar-de-novo'),
        label: 'Tentar de novo',
        loading: _busy,
        expand: true,
        onPressed: _retry,
      ),
      const SizedBox(height: 12),
      const Text(
        'Você continua com a sessão aberta. Assim que a internet voltar, o app abre com seus dados.',
        style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.inkWeak),
      ),
    ],
  );
}
