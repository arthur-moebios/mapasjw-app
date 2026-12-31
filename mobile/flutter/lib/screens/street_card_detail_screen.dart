import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as google_maps;
import 'package:latlong2/latlong.dart';

import '../data/mobile_api.dart';
import '../location/distance.dart';
import '../location/ui/app_map.dart';
import '../location/ui/directions.dart';
import '../location/ui/route_widgets.dart';
import '../models/mobile_models.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'casa_shared.dart';
import 'map_point_sheets.dart';
import 'outing_work_screen.dart';
import 'territory_details_sheet.dart';

class StreetCardDetailScreen extends ConsumerStatefulWidget {
  const StreetCardDetailScreen({required this.card, super.key});

  final StreetCardSummary card;

  @override
  ConsumerState<StreetCardDetailScreen> createState() =>
      _StreetCardDetailScreenState();
}

class _StreetCardDetailScreenState
    extends ConsumerState<StreetCardDetailScreen> {
  late Future<StreetCardDetail> _detail;
  String? _recordedRouteDayFilter;
  int? _recordedRouteUserFilter;
  List<StreetRecordedRoute>? _serverFilteredRoutes;
  bool _isLoadingRecordedRoutes = false;
  String? _recordedRoutesError;
  int _recordedRouteFilterRequestId = 0;

  @override
  void initState() {
    super.initState();
    _detail = _load();
  }

  Future<StreetCardDetail> _load() => ref
      .read(mobileAppControllerProvider.notifier)
      .loadStreetCard(widget.card.id);

  void _reload() => setState(() {
    _detail = _load();
    _resetRecordedRouteFilters();
  });

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(mobileAppControllerProvider).asData?.value;
    ref.listen(mobileAppControllerProvider, (previous, next) {
      final previousState = previous?.asData?.value;
      final currentState = next.asData?.value;
      if (previousState?.isTracking == true &&
          currentState?.isTracking == false &&
          previousState?.trackingStreetCardId == widget.card.id) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _reload();
        });
      }
    });

    return AppPage(
      title: widget.card.code.isEmpty
          ? 'Cartão de rua'
          : 'Cartão ${widget.card.code}',
      body: FutureBuilder<StreetCardDetail>(
        future: _detail,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: AppSkeleton.cards(count: 3),
            );
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return AppErrorState(
              message: snapshot.error == null
                  ? 'Não foi possível abrir o cartão. Tente de novo.'
                  : MobileApi.messageForError(snapshot.error!),
              onRetry: _reload,
            );
          }
          return _content(context, snapshot.data!, appState);
        },
      ),
    );
  }

  Widget _content(
    BuildContext context,
    StreetCardDetail detail,
    MobileAppState? appState,
  ) {
    final routeUsers = {
      for (final user in detail.recordedRouteUsers) user.id: user.name,
    };
    final visibleRoutes = _serverFilteredRoutes ?? detail.recordedRoutes;
    final isTrackingThisCard =
        appState?.isTracking == true &&
        appState?.trackingStreetCardId == detail.summary.id;
    final isTrackingAnotherCard =
        appState?.isTracking == true && !isTrackingThisCard;
    final isPreparingRoute = appState?.isStartingRoute == true;
    final summary = detail.summary;
    final situation =
        CardSituation.fromSummary(summary) ??
        CardSituation.fromSummary(widget.card);
    // Registrar vale em qualquer estado (concluído abre nova volta), menos
    // inatingível.
    final canWork =
        (appState?.canManageTerritoryCards ?? false) &&
        (summary.statusKey ?? widget.card.statusKey) != 'inatingivel';
    final destination = _destinationOf(detail);
    final streetCount = detail.streets.map((s) => s.name).toSet().length;
    final km = summary.meters != null
        ? summary.meters! / 1000
        : (detail.streets.isEmpty
              ? null
              : detail.streets.fold<double>(
                      0,
                      (s, l) => s + lineLengthMeters(l.coordinates),
                    ) /
                    1000);
    final support = [
      if (summary.neighborhood.isNotEmpty) summary.neighborhood,
      if (summary.group.isNotEmpty) summary.group,
      if (km != null && km > 0) formatKm(km),
      if (streetCount > 0) '$streetCount ${streetCount == 1 ? 'rua' : 'ruas'}',
    ].join(' · ');

    return RefreshIndicator(
      onRefresh: () async {
        final refresh = _load();
        setState(() {
          _detail = refresh;
          _resetRecordedRouteFilters();
        });
        try {
          await refresh;
        } on Object {
          // O FutureBuilder mostra o erro e oferece "Tentar de novo".
        }
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          SizedBox(
            height: 240,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: _CardMap(
                detail: detail,
                routes: visibleRoutes,
                situation: situation,
                currentPosition: isTrackingThisCard
                    ? appState?.currentPosition
                    : null,
                onExpand: () =>
                    _openStreetCardMap(context, detail, routes: visibleRoutes),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  summary.name.isEmpty
                      ? 'Cartão ${summary.code}'
                      : summary.name,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (situation != null) ...[
                const SizedBox(width: 8),
                CardSituationChip(
                  situation,
                  label: summary.statusLabel ?? widget.card.statusLabel,
                ),
              ],
            ],
          ),
          if (support.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                support,
                style: const TextStyle(fontSize: 14, color: AppColors.inkMid),
              ),
            ),
          if (destination != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: DistanceLabel(
                to: destination,
                askOnTap: true,
                style: const TextStyle(fontSize: 13.5, color: AppColors.inkMid),
              ),
            ),
          if (detail.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                detail.description,
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.35,
                  color: AppColors.ink,
                ),
              ),
            ),
          const SizedBox(height: 14),
          if (canWork)
            AppButton.primary(
              key: const ValueKey('card-registrar-trabalho'),
              label: 'Registrar trabalho',
              icon: AppIcons.lapis,
              expand: true,
              onPressed: () => _registerWork(summary.id, canWork),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (destination != null)
                Expanded(
                  child: AppButton.secondary(
                    key: const ValueKey('como-chegar'),
                    label: 'Como chegar',
                    icon: AppIcons.comoChegar,
                    onPressed: () => showDirectionsSheet(
                      context,
                      destination: destination,
                      label: [
                        'Cartão ${summary.code}',
                        if (detail.entrances.isNotEmpty)
                          detail.entrances.first.name,
                      ].join(' · '),
                    ),
                  ),
                ),
              if (destination != null &&
                  (appState?.canManageMapPoints ?? false))
                const SizedBox(width: 8),
              if (appState?.canManageMapPoints ?? false)
                Expanded(
                  child: AppButton.secondary(
                    key: const ValueKey('card-add-point'),
                    label: 'Adicionar ponto',
                    icon: AppIcons.pino,
                    onPressed: () => _chooseAddPointMode(detail, visibleRoutes),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (isTrackingThisCard)
            AppButton.danger(
              label: 'Encerrar trajeto',
              icon: AppIcons.parar,
              expand: true,
              onPressed: () =>
                  ref.read(mobileAppControllerProvider.notifier).stopRoute(),
            )
          else
            AppButton.secondary(
              key: const ValueKey('trajeto-iniciar'),
              label: isPreparingRoute
                  ? 'Preparando…'
                  : 'Iniciar trajeto neste cartão',
              icon: AppIcons.rota,
              expand: true,
              loading: isPreparingRoute,
              onPressed:
                  isPreparingRoute ||
                      isTrackingAnotherCard ||
                      !detail.canRecordRoute
                  ? null
                  : () => _startRoute(),
            ),
          if (isTrackingAnotherCard)
            const _Hint(
              'Há outro cartão com trajeto ativo. Encerre-o antes de iniciar um novo.',
            )
          else if (!detail.canRecordRoute && detail.routeMessage.isNotEmpty)
            _Hint(detail.routeMessage)
          else if (isTrackingThisCard && appState != null)
            _Hint(
              [
                appState.isTestTracking
                    ? 'Trajeto de teste: não altera a cobertura real.'
                    : 'A localização continua sendo registrada com a tela bloqueada.',
                if (appState.pendingRoutePoints > 0)
                  '${appState.pendingRoutePoints} ${appState.pendingRoutePoints == 1 ? 'ponto aguardando' : 'pontos aguardando'} envio.',
              ].join(' '),
            ),
          const SizedBox(height: 14),
          CardWorkDetailBlock(cardId: summary.id),
          if (detail.territoryDetails != null) ...[
            const SizedBox(height: 14),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TerritorySituationSummary.fromDetails(
                    detail.territoryDetails!,
                  ),
                  const SizedBox(height: 6),
                  AppButton.quiet(
                    key: const ValueKey('card-territory-details'),
                    label: 'Ver detalhes do cartão',
                    onPressed: () => showTerritoryDetailsSheet(
                      context,
                      title: 'Cartão ${detail.territoryDetails!.title}',
                      details: detail.territoryDetails,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const _Heading('Ruas'),
          if (detail.streets.isEmpty)
            const AppCard(
              child: Text(
                'Nenhum trecho de rua cadastrado.',
                style: TextStyle(color: AppColors.inkMid),
              ),
            )
          else
            AppListCard(
              children: [
                for (final street in detail.streets)
                  AppListRow(
                    title: street.name,
                    subtitle: [
                      if (street.startAddress.isNotEmpty) street.startAddress,
                      if (street.endAddress.isNotEmpty)
                        'até ${street.endAddress}',
                    ].join(' · ').ifEmpty,
                    icon: AppIcons.rota,
                    showArrow: false,
                  ),
              ],
            ),
          if (detail.entrances.isNotEmpty) ...[
            const _Heading('Entradas'),
            AppListCard(
              children: [
                for (final entrance in detail.entrances)
                  AppListRow(
                    title: entrance.name,
                    subtitle: 'Entrada marcada no mapa',
                    icon: AppIcons.pino,
                    iconTone: AppStatusTone.blue,
                    onTap: () => showDirectionsSheet(
                      context,
                      destination: entrance.position,
                      label: entrance.name,
                    ),
                  ),
              ],
            ),
          ],
          _Heading(
            'Percursos gravados',
            trailing: visibleRoutes.isEmpty ? null : '${visibleRoutes.length}',
          ),
          if (detail.recordedRoutes.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: AppButton.secondary(
                    key: const ValueKey('route-day-filter'),
                    label: _recordedRouteDayFilter == null
                        ? 'Qualquer dia'
                        : _recordedRouteDayLabel(_recordedRouteDayFilter!),
                    icon: AppIcons.calendario,
                    onPressed: () => _chooseRecordedRouteDate(detail),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton.secondary(
                    key: const ValueKey('route-user-filter'),
                    label: _recordedRouteUserFilter == null
                        ? 'Qualquer pessoa'
                        : (routeUsers[_recordedRouteUserFilter] ?? 'Pessoa'),
                    icon: AppIcons.pessoa,
                    onPressed: routeUsers.isEmpty
                        ? null
                        : () => _chooseRouteUser(detail, routeUsers),
                  ),
                ),
              ],
            ),
            if (_recordedRouteDayFilter != null ||
                _recordedRouteUserFilter != null)
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton.quiet(
                  label: 'Limpar filtros',
                  onPressed: () => _loadRecordedRoutes(detail),
                ),
              ),
            if (_isLoadingRecordedRoutes)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (_recordedRoutesError != null) _Hint(_recordedRoutesError!),
            const SizedBox(height: 8),
          ],
          if (detail.recordedRoutes.isEmpty)
            AppCard(
              child: Text(
                isTrackingThisCard
                    ? 'O trajeto está ativo. Os pontos aguardando envio aparecerão aqui quando forem sincronizados.'
                    : 'Ainda não há trajetos neste cartão. Puxe a tela para atualizar depois de gravar um.',
                style: const TextStyle(color: AppColors.inkMid, height: 1.35),
              ),
            )
          else if (visibleRoutes.isEmpty)
            const AppCard(
              child: Text(
                'Nenhum percurso corresponde a estes filtros.',
                style: TextStyle(color: AppColors.inkMid),
              ),
            )
          else
            AppListCard(
              children: [
                for (final route in visibleRoutes)
                  AppListRow(
                    title:
                        '${route.isTest ? 'Teste' : 'Percurso'} · ${route.name}',
                    subtitle:
                        '${_recordedRouteTimeLabel(route)} · ${route.pointCount} posições',
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: route.color.withValues(alpha: .15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: AppIcon(
                        AppIcons.rota,
                        size: 20,
                        color: route.color,
                      ),
                    ),
                    onTap: () => _openStreetCardMap(
                      context,
                      detail,
                      focusRouteId: route.id,
                      routes: visibleRoutes,
                    ),
                  ),
              ],
            ),
          if (detail.canTestRoute) ...[
            const _Heading('Teste de trajeto'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'O teste fica só neste cartão e não altera a cobertura.',
                    style: TextStyle(fontSize: 13.5, color: AppColors.inkMid),
                  ),
                  const SizedBox(height: 10),
                  AppButton.secondary(
                    label: 'Testar trajeto neste cartão',
                    onPressed: isPreparingRoute || appState?.isTracking == true
                        ? null
                        : () => _startRoute(testMode: true),
                  ),
                  if (detail.testRoutePointsCount > 0) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${detail.testRoutePointsCount} ${detail.testRoutePointsCount == 1 ? 'ponto' : 'pontos'} de teste',
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: AppColors.inkMid,
                            ),
                          ),
                        ),
                        AppButton.quiet(
                          label: 'Limpar teste',
                          icon: AppIcons.lixeira,
                          onPressed: appState?.isTracking == true
                              ? null
                              : () => _clearTestPoints(detail),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (detail.originTerritoryId != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'Território de origem: ${summary.originTerritoryCode} · ${summary.originTerritoryName}.',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.inkWeak,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Entrada do cartão ou, sem ela, o meio das ruas.
  LatLng? _destinationOf(StreetCardDetail detail) {
    if (detail.entrances.isNotEmpty) return detail.entrances.first.position;
    final points = [for (final s in detail.streets) ...s.coordinates];
    if (points.isEmpty) return null;
    var lat = 0.0, lng = 0.0;
    for (final p in points) {
      lat += p.latitude;
      lng += p.longitude;
    }
    return LatLng(lat / points.length, lng / points.length);
  }

  Future<void> _registerWork(int cardId, bool canSave) async {
    final saved = await showCardWorkScreen(
      context,
      cardId: cardId,
      canSave: canSave,
    );
    if (saved == true && mounted) {
      ref.invalidate(cardWorkDetailProvider(cardId));
      unawaited(
        ref
            .read(mobileAppControllerProvider.notifier)
            .refreshStreetCards(force: true, includeGeometry: true),
      );
      _reload();
    }
  }

  void _resetRecordedRouteFilters() {
    _recordedRouteFilterRequestId++;
    _recordedRouteDayFilter = null;
    _recordedRouteUserFilter = null;
    _serverFilteredRoutes = null;
    _isLoadingRecordedRoutes = false;
    _recordedRoutesError = null;
  }

  Future<void> _chooseRouteUser(
    StreetCardDetail detail,
    Map<int, String> users,
  ) async {
    final picked = await showAppSheet<int>(
      context,
      title: 'Percursos de quem?',
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Todas as pessoas',
            selected: _recordedRouteUserFilter == null,
            onTap: () => Navigator.pop(ctx, -1),
          ),
          for (final entry in users.entries)
            AppSheetItem(
              label: entry.value,
              selected: _recordedRouteUserFilter == entry.key,
              onTap: () => Navigator.pop(ctx, entry.key),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    await _loadRecordedRoutes(
      detail,
      routeDate: _recordedRouteDayFilter,
      routeUserId: picked == -1 ? null : picked,
    );
  }

  Future<void> _chooseRecordedRouteDate(StreetCardDetail detail) async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate:
          DateTime.tryParse(_recordedRouteDayFilter ?? '') ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (selectedDate == null || !mounted) return;

    await _loadRecordedRoutes(
      detail,
      routeDate: _recordedRouteDayKey(selectedDate),
      routeUserId: _recordedRouteUserFilter,
    );
  }

  Future<void> _loadRecordedRoutes(
    StreetCardDetail detail, {
    String? routeDate,
    int? routeUserId,
  }) async {
    final requestId = ++_recordedRouteFilterRequestId;
    setState(() {
      _recordedRouteDayFilter = routeDate;
      _recordedRouteUserFilter = routeUserId;
      _serverFilteredRoutes = routeDate == null && routeUserId == null
          ? null
          : const [];
      _isLoadingRecordedRoutes = routeDate != null || routeUserId != null;
      _recordedRoutesError = null;
    });
    if (routeDate == null && routeUserId == null) return;

    try {
      final routes = await ref
          .read(mobileAppControllerProvider.notifier)
          .loadStreetCardRoutes(
            streetCardId: detail.summary.id,
            routeDate: routeDate,
            routeUserId: routeUserId,
          );
      if (!mounted || requestId != _recordedRouteFilterRequestId) return;
      setState(() {
        _serverFilteredRoutes = routes;
        _isLoadingRecordedRoutes = false;
      });
    } on Object catch (error) {
      if (!mounted || requestId != _recordedRouteFilterRequestId) return;
      setState(() {
        _isLoadingRecordedRoutes = false;
        _recordedRoutesError = MobileApi.messageForError(error);
      });
    }
  }

  Future<void> _startRoute({bool testMode = false}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RouteScreen(
          streetCardId: widget.card.id,
          testMode: testMode,
          title: testMode ? 'Teste de trajeto' : 'Trajeto do cartão',
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _clearTestPoints(StreetCardDetail detail) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'Limpar trajeto de teste?',
      message:
          'Apaga só ${detail.testRoutePointsCount == 1 ? 'o ponto' : 'os ${detail.testRoutePointsCount} pontos'} de teste deste cartão. Trajetos reais ficam.',
      confirmLabel: 'Limpar teste',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final message = await ref
        .read(mobileAppControllerProvider.notifier)
        .clearStreetCardTestRoutePoints(widget.card.id);
    if (!mounted) return;
    showAppToast(context, message ?? 'Teste limpo.');
    _reload();
  }

  Future<void> _chooseAddPointMode(
    StreetCardDetail detail,
    List<StreetRecordedRoute> routes,
  ) async {
    final choice = await showAppSheet<String>(
      context,
      title: 'Adicionar ponto',
      builder: (sheetContext) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Usar minha posição',
            icon: AppIcons.localizacao,
            onTap: () => Navigator.pop(sheetContext, 'here'),
          ),
          AppSheetItem(
            label: 'Escolher no mapa (toque e segure)',
            icon: AppIcons.pino,
            onTap: () => Navigator.pop(sheetContext, 'map'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'here') {
      await addMapPointAtCurrentLocation(context, ref);
    } else {
      _openStreetCardMap(context, detail, routes: routes);
    }
  }

  void _openStreetCardMap(
    BuildContext context,
    StreetCardDetail detail, {
    String? focusRouteId,
    List<StreetRecordedRoute>? routes,
  }) {
    final appState = ref.read(mobileAppControllerProvider).asData?.value;
    final currentPosition =
        appState?.isTracking == true &&
            appState?.trackingStreetCardId == detail.summary.id
        ? appState?.currentPosition
        : null;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StreetCardMapScreen(
          detail: detail,
          routes: routes,
          focusRouteId: focusRouteId,
          currentPosition: currentPosition,
        ),
      ),
    );
  }
}

extension on String {
  String? get ifEmpty => isEmpty ? null : this;
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 22, 2, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: AppColors.inkWeak,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.inkWeak,
            ),
          ),
      ],
    ),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13.5,
        height: 1.35,
        color: AppColors.inkMid,
      ),
    ),
  );
}

