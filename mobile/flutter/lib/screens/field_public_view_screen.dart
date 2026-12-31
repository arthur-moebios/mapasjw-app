import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/mobile_api.dart';
import '../location/ui/app_map.dart';
import '../location/ui/directions.dart';
import '../models/attendance.dart' show parseIsoDate;
import '../models/cart.dart' show weekdayAbbr;
import '../models/field_public_view.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'map_point_sheets.dart' show mapPointMarkerHue;

/// Abre o mapa externo; troque nos testes.
Future<bool> Function(Uri uri) fieldMapLauncher = (uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Campo do publicador (somente leitura): a próxima saída em destaque, com
/// mapa e "Como chegar", e as próximas da semana em lista.
class FieldPublicViewScreen extends ConsumerStatefulWidget {
  const FieldPublicViewScreen({super.key});

  @override
  ConsumerState<FieldPublicViewScreen> createState() =>
      _FieldPublicViewScreenState();
}

class _FieldPublicViewScreenState extends ConsumerState<FieldPublicViewScreen> {
  FieldPublicView? _data;
  Object? _error;
  bool _loading = true;
  int? _congregationId;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _congregationId = ref
        .read(mobileAppControllerProvider)
        .value
        ?.selectedCongregationId;
    _load();
  }

  Future<void> _load({bool keepContent = false}) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
      if (!keepContent) _data = null;
    });
    try {
      final data = await ref
          .read(mobileAppControllerProvider.notifier)
          .loadFieldPublicView();
      if (!mounted || request != _request) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = error;
        _loading = false;
        _data = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int?>(
      mobileAppControllerProvider.select(
        (value) => value.value?.selectedCongregationId,
      ),
      (previous, next) {
        if (next != _congregationId) {
          _congregationId = next;
          _load();
        }
      },
    );
    final data = _data;
    final List<Widget> children;
    if (data != null) {
      children = _children(context, data);
    } else if (_loading) {
      children = const [AppSkeleton.cards(count: 2)];
    } else {
      children = [
        SizedBox(
          height: 360,
          child: AppErrorState(message: fieldErrorText(_error), onRetry: _load),
        ),
      ];
    }
    return AppPage(
      title: 'Campo',
      showBack: false,
      body: RefreshIndicator(
        onRefresh: () => _load(keepContent: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
          children: children,
        ),
      ),
    );
  }

  List<Widget> _children(BuildContext context, FieldPublicView data) {
    final featured = data.featured;
    return [
      if (featured == null)
        const AppEmpty(
          icon: AppIcons.calendario,
          message: 'Nenhuma saída marcada para esta semana',
        )
      else ...[
        if (data.upcomingNotice)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AppStatusChip(
                'Próxima saída',
                AppStatusTone.amber,
                dot: true,
              ),
            ),
          ),
        _FeaturedCard(outing: featured),
      ],
      if (data.others.isNotEmpty) ...[
        const SizedBox(height: 24),
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'PRÓXIMAS SAÍDAS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: AppColors.inkWeak,
            ),
          ),
        ),
        AppListCard(
          children: [for (final o in data.others) _UpcomingTile(outing: o)],
        ),
      ],
    ];
  }
}

/// Texto do erro: StateError traz a mensagem do app; o resto vem da API.
String fieldErrorText(Object? error) {
  if (error is StateError) return error.message.toString();
  if (error == null) return 'Verifique a conexão e tente novamente.';
  return MobileApi.messageForError(error);
}

LatLng? _point(FieldPublicOuting o) =>
    o.hasCoordinates ? LatLng(o.latitude!, o.longitude!) : null;

