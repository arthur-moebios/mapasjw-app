import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../data/mobile_api.dart';
import '../location/distance.dart';
import '../models/mobile_models.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'casa_shared.dart';
import 'street_card_detail_screen.dart';

enum _Order { code, nearest }

/// Lista dos cartões de rua: busca, situação, bairro e grupo, e a ordem
/// pelo código ou pela distância.
class StreetCardsScreen extends ConsumerStatefulWidget {
  const StreetCardsScreen({super.key});

  @override
  ConsumerState<StreetCardsScreen> createState() => _StreetCardsScreenState();
}

class _StreetCardsScreenState extends ConsumerState<StreetCardsScreen> {
  String _searchQuery = '';
  String? _selectedNeighborhood;
  String? _selectedGroup;
  CardSituation? _situation;
  _Order _order = _Order.code;
  LatLng? _origin;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = ref.read(mobileAppControllerProvider.notifier);
      final state = ref.read(mobileAppControllerProvider).value;
      if (state?.canViewStreetCards ?? false) {
        unawaited(controller.refreshStreetCards(includeGeometry: true));
      }
    });
  }

  Future<void> _refresh() async {
    await ref
        .read(mobileAppControllerProvider.notifier)
        .refreshStreetCards(force: true, includeGeometry: true);
  }

  Future<void> _showMapImport(MobileAppController controller) async {
    await showAppSheet<void>(
      context,
      title: 'Importar mapa da congregação',
      builder: (_) => _TerritoryMapImportSheet(
        controller: controller,
        onImported: () async {
          await controller.refreshStreetCards(
            force: true,
            includeGeometry: true,
          );
        },
      ),
    );
  }

  Future<void> _pickOrder() async {
    final picked = await showAppSheet<_Order>(
      context,
      title: 'Ordem da lista',
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Pelo código',
            icon: AppIcons.cartas,
            selected: _order == _Order.code,
            onTap: () => Navigator.pop(ctx, _Order.code),
          ),
          AppSheetItem(
            label: 'Mais perto de mim',
            icon: AppIcons.localizacao,
            selected: _order == _Order.nearest,
            onTap: () => Navigator.pop(ctx, _Order.nearest),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    if (picked == _Order.code) {
      setState(() => _order = _Order.code);
      return;
    }
    setState(() => _locating = true);
    final position = await askMyPosition(context, ref);
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (position != null) {
        _origin = position;
        _order = _Order.nearest;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(mobileAppControllerProvider).requireValue;
    final controller = ref.read(mobileAppControllerProvider.notifier);
    final actions = <Widget>[
      if (state.canManageTerritoryCards)
        IconButton(
          tooltip: 'Importar KML ou KMZ',
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: () => _showMapImport(controller),
          icon: const AppIcon(CasaIcons.enviar, size: 22, color: AppColors.ink),
        ),
    ];
    return AppPage(
      title: 'Cartões de rua',
      actions: actions,
      body: _body(state, controller),
    );
  }

  Widget _body(MobileAppState state, MobileAppController controller) {
    if (state.selectedCongregationId == null && state.isSuperAdmin) {
      return const AppEmpty(
        icon: AppIcons.pessoas,
        message: 'Selecione uma congregação para abrir seus cartões de rua.',
      );
    }
    if (!state.canViewStreetCards) {
      return const AppEmpty(
        icon: AppIcons.alerta,
        message: 'Seu perfil não tem permissão para consultar cartões de rua.',
      );
    }
    if (state.isLoadingStreetCards && state.streetCards.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: AppSkeleton.list(count: 6),
      );
    }
    if (state.streetCardsError != null && state.streetCards.isEmpty) {
      return AppErrorState(message: state.streetCardsError!, onRetry: _refresh);
    }

    final hasSituation = state.streetCards.any((c) => c.statusKey != null);
    CardSituation? situationOf(StreetCardSummary c) =>
        CardSituation.fromSummary(c);

    final neighborhoods = _streetCardFilterOptions(
      state.streetCards.map((card) => card.neighborhood),
    );
    final groups = _streetCardFilterOptions(
      state.streetCards.map((card) => card.group),
    );
    final selectedNeighborhood = neighborhoods.contains(_selectedNeighborhood)
        ? _selectedNeighborhood
        : null;
    final selectedGroup = groups.contains(_selectedGroup)
        ? _selectedGroup
        : null;
    final base = state.streetCards
        .where(
          (card) => card.matchesFilters(
            searchQuery: _searchQuery,
            neighborhoodFilter: selectedNeighborhood,
            groupFilter: selectedGroup,
          ),
        )
        .toList(growable: false);
    final counts = <CardSituation, int>{
      for (final s in CardSituation.values) s: 0,
    };
    for (final c in base) {
      final s = situationOf(c);
      if (s != null) counts[s] = counts[s]! + 1;
    }
    final activeSituation = hasSituation ? _situation : null;
    var shown = activeSituation == null
        ? base
        : base
              .where((c) => situationOf(c) == activeSituation)
              .toList(growable: false);
    if (_order == _Order.nearest && _origin != null) {
      shown = sortByDistance(shown, _origin, _centerOf);
    }
    final activeFilterCount =
        (selectedNeighborhood == null ? 0 : 1) +
        (selectedGroup == null ? 0 : 1);
    final total = state.streetCards.length;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.streetCardsError != null)
                  AppOfflineBanner(message: state.streetCardsError!),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: CasaSearchField(
                          fieldKey: const ValueKey('cartoes-busca'),
                          hint: 'Buscar código, rua, bairro…',
                          onChanged: (v) => setState(() => _searchQuery = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      CasaSquareButton(
                        tooltip: activeFilterCount == 0
                            ? 'Filtrar por bairro e grupo'
                            : 'Filtros ativos: $activeFilterCount',
                        icon: CasaIcons.filtros,
                        badge: activeFilterCount,
                        onTap: () => _showFilters(
                          neighborhoods: neighborhoods,
                          groups: groups,
                        ),
                      ),
                    ],
                  ),
                ),
                if (hasSituation)
                  AppFilterBar<CardSituation?>(
                    options: [
                      AppFilterOption(null, 'Todos', count: base.length),
                      for (final s in _filterSituations)
                        AppFilterOption(s, s.label, count: counts[s]),
                    ],
                    selected: activeSituation,
                    onChanged: (v) => setState(() => _situation = v),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          shown.length == total
                              ? '$total ${total == 1 ? 'cartão' : 'cartões'}'
                              : '${shown.length} de $total cartões',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkMid,
                          ),
                        ),
                      ),
                      InkWell(
                        key: const ValueKey('cartoes-ordem'),
                        onTap: _locating ? null : _pickOrder,
                        borderRadius: BorderRadius.circular(10),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AppIcon(
                                  CasaIcons.ordem,
                                  size: 18,
                                  color: _locating
                                      ? AppColors.arrow
                                      : AppColors.primary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _locating
                                      ? 'Buscando sua posição…'
                                      : _order == _Order.nearest
                                      ? 'Mais perto de mim'
                                      : 'Pelo código',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (state.streetCards.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: AppEmpty(
                icon: AppIcons.cartas,
                message: 'Nenhum cartão de rua ainda. Os cartões cadastrados para esta congregação aparecerão aqui.',
              ),
            )
          else if (shown.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppEmpty(
                icon: AppIcons.busca,
                message: 'Nenhum cartão combina com a busca. Tente outro nome de rua ou limpe os filtros.',
                actionLabel: 'Limpar busca e filtros',
                onAction: _clearFilters,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              sliver: SliverList.builder(
                itemCount: shown.length,
                itemBuilder: (context, i) {
                  final card = shown[i];
                  final origin = _order == _Order.nearest ? _origin : null;
                  final center = origin == null ? null : _centerOf(card);
                  return _StreetCardRow(
                    key: ValueKey('cartao-${card.id}'),
                    card: card,
                    situation: situationOf(card),
                    distance: center == null
                        ? null
                        : formatDistance(distanceBetween(origin!, center)),
                    first: i == 0,
                    last: i == shown.length - 1,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => StreetCardDetailScreen(card: card),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  /// Ponto médio do traçado, para a ordem por distância.
  LatLng? _centerOf(StreetCardSummary card) {
    var n = 0;
    var lat = 0.0, lng = 0.0;
    for (final line in card.streetLines) {
      for (final p in line.coordinates) {
        lat += p.latitude;
        lng += p.longitude;
        n++;
      }
    }
    return n == 0 ? null : LatLng(lat / n, lng / n);
  }

  Future<void> _showFilters({
    required List<String> neighborhoods,
    required List<String> groups,
  }) async {
    await showAppSheet<void>(
      context,
      title: 'Filtrar cartões',
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) {
          void pick({String? neighborhood, String? group, bool clear = false}) {
            setState(() {
              if (clear) {
                _selectedNeighborhood = null;
                _selectedGroup = null;
              }
              if (neighborhood != null) {
                _selectedNeighborhood = neighborhood == _all
                    ? null
                    : neighborhood;
              }
              if (group != null) {
                _selectedGroup = group == _all ? null : group;
              }
            });
            setSheet(() {});
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (neighborhoods.isNotEmpty)
                AppSheetGroup(
                  label: 'Bairro',
                  children: [
                    AppSheetItem(
                      label: 'Todos os bairros',
                      selected: _selectedNeighborhood == null,
                      onTap: () => pick(neighborhood: _all),
                    ),
                    for (final n in neighborhoods)
                      AppSheetItem(
                        label: n,
                        selected: _selectedNeighborhood == n,
                        onTap: () => pick(neighborhood: n),
                      ),
                  ],
                ),
              if (groups.isNotEmpty)
                AppSheetGroup(
                  label: 'Grupo',
                  children: [
                    AppSheetItem(
                      label: 'Todos os grupos',
                      selected: _selectedGroup == null,
                      onTap: () => pick(group: _all),
                    ),
                    for (final g in groups)
                      AppSheetItem(
                        label: g,
                        selected: _selectedGroup == g,
                        onTap: () => pick(group: g),
                      ),
                  ],
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: AppButton.secondary(
                        label: 'Limpar filtros',
                        onPressed:
                            _selectedNeighborhood == null &&
                                _selectedGroup == null
                            ? null
                            : () => pick(clear: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton.primary(
                        label: 'Pronto',
                        onPressed: () => Navigator.pop(sheetContext),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static const _filterSituations = [
    CardSituation.pending,
    CardSituation.inProgress,
    CardSituation.done,
  ];

  static const String _all = '\u0000todos';

  void _clearFilters() => setState(() {
    _searchQuery = '';
    _selectedNeighborhood = null;
    _selectedGroup = null;
    _situation = null;
  });
}

class _StreetCardRow extends StatelessWidget {
  const _StreetCardRow({
    super.key,
    required this.card,
    required this.situation,
    required this.distance,
    required this.first,
    required this.last,
    required this.onTap,
  });

  final StreetCardSummary card;
  final CardSituation? situation;
  final String? distance;
  final bool first;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lines = [for (final l in card.streetLines) l.coordinates];
    final km = card.meters != null
        ? card.meters! / 1000
        : (lines.isEmpty
              ? null
              : lines.fold<double>(0, (s, l) => s + lineLengthMeters(l)) /
                    1000);
    final streets = card.streetNames.isNotEmpty
        ? card.streetNames.length
        : card.streetsCount;
    final lastWork = shortDate(card.lastWorkedAt);
    final support = [
      if (distance != null) 'a $distance',
      if (card.neighborhood.isNotEmpty) card.neighborhood,
      if (km != null && km > 0) formatKm(km),
      if (streets > 0) '$streets ${streets == 1 ? 'rua' : 'ruas'}',
      if (lastWork != null) 'último $lastWork',
    ].join(' · ');
    final name = card.name.isNotEmpty ? card.name : 'Cartão ${card.code}';
    final radius = BorderRadius.vertical(
      top: Radius.circular(first ? 16 : 0),
      bottom: Radius.circular(last ? 16 : 0),
    );
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: radius,
        border: Border(
          left: const BorderSide(color: AppColors.border),
          right: const BorderSide(color: AppColors.border),
          top: BorderSide(color: AppColors.border, width: first ? 1 : .5),
          bottom: BorderSide(color: AppColors.border, width: last ? 1 : .5),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 88),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  StreetShapeThumb(
                    lines: lines,
                    color: situation?.lineColor ?? AppColors.inkWeak,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              card.code.isEmpty ? '—' : card.code,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            if (situation != null)
                              CardSituationChip(situation!),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                            color: AppColors.ink,
                          ),
                        ),
                        if (support.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              support,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.3,
                                color: AppColors.inkMid,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const AppIcon(
                    AppIcons.chevronDireita,
                    size: 18,
                    color: AppColors.arrow,
                    strokeWidth: 2,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

List<String> _streetCardFilterOptions(Iterable<String> values) {
  final options = values
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toSet()
      .toList();
  options.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return options;
}

// ---------------------------------------------------------------------------
// Importar KML/KMZ
// ---------------------------------------------------------------------------

class _TerritoryMapImportSheet extends StatefulWidget {
  const _TerritoryMapImportSheet({
    required this.controller,
    required this.onImported,
  });

  final MobileAppController controller;
  final Future<void> Function() onImported;

  @override
  State<_TerritoryMapImportSheet> createState() =>
      _TerritoryMapImportSheetState();
}

class _TerritoryMapImportSheetState extends State<_TerritoryMapImportSheet> {
  static const MethodChannel _filePicker = MethodChannel(
    'br.com.mapasjw.cartas/map_import',
  );
  static const int _maximumFileBytes = 20 * 1024 * 1024;

  final TextEditingController _mapsUrlController = TextEditingController();
  List<int>? _fileBytes;
  String? _fileName;
  Map<String, dynamic>? _preview;
  String? _errorMessage;
  bool _isBusy = false;
  bool _isImported = false;
  bool _selectionSimulated = false;
  Set<String> _selectedTerritoryCodes = {};

  @override
  void dispose() {
    _mapsUrlController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final selection = await _filePicker.invokeMapMethod<String, Object?>(
        'pickMapFile',
      );
      if (!mounted || selection == null) return;

      final fileName = selection['fileName'] as String? ?? 'territorios.kml';
      final bytes = selection['bytes'];
      final extension = fileName.split('.').last.toLowerCase();
      if (bytes is! List<int>) {
        throw StateError('Não consegui ler o arquivo selecionado.');
      }
      if (!{'kml', 'kmz', 'xml'}.contains(extension)) {
        throw StateError('Escolha um arquivo KML ou KMZ.');
      }
      if (bytes.isEmpty || bytes.length > _maximumFileBytes) {
        throw StateError('O arquivo deve ter até 20 MB.');
      }

      setState(() {
        _fileName = fileName;
        _fileBytes = bytes;
        _mapsUrlController.clear();
        _preview = null;
        _selectedTerritoryCodes = {};
        _selectionSimulated = false;
        _errorMessage = null;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(
        () =>
            _errorMessage = error.message ?? 'Não consegui abrir os arquivos.',
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = _friendlyError(error));
    }
  }

  Future<void> _simulate() => _submit(simulate: true);

  Future<void> _simulateSelection() => _submit(
    simulate: true,
    territoryCodes: _selectedTerritoryCodes.toList()..sort(),
  );

  Future<void> _submit({
    required bool simulate,
    List<String>? territoryCodes,
  }) async {
    if (_isBusy || _isImported) return;

    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });

    try {
      final response = await widget.controller.importTerritoryMap(
        simulate: simulate,
        fileBytes: _fileBytes,
        fileName: _fileName,
        mapsUrl: _fileBytes == null ? _mapsUrlController.text : null,
        territoryCodes: territoryCodes,
      );
      if (!mounted) return;

      setState(() {
        _preview = response;
        _isImported = !simulate;
        if (!simulate || territoryCodes != null) {
          _selectionSimulated = true;
        } else {
          final territories = _territoriesFrom(response);
          _selectedTerritoryCodes = territories.length == 1
              ? {_territoryKey(territories.single)}
              : {};
          _selectionSimulated = territories.length == 1;
        }
      });
      if (!simulate) {
        await widget.onImported();
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _confirmImport() async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'Gerar cartões de rua?',
      message:
          'A prévia encontrou ${_count('criados')} território(s) novo(s) e '
          '${_count('atualizados')} cartão(ões) existente(s) com ruas que '
          'ainda não estão representadas. Serão preparados '
          '${_count('cartoes_rua_preparados')} cartão(ões) de rua com '
          '${_count('trechos_rua_preparados')} trecho(s) novo(s); '
          '${_count('territorios_ja_contemplados')} território(s) já coberto(s) '
          'serão ignorados. O histórico e os trajetos existentes serão mantidos.',
      confirmLabel: 'Gerar cartões',
      cancelLabel: 'Voltar',
    );
    if (confirmed && mounted) {
      final territoryCodes = _selectedTerritoryCodes.toList()..sort();
      await _submit(simulate: false, territoryCodes: territoryCodes);
    }
  }

  int _count(String key) {
    final result = _preview?['resultado'];
    if (result is! Map) return 0;
    return (result[key] as num?)?.toInt() ?? 0;
  }

  List<String> _sampleNames() {
    final result = _preview?['resultado'];
    final sample = result is Map ? result['amostra'] : null;
    if (sample is! List) return const [];
    return sample
        .whereType<Map>()
        .map((item) => '${item['codigo'] ?? ''} · ${item['nome'] ?? ''}'.trim())
        .where((name) => name != '·')
        .take(4)
        .toList(growable: false);
  }

  List<String> _distributionSummary() {
    final result = _preview?['resultado'];
    final distribution = result is Map ? result['distribuicao'] : null;
    if (distribution is! List) return const [];
    return distribution
        .whereType<Map>()
        .map((item) {
          final existing = item['tipo'] == 'cartao_existente';
          final label = existing ? 'Cartão existente' : 'Fora dos limites';
          return '$label · ${item['codigo'] ?? ''} · ${item['nome'] ?? ''} · '
              '${item['trechos'] ?? 0} trecho(s)';
        })
        .take(8)
        .toList(growable: false);
  }

  List<Map<String, dynamic>> _territories() => _territoriesFrom(_preview ?? {});

  List<Map<String, dynamic>> _territoriesFrom(Map<String, dynamic> response) {
    final result = response['resultado'];
    final territories = result is Map ? result['territorios'] : null;
    if (territories is! List) return const [];
    return territories
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  String _territoryCode(Map<String, dynamic> territory) =>
      '${territory['codigo'] ?? ''}'.trim();

  String _territoryKey(Map<String, dynamic> territory) =>
      '${territory['chave'] ?? _territoryCode(territory)}'.trim();

  String _territoryStatus(Map<String, dynamic> territory) {
    final status = territory['situacao'];
    return switch (status) {
      'trechos_novos' => '${territory['trechos_novos'] ?? 0} trecho(s) novo(s)',
      'ja_contemplado' => 'Ruas já representadas',
      'sem_ruas' => 'Sem ruas nomeadas no mapa',
      _ => 'Aguardando seleção para conferir',
    };
  }

  void _setAllTerritoriesSelected(bool selected) {
    setState(() {
      _selectedTerritoryCodes = selected
          ? _territories()
                .map(_territoryKey)
                .where((key) => key.isNotEmpty)
                .toSet()
          : {};
      _selectionSimulated = false;
    });
  }

  Widget _territorySelection() {
    final territories = _territories();
    if (territories.isEmpty) return const SizedBox.shrink();

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppCardHeader('Quais territórios são desta congregação?'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Selecione somente os seus. O mapa pode conter territórios de outras localidades.',
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.3,
                      color: AppColors.inkMid,
                    ),
                  ),
                ),
                if (territories.length > 1)
                  TextButton(
                    onPressed: _isBusy
                        ? null
                        : () => _setAllTerritoriesSelected(true),
                    child: const Text('Todos'),
                  ),
              ],
            ),
          ),
          for (final territory in territories) ...[
            const Divider(height: 1, color: AppColors.border),
            _TerritoryChoiceRow(
              title:
                  '${_territoryCode(territory)}${(territory['nome'] as String? ?? '').trim().isEmpty ? '' : ' · ${territory['nome']}'}',
              subtitle: _territoryStatus(territory),
              selected: _selectedTerritoryCodes.contains(
                _territoryKey(territory),
              ),
              onTap: _isBusy
                  ? null
                  : () => setState(() {
                      final code = _territoryKey(territory);
                      if (!_selectedTerritoryCodes.add(code)) {
                        _selectedTerritoryCodes.remove(code);
                      }
                      _selectionSimulated = false;
                    }),
            ),
          ],
          if (_selectedTerritoryCodes.isNotEmpty && !_selectionSimulated)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Text(
                'A seleção mudou. Confira novamente os números antes de importar.',
                style: TextStyle(fontSize: 13.5, color: AppColors.primary),
              ),
            ),
        ],
      ),
    );
  }

  List<String> _warnings() {
    final result = _preview?['resultado'];
    final warnings = result is Map ? result['avisos'] : null;
    if (warnings is! List) return const [];
    return warnings.whereType<String>().take(4).toList(growable: false);
  }

  String _friendlyError(Object error) {
    if (error is DioException) return MobileApi.messageForError(error);
    return error.toString().replaceFirst('Bad state: ', '');
  }

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(
      fontSize: 13.5,
      height: 1.3,
      color: AppColors.inkMid,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Escolha os territórios; só ruas novas entram nos cartões.',
            style: muted,
          ),
          const SizedBox(height: 14),
          AppButton.secondary(
            label: 'Escolher arquivo KML ou KMZ',
            icon: AppIcons.linkExterno,
            expand: true,
            onPressed: _isBusy ? null : _pickFile,
          ),
          if (_fileName != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const AppIcon(
                  AppIcons.mapa,
                  size: 22,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _fileName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${((_fileBytes?.length ?? 0) / 1024).ceil()} KB',
                        style: muted,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Remover arquivo',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  onPressed: _isBusy
                      ? null
                      : () => setState(() {
                          _fileName = null;
                          _fileBytes = null;
                          _preview = null;
                          _selectedTerritoryCodes = {};
                          _selectionSimulated = false;
                        }),
                  icon: const AppIcon(AppIcons.fechar, size: 20),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _mapsUrlController,
            enabled: !_isBusy,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            onChanged: (value) {
              if (value.trim().isNotEmpty && _fileBytes != null) {
                setState(() {
                  _fileName = null;
                  _fileBytes = null;
                  _preview = null;
                  _selectedTerritoryCodes = {};
                  _selectionSimulated = false;
                });
              } else if (_preview != null) {
                setState(() {
                  _preview = null;
                  _selectedTerritoryCodes = {};
                  _selectionSimulated = false;
                });
              }
            },
            decoration: const InputDecoration(
              labelText: 'Ou link/código do Google My Maps',
              hintText: 'Cole o link ou o código <iframe>',
              counterText: '',
            ),
            maxLength: 2048,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Cole a URL ou o código de incorporação do mapa.',
                  style: muted,
                ),
              ),
              const HelpButton(
                title: 'Mapa compartilhado',
                message: 'O mapa precisa estar compartilhado para qualquer pessoa com o link. Links de rotas comuns não incluem polígonos.',
              ),
            ],
          ),
          if (_preview != null) ...[
            const SizedBox(height: 16),
            _territorySelection(),
            const SizedBox(height: 8),
            if (!_selectionSimulated)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _selectedTerritoryCodes.isEmpty
                      ? 'Marque os territórios da congregação para conferir somente esses itens.'
                      : 'A prévia abaixo ainda não corresponde à seleção atual. Confira novamente antes de importar.',
                  style: muted,
                ),
              ),
            _ImportMapSummary(
              count: _count,
              sampleNames: _sampleNames(),
              distribution: _distributionSummary(),
              warnings: _warnings(),
              imported: _isImported,
            ),
          ],
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: const TextStyle(color: AppColors.danger, fontSize: 14),
            ),
          ],
          const SizedBox(height: 18),
          if (_isImported)
            AppButton.primary(
              label: 'Concluir',
              icon: AppIcons.check,
              expand: true,
              onPressed: () => Navigator.of(context).pop(),
            )
          else if (_preview == null)
            AppButton.primary(
              label: _isBusy ? 'Analisando mapa…' : 'Conferir sem gravar',
              loading: _isBusy,
              expand: true,
              onPressed: _isBusy ? null : _simulate,
            )
          else if (!_selectionSimulated)
            AppButton.primary(
              label: _isBusy
                  ? 'Conferindo seleção…'
                  : 'Conferir ${_selectedTerritoryCodes.length} selecionado(s)',
              loading: _isBusy,
              expand: true,
              onPressed: _isBusy || _selectedTerritoryCodes.isEmpty
                  ? null
                  : _simulateSelection,
            )
          else
            AppButton.primary(
              label: _isBusy ? 'Gerando cartões…' : 'Importar selecionados',
              loading: _isBusy,
              expand: true,
              onPressed: _isBusy ? null : _confirmImport,
            ),
        ],
      ),
    );
  }
}