/// Mapa em tela cheia do cartão (ruas, entradas, percursos e pontos).
class StreetCardMapScreen extends ConsumerWidget {
  const StreetCardMapScreen({
    required this.detail,
    this.routes,
    this.focusRouteId,
    this.currentPosition,
    super.key,
  });

  final StreetCardDetail detail;
  final List<StreetRecordedRoute>? routes;
  final String? focusRouteId;
  final LatLng? currentPosition;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: 'Mapa · ${detail.summary.code}',
    body: _CardMap(
      detail: detail,
      routes: routes,
      expanded: true,
      focusRouteId: focusRouteId,
      currentPosition: currentPosition,
      situation: CardSituation.fromSummary(detail.summary),
    ),
  );
}

class _CardMap extends ConsumerWidget {
  const _CardMap({
    required this.detail,
    this.routes,
    this.expanded = false,
    this.onExpand,
    this.focusRouteId,
    this.currentPosition,
    this.situation,
  });

  final StreetCardDetail detail;
  final List<StreetRecordedRoute>? routes;
  final bool expanded;
  final VoidCallback? onExpand;
  final String? focusRouteId;
  final LatLng? currentPosition;
  final CardSituation? situation;

  List<LatLng> _fitPoints(List<StreetRecordedRoute> routes) {
    for (final route in routes) {
      if (route.id == focusRouteId && route.coordinates.isNotEmpty) {
        return route.coordinates;
      }
    }
    return [
      for (final street in detail.streets) ...street.coordinates,
      for (final entrance in detail.entrances) entrance.position,
      for (final route in routes) ...route.coordinates,
      ?currentPosition,
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visibleRoutes = routes ?? detail.recordedRoutes;
    final fit = _fitPoints(visibleRoutes);
    final appState = ref.watch(mobileAppControllerProvider).asData?.value;
    final canManagePoints = appState?.canManageMapPoints ?? false;
    final cardPoints = mapPointsNear(appState?.mapPoints ?? const [], [
      for (final street in detail.streets) ...street.coordinates,
      for (final entrance in detail.entrances) entrance.position,
    ]);
    final color = situation?.lineColor ?? AppColors.primary;

    return AppMap(
      initialTarget: fit.isNotEmpty
          ? fit.first
          : const LatLng(-23.5505, -46.6333),
      fitTo: fit,
      onLongPress: canManagePoints
          ? (position) => showMapPointFormSheet(context, position: position)
          : null,
      polylines: {
        for (final entry in detail.streets.asMap().entries)
          if (entry.value.coordinates.length > 1)
            google_maps.Polyline(
              polylineId: google_maps.PolylineId('street-${entry.key}'),
              points: entry.value.coordinates.map(toMap).toList(),
              width: 5,
              color: color,
            ),
        for (final route in visibleRoutes)
          if (route.coordinates.length > 1)
            google_maps.Polyline(
              polylineId: google_maps.PolylineId('route-${route.id}'),
              points: route.coordinates.map(toMap).toList(),
              width: route.id == focusRouteId ? 9 : (route.isTest ? 4 : 6),
              color: route.color,
            ),
      },
      markers: {
        for (final point in cardPoints)
          google_maps.Marker(
            markerId: google_maps.MarkerId('map-point-${point.id}'),
            position: toMap(point.position),
            icon: google_maps.BitmapDescriptor.defaultMarkerWithHue(
              mapPointMarkerHue(point.color),
            ),
            onTap: () => showMapPointDetailsSheet(context, point),
          ),
        for (final entry in detail.entrances.asMap().entries)
          google_maps.Marker(
            markerId: google_maps.MarkerId('entrance-${entry.key}'),
            position: toMap(entry.value.position),
            icon: google_maps.BitmapDescriptor.defaultMarkerWithHue(
              google_maps.BitmapDescriptor.hueAzure,
            ),
            infoWindow: google_maps.InfoWindow(title: entry.value.name),
          ),
      },
      overlays: [
        if (!expanded && onExpand != null)
          Positioned(
            left: 10,
            top: 10,
            child: Semantics(
              button: true,
              label: 'Abrir mapa em tela cheia',
              child: Material(
                color: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.borderStrong),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onExpand,
                  child: const SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(child: AppIcon(AppIcons.mapa, size: 22)),
                  ),
                ),
              ),
            ),
          ),
        if (expanded && canManagePoints)
          Positioned(
            left: 12,
            right: 70,
            bottom: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: AppColors.cardShadow,
              ),
              child: const Text(
                mapPointLongPressHint,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: AppColors.inkMid),
              ),
            ),
          ),
      ],
    );
  }
}

String _recordedRouteTimeLabel(StreetRecordedRoute route) {
  final start = route.startedAt;
  if (start == null) return 'Horário não disponível';

  final end = route.endedAt ?? start;
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  final day = '${twoDigits(start.day)}/${twoDigits(start.month)}/${start.year}';
  final startTime = '${twoDigits(start.hour)}:${twoDigits(start.minute)}';
  final endTime = '${twoDigits(end.hour)}:${twoDigits(end.minute)}';

  return '$day · $startTime–$endTime';
}

String _recordedRouteDayKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String _recordedRouteDayLabel(String dayKey) {
  final day = DateTime.tryParse(dayKey);
  if (day == null) return dayKey;
  return '${day.day.toString().padLeft(2, '0')}/'
      '${day.month.toString().padLeft(2, '0')}/${day.year}';
}
