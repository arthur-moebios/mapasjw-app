import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../location/my_location.dart';
import '../location/ui/directions.dart';
import '../models/letter_layout.dart';
import '../models/mobile_models.dart';
import '../models/publication_citation.dart';
import '../services/field_schedule_share_service.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import '../location/distance.dart';
import 'apartment_status_wizard_sheet.dart';
import 'letters_common.dart';
import 'letters_map_screen.dart';

enum _LettersSort { code, nearest }

/// Condomínios: lista com campanha, busca, situação e "Como chegar".
class LettersScreen extends ConsumerStatefulWidget {
  const LettersScreen({super.key});

  @override
  ConsumerState<LettersScreen> createState() => _LettersScreenState();
}

class _LettersScreenState extends ConsumerState<LettersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  CondominiumSituation? _filter;
  _LettersSort _sort = _LettersSort.code;

  /// Até a primeira carga responder, a lista vazia ainda não quer dizer nada.
  bool _opening = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await ref
          .read(mobileAppControllerProvider.notifier)
          .refreshCondominiums();
      if (mounted) setState(() => _opening = false);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickSort() async {
    final picked = await showAppSheet<_LettersSort>(
      context,
      title: 'Ordenar condomínios',
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Por código',
            selected: _sort == _LettersSort.code,
            onTap: () => Navigator.of(ctx).pop(_LettersSort.code),
          ),
          AppSheetItem(
            label: 'Mais perto de mim',
            icon: AppIcons.localizacao,
            selected: _sort == _LettersSort.nearest,
            onTap: () => Navigator.of(ctx).pop(_LettersSort.nearest),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    if (picked == _LettersSort.code) {
      setState(() => _sort = picked);
      return;
    }
    final position =
        ref.read(myLocationProvider).position ??
        await askMyLocation(context, ref);
    if (!mounted) return;
    setState(() => _sort = position == null ? _LettersSort.code : picked);
  }

  void _open(CondominiumSummary condominium) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CondominiumLettersScreen(condominium: condominium),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(mobileAppControllerProvider).requireValue;
    final controller = ref.read(mobileAppControllerProvider.notifier);
    final me = ref.watch(myLocationProvider.select((s) => s.position));

    if (state.selectedCongregationId == null && state.isSuperAdmin) {
      return const AppPage(
        title: 'Condomínios',
        body: AppEmpty(
          icon: LetterIcons.predio,
          message: 'Escolha uma congregação para ver os condomínios.',
        ),
      );
    }
    if (!state.canViewLetters) {
      return const AppPage(
        title: 'Condomínios',
        body: AppEmpty(
          icon: LetterIcons.cadeado,
          message: 'Seu perfil não tem permissão para ver os condomínios.',
        ),
      );
    }

    final all = state.condominiums;
    final campaignName = all
        .map((c) => c.campaignName)
        .whereType<String>()
        .firstOrNull;
    final query = normalizeLetterSearch(_searchQuery);
    var shown = all
        .where((c) {
          if (query.isNotEmpty &&
              !normalizeLetterSearch('${c.code} ${c.name} ${c.address}')
                  .contains(query)) {
            return false;
          }
          return _filter == null || c.situation == _filter;
        })
        .toList(growable: false);
    shown = _sort == _LettersSort.nearest && me != null
        ? sortByDistance(shown, me, (c) => c.position)
        : ([...shown]..sort((a, b) => naturalCompare(a.code, b.code)));
    final counts = countBySituation(all);

    final Widget body;
    if ((state.isLoadingLetters || _opening) && all.isEmpty) {
      body = const AppSkeleton.cards();
    } else if (state.lettersError != null && all.isEmpty) {
      body = AppErrorState(
        message: state.lettersError!,
        onRetry: () => controller.refreshCondominiums(force: true),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: () => controller.refreshCondominiums(force: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 28),
          children: [
            if (campaignName != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _CampaignPill(name: campaignName),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: LetterSearchField(
                controller: _searchController,
                hint: 'Código, nome ou endereço',
                onChanged: (value) => setState(() => _searchQuery = value),
              ),
            ),
            AppFilterBar<CondominiumSituation?>(
              options: [
                AppFilterOption(null, 'Todos', count: all.length),
                for (final s in CondominiumSituation.values)
                  AppFilterOption(s, s.label, count: counts[s]),
              ],
              selected: _filter,
              onChanged: (value) => setState(() => _filter = value),
            ),
            if (state.lettersError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Row(
                  children: [
                    const AppStatusChip(
                      'Sem atualizar agora. Puxe para tentar de novo.',
                      AppStatusTone.amber,
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      shown.length == 1
                          ? '1 condomínio'
                          : '${shown.length} condomínios',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.inkMid,
                      ),
                    ),
                  ),
                  AppButton.quiet(
                    key: const ValueKey('ordenar-condominios'),
                    label: _sort == _LettersSort.nearest
                        ? 'Mais perto de mim'
                        : 'Por código',
                    icon: LetterIcons.ordenar,
                    onPressed: _pickSort,
                  ),
                ],
              ),
            ),
            if (all.isEmpty)
              const AppEmpty(
                icon: LetterIcons.predio,
                message: 'Nenhum condomínio por aqui ainda. Os autorizados aparecem nesta lista.',
              )
            else if (shown.isEmpty)
              const AppEmpty(
                icon: AppIcons.busca,
                message: 'Nenhum condomínio com essa busca ou situação.',
              )
            else
              for (final c in shown)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: CondominiumCard(condominium: c, onTap: () => _open(c)),
                ),
          ],
        ),
      );
    }

    return AppPage(
      title: 'Condomínios',
      trailing: AppButton.quiet(
        key: const ValueKey('abrir-mapa-cartas'),
        label: 'Mapa',
        icon: AppIcons.mapa,
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const LettersMapScreen()),
        ),
      ),
      body: body,
    );
  }
}

