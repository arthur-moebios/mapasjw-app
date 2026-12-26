/// Mapa único do app: Google Maps com a chave da congregação, ponto azul,
/// botão "onde estou / seguir" e enquadramento. Toda tela com mapa usa este.
///
/// Uso: `AppMap(initialTarget: centro, polylines: ruas, onTap: tocar)`.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';

import '../../screens/maps_config_gate.dart';
import '../../state/mobile_app_controller.dart';
import '../../ui/ui.dart';
import '../location_access.dart';
import '../distance.dart';
import '../my_location.dart';
import 'location_help.dart';
import 'map_placeholder.dart';

gm.LatLng toMap(LatLng p) => gm.LatLng(p.latitude, p.longitude);

/// Comanda a câmera de um [AppMap] de fora dele.
class AppMapController {
  _AppMapState? _state;

  Future<void> moveTo(LatLng point, {double zoom = 17}) async =>
      _state?._moveTo(point, zoom);

  /// Enquadra os pontos (um só ponto: aproxima nele).
  Future<void> fit(Iterable<LatLng> points, {double padding = 48}) async =>
      _state?._fit(points, padding);
}

class AppMap extends ConsumerStatefulWidget {
  const AppMap({
    required this.initialTarget,
    this.initialZoom = 15,
    this.fitTo = const <LatLng>[],
    this.markers = const <gm.Marker>{},
    this.polylines = const <gm.Polyline>{},
    this.polygons = const <gm.Polygon>{},
    this.circles = const <gm.Circle>{},
    this.onTap,
    this.onLongPress,
    this.controller,
    this.showLocationButton = true,
    this.padding = EdgeInsets.zero,
    this.overlays = const <Widget>[],
    super.key,
  });

  final LatLng initialTarget;
  final double initialZoom;

  /// Pontos a enquadrar quando o mapa abre.
  final List<LatLng> fitTo;
  final Set<gm.Marker> markers;
  final Set<gm.Polyline> polylines;
  final Set<gm.Polygon> polygons;
  final Set<gm.Circle> circles;
  final ValueChanged<LatLng>? onTap;
  final ValueChanged<LatLng>? onLongPress;
  final AppMapController? controller;
  final bool showLocationButton;

  /// Área coberta por painéis (o Google desloca a câmera e o logotipo).
  final EdgeInsets padding;

  /// Peças por cima do mapa (legenda, busca), já posicionadas (`Positioned`).
  final List<Widget> overlays;

  @override
  ConsumerState<AppMap> createState() => _AppMapState();
}

/// Chave (no cache do aparelho) do tipo de mapa escolhido.
const String _mapTypeCacheKey = 'map_type';

// Ícones que só o mapa usa (viewBox 24, traço).
const String _fitIcon =
    '<path d="M8 3H5a2 2 0 0 0-2 2v3"></path><path d="M21 8V5a2 2 0 0 0-2-2h-3"></path><path d="M3 16v3a2 2 0 0 0 2 2h3"></path><path d="M16 21h3a2 2 0 0 0 2-2v-3"></path>';
const String _layersIcon =
    '<path d="m12.83 2.18a2 2 0 0 0-1.66 0L2.6 6.08a1 1 0 0 0 0 1.83l8.58 3.91a2 2 0 0 0 1.66 0l8.58-3.9a1 1 0 0 0 0-1.83Z"></path><path d="m22 17.65-9.17 4.16a2 2 0 0 1-1.66 0L2 17.65"></path><path d="m22 12.65-9.17 4.16a2 2 0 0 1-1.66 0L2 12.65"></path>';
const String _locateOffIcon =
    '${AppIcons.localizacao}<path d="m3 3 18 18"></path>';