/// Com posição: folha "Como chegar" (Google Maps, Waze, Apple). Sem posição:
/// o link do servidor no navegador.
Future<void> _comoChegar(BuildContext context, FieldPublicOuting outing) async {
  final point = _point(outing);
  if (point != null) {
    await showDirectionsSheet(
      context,
      destination: point,
      label: outing.address ?? 'Saída de campo',
    );
    return;
  }
  final uri = outing.mapUri;
  if (uri == null) return;
  var opened = false;
  try {
    opened = await fieldMapLauncher(uri);
  } on Object {
    opened = false;
  }
  if (!opened && context.mounted) {
    showAppToast(
      context,
      'Não foi possível abrir o mapa.',
      tone: AppStatusTone.red,
    );
  }
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.outing});

  final FieldPublicOuting outing;

  @override
  Widget build(BuildContext context) {
    final cancelled = outing.cancelled;
    final ink = cancelled ? AppColors.gray : AppColors.ink;
    final point = _point(outing);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // O destaque está no alto da tela: o mapa já nasce com ele.
          if (point != null && !cancelled) _OutingMapBlock(outing: outing),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        outing.dateLabel,
                        style: TextStyle(
                          color: ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          decoration: cancelled
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                    if (cancelled)
                      const AppStatusChip('Cancelada', AppStatusTone.gray),
                  ],
                ),
                if (outing.time != null)
                  Text(
                    outing.time!,
                    style: TextStyle(
                      color: ink,
                      fontSize: 34,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                const SizedBox(height: 10),
                if (outing.address != null)
                  _Line(icon: AppIcons.pino, text: outing.address!),
                if (point != null && !cancelled)
                  Padding(
                    padding: const EdgeInsets.only(left: 28, bottom: 6),
                    child: DistanceLabel(
                      to: point,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.inkWeak,
                      ),
                    ),
                  ),
                if (outing.reference != null)
                  _Line(text: 'Ref.: ${outing.reference}', muted: true),
                if (outing.leader != null)
                  _Line(icon: AppIcons.pessoa, text: outing.leader!),
                if (outing.groups.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final group in outing.groups)
                        AppStatusChip(group, AppStatusTone.brand),
                    ],
                  ),
                ],
                if (outing.note != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.amberSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      outing.note!,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.amber,
                      ),
                    ),
                  ),
                ],
                if (outing.mapUri != null && !cancelled) ...[
                  const SizedBox(height: 14),
                  AppButton.primary(
                    label: 'Como chegar',
                    icon: AppIcons.comoChegar,
                    expand: true,
                    onPressed: () => _comoChegar(context, outing),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({this.icon, required this.text, this.muted = false});

  final String? icon;
  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 19,
          child: icon == null
              ? null
              : AppIcon(icon!, size: 19, color: AppColors.inkWeak),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 15,
              height: 1.3,
              color: muted ? AppColors.inkWeak : AppColors.ink,
              fontWeight: muted ? FontWeight.w500 : FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _UpcomingTile extends StatefulWidget {
  const _UpcomingTile({required this.outing});

  final FieldPublicOuting outing;

  @override
  State<_UpcomingTile> createState() => _UpcomingTileState();
}

class _UpcomingTileState extends State<_UpcomingTile> {
  // O mapa só é criado quando a pessoa toca em "Ver mapa": várias saídas na
  // lista não abrem vários mapas de uma vez.
  bool _showMap = false;

  @override
  Widget build(BuildContext context) {
    final outing = widget.outing;
    final date = parseIsoDate(outing.date);
    final cancelled = outing.cancelled;
    final details = [?outing.time, ?outing.address].join(' · ');
    final canGo = outing.mapUri != null && !cancelled;
    final canMap = outing.hasCoordinates && !cancelled;
    final row = AppListRow(
      leading: SizedBox(
        width: 44,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              date == null ? '' : weekdayAbbr(date),
              style: const TextStyle(
                color: AppColors.inkWeak,
                fontSize: 11,
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              date?.day.toString() ?? outing.date,
              style: TextStyle(
                color: cancelled ? AppColors.gray : AppColors.ink,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
      title: details.isEmpty ? 'Saída de campo' : details,
      subtitle: outing.leader,
      chip: cancelled
          ? const AppStatusChip('Cancelada', AppStatusTone.gray)
          : null,
      trailing: canGo || canMap
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canMap)
                  TextButton(
                    key: ValueKey('ver-mapa-${outing.id}'),
                    onPressed: () => setState(() => _showMap = !_showMap),
                    child: Text(_showMap ? 'Ocultar mapa' : 'Ver mapa'),
                  ),
                if (canGo)
                  IconButton(
                    tooltip: 'Como chegar',
                    icon: const AppIcon(
                      AppIcons.comoChegar,
                      color: AppColors.primary,
                    ),
                    onPressed: () => _comoChegar(context, outing),
                  ),
              ],
            )
          : null,
      showArrow: false,
    );
    if (!_showMap || !canMap) return row;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: _OutingMapBlock(outing: outing),
          ),
        ),
      ],
    );
  }
}

