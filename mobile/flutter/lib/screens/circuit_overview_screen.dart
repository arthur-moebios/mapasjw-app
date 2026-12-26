import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';

import '../location/ui/app_map.dart';
import '../models/mobile_models.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';

/// Superadministrador: limites e atividade de todas as congregações.
class CircuitOverviewScreen extends ConsumerStatefulWidget {
  const CircuitOverviewScreen({super.key});

  @override
  ConsumerState<CircuitOverviewScreen> createState() =>
      _CircuitOverviewScreenState();
}

class _CircuitOverviewScreenState extends ConsumerState<CircuitOverviewScreen> {
  Future<CircuitOverviewData>? _overviewFuture;
  final _map = AppMapController();
  int? _congregationFilter;

  @override
  void initState() {
    super.initState();
    _overviewFuture = _load();
  }

  Future<CircuitOverviewData> _load() =>
      ref.read(mobileAppControllerProvider.notifier).loadCircuitOverview();

  Future<void> _refresh() async {
    setState(() => _overviewFuture = _load());
    try {
      await _overviewFuture;
    } on Object {
      // O erro aparece na tela.
    }
  }

  List<CircuitBoundary> _visible(CircuitOverviewData o) => [
    for (final b in o.boundaries)
      if (_congregationFilter == null ||
          b.congregationId == _congregationFilter)
        b,
  ];

  Future<void> _pickFilter(CircuitOverviewData overview) async {
    final picked = await showAppSheet<int>(
      context,
      title: 'Mostrar congregação',
      builder: (ctx) => AppSheetGroup(
        children: [
          AppSheetItem(
            label: 'Todas as congregações',
            selected: _congregationFilter == null,
            onTap: () => Navigator.of(ctx).pop(0),
          ),
          for (final c in overview.congregations)
            AppSheetItem(
              label: c.name,
              selected: _congregationFilter == c.id,
              onTap: () => Navigator.of(ctx).pop(c.id),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _congregationFilter = picked == 0 ? null : picked);
    final points = _visible(overview).expand(_points).toList(growable: false);
    if (points.isNotEmpty) _map.fit(points);
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Circuito RJ-14',
      body: FutureBuilder<CircuitOverviewData>(
        future: _overviewFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: AppSkeleton.cards(count: 3),
            );
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return AppErrorState(
              message: error is StateError ? error.message.toString() : 'Não foi possível carregar o circuito. Confira sua conexão.',
              onRetry: _refresh,
            );
          }
          final overview = snapshot.data!;
          final boundaries = _visible(overview);
          final congregations = [
            for (final c in overview.congregations)
              if (_congregationFilter == null || c.id == _congregationFilter) c,
          ];
          final filterName = _congregationFilter == null
              ? 'Todas as congregações'
              : overview.congregations
                    .where((c) => c.id == _congregationFilter)
                    .map((c) => c.name)
                    .firstOrNull;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                const Text(
                  'Limites e atividade por congregação, sem dados pessoais.',
                  style: TextStyle(fontSize: 14, color: AppColors.inkMid),
                ),
                const SizedBox(height: 14),
                _Totals(totals: overview.totals),
                const SizedBox(height: 18),
                AppListCard(
                  children: [
                    AppListRow(
                      key: const ValueKey('circuito-filtro'),
                      icon: AppIcons.inicio,
                      title: filterName ?? 'Todas as congregações',
                      subtitle: 'Mostrar congregação',
                      onTap: () => _pickFilter(overview),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: 300,
                    child: AppMap(
                      initialTarget:
                          boundaries.expand(_points).firstOrNull ??
                          const LatLng(-22.43, -43.13),
                      initialZoom: 9,
                      fitTo: boundaries.expand(_points).toList(growable: false),
                      polygons: _polygons(boundaries),
                      controller: _map,
                      showLocationButton: false,
                    ),
                  ),
                ),
                const _GroupLabel('Atividade por congregação'),
                if (congregations.isEmpty)
                  const AppEmpty(
                    message: 'Nenhuma congregação neste circuito. Os limites ainda não foram cadastrados.',
                    icon: AppIcons.mapa,
                  )
                else
                  for (final c in congregations) ...[
                    _SummaryCard(summary: c),
                    const SizedBox(height: 10),
                  ],
                const Text(
                  'Dias de percurso por congregação; testes ficam fora.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.inkWeak),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        color: AppColors.inkWeak,
      ),
    ),
  );
}

class _Totals extends StatelessWidget {
  const _Totals({required this.totals});

  final CircuitOverviewTotals totals;

  @override
  Widget build(BuildContext context) {
    final tiles = [
      (totals.congregations, 'Congregações'),
      (totals.boundaries, 'Limites históricos'),
      (totals.streetCards, 'Cartões de rua'),
      (totals.streetSegments, 'Trechos de rua'),
      (totals.workEntries, 'Registros de trabalho'),
      (totals.routePoints, 'Pontos de percurso'),
    ];
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      rows.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _Tile(tiles[i].$1, tiles[i].$2)),
                const SizedBox(width: 10),
                Expanded(child: _Tile(tiles[i + 1].$1, tiles[i + 1].$2)),
              ],
            ),
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.value, this.label);

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '$value',
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            height: 1.3,
            color: AppColors.inkMid,
          ),
        ),
      ],
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary});

  final CircuitCongregationSummary summary;

  @override
  Widget build(BuildContext context) {
    final usage = summary.legacyUsagePercent;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: summary.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  summary.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              AppStatusChip(
                '${summary.boundaries} ${summary.boundaries == 1 ? 'limite' : 'limites'}',
                AppStatusTone.gray,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppStatusChip(
                '${summary.streetCards} cartões de rua',
                AppStatusTone.brand,
              ),
              AppStatusChip(
                '${summary.streetSegments} trechos',
                AppStatusTone.blue,
              ),
              AppStatusChip(
                '${summary.routeDays} dias de percurso',
                AppStatusTone.green,
              ),
            ],
          ),
          const Divider(height: 24),
          Text(
            summary.legacyCards == 0
                ? 'Sem cartões históricos para medir uso'
                : 'Cartões históricos com registro: ${summary.legacyCardsWorked} de ${summary.legacyCards}${usage == null ? '' : ' · $usage%'}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            '${summary.workEntries} registros de trabalho · ${summary.routePoints} pontos de percurso',
            style: const TextStyle(fontSize: 13, color: AppColors.inkMid),
          ),
        ],
      ),
    );
  }
}

