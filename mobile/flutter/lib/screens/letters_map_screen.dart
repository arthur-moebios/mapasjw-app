import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';

import '../location/distance.dart';
import '../location/my_location.dart';
import '../location/ui/app_map.dart';
import '../location/ui/directions.dart';
import '../models/mobile_models.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'letters_common.dart';
import 'letters_screen.dart';

/// Mapa das cartas: condomínios coloridos pela situação, filtro, "Perto de
/// você" e os que ainda não têm localização.
class LettersMapScreen extends ConsumerStatefulWidget {
  const LettersMapScreen({super.key});

  @override
  ConsumerState<LettersMapScreen> createState() => _LettersMapScreenState();
}

class _LettersMapScreenState extends ConsumerState<LettersMapScreen> {
  final AppMapController _map = AppMapController();
  CondominiumSituation? _filter;
  final DraggableScrollableController _sheet = DraggableScrollableController();
  double _sheetSize = _NearbySheet.minSize;
  final Map<(CondominiumSituation, bool), gm.BitmapDescriptor> _icons = {};

  @override
  void initState() {
    super.initState();
    unawaited(_buildIcons());
    _sheet.addListener(() {
      if (_sheet.isAttached && mounted) {
        setState(() => _sheetSize = _sheet.size);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = ref.read(mobileAppControllerProvider).asData?.value;
      if (s != null && s.canViewLetters && s.condominiums.isEmpty) {
        ref.read(mobileAppControllerProvider.notifier).refreshCondominiums();
      }
    });
  }

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  Future<void> _buildIcons() async {
    try {
      for (final s in CondominiumSituation.values) {
        for (final approx in [false, true]) {
          final bytes = await _pin(s.color, approx);
          if (!mounted) return;
          _icons[(s, approx)] = gm.BitmapDescriptor.bytes(
            bytes,
            imagePixelRatio: 3,
          );
        }
      }
      if (mounted) setState(() {});
    } on Object {
      // Sem bitmap: vale o marcador padrão do mapa.
    }
  }

  static Future<Uint8List> _pin(Color color, bool approximate) async {
    const px = 108.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const c = Offset(px / 2, px / 2);
    canvas.drawCircle(c, 40, Paint()..color = Colors.white);
    canvas.drawCircle(c, 31, Paint()..color = color);
    canvas.drawCircle(c, 10, Paint()..color = Colors.white);
    if (approximate) {
      final dash = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = color;
      const n = 14;
      for (var i = 0; i < n; i++) {
        final a = i * 2 * math.pi / n;
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: 46),
          a,
          math.pi / n,
          false,
          dash,
        );
      }
    }
    final image = await recorder.endRecording().toImage(108, 108);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  void _open(CondominiumSummary c) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CondominiumLettersScreen(condominium: c),
      ),
    );
  }

  Future<void> _showCondominium(CondominiumSummary c) async {
    final position = c.position;
    if (position != null) unawaited(_map.moveTo(position, zoom: 17));
    final container = ProviderScope.containerOf(context);
    await showAppSheet<void>(
      context,
      title: c.name,
      builder: (ctx) => UncontrolledProviderScope(
        container: container,
        child: _CondominiumSheet(
          condominium: c,
          onOpen: () {
            Navigator.of(ctx).pop();
            _open(c);
          },
        ),
      ),
    );
  }

  Future<void> _showMissing(List<CondominiumSummary> missing) =>
      showAppSheet<void>(
        context,
        title: 'Sem localização (${missing.length})',
        builder: (ctx) => AppListCard(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          children: [
            for (final c in missing)
              AppListRow(
                icon: LetterIcons.predio,
                title: c.name,
                subtitle: c.address.isEmpty ? c.code : c.address,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _open(c);
                },
              ),
          ],
        ),
      );

  Future<void> _pickFilter(Map<CondominiumSituation, int> counts, int total) =>
      showAppSheet<void>(
        context,
        title: 'Mostrar no mapa',
        builder: (ctx) => AppSheetGroup(
          children: [
            AppSheetItem(
              label: 'Todos · $total',
              selected: _filter == null,
              onTap: () {
                setState(() => _filter = null);
                Navigator.of(ctx).pop();
              },
            ),
            for (final s in CondominiumSituation.values)
              AppSheetItem(
                label: '${s.label} · ${counts[s]}',
                selected: _filter == s,
                onTap: () {
                  setState(() => _filter = s);
                  Navigator.of(ctx).pop();
                },
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(mobileAppControllerProvider).requireValue;
    if (!state.canViewLetters) {
      return const AppPage(
        title: 'Mapa',
        body: AppEmpty(
          icon: LetterIcons.cadeado,
          message: 'Seu perfil não tem permissão para ver o mapa das cartas.',
        ),
      );
    }
    final all = state.condominiums;
    if (state.isLoadingLetters && all.isEmpty) {
      return const AppPage(title: 'Mapa', body: AppSkeleton.cards());
    }
    if (all.isEmpty) {
      return AppPage(
        title: 'Mapa',
        body: state.lettersError != null
            ? AppErrorState(
                message: state.lettersError!,
                onRetry: () => ref
                    .read(mobileAppControllerProvider.notifier)
                    .refreshCondominiums(force: true),
              )
            : const AppEmpty(
                icon: LetterIcons.predio,
                message: 'Nenhum condomínio para mostrar no mapa.',
              ),
      );
    }

    final me = ref.watch(myLocationProvider.select((s) => s.position));
    final located = all.where((c) => c.position != null).toList();
    final missing = all.where((c) => c.position == null).toList();
    final counts = countBySituation(located);
    final visible = located
        .where((c) => _filter == null || c.situation == _filter)
        .toList();
    final points = [for (final c in visible) c.position!];
    final center = points.isEmpty
        ? const LatLng(-15.78, -47.93)
        : LatLng(
            points.map((p) => p.latitude).reduce((a, b) => a + b) /
                points.length,
            points.map((p) => p.longitude).reduce((a, b) => a + b) /
                points.length,
          );
    final near = sortByDistance(
      located,
      me,
      (c) => c.position,
    ).take(5).toList();

    final markers = <gm.Marker>{
      for (final c in visible)
        gm.Marker(
          markerId: gm.MarkerId('cond-${c.id}'),
          position: toMap(c.position!),
          anchor: const Offset(.5, .5),
          icon:
              _icons[(c.situation, c.locationApproximate)] ??
              gm.BitmapDescriptor.defaultMarker,
          onTap: () => _showCondominium(c),
        ),
    };

    return AppPage(
      title: 'Mapa',
      body: LayoutBuilder(
        builder: (context, box) => AppMap(
          initialTarget: center,
          initialZoom: points.isEmpty ? 4 : 14,
          fitTo: points,
          markers: markers,
          controller: _map,
          padding: EdgeInsets.only(bottom: _sheetSize * box.maxHeight),
          overlays: [
            Positioned(left: 12, top: 12, child: _Legend(filter: _filter)),
            Positioned(
              right: 12,
              top: 12,
              child: _MapPill(
                key: const ValueKey('filtro-mapa'),
                label: _filter == null ? 'Todos' : _filter!.label,
                count: _filter == null ? located.length : counts[_filter],
                onTap: () => _pickFilter(counts, located.length),
              ),
            ),
            if (missing.isNotEmpty)
              Positioned(
                right: 12,
                top: 60,
                child: _MapPill(
                  key: const ValueKey('sem-localizacao'),
                  label: 'Sem localização',
                  count: missing.length,
                  tone: true,
                  onTap: () => _showMissing(missing),
                ),
              ),
            Positioned.fill(
              child: _NearbySheet(
                near: near,
                hasPosition: me != null,
                onSelect: _showCondominium,
                onLocate: () => askMyLocation(context, ref),
                controller: _sheet,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapPill extends StatelessWidget {
  const _MapPill({
    required this.label,
    required this.count,
    required this.onTap,
    this.tone = false,
    super.key,
  });

  final String label;
  final int? count;
  final bool tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: tone ? AppColors.amberSoft : Colors.white,
    elevation: 2,
    shadowColor: Colors.black26,
    borderRadius: BorderRadius.circular(22),
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: tone ? AppColors.amber : AppColors.ink,
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: tone ? AppColors.amber : AppColors.inkWeak,
                  ),
                ),
              ],
              if (!tone) ...[
                const SizedBox(width: 4),
                const AppIcon(
                  AppIcons.chevronBaixo,
                  size: 16,
                  color: AppColors.inkWeak,
                  strokeWidth: 2,
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.filter});

  final CondominiumSituation? filter;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .94),
      borderRadius: BorderRadius.circular(12),
      boxShadow: AppColors.cardShadow,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in CondominiumSituation.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: s.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  s.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: filter == s ? FontWeight.w800 : FontWeight.w600,
                    color: AppColors.inkMid,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Folha pequena e arrastável com os 5 condomínios mais perto.
class _NearbySheet extends StatelessWidget {
  const _NearbySheet({
    required this.near,
    required this.hasPosition,
    required this.onSelect,
    required this.onLocate,
    required this.controller,
  });

  static const double minSize = .13;
  final DraggableScrollableController controller;
  final List<CondominiumSummary> near;
  final bool hasPosition;
  final ValueChanged<CondominiumSummary> onSelect;
  final VoidCallback onLocate;

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
    controller: controller,
    initialChildSize: minSize,
    minChildSize: minSize,
    maxChildSize: .6,
    snap: true,
    snapSizes: const [minSize, .6],
    builder: (context, controller) => DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: .16), blurRadius: 12),
        ],
      ),
      child: ListView(
        controller: controller,
        padding: EdgeInsets.zero,
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderStrong,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Perto de você',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
          if (!hasPosition)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: AppButton.secondary(
                key: const ValueKey('perto-localizar'),
                label: 'Ver os mais perto de mim',
                icon: AppIcons.localizacao,
                expand: true,
                onPressed: onLocate,
              ),
            )
          else if (near.isEmpty)
            const AppEmpty(
              compact: true,
              message: 'Nenhum condomínio com localização.',
            )
          else
            Consumer(
              builder: (context, ref, _) {
                final me = ref.watch(myLocationProvider).position;
                return Column(
                  children: [
                    for (final c in near) ...[
                      const Divider(height: 1, color: AppColors.border),
                      AppListRow(
                        title: c.name,
                        subtitle: c.address.isEmpty ? c.code : c.address,
                        icon: LetterIcons.predio,
                        iconTone: c.situation.tone,
                        chip: AppStatusChip(
                          shortDistance(me, c.position) ?? '',
                          AppStatusTone.gray,
                        ),
                        onTap: () => onSelect(c),
                      ),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    ),
  );
}

class _CondominiumSheet extends StatelessWidget {
  const _CondominiumSheet({required this.condominium, required this.onOpen});

  final CondominiumSummary condominium;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = condominium;
    final count = c.displayedApartmentsCount;
    final position = c.position;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (c.code.isNotEmpty)
                Text(
                  c.code,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.inkMid,
                  ),
                ),
              AppStatusChip(c.situation.label, c.situation.tone, dot: true),
            ],
          ),
          if (c.address.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                c.address,
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.35,
                  color: AppColors.inkMid,
                ),
              ),
            ),
          if (c.locationApproximate)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Localização aproximada',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.amber,
                ),
              ),
            ),
          if (count > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(
                    child: ProgressBar(
                      value: c.deliveredCount / count,
                      color: c.situation.color,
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
          if (position != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DistanceLabel(to: position),
            ),
          const SizedBox(height: 14),
          AppButton.primary(
            key: const ValueKey('abrir-condominio'),
            label: 'Abrir',
            expand: true,
            onPressed: onOpen,
          ),
          if (position != null) ...[
            const SizedBox(height: 8),
            AppButton.secondary(
              key: const ValueKey('como-chegar'),
              label: 'Como chegar',
              icon: AppIcons.comoChegar,
              expand: true,
              onPressed: () => showDirectionsSheet(
                context,
                destination: position,
                label: c.name,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