class _CampaignPill extends StatelessWidget {
  const _CampaignPill({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 40),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.borderStrong),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppIcon(LetterIcons.campanha, size: 17, color: AppColors.primary),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            'Campanha · $name',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Cartão do condomínio: anel de progresso, código, nome, endereço, barra,
/// blocos e andares, distância e "Como chegar".
class CondominiumCard extends StatelessWidget {
  const CondominiumCard({
    required this.condominium,
    required this.onTap,
    super.key,
  });

  final CondominiumSummary condominium;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = condominium;
    final situation = c.situation;
    final count = c.displayedApartmentsCount;
    final position = c.position;
    final parts = <String>[
      if (c.blocksCount > 0)
        '${c.blocksCount} ${c.blocksCount == 1 ? 'bloco' : 'blocos'}',
      if (c.floorsCount > 0)
        '${c.floorsCount} ${c.floorsCount == 1 ? 'andar' : 'andares'}',
      if (c.assignmentLimited) 'designados a você',
    ];
    final hasFooter = parts.isNotEmpty || position != null;

    return Semantics(
      container: true,
      label: '${c.code} ${c.name}, ${situation.label}',
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProgressRing(
                    percent: c.progressPercent,
                    color: situation.color,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (c.code.isNotEmpty)
                          Text(
                            c.code,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: .3,
                              color: AppColors.inkMid,
                            ),
                          ),
                        Text(
                          c.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        if (c.address.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              c.address,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.3,
                                color: AppColors.inkMid,
                              ),
                            ),
                          ),
                        if (position != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: DistanceLabel(to: position),
                          ),
                        if (c.isBlocked)
                          const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: AppStatusChip(
                              'Bloqueado',
                              AppStatusTone.red,
                            ),
                          ),
                        if (count > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: ProgressBar(
                                    value: c.deliveredCount / count,
                                    color: situation.color,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '${c.deliveredCount}/$count',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.inkMid,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(left: 6, top: 18),
                    child: AppIcon(
                      AppIcons.chevronDireita,
                      size: 18,
                      color: AppColors.arrow,
                      strokeWidth: 2,
                    ),
                  ),
                ],
              ),
            ),
            if (hasFooter) ...[
              const Divider(height: 1, color: AppColors.border),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
                child: Builder(
                  builder: (context) {
                    final big =
                        MediaQuery.textScalerOf(context).scale(10) > 11.5;
                    final info = parts.isEmpty
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: EdgeInsets.only(
                              top: big ? 10 : 0,
                              right: 8,
                            ),
                            child: Text(
                              parts.join(' · '),
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: AppColors.inkMid,
                              ),
                            ),
                          );
                    final button = position == null
                        ? const SizedBox.shrink()
                        : AppButton.quiet(
                            key: const ValueKey('como-chegar'),
                            label: 'Como chegar',
                            icon: AppIcons.comoChegar,
                            onPressed: () => showDirectionsSheet(
                              context,
                              destination: position,
                              label: c.name,
                            ),
                          );
                    return big
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [info, button],
                          )
                        : Row(
                            children: [
                              Expanded(child: info),
                              button,
                            ],
                          );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Condomínio: cabeçalho, campanha, blocos recolhíveis e apartamentos.
