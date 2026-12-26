import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/mobile_api.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'login_screen.dart';

/// Conta criada pelo Google sem convite: existe, mas ainda não pertence a
/// nenhuma congregação. A indicação da congregação e o uso de convite são
/// feitos na web; aqui só se informa, se verifica de novo e se sai.
class PendingAccountScreen extends ConsumerStatefulWidget {
  const PendingAccountScreen({super.key, required this.state});

  final MobileAppState state;

  @override
  ConsumerState<PendingAccountScreen> createState() =>
      _PendingAccountScreenState();
}

class _PendingAccountScreenState extends ConsumerState<PendingAccountScreen> {
  bool _checking = false;

  Future<void> _recheck() async {
    setState(() => _checking = true);
    try {
      await ref.read(mobileAppControllerProvider.notifier).recheckAccount();
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _openWeb() async {
    final apiUri = Uri.parse(MobileApi.baseUrl);
    final uri = Uri.https(apiUri.host, '/cartas/aguardando');
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      showAppToast(
        context,
        'Não foi possível abrir o navegador.',
        tone: AppStatusTone.red,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.state.errorMessage;
    return EntryFrame(
      icon: AppIcons.calendario,
      title: 'Aguardando liberação',
      subtitle:
          'Sua conta do Mapas JW foi criada, mas ainda não faz parte de nenhuma congregação. '
          'Para liberar o acesso, use um convite ou peça a quem cuida da sua congregação para '
          'aprovar o seu pedido. Isso é feito no site.',
      children: [
        if (message != null) ...[
          EntryNote(message, error: true),
          const SizedBox(height: 16),
        ],
        AppButton.primary(
          key: const ValueKey('verificar-novamente'),
          label: 'Verificar novamente',
          loading: _checking,
          expand: true,
          onPressed: _recheck,
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          label: 'Abrir no navegador',
          icon: AppIcons.linkExterno,
          expand: true,
          onPressed: _openWeb,
        ),
        const SizedBox(height: 6),
        AppButton.quiet(
          label: 'Sair',
          expand: true,
          onPressed: _checking
              ? null
              : () => ref.read(mobileAppControllerProvider.notifier).signOut(),
        ),
      ],
    );
  }
}
