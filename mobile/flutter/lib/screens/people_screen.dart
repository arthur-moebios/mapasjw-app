import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/mobile_models.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'native_state_message.dart';

class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key});

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  Future<List<MobilePerson>>? _peopleFuture;
  List<MobilePerson>? _last;
  int? _congregationId;
  String _search = '';

  /// Convidar é feito no site (gerar e enviar o convite): abre a página lá.
  Future<void> _invite(String url) async {
    final uri = Uri.tryParse(url);
    var opened = false;
    if (uri != null) {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } on Object {
        opened = false;
      }
    }
    if (!opened && mounted) {
      showAppToast(
        context,
        'Não consegui abrir o navegador.',
        tone: AppStatusTone.red,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(mobileAppControllerProvider).requireValue;
    final congregationId = app.selectedCongregationId;
    if (_congregationId != congregationId) {
      _congregationId = congregationId;
      _last = null;
      _peopleFuture = congregationId == null
          ? null
          : ref.read(mobileAppControllerProvider.notifier).loadNativePeople();
    }

    return AppPage(
      title: 'Pessoas',
      actions: [
        if (app.canManageInvitations && app.invitationsUrl != null)
          IconButton(
            key: const ValueKey('acao-convidar'),
            tooltip: 'Convidar',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: const Icon(Icons.person_add_alt_1_outlined),
            onPressed: () => _invite(app.invitationsUrl!),
          ),
      ],
      body: congregationId == null
          ? const StateMessage(
              icon: Icons.apartment_outlined,
              title: 'Escolha uma congregação',
              message: 'Selecione uma congregação para consultar as pessoas.',
            )
          : FutureBuilder<List<MobilePerson>>(
              future: _peopleFuture,
              builder: (context, snapshot) {
                if (snapshot.hasData) _last = snapshot.data;
                final data = snapshot.data ?? _last;
                if (data == null) {
                  if (snapshot.hasError) {
                    return LoadErrorView(
                      error: snapshot.error,
                      onRetry: _reload,
                    );
                  }
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: AppSkeleton.list(),
                  );
                }
                return _list(data);
              },
            ),
    );
  }

  Widget _list(List<MobilePerson> all) {
    final query = _search.trim().toLowerCase();
    final people = all
        .where(
          (p) =>
              query.isEmpty ||
              p.name.toLowerCase().contains(query) ||
              p.email.toLowerCase().contains(query) ||
              p.profile.toLowerCase().contains(query),
        )
        .toList(growable: false);
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '${all.length} ${all.length == 1 ? 'cadastrada' : 'cadastradas'}',
              style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            onChanged: (value) => setState(() => _search = value),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Padding(
                padding: EdgeInsets.all(13),
                child: AppIcon(
                  AppIcons.busca,
                  size: 20,
                  color: AppColors.inkWeak,
                ),
              ),
              hintText: 'Buscar nome, e-mail ou perfil',
              suffixIcon: _search.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpar busca',
                      onPressed: () => setState(() => _search = ''),
                      icon: const AppIcon(AppIcons.fechar, size: 18),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          if (people.isEmpty)
            const StateMessage(
              icon: Icons.search_off_rounded,
              title: 'Nenhuma pessoa encontrada',
              message: 'Tente outro nome, e-mail ou perfil.',
            )
          else
            AppListCard(
              children: [
                for (final person in people)
                  AppListRow(
                    leading: AppAvatar(name: person.name, size: 40),
                    title: '${person.name}${person.isSelf ? ' · Você' : ''}',
                    subtitle: person.profile,
                    chip: person.isActive
                        ? null
                        : const AppStatusChip('Inativa', AppStatusTone.red),
                    onTap: () => _open(person),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _open(MobilePerson person) =>
      showAppSheet<void>(context, builder: (_) => PersonSheet(person: person));

  Future<void> _reload() async {
    setState(() {
      _peopleFuture = ref
          .read(mobileAppControllerProvider.notifier)
          .loadNativePeople();
    });
    try {
      await _peopleFuture;
    } catch (_) {
      // O erro aparece na tela, com "Tentar de novo".
    }
  }
}

/// Perfil da pessoa numa folha (o servidor não envia telefone).
class PersonSheet extends StatelessWidget {
  const PersonSheet({required this.person, super.key});

  final MobilePerson person;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppAvatar(name: person.name, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      person.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        AppStatusChip(person.profile, AppStatusTone.brand),
                        AppStatusChip(
                          person.isActive ? 'Ativa' : 'Inativa',
                          person.isActive
                              ? AppStatusTone.green
                              : AppStatusTone.red,
                        ),
                        if (person.isSelf)
                          const AppStatusChip('Você', AppStatusTone.gray),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (person.email.isNotEmpty)
            _Info(label: 'E-mail', value: person.email),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            color: AppColors.inkWeak,
          ),
        ),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 15)),
      ],
    ),
  );
}