class CondominiumLettersScreen extends ConsumerStatefulWidget {
  const CondominiumLettersScreen({required this.condominium, super.key});

  final CondominiumSummary condominium;

  @override
  ConsumerState<CondominiumLettersScreen> createState() =>
      _CondominiumLettersScreenState();
}

class _CondominiumLettersScreenState
    extends ConsumerState<CondominiumLettersScreen> {
  late Future<CondominiumDetail> _detail;
  int? _campaignId;
  int? _savingApartmentId;

  /// Último detalhe carregado: fica na tela enquanto recarrega.
  CondominiumDetail? _last;

  /// Blocos recolhidos (chave de [LetterBlockGroup]); sobrevive ao recarregar.
  final Set<String> _collapsedGroups = {};

  @override
  void initState() {
    super.initState();
    _detail = ref
        .read(mobileAppControllerProvider.notifier)
        .loadCondominium(widget.condominium.id);
  }

  void _load({int? campaignId}) {
    setState(() {
      _campaignId = campaignId;
      _detail = ref
          .read(mobileAppControllerProvider.notifier)
          .loadCondominium(widget.condominium.id, campaignId: campaignId);
    });
  }

  Future<void> _refresh() async {
    _load(campaignId: _campaignId);
    try {
      await _detail;
    } on Object {
      // O erro aparece na tela.
    }
  }

  void _toggleGroup(String key) => setState(() {
    if (!_collapsedGroups.remove(key)) _collapsedGroups.add(key);
  });

  void _toggleAllGroups(List<LetterBlockGroup> groups) => setState(() {
    final allCollapsed = groups.every((g) => _collapsedGroups.contains(g.key));
    if (allCollapsed) {
      _collapsedGroups.removeAll(groups.map((g) => g.key));
    } else {
      _collapsedGroups.addAll(groups.map((g) => g.key));
    }
  });

  Future<Uint8List> _generateQr(QrOption option) =>
      ref.read(mobileAppControllerProvider.notifier).publicationQrPdf(option);

  Future<void> _shareQr(
    Uint8List bytes,
    QrOption option,
  ) => FieldScheduleShareService.shareFile(
    bytes: bytes,
    fileName:
        'qr-${normalizeSearch(option.code.isEmpty ? option.title : option.code).replaceAll(RegExp(r'[^a-z0-9]+'), '-')}.pdf',
    mimeType: 'application/pdf',
    title: 'QR · ${option.label}',
  );

  Future<void> _pickCampaign(CondominiumDetail detail) async {
    final current = _campaignId ?? detail.campaign?.id;
    final picked = await showAppSheet<int>(
      context,
      title: 'Campanha',
      builder: (ctx) => AppSheetGroup(
        children: [
          for (final campaign in detail.campaigns)
            AppSheetItem(
              label: campaign.isOpen
                  ? campaign.name
                  : '${campaign.name} · encerrada',
              selected: campaign.id == current,
              onTap: () => Navigator.of(ctx).pop(campaign.id),
            ),
        ],
      ),
    );
    if (picked != null && picked != current) _load(campaignId: picked);
  }

  Future<void> _chooseStatus(
    CondominiumDetail detail,
    ApartmentLetter apartment,
  ) async {
    if (!apartment.canUpdate || detail.campaign == null) return;
    final controller = ref.read(mobileAppControllerProvider.notifier);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ApartmentStatusWizardSheet(
          detail: detail,
          apartment: apartment,
          today: DateTime.now,
          loadCatalog: () => controller.loadPublicationCatalog(detail),
          generateQr: _generateQr,
          shareQr: _shareQr,
          loadHistory: () => controller.loadApartmentHistory(
            condominiumId: detail.id,
            campaignId: detail.campaign!.id,
            apartmentId: apartment.id,
          ),
          onSave: (payload) async {
            if (!mounted) return 'Esta tela não está mais disponível.';
            setState(() => _savingApartmentId = apartment.id);
            final message = await controller.updateApartmentStatus(
              condominiumId: detail.id,
              campaignId: detail.campaign!.id,
              apartment: apartment,
              payload: payload,
            );
            if (!mounted) return message;
            setState(() => _savingApartmentId = null);
            if (message == null) {
              _load(campaignId: detail.campaign!.id);
            }
            return message;
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Condomínio',
    body: FutureBuilder<CondominiumDetail>(
      future: _detail,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data != null) _last = data;
        final detail = data ?? _last;
        final waiting = snapshot.connectionState != ConnectionState.done;
        if (detail == null) {
          if (waiting) return const AppSkeleton.cards();
          final error = snapshot.error;
          return AppErrorState(
            message: error is StateError ? error.message.toString() : 'Não deu para abrir os endereços. Confira a conexão e tente de novo.',
            onRetry: _refresh,
          );
        }
        return _content(context, detail, waiting: waiting);
      },
    ),
  );

  Widget _content(
    BuildContext context,
    CondominiumDetail detail, {
    required bool waiting,
  }) {
    final canSelectCampaign =
        detail.canChooseCampaign && detail.campaigns.isNotEmpty;
    final groups = LetterLayout.group(detail.apartments);
    final canTap = detail.canUpdateStatus;
    final allCollapsed =
        groups.isNotEmpty &&
        groups.every((group) => _collapsedGroups.contains(group.key));
    final deliveredSlugs = {
      for (final s in detail.statuses)
        if (s.countsAsDelivered) s.slug,
    };
    final total = detail.apartments.length;
    final delivered = detail.apartments
        .where((a) => deliveredSlugs.contains(a.status))
        .length;
    final position = widget.condominium.position;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
        children: [
          if (waiting)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          AppCard(
            margin: const EdgeInsets.only(top: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (detail.code.isNotEmpty)
                  Text(
                    detail.code,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .3,
                      color: AppColors.inkMid,
                    ),
                  ),
                Text(
                  detail.name,
                  style: const TextStyle(
                    fontSize: 20,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                if (detail.address.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: AppIcon(
                            AppIcons.pino,
                            size: 17,
                            color: AppColors.inkWeak,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            detail.address,
                            style: const TextStyle(
                              fontSize: 14.5,
                              height: 1.35,
                              color: AppColors.inkMid,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (detail.isBlocked)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: AppStatusChip('Bloqueado', AppStatusTone.red),
                  ),
                if (total > 0) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ProgressBar(
                          value: delivered / total,
                          color: AppColors.mapDone,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '$delivered/$total entregues',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.inkMid,
                        ),
                      ),
                    ],
                  ),
                ],
                if (position != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: DistanceLabel(to: position)),
                      AppButton.secondary(
                        key: const ValueKey('como-chegar'),
                        label: 'Como chegar',
                        icon: AppIcons.comoChegar,
                        onPressed: () => showDirectionsSheet(
                          context,
                          destination: position,
                          label: detail.name,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (detail.observations.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.blueSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                detail.observations,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: AppColors.blue,
                ),
              ),
            ),
          if (canSelectCampaign || detail.campaign != null)
            AppListCard(
              margin: const EdgeInsets.only(top: 10),
              children: [
                AppListRow(
                  icon: LetterIcons.campanha,
                  title: detail.campaign?.name ?? 'Sem campanha',
                  subtitle: canSelectCampaign
                      ? 'Campanha · toque para trocar'
                      : 'Campanha atual',
                  onTap: canSelectCampaign ? () => _pickCampaign(detail) : null,
                ),
              ],
            ),
          if (detail.statuses.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final status in detail.statuses)
                    _StatusCountChip(
                      label:
                          '${status.label} · ${detail.apartments.where((a) => a.status == status.slug).length}${status.countsAsDelivered && !status.label.toLowerCase().contains('entreg') ? ' · entregue' : ''}',
                      color: status.color,
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  total == 1 ? '1 unidade' : '$total unidades',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: AppColors.inkWeak,
                  ),
                ),
                if (groups.length > 1)
                  AppButton.quiet(
                    label: allCollapsed
                        ? 'Expandir todos os blocos'
                        : 'Recolher todos os blocos',
                    icon: allCollapsed
                        ? AppIcons.chevronBaixo
                        : AppIcons.chevronCima,
                    onPressed: () => _toggleAllGroups(groups),
                  ),
              ],
            ),
          ),
          if (detail.apartments.isEmpty)
            const AppEmpty(
              icon: LetterIcons.predio,
              message: 'Nenhum endereço nesta lista. Confira a campanha ou suas designações.',
            ),
          for (final group in groups)
            _LetterBlockCard(
              group: group,
              statuses: detail.statuses,
              expanded: !_collapsedGroups.contains(group.key),
              savingApartmentId: _savingApartmentId,
              canTap: canTap,
              onToggle: () => _toggleGroup(group.key),
              onTapApartment: (apartment) => _chooseStatus(detail, apartment),
            ),
        ],
      ),
    );
  }
}