Set<gm.Polygon> _polygons(List<CircuitBoundary> boundaries) {
  final result = <gm.Polygon>{};
  for (final boundary in boundaries) {
    final type = boundary.geometry['type'];
    final coordinates = boundary.geometry['coordinates'];
    if (type == 'Polygon' && coordinates is List) {
      _addPolygon(result, boundary, coordinates, 0);
    } else if (type == 'MultiPolygon' && coordinates is List) {
      for (var i = 0; i < coordinates.length; i++) {
        final polygon = coordinates[i];
        if (polygon is List) _addPolygon(result, boundary, polygon, i);
      }
    }
  }
  return result;
}

void _addPolygon(
  Set<gm.Polygon> result,
  CircuitBoundary boundary,
  List<dynamic> rings,
  int part,
) {
  if (rings.isEmpty) return;
  final outer = _coordinates(rings.first);
  if (outer.length < 3) return;
  final holes = [
    for (final ring in rings.skip(1))
      if (_coordinates(ring).length >= 3) _coordinates(ring),
  ];
  result.add(
    gm.Polygon(
      polygonId: gm.PolygonId(
        'boundary-${boundary.congregationId}-${boundary.label}-$part',
      ),
      points: [for (final p in outer) gm.LatLng(p.latitude, p.longitude)],
      holes: [
        for (final h in holes)
          [for (final p in h) gm.LatLng(p.latitude, p.longitude)],
      ],
      strokeColor: boundary.color,
      strokeWidth: 2,
      fillColor: boundary.color.withValues(alpha: 0.18),
    ),
  );
}

List<LatLng> _coordinates(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final pair in raw.whereType<List>())
      if (pair.length >= 2)
        LatLng((pair[1] as num).toDouble(), (pair[0] as num).toDouble()),
  ];
}

Iterable<LatLng> _points(CircuitBoundary boundary) sync* {
  final coordinates = boundary.geometry['coordinates'];
  if (coordinates is! List) return;
  final type = boundary.geometry['type'];
  if (type == 'Polygon') {
    for (final ring in coordinates) {
      yield* _coordinates(ring);
    }
  } else if (type == 'MultiPolygon') {
    for (final polygon in coordinates) {
      if (polygon is! List) continue;
      for (final ring in polygon) {
        yield* _coordinates(ring);
      }
    }
  }
}
