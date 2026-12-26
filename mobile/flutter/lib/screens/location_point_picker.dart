import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as google_maps;
import 'package:latlong2/latlong.dart';

import '../location/ui/app_map.dart';
import '../state/mobile_app_controller.dart';
import '../ui/ui.dart';
import 'casa_shared.dart';

/// Ponto escolhido no mapa e o endereço que o servidor sugeriu para ele.
class PickedLocation {
  const PickedLocation(this.point, {this.address});

  final LatLng point;
  final String? address;
}

/// Tela para marcar o ponto de um local de saída no mapa.
/// Retorna o ponto escolhido (ou null se a pessoa voltar sem confirmar).
/// O servidor troca o link do Maps pelo novo ponto, mantendo os dois alinhados.
Future<LatLng?> pickLocationPoint(
  BuildContext context, {
  LatLng? initial,
  LatLng fallbackCenter = const LatLng(-22.45, -43.1),
}) async => (await pickLocationWithAddress(
  context,
  initial: initial,
  fallbackCenter: fallbackCenter,
))?.point;

/// Como [pickLocationPoint], devolvendo também o endereço sugerido.
Future<PickedLocation?> pickLocationWithAddress(
  BuildContext context, {
  LatLng? initial,
  LatLng fallbackCenter = const LatLng(-22.45, -43.1),
}) => Navigator.of(context).push<PickedLocation>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => LocationPointPicker(
      initial: initial,
      center: initial ?? fallbackCenter,
      zoom: initial == null ? 13 : 17,
    ),
  ),
);

class LocationPointPicker extends ConsumerStatefulWidget {
  const LocationPointPicker({
    required this.center,
    required this.zoom,
    this.initial,
    super.key,
  });

  final LatLng? initial;
  final LatLng center;
  final double zoom;

  @override
  ConsumerState<LocationPointPicker> createState() =>
      _LocationPointPickerState();
}

class _LocationPointPickerState extends ConsumerState<LocationPointPicker> {
  final AppMapController _map = AppMapController();
  LatLng? _point;
  String? _address;
  bool _loadingAddress = false;
  bool _locating = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _point = widget.initial;
    if (_point != null) unawaited(_loadAddress(_point!));
  }

  void _set(LatLng point, {bool move = false}) {
    setState(() {
      _point = point;
      _address = null;
    });
    if (move) unawaited(_map.moveTo(point));
    unawaited(_loadAddress(point));
  }

  /// Endereço sugerido pelo servidor; sem permissão ou sem resultado, some.
  Future<void> _loadAddress(LatLng point) async {
    final id = ++_request;
    setState(() => _loadingAddress = true);
    String? address;
    try {
      final json = await ref
          .read(mobileAppControllerProvider.notifier)
          .withAccount(
            (api, token, cong) => api.getJson(
              '/mobile/field-locations/address',
              token: token,
              congregationId: cong,
              query: {'lat': point.latitude, 'lng': point.longitude},
            ),
          );
      final value = json['address'];
      if (value is String && value.trim().isNotEmpty) address = value.trim();
    } on Object {
      address = null;
    }
    if (!mounted || id != _request) return;
    setState(() {
      _address = address;
      _loadingAddress = false;
    });
  }

  Future<void> _useMyPosition() async {
    setState(() => _locating = true);
    final position = await askMyPosition(context, ref);
    if (!mounted) return;
    setState(() => _locating = false);
    if (position != null) _set(position, move: true);
  }

  @override
  Widget build(BuildContext context) {
    final point = _point;
    return AppPage(
      title: 'Marcar o ponto no mapa',
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (point != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  const AppIcon(
                    AppIcons.pino,
                    size: 20,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _loadingAddress
                          ? 'Buscando o endereço…'
                          : (_address ?? 'Ponto marcado no mapa'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: AppButton.secondary(
                  key: const ValueKey('usar-minha-posicao'),
                  label: 'Minha posição',
                  icon: AppIcons.localizacao,
                  loading: _locating,
                  onPressed: _locating ? null : _useMyPosition,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton.primary(
                  label: 'Usar este ponto',
                  icon: AppIcons.check,
                  onPressed: point == null
                      ? null
                      : () => Navigator.pop(
                          context,
                          PickedLocation(point, address: _address),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
      body: AppMap(
        initialTarget: widget.center,
        initialZoom: widget.zoom,
        controller: _map,
        onTap: _set,
        onLongPress: _set,
        markers: {
          if (point != null)
            google_maps.Marker(
              markerId: const google_maps.MarkerId('picked'),
              position: toMap(point),
              draggable: true,
              onDragEnd: (p) => _set(LatLng(p.latitude, p.longitude)),
            ),
        },
        overlays: [
          Positioned(
            left: 12,
            right: 64,
            top: 12,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: AppColors.cardShadow,
                ),
                child: Text(
                  point == null
                      ? 'Toque no mapa onde fica o ponto de encontro.'
                      : 'Arraste o alfinete ou toque em outro lugar para ajustar.',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.inkMid,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