class _StatusCountChip extends StatelessWidget {
  const _StatusCountChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    ),
  );
}

class _LetterBlockCard extends StatelessWidget {
  const _LetterBlockCard({
    required this.group,
    required this.statuses,
    required this.expanded,
    required this.savingApartmentId,
    required this.canTap,
    required this.onToggle,
    required this.onTapApartment,
  });

  final LetterBlockGroup group;
  final List<LetterStatusOption> statuses;
  final bool expanded;
  final int? savingApartmentId;
  final bool canTap;
  final VoidCallback onToggle;
  final void Function(ApartmentLetter apartment) onTapApartment;

  @override
  Widget build(BuildContext context) {
    final counts = group.statusCounts(statuses);
    return AppCard(
      margin: const EdgeInsets.only(top: 10),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: expanded,
            label:
                '${group.title}, ${group.summary}. ${expanded ? 'Toque para recolher' : 'Toque para expandir'}',
            excludeSemantics: true,
            child: InkWell(
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              group.title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              group.summary,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: AppColors.inkMid,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                for (final count in counts)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          color: count.color,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        '${count.count}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.inkMid,
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      AnimatedRotation(
                        turns: expanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: const AppIcon(
                          AppIcons.chevronBaixo,
                          size: 20,
                          color: AppColors.arrow,
                          strokeWidth: 2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (expanded)
            for (var i = 0; i < group.floors.length; i++) ...[
              const Divider(height: 1, color: AppColors.border),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (group.isBlock)
                      SizedBox(
                        width: 48,
                        height: 64,
                        child: Center(
                          child: Text(
                            group.floors[i].label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.inkMid,
                            ),
                          ),
                        ),
                      ),
                    if (group.isBlock) const SizedBox(width: 6),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final apartment in group.floors[i].apartments)
                            _ApartmentStatusTile(
                              apartment: apartment,
                              isSaving: savingApartmentId == apartment.id,
                              onTap: apartment.canUpdate && canTap
                                  ? () => onTapApartment(apartment)
                                  : null,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class _ApartmentStatusTile extends StatelessWidget {
  const _ApartmentStatusTile({
    required this.apartment,
    required this.isSaving,
    required this.onTap,
  });

  final ApartmentLetter apartment;
  final bool isSaving;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = apartment.statusColor;
    final text = readableOnTint(color);
    final by = apartment.writtenBy?.isNotEmpty == true
        ? ', escrita por ${apartment.writtenBy}'
        : '';
    return Semantics(
      button: onTap != null,
      label: '${apartment.apartmentNumber}, ${apartment.statusLabel}$by',
      excludeSemantics: true,
      child: Material(
        color: color.withValues(alpha: apartment.isBlocked ? 0.08 : 0.16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: color, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: 76,
              maxWidth: 76,
              minHeight: 64,
            ),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 7),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        apartment.apartmentNumber.isEmpty
                            ? '—'
                            : apartment.apartmentNumber,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: text,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      SizedBox(
                        width: double.infinity,
                        child: Text(
                          apartment.statusLabel,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: text,
                            fontSize: 10.5,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (apartment.isBlocked)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: AppIcon(LetterIcons.cadeado, size: 12, color: text),
                  ),
                if (isSaving)
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.white.withValues(alpha: 0.78),
                      child: const Center(
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
