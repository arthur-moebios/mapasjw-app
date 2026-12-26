/// Conta: cartão com foto, congregação, atalhos, SideStore, versão e Sair.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appBuildName;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../screens/my_cart_identify_screen.dart';
import '../features/profile/profile_models.dart';
import '../features/qr/scan_and_open_qr.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'shell_data.dart';
import 'shell_widgets.dart';

/// Versão do pacote instalado (o Flutter entrega o `--build-name` do release).
const appVersion = appBuildName ?? '';

const _sideStoreSource =
    'https://app.moebiosenergy.com.br/sidestore/source.json';

class AccountTab extends ConsumerWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(mobileAppControllerProvider).value;
    final shell = ref.watch(shellProvider).value;
    final profile = ref.watch(profileInfoProvider).value;
    if (app == null) return const SizedBox.shrink();
    final name = (profile?.name.isNotEmpty ?? false)
        ? profile!.name
        : app.userName;
    final email = (profile?.email.isNotEmpty ?? false)
        ? profile!.email
        : app.userEmail;
    final congregation =
        app.selectedCongregation?.name ?? (profile?.congregation ?? '');
    final canSwitch = app.isSuperAdmin || app.congregations.length > 1;
    final profileLabel = shell?.profile ?? profile?.profile ?? '';

    final rows = <Widget>[
      if (app.canViewStreetCards || shell?.module('casa') != null)
        AppListRow(
          key: const ValueKey('conta-qr'),
          icon: AppIcons.qr,
          title: 'Ler QR do cartão',
          onTap: () => scanAndOpenQr(context, ref),
        ),
      AppListRow(
        key: const ValueKey('conta-perfil'),
        icon: AppIcons.pessoa,
        title: 'Meu perfil',
        onTap: () => openItem(context, 'cartas.perfil', const {}, ''),
      ),
      if (app.hasMyCartDay)
        AppListRow(
          key: const ValueKey('conta-meu-dia'),
          icon: AppIcons.carrinho,
          iconTone: AppStatusTone.blue,
          title: 'Meu dia no carrinho',
          onTap: () =>
              openItem(context, 'cartas.meu-carrinho.conta', const {}, ''),
        )
      else
        AppListRow(
          key: const ValueKey('conta-participo'),
          icon: AppIcons.carrinho,
          iconTone: AppStatusTone.blue,
          title: 'Participo do carrinho (TPE)',
          subtitle: 'Confirme seu telefone para ver seus turnos.',
          onTap: () async {
            final done = await openMyCartIdentify(
              context,
              MyCartIdentifyMode.link,
            );
            if (done == true && context.mounted) {
              showAppToast(
                context,
                'Pronto! "Meu dia no carrinho" está no Início.',
                tone: AppStatusTone.green,
              );
            }
          },
        ),
      if (app.isSuperAdmin)
        AppListRow(
          key: const ValueKey('conta-circuito'),
          icon: AppIcons.pino,
          title: 'Todos · Circuito RJ-14',
          subtitle: 'Limites e atividade das congregações.',
          onTap: () =>
              openItem(context, 'cartas.superadmin.index', const {}, ''),
        ),
      if (shell?.whatsappUrl != null)
        _External(
          key: const ValueKey('conta-whatsapp'),
          icon: AppIcons.whatsapp,
          title: 'Meu WhatsApp',
          url: shell!.whatsappUrl!,
        ),
      if (shell?.panelUrl != null)
        _External(
          key: const ValueKey('conta-painel'),
          icon: AppIcons.modulos,
          title: 'Painel geral',
          url: shell!.panelUrl!,
        ),
      if (Theme.of(context).platform == TargetPlatform.iOS)
        AppListRow(
          key: const ValueKey('conta-sidestore'),
          icon: AppIcons.linkExterno,
          title: 'Mapas JW no SideStore',
          subtitle: 'Atualizações pela fonte Arthur’s Apps.',
          showArrow: false,
          trailing: const AppIcon(
            AppIcons.linkExterno,
            size: 18,
            color: AppColors.arrow,
            strokeWidth: 2,
          ),
          onTap: () => _openSideStore(context),
        ),
    ];

    return AppPage(
      title: 'Conta',
      showBack: false,
      showBell: true,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          AppCard(
            child: Row(
              children: [
                AppAvatar(
                  name: name,
                  url: ref
                      .watch(profilePhotoProvider)
                      .resolve(profile?.photoUrl),
                  size: 56,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      if (email.isNotEmpty)
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: AppColors.inkMid,
                          ),
                        ),
                      if (profileLabel.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: AppStatusChip(
                            profileLabel,
                            AppStatusTone.brand,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppListCard(
            children: [
              AppListRow(
                key: const ValueKey('conta-congregacao'),
                icon: AppIcons.inicio,
                title: congregation.isEmpty
                    ? 'Nenhuma selecionada'
                    : congregation,
                subtitle: 'Congregação ativa',
                showArrow: false,
                trailing: canSwitch
                    ? const Text(
                        'Trocar',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      )
                    : null,
                onTap: canSwitch ? () => _pickCongregation(context, ref) : null,
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppListCard(children: rows),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 14, 4, 0),
            child: Text(
              'A localização só é usada quando você toca em “onde estou” num mapa ou registra um trajeto.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.inkWeak,
              ),
            ),
          ),
          const SizedBox(height: 20),
          AppCard(
            key: const ValueKey('conta-sair'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            onTap: () => _signOut(context, ref),
            child: const Row(
              children: [
                AppIcon(AppIcons.sair, color: AppColors.danger),
                SizedBox(width: 14),
                Text(
                  'Sair da conta',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              appVersion.isEmpty ? 'Mapas JW' : 'Mapas JW · versão $appVersion',
              key: const ValueKey('conta-versao'),
              style: const TextStyle(fontSize: 12.5, color: AppColors.inkWeak),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openSideStore(BuildContext context) async {
    final uri = Uri.parse(
      'sidestore://source?url=${Uri.encodeComponent(_sideStoreSource)}',
    );
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    if (!opened && context.mounted) {
      showAppToast(
        context,
        'Adicione esta fonte no SideStore: app.moebiosenergy.com.br/sidestore/source.json',
      );
    }
  }

  Future<void> _pickCongregation(BuildContext context, WidgetRef ref) async {
    final app = ref.read(mobileAppControllerProvider).value;
    if (app == null) return;
    final busy =
        app.isTracking ||
        app.isStartingRoute ||
        app.isLoadingTerritories ||
        app.isLoadingLetters ||
        app.isLoadingStreetCards;
    if (busy) {
      showAppToast(
        context,
        app.isTracking
            ? 'Encerre o trajeto antes de trocar de congregação.'
            : 'Aguarde carregar para trocar de congregação.',
        tone: AppStatusTone.amber,
      );
      return;
    }
    final id = await showAppSheet<int>(
      context,
      title: 'Congregação',
      builder: (ctx) => _CongregationList(
        app: app,
        onPick: (id) => Navigator.of(ctx).pop(id),
      ),
    );
    if (id == null || id == app.selectedCongregationId) return;
    await ref.read(mobileAppControllerProvider.notifier).selectCongregation(id);
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await AppDialog.confirm(
      context,
      title: 'Sair da conta?',
      message: 'Você precisará entrar de novo para usar o app.',
      confirmLabel: 'Sair',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final controller = ref.read(mobileAppControllerProvider.notifier);
    final remaining = await controller.signOut();
    if (remaining <= 0 || !context.mounted) return;
    final force = await AppDialog.confirm(
      context,
      title: 'Há pontos sem enviar',
      message:
          '$remaining ${remaining == 1 ? 'ponto do trajeto ainda não foi enviado' : 'pontos do trajeto ainda não foram enviados'}. '
          'Se sair agora, ${remaining == 1 ? 'ele será perdido' : 'eles serão perdidos'}.',
      confirmLabel: 'Sair mesmo assim',
      cancelLabel: 'Ficar',
      destructive: true,
    );
    if (force) await controller.signOut(force: true);
  }
}

class _External extends StatelessWidget {
  const _External({
    required this.icon,
    required this.title,
    required this.url,
    super.key,
  });

  final String icon;
  final String title;
  final String url;

  @override
  Widget build(BuildContext context) => AppListRow(
    icon: icon,
    title: title,
    showArrow: false,
    trailing: const AppIcon(
      AppIcons.linkExterno,
      size: 18,
      color: AppColors.arrow,
      strokeWidth: 2,
    ),
    onTap: () =>
        launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
  );
}

/// Lista pesquisável de congregações.
class _CongregationList extends StatefulWidget {
  const _CongregationList({required this.app, required this.onPick});

  final MobileAppState app;
  final ValueChanged<int> onPick;

  @override
  State<_CongregationList> createState() => _CongregationListState();
}

class _CongregationListState extends State<_CongregationList> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final all = widget.app.congregations;
    final list = [
      for (final c in all)
        if (c.name.toLowerCase().contains(_q.toLowerCase())) c,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (all.length > 6)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              key: const ValueKey('busca-congregacao'),
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(
                hintText: 'Buscar congregação',
                prefixIcon: Padding(
                  padding: EdgeInsets.all(13),
                  child: AppIcon(AppIcons.busca, size: 20),
                ),
              ),
            ),
          ),
        if (list.isEmpty)
          const AppEmpty(
            message: 'Nenhuma congregação encontrada.',
            compact: true,
          )
        else
          AppSheetGroup(
            children: [
              for (final c in list)
                AppSheetItem(
                  key: ValueKey('congregacao-${c.id}'),
                  label: c.name,
                  selected: c.id == widget.app.selectedCongregationId,
                  onTap: () => widget.onPick(c.id),
                ),
            ],
          ),
      ],
    );
  }
}