/// Cor `#rrggbb` do servidor (tipo do ponto); sem ela, [fallback].
Color _hexColor(String? value, Color fallback) {
  final hex = (value ?? '').replaceFirst('#', '');
  if (hex.length != 6) return fallback;
  final n = int.tryParse(hex, radix: 16);
  return n == null ? fallback : Color(0xFF000000 | n);
}

/// Mapa pequeno da saída (ponto de encontro e pontos cadastrados por perto) e
/// a lista desses pontos com o crachá do tipo. Tocar num ponto da lista
/// aproxima o mapa nele.
class _OutingMapBlock extends StatefulWidget {
  const _OutingMapBlock({required this.outing});

  final FieldPublicOuting outing;

  @override
  State<_OutingMapBlock> createState() => _OutingMapBlockState();
}

class _OutingMapBlockState extends State<_OutingMapBlock> {
  final _controller = AppMapController();

  @override
  Widget build(BuildContext context) {
    final outing = widget.outing;
    final meeting = _point(outing);
    if (meeting == null) return const SizedBox.shrink();
    final points = outing.nearbyPoints;
    final markers = <gm.Marker>{
      gm.Marker(
        markerId: const gm.MarkerId('encontro'),
        position: toMap(meeting),
        infoWindow: const gm.InfoWindow(title: 'Ponto de encontro'),
      ),
      for (final (i, p) in points.indexed)
        gm.Marker(
          markerId: gm.MarkerId('ponto-$i'),
          position: gm.LatLng(p.latitude, p.longitude),
          icon: gm.BitmapDescriptor.defaultMarkerWithHue(
            mapPointMarkerHue(_hexColor(p.color, AppColors.primary)),
          ),
          infoWindow: gm.InfoWindow(title: p.address, snippet: p.type),
        ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 150,
          child: IgnorePointer(
            child: AppMap(
              initialTarget: meeting,
              initialZoom: 16,
              showLocationButton: false,
              controller: _controller,
              markers: markers,
              fitTo: [
                meeting,
                for (final p in points) LatLng(p.latitude, p.longitude),
              ],
            ),
          ),
        ),
        if (points.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              key: ValueKey('pontos-perto-${outing.id}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'MARCADOS PERTO DESTA SAÍDA',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: AppColors.inkWeak,
                  ),
                ),
                const SizedBox(height: 6),
                for (final p in points)
                  _NearbyPointTile(
                    point: p,
                    onTap: () => _controller.moveTo(
                      LatLng(p.latitude, p.longitude),
                      zoom: 18,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _NearbyPointTile extends StatelessWidget {
  const _NearbyPointTile({required this.point, required this.onTap});

  final FieldNearbyPoint point;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = _hexColor(point.color, AppColors.primary);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: Text(
                point.icon ?? '•',
                style: const TextStyle(fontSize: 15, color: Colors.white),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    point.address,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                      color: AppColors.ink,
                    ),
                  ),
                  if (point.title != null)
                    Text(
                      point.title!,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.inkMid,
                      ),
                    ),
                  if (point.note != null)
                    Text(
                      point.note!,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.inkMid,
                      ),
                    ),
                  if (point.type.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        point.type.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