class _AppMapState extends ConsumerState<AppMap> {
  gm.GoogleMapController? _map;
  gm.MapType _type = gm.MapType.normal;
  bool _fitted = false;
  bool _moving = false;
  bool _ready = false;
  Timer? _movingTimer;
  MyLocation? _location;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    _location = ref.read(myLocationProvider.notifier);
    unawaited(_loadType());
  }

  bool _listening = false;

  /// GPS ligado só com o mapa à vista: aba escondida ou tela por cima desliga.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (appMapPlaceholder) return;
    final visible = TickerMode.valuesOf(context).enabled;
    // Depois do quadro: não mexe em provider durante a montagem.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || visible == _listening) return;
      _listening = visible;
      if (visible) {
        unawaited(_location?.start());
      } else {
        _location?.stop();
      }
    });
  }

  @override
  void didUpdateWidget(AppMap old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (old.controller?._state == this) old.controller?._state = null;
      widget.controller?._state = this;
    }
    // Dados que chegam depois: enquadra uma vez, sem a câmera pular nas
    // recargas seguintes.
    if (!_fitted && old.fitTo.isEmpty && widget.fitTo.isNotEmpty) {
      unawaited(_fit(widget.fitTo, 48));
    }
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    _movingTimer?.cancel();
    final location = _location;
    if (_listening && location != null) {
      // Fora da desmontagem: o provider não pode mudar com a árvore travada.
      Future<void>.microtask(() {
        try {
          location.stop();
        } on Object {
          // O contêiner já foi descartado (fim do app ou do teste).
        }
      });
    }
    super.dispose();
  }

  Future<void> _loadType() async {
    try {
      final saved = await ref
          .read(routeStoreProvider)
          .cacheGet(_mapTypeCacheKey);
      if (saved == 'satellite' && mounted) {
        setState(() => _type = gm.MapType.hybrid);
      }
    } on Object {
      // Sem preferência guardada: mapa normal.
    }
  }

  Future<void> _toggleType() async {
    final next = _type == gm.MapType.normal
        ? gm.MapType.hybrid
        : gm.MapType.normal;
    setState(() => _type = next);
    try {
      await ref
          .read(routeStoreProvider)
          .cachePut(
            _mapTypeCacheKey,
            next == gm.MapType.hybrid ? 'satellite' : 'normal',
          );
    } on Object {
      // A escolha só vale nesta tela.
    }
  }

  /// Movimentos da câmera feitos pelo app não soltam o "seguir".
  Future<void> _programmatic(Future<void> Function() move) async {
    _moving = true;
    _movingTimer?.cancel();
    try {
      await move();
    } finally {
      _movingTimer = Timer(const Duration(milliseconds: 400), () {
        _moving = false;
      });
    }
  }

  Future<void> _moveTo(LatLng point, double zoom) async {
    final map = _map;
    if (map == null) return;
    await _programmatic(
      () =>
          map.animateCamera(gm.CameraUpdate.newLatLngZoom(toMap(point), zoom)),
    );
  }

  Future<void> _follow(LatLng point) async {
    final map = _map;
    if (map == null) return;
    await _programmatic(
      () => map.animateCamera(gm.CameraUpdate.newLatLng(toMap(point))),
    );
  }

  Future<void> _fit(Iterable<LatLng> points, double padding) async {
    if (points.isEmpty) return;
    _fitted = true;
    final b = LatLngBoundsBuilder(points);
    if (b.isPoint) return _moveTo(points.first, 17);
    if (b.isTiny) return _moveTo(b.center, 18);
    final map = _map;
    if (map == null) return;
    await _programmatic(
      () =>
          map.animateCamera(gm.CameraUpdate.newLatLngBounds(b.bounds, padding)),
    );
  }

  Future<void> _onLocate() async {
    final notifier = ref.read(myLocationProvider.notifier);
    final current = ref.read(myLocationProvider);
    if (current.following) {
      // 2º toque: enquadra tudo (ou só para de seguir).
      notifier.setFollowing(false);
      if (widget.fitTo.isNotEmpty) await _fit(widget.fitTo, 48);
      return;
    }
    final ok = await ensureLocation(context, ref);
    if (!ok || !mounted) return;
    final issue = await notifier.locate();
    if (!mounted) return;
    final now = ref.read(myLocationProvider);
    if (issue != LocationIssue.none) {
      await showLocationHelp(context, issue);
    } else if (now.weakSignal && now.position == null) {
      showAppToast(
        context,
        'Sinal de GPS fraco. Vá para um lugar aberto e tente de novo.',
        tone: AppStatusTone.amber,
      );
    } else if (now.position != null) {
      await _moveTo(now.position!, 17);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<MyLocationState>(myLocationProvider, (before, now) {
      if (now.following &&
          now.position != null &&
          now.position != before?.position) {
        unawaited(_follow(now.position!));
      }
    });
    final me = ref.watch(myLocationProvider);

    Widget map;
    if (appMapPlaceholder) {
      map = MapPlaceholder(
        center: widget.initialTarget,
        fit: widget.fitTo,
        polylines: widget.polylines,
        polygons: widget.polygons,
        markers: widget.markers,
        circles: widget.circles,
        me: me.position,
        meAccuracy: me.accuracy,
        padding: widget.padding,
        satellite: _type == gm.MapType.hybrid,
      );
    } else {
      map = MapsConfigGate(
        builder: (context) => gm.GoogleMap(
          initialCameraPosition: gm.CameraPosition(
            target: toMap(widget.initialTarget),
            zoom: widget.initialZoom,
          ),
          mapType: _type,
          onMapCreated: (map) {
            _map = map;
            if (mounted) setState(() => _ready = true);
            if (widget.fitTo.isNotEmpty) unawaited(_fit(widget.fitTo, 48));
          },
          onCameraMoveStarted: () {
            // Arrastar o mapa solta o "seguir".
            if (!_moving && ref.read(myLocationProvider).following) {
              ref.read(myLocationProvider.notifier).setFollowing(false);
            }
          },
          markers: widget.markers,
          polylines: widget.polylines,
          polygons: widget.polygons,
          circles: widget.circles,
          padding: widget.padding,
          myLocationEnabled: me.permitted,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          compassEnabled: false,
          gestureRecognizers: const {
            Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
          },
          onTap: widget.onTap == null
              ? null
              : (p) => widget.onTap!(LatLng(p.latitude, p.longitude)),
          onLongPress: widget.onLongPress == null
              ? null
              : (p) => widget.onLongPress!(LatLng(p.latitude, p.longitude)),
        ),
      );
    }

    // `denied` é também "ainda não perguntamos": o botão só fica riscado quando
    // a pessoa precisa resolver algo fora do app.
    final hasProblem =
        !me.loading &&
        (me.issue == LocationIssue.deniedForever ||
            me.issue == LocationIssue.serviceOff);
    return Stack(
      children: [
        Positioned.fill(child: map),
        ...widget.overlays,
        if (_ready || appMapPlaceholder)
          Positioned(
            right: 12 + widget.padding.right,
            bottom: 12 + widget.padding.bottom,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _MapButton(
                  key: const ValueKey('mapa-tipo'),
                  icon: _layersIcon,
                  size: 44,
                  active: _type == gm.MapType.hybrid,
                  label: _type == gm.MapType.hybrid
                      ? 'Mapa normal'
                      : 'Mapa de satélite',
                  onTap: _toggleType,
                ),
                if (widget.fitTo.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _MapButton(
                    key: const ValueKey('mapa-enquadrar'),
                    icon: _fitIcon,
                    size: 44,
                    label: 'Enquadrar tudo',
                    onTap: () {
                      ref.read(myLocationProvider.notifier).setFollowing(false);
                      unawaited(_fit(widget.fitTo, 48));
                    },
                  ),
                ],
                if (widget.showLocationButton) ...[
                  const SizedBox(height: 10),
                  _MapButton(
                    key: const ValueKey('mapa-localizar'),
                    icon: hasProblem ? _locateOffIcon : AppIcons.localizacao,
                    size: 48,
                    active: me.following,
                    warning: hasProblem,
                    busy: me.loading,
                    label: me.following
                        ? 'Parar de seguir'
                        : hasProblem
                        ? 'Localização com problema'
                        : 'Onde estou',
                    onTap: _onLocate,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Botão redondo, branco, com sombra. Preenchido na marca quando ativo.
class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.icon,
    required this.size,
    required this.label,
    required this.onTap,
    this.active = false,
    this.warning = false,
    this.busy = false,
    super.key,
  });

  final String icon;
  final double size;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool warning;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final fg = active
        ? Colors.white
        : warning
        ? AppColors.amber
        : AppColors.ink;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: active ? AppColors.primary : Colors.white,
        shape: CircleBorder(
          side: BorderSide(
            color: active ? AppColors.primary : AppColors.border,
          ),
        ),
        elevation: 3,
        shadowColor: Colors.black.withValues(alpha: .35),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: busy ? null : onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: busy
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: AppColors.primary,
                      ),
                    )
                  : AppIcon(icon, size: size > 46 ? 24 : 22, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

/// Caixa que envolve os pontos.
class LatLngBoundsBuilder {
  LatLngBoundsBuilder(Iterable<LatLng> points) {
    for (final p in points) {
      south = p.latitude < south ? p.latitude : south;
      north = p.latitude > north ? p.latitude : north;
      west = p.longitude < west ? p.longitude : west;
      east = p.longitude > east ? p.longitude : east;
    }
  }

  double south = 90, north = -90, west = 180, east = -180;

  bool get isPoint => north - south < 1e-6 && east - west < 1e-6;

  /// Menor que uma quadra (o começo de um trajeto): enquadrar isto colaria a
  /// câmera no chão e esconderia as ruas em volta.
  bool get isTiny =>
      distanceBetween(LatLng(south, west), LatLng(north, east)) < 60;

  LatLng get center => LatLng((south + north) / 2, (west + east) / 2);

  gm.LatLngBounds get bounds => gm.LatLngBounds(
    southwest: gm.LatLng(south, west),
    northeast: gm.LatLng(north, east),
  );
}
