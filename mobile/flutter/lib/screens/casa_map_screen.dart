import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as google_maps;
import 'package:latlong2/latlong.dart';

import '../location/ui/app_map.dart';
import '../location/ui/directions.dart';
import '../models/mobile_models.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'casa_shared.dart';
import 'map_point_sheets.dart';
import 'outing_work_screen.dart';
import 'street_card_detail_screen.dart';
import 'territory_details_sheet.dart';

const Color _historicalBoundaryColor = Color(0xFF75808A);

/// Camadas: `cartoes_rua` (padrão, só as ruas), `todos` (ruas e limites
/// históricos) e `limites_historicos`. Os limites antigos não respondem mais
/// pelo controle: ficam desligados até a pessoa pedir.
const String mapLayerStreets = 'cartoes_rua';

class CasaMapView extends ConsumerStatefulWidget {
  const CasaMapView({
    super.key,
    required this.state,
    required this.onSelectTerritory,
    required this.onSelectStreetCard,
    required this.searchQuery,
    required this.layerFilter,
    required this.groupFilter,
    required this.onSearchQueryChanged,
    required this.onLayerFilterChanged,
    required this.onGroupFilterChanged,
    required this.showMapPoints,
    required this.onShowMapPointsChanged,
    this.onMapCreated,
    this.onLocateCurrentPosition,
    this.isLocating = false,
    this.controller,
  });

  final MobileAppState state;
  final ValueChanged<Territory> onSelectTerritory;
  final ValueChanged<StreetCardSummary> onSelectStreetCard;
  final String searchQuery;
  final String layerFilter;
  final String? groupFilter;
  final ValueChanged<String> onSearchQueryChanged;
  final ValueChanged<String> onLayerFilterChanged;
  final ValueChanged<String?> onGroupFilterChanged;
  final bool showMapPoints;
  final ValueChanged<bool> onShowMapPointsChanged;

  /// Legado: o mapa único do app já traz o botão "onde estou".
  final ValueChanged<google_maps.GoogleMapController>? onMapCreated;
  final VoidCallback? onLocateCurrentPosition;
  final bool isLocating;
  final AppMapController? controller;

  @override
  ConsumerState<CasaMapView> createState() => _CasaMapViewState();
}

class _CasaMapViewState extends ConsumerState<CasaMapView> {
  late final AppMapController _controller =
      widget.controller ?? AppMapController();
  String? _fitKey;

  Future<void> _openCard(StreetCardSummary card) => showCasaStreetSheet(
    context,
    ref,
    card: card,
    canRegister: widget.state.canManageTerritoryCards,
    onOpenCard: widget.onSelectStreetCard,
  );

  void _selectTerritory(Territory territory) {
    final linked = widget.state.streetCards
        .where((card) => card.originTerritoryId == territory.id)
        .firstOrNull;
    if (linked != null) {
      unawaited(_openCard(linked));
    } else {
      widget.onSelectTerritory(territory);
    }
  }

  Future<void> _markHere() async {
    final position = await askMyPosition(context, ref);
    if (position == null || !mounted) return;
    await _markAt(position);
  }

  /// Ponto novo aparece no mapa mesmo que a camada de pontos esteja desligada.
  Future<void> _markAt(LatLng position) async {
    final saved = await showMapPointFormSheet(context, position: position);
    if (saved && mounted && !widget.showMapPoints) {
      widget.onShowMapPointsChanged(true);
    }
  }