class _TerritoryChoiceRow extends StatelessWidget {
  const _TerritoryChoiceRow({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : Colors.white,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: selected
                        ? AppColors.primary
                        : AppColors.borderStrong,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? const AppIcon(
                        AppIcons.check,
                        size: 16,
                        color: Colors.white,
                        strokeWidth: 2.6,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.inkMid,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ImportMapSummary extends StatelessWidget {
  const _ImportMapSummary({
    required this.count,
    required this.sampleNames,
    required this.distribution,
    required this.warnings,
    required this.imported,
  });

  final int Function(String key) count;
  final List<String> sampleNames;
  final List<String> distribution;
  final List<String> warnings;
  final bool imported;

  @override
  Widget build(BuildContext context) {
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Text(
        t.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: AppColors.inkWeak,
        ),
      ),
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            imported ? 'Importação concluída' : 'Prévia da importação',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _ImportCountChip('Territórios novos', count('criados')),
              _ImportCountChip('Com ruas novas', count('atualizados')),
              _ImportCountChip('Cartões', count('cartoes_rua_preparados')),
              _ImportCountChip(
                'Trechos novos',
                count('trechos_rua_preparados'),
              ),
              _ImportCountChip('Sem ruas', count('territorios_sem_ruas')),
              _ImportCountChip(
                'Já cobertos',
                count('territorios_ja_contemplados'),
              ),
              _ImportCountChip('Ignorados', count('ignorados')),
            ],
          ),
          if (!imported) ...[
            const SizedBox(height: 10),
            const Text(
              'Esta conferência não grava nenhuma alteração.',
              style: TextStyle(fontSize: 13.5, color: AppColors.inkMid),
            ),
          ],
          if (sampleNames.isNotEmpty) ...[
            label('Exemplos'),
            for (final name in sampleNames)
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
          if (distribution.isNotEmpty) ...[
            label('Destino dos trechos'),
            for (final item in distribution)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(item),
              ),
          ],
          if (warnings.isNotEmpty) ...[
            label('Observações'),
            for (final warning in warnings)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(warning),
              ),
          ],
        ],
      ),
    );
  }
}

class _ImportCountChip extends StatelessWidget {
  const _ImportCountChip(this.label, this.count);

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) => AppStatusChip(
    '$label · $count',
    count == 0 ? AppStatusTone.gray : AppStatusTone.brand,
  );
}