  Future<void> _showOptions({
    required List<String> groups,
    required List<Territory> visibleTerritories,
  }) async {
    final state = widget.state;
    await showAppSheet<void>(
      context,
      title: 'Filtros do mapa',
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) {
          void layer(String value) {
            widget.onLayerFilterChanged(value);
            setSheet(() {});
          }

          final showLimits = widget.layerFilter != mapLayerStreets;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSheetGroup(
                label: 'Camadas',
                children: [
                  _ToggleItem(
                    key: const ValueKey('map-points-visibility'),
                    label: 'Pontos do mapa · ${state.mapPoints.length}',
                    detail:
                        state.mapPointsError ??
                        (state.canManageMapPoints
                            ? '$mapPointLongPressHint.'
                            : 'Inclui locais marcados como “Não bater”.'),
                    value: widget.showMapPoints,
                    onChanged: (v) {
                      widget.onShowMapPointsChanged(v);
                      setSheet(() {});
                    },
                  ),
                  if (state.canViewTerritories)
                    _ToggleItem(
                      key: const ValueKey('map-limites-historicos'),
                      label: 'Limites históricos',
                      detail: 'Desenho antigo dos territórios. Não vale mais para o controle.',
                      value: showLimits,
                      onChanged: (v) => layer(v ? 'todos' : mapLayerStreets),
                    ),
                ],
              ),
              if (groups.isNotEmpty)
                AppSheetGroup(
                  label: 'Grupo',
                  children: [
                    AppSheetItem(
                      label: 'Todos os grupos',
                      selected: widget.groupFilter == null,
                      onTap: () {
                        widget.onGroupFilterChanged(null);
                        setSheet(() {});
                      },
                    ),
                    for (final g in groups)
                      AppSheetItem(
                        label: g,
                        selected: widget.groupFilter == g,
                        onTap: () {
                          widget.onGroupFilterChanged(g);
                          setSheet(() {});
                        },
                      ),
                  ],
                ),
              if (showLimits && visibleTerritories.isNotEmpty)
                AppSheetGroup(
                  children: [
                    AppSheetItem(
                      label: 'Lista de limites (${visibleTerritories.length})',
                      icon: AppIcons.mapa,
                      arrow: true,
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _showTerritoryList(visibleTerritories);
                      },
                    ),
                  ],
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: AppButton.primary(
                  label: 'Pronto',
                  onPressed: () => Navigator.pop(sheetContext),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showTerritoryList(List<Territory> territories) {
    unawaited(
      showAppSheet<void>(
        context,
        title: 'Limites históricos',
        builder: (sheetContext) => AppListCard(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          children: [
            for (final territory in territories)
              AppListRow(
                title: '${territory.code} · ${territory.name}',
                subtitle: [
                  territory.situationLabel,
                  if (territory.group?.isNotEmpty == true) territory.group!,
                  if (territory.totalPlaces > 0)
                    '${territory.coveragePercent}% no histórico',
                ].join(' · '),
                icon: AppIcons.mapa,
                iconTone: AppStatusTone.gray,
                onTap: () {
                  Navigator.pop(sheetContext);
                  _selectTerritory(territory);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    if (state.selectedCongregationId == null && state.isSuperAdmin) {
      return const AppEmpty(
        icon: AppIcons.pessoas,
        message: 'Selecione uma congregação para ver o mapa dela.',
      );
    }
    if (!state.canViewTerritories && !state.canViewStreetCards) {
      return const AppEmpty(
        icon: AppIcons.alerta,
        message: 'Sua conta ainda não tem permissão para ver os cartões desta congregação.',
      );
    }
    final loading =
        state.isLoadingTerritories ||
        state.isLoadingMapPoints ||
        state.isLoadingStreetCards;
    final cardsWithGeometry = state.streetCards
        .where((c) => c.streetLines.any((l) => l.coordinates.length >= 2))
        .toList(growable: false);
    if (loading && state.territories.isEmpty && state.streetCards.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: AppSkeleton.cards(count: 2),
      );
    }
    if (state.territories.isEmpty &&
        cardsWithGeometry.isEmpty &&
        state.mapPoints.isEmpty) {
      return const AppEmpty(
        icon: AppIcons.mapa,
        message: 'Nenhum cartão com mapa ainda. Os cartões de rua aparecem aqui quando tiverem trechos cadastrados.',
      );
    }

    final showStreets = widget.layerFilter != 'limites_historicos';
    final showLimits = widget.layerFilter != mapLayerStreets;
    final visibleTerritories = filterTerritories(
      territories: state.canViewTerritories && showLimits
          ? state.territories
          : const <Territory>[],
      searchQuery: widget.searchQuery,
      situation: 'todos',
      group: widget.groupFilter,
    );
    final visibleCards = state.canViewStreetCards && showStreets
        ? cardsWithGeometry
              .where(
                (card) => card.matchesFilters(
                  searchQuery: widget.searchQuery,
                  groupFilter: widget.groupFilter,
                ),
              )
              .toList(growable: false)
        : const <StreetCardSummary>[];
    final selected = visibleTerritories
        .where((t) => t.id == state.selectedTerritoryId)
        .firstOrNull;
    final points = [
      for (final card in visibleCards)
        for (final line in card.streetLines) ...line.coordinates,
    ];
    final visibleMapPoints = widget.showMapPoints
        ? state.mapPoints
        : const <MapPoint>[];
    final initial =
        selected?.preferredCenter ??
        points.firstOrNull ??
        visibleMapPoints.firstOrNull?.position ??
        state.territories.firstOrNull?.preferredCenter ??
        const LatLng(-15.78, -47.93);

    final key =
        '${widget.searchQuery}|${widget.groupFilter}|${widget.layerFilter}';
    if (_fitKey != null && _fitKey != key && points.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_controller.fit(points));
      });
    }
    _fitKey = key;

    final groups =
        <String>{
            ...state.territories.map((t) => t.group?.trim() ?? ''),
            ...state.streetCards.map((c) => c.group.trim()),
          }.where((g) => g.isNotEmpty).toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final polygons = <google_maps.Polygon>{};
    for (final territory in visibleTerritories) {
      final isSelected = territory.id == selected?.id;
      for (final entry in territory.polygonRings().asMap().entries) {
        final rings = entry.value;
        polygons.add(
          google_maps.Polygon(
            polygonId: google_maps.PolygonId('${territory.id}-${entry.key}'),
            points: rings.first.map(toMap).toList(growable: false),
            holes: rings
                .skip(1)
                .map((r) => r.map(toMap).toList(growable: false))
                .toList(growable: false),
            fillColor: _historicalBoundaryColor.withValues(
              alpha: isSelected ? .12 : .045,
            ),
            strokeColor: _historicalBoundaryColor,
            strokeWidth: isSelected ? 3 : 2,
            consumeTapEvents: true,
            onTap: () => _selectTerritory(territory),
          ),
        );
      }
    }
    final polylines = <google_maps.Polyline>{};
    for (final card in visibleCards) {
      final color =
          CardSituation.fromSummary(card)?.lineColor ?? AppColors.inkWeak;
      for (final entry in card.streetLines.asMap().entries) {
        final coordinates = entry.value.coordinates;
        if (coordinates.length < 2) continue;
        polylines.add(
          google_maps.Polyline(
            polylineId: google_maps.PolylineId(
              'street-${card.id}-${entry.key}',
            ),
            points: coordinates.map(toMap).toList(growable: false),
            color: color,
            width: 6,
            consumeTapEvents: true,
            onTap: () => unawaited(_openCard(card)),
          ),
        );
      }
    }
    final markers = <google_maps.Marker>{
      for (final point in visibleMapPoints)
        google_maps.Marker(
          markerId: google_maps.MarkerId('map-point-${point.id}'),
          position: toMap(point.position),
          icon: google_maps.BitmapDescriptor.defaultMarkerWithHue(
            mapPointMarkerHue(point.color),
          ),
          onTap: () => showMapPointDetailsSheet(context, point),
        ),
    };

    final activeFilters =
        (widget.groupFilter == null ? 0 : 1) +
        (showLimits ? 1 : 0) +
        (widget.showMapPoints ? 1 : 0);

    return Column(
      children: [
        if (state.errorMessage != null)
          AppOfflineBanner(message: state.errorMessage!),
        Expanded(
          child: AppMap(
            initialTarget: initial,
            initialZoom: 14,
            fitTo: points,
            controller: _controller,
            polylines: polylines,
            polygons: polygons,
            markers: markers,
            onLongPress: state.canManageMapPoints ? _markAt : null,
            onTap: (p) {
              for (final territory in visibleTerritories.reversed) {
                if (territory.contains(p)) {
                  _selectTerritory(territory);
                  break;
                }
              }
            },
            overlays: [
              Positioned(
                left: 12,
                right: 12,
                top: 10,
                child: Row(
                  children: [
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: AppColors.cardShadow,
                        ),
                        child: CasaSearchField(
                          fieldKey: const ValueKey('territory-search'),
                          hint: 'Buscar cartão, rua ou grupo',
                          compact: true,
                          onChanged: widget.onSearchQueryChanged,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      button: true,
                      label: 'Filtros e camadas do mapa',
                      child: Material(
                        color: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: AppColors.borderStrong),
                        ),
                        child: InkWell(
                          key: const ValueKey('mapa-filtros'),
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _showOptions(
                            groups: groups,
                            visibleTerritories: visibleTerritories,
                          ),
                          child: SizedBox(
                            width: 46,
                            height: 46,
                            child: Stack(
                              alignment: Alignment.center,
                              clipBehavior: Clip.none,
                              children: [
                                const AppIcon(CasaIcons.filtros, size: 22),
                                if (activeFilters > 0 &&
                                    widget.groupFilter != null)
                                  const Positioned(
                                    top: 6,
                                    right: 6,
                                    child: CircleAvatar(
                                      radius: 4,
                                      backgroundColor: AppColors.danger,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (state.canManageMapPoints)
                Positioned(
                  left: 12,
                  top: 66,
                  child: Material(
                    color: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                      side: const BorderSide(color: AppColors.borderStrong),
                    ),
                    child: InkWell(
                      key: const ValueKey('mapa-marcar-aqui'),
                      borderRadius: BorderRadius.circular(22),
                      onTap: _markHere,
                      child: const SizedBox(
                        height: 44,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(
                                AppIcons.pino,
                                size: 18,
                                color: AppColors.primary,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Marcar aqui',
                                style: TextStyle(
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
                  ),
                ),
              Positioned(
                left: 12,
                // Deixa a marca do Google à vista (exigência do mapa).
                bottom: 34,
                child: _Legend(showLimits: showLimits),
              ),
              if (selected != null)
                Positioned(
                  left: 12,
                  right: 70,
                  bottom: 122,
                  child: _SelectedTerritoryChip(territory: selected),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Folha da rua tocada no mapa: último trabalho, Registrar trabalho,
/// Como chegar e Abrir cartão.
Future<void> showCasaStreetSheet(
  BuildContext context,
  WidgetRef ref, {
  required StreetCardSummary card,
  required bool canRegister,
  required ValueChanged<StreetCardSummary> onOpenCard,
}) => showAppSheet<void>(
  context,
  title: [card.code, card.name].where((p) => p.isNotEmpty).join(' · '),
  builder: (sheetContext) => CasaStreetSheetBody(
    card: card,
    canRegister: canRegister,
    onOpenCard: onOpenCard,
    hostContext: context,
    ref: ref,
  ),
);

/// Conteúdo da folha da rua (público para as capturas de tela).
class CasaStreetSheetBody extends StatelessWidget {
  const CasaStreetSheetBody({
    required this.card,
    required this.canRegister,
    required this.onOpenCard,
    required this.hostContext,
    required this.ref,
    super.key,
  });

  final StreetCardSummary card;
  final bool canRegister;
  final ValueChanged<StreetCardSummary> onOpenCard;
  final BuildContext hostContext;
  final WidgetRef ref;

  @override
  Widget build(BuildContext sheetContext) {
    final context = hostContext;
    final center = _centerOfCard(card);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardWorkDetailBlock(cardId: card.id, flat: true),
          const SizedBox(height: 4),
          // Vale nos três estados (não trabalhado, em andamento e concluído,
          // que abre nova volta); só o inatingível não recebe registro.
          if (canRegister && card.statusKey != 'inatingivel')
            AppButton.primary(
              key: const ValueKey('mapa-registrar-trabalho'),
              label: 'Registrar trabalho',
              icon: AppIcons.lapis,
              expand: true,
              onPressed: () async {
                Navigator.pop(sheetContext);
                final saved = await showCardWorkScreen(
                  context,
                  cardId: card.id,
                  canSave: true,
                );
                if (saved == true && context.mounted) {
                  ref.invalidate(cardWorkDetailProvider(card.id));
                  unawaited(
                    ref
                        .read(mobileAppControllerProvider.notifier)
                        .refreshStreetCards(force: true, includeGeometry: true),
                  );
                }
              },
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (center != null)
                Expanded(
                  child: AppButton.secondary(
                    key: const ValueKey('como-chegar'),
                    label: 'Como chegar',
                    icon: AppIcons.comoChegar,
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      showDirectionsSheet(
                        context,
                        destination: center,
                        label: 'Cartão ${card.code}',
                      );
                    },
                  ),
                ),
              if (center != null) const SizedBox(width: 8),
              Expanded(
                child: AppButton.secondary(
                  key: const ValueKey('mapa-abrir-cartao'),
                  label: 'Abrir cartão',
                  icon: AppIcons.mapa,
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    onOpenCard(card);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

LatLng? _centerOfCard(StreetCardSummary card) {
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

class _ToggleItem extends StatelessWidget {
  const _ToggleItem({
    required this.label,
    required this.detail,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final String detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => onChanged(!value),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.25,
                      color: AppColors.inkMid,
                    ),
                  ),
                ],
              ),
            ),
            Switch.adaptive(
              value: value,
              activeTrackColor: AppColors.primary,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.showLimits});

  final bool showLimits;

  @override
  Widget build(BuildContext context) {
    Widget item(Color color, String label) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14,
            height: 5,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .94),
        borderRadius: BorderRadius.circular(12),
        boxShadow: AppColors.cardShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          item(CardSituation.pending.lineColor, 'Não trabalhado'),
          item(CardSituation.inProgress.lineColor, 'Em andamento'),
          item(CardSituation.done.lineColor, 'Concluído'),
          if (showLimits) item(_historicalBoundaryColor, 'Limite histórico'),
        ],
      ),
    );
  }
}

/// Faixa do limite histórico escolhido, com o detalhe do cartão.
class _SelectedTerritoryChip extends ConsumerWidget {
  const _SelectedTerritoryChip({required this.territory});

  final Territory territory;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Material(
    color: Colors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: AppColors.borderStrong),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => showTerritoryDetailsSheet(
        context,
        title: 'Cartão ${territory.code} · ${territory.name}',
        loader: () => ref
            .read(mobileAppControllerProvider.notifier)
            .loadTerritoryDetails(territory.id),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${territory.code} · ${territory.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Limite histórico · ${territory.situationLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.inkMid,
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
  );
}

/// Mapa da Casa em casa como tela própria (seção "Mapa" do módulo).
class CasaMapScreen extends ConsumerStatefulWidget {
  const CasaMapScreen({this.showPoints = false, super.key});

  /// Abre com os pontos do mapa ligados (seção "Pontos").
  final bool showPoints;

  @override
  ConsumerState<CasaMapScreen> createState() => _CasaMapScreenState();
}

class _CasaMapScreenState extends ConsumerState<CasaMapScreen> {
  final AppMapController _map = AppMapController();
  String _query = '';
  String _layer = mapLayerStreets;
  String? _group;
  late bool _points = widget.showPoints;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final controller = ref.read(mobileAppControllerProvider.notifier);
      unawaited(controller.ensureMapsConfigured());
      unawaited(controller.refreshTerritories());
      unawaited(controller.refreshMapPoints());
      unawaited(controller.refreshStreetCards(includeGeometry: true));
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(mobileAppControllerProvider).requireValue;
    return AppPage(
      title: 'Mapa',
      body: CasaMapView(
        state: state,
        controller: _map,
        onSelectTerritory: (territory) {
          ref
              .read(mobileAppControllerProvider.notifier)
              .selectTerritory(territory.id);
          final center = territory.preferredCenter;
          if (center != null) unawaited(_map.moveTo(center, zoom: 15));
        },
        onSelectStreetCard: (card) => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => StreetCardDetailScreen(card: card),
          ),
        ),
        searchQuery: _query,
        layerFilter: _layer,
        groupFilter: _group,
        onSearchQueryChanged: (value) => setState(() => _query = value),
        onLayerFilterChanged: (value) => setState(() => _layer = value),
        onGroupFilterChanged: (value) => setState(() => _group = value),
        showMapPoints: _points,
        onShowMapPointsChanged: (value) => setState(() => _points = value),
      ),
    );
  }
}
