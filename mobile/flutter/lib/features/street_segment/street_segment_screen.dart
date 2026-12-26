/// Tela cheia para escolher um trecho de rua (A → B) sobre o mapa.
///
/// Toque na rua marca A e depois B (gruda na rua até 80 m); o trecho fica em
/// verde com os metros. Só no app: "Estou aqui" usa a posição da pessoa como A
/// ou B, e os marcadores A e B podem ser arrastados.
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';

import '../../location/current_position.dart';
import '../../location/my_location.dart';
import '../../location/ui/app_map.dart';
import '../../ui/ui.dart';
import 'segment_math.dart';

/// Trecho escolhido.
class SegmentChoice {
  const SegmentChoice({required this.a, required this.b, required this.meters});

  final LatLng a;
  final LatLng b;
  final int meters;
}

/// Abre a tela e devolve o trecho, ou null se a pessoa desistir.
Future<SegmentChoice?> showStreetSegmentScreen(
  BuildContext context, {
  required String title,
  required List<StreetLine> lines,
  List<StreetLine> others = const <StreetLine>[],
}) => Navigator.of(context).push<SegmentChoice>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) =>
        StreetSegmentScreen(title: title, lines: lines, others: others),
  ),
);

class StreetSegmentScreen extends ConsumerStatefulWidget {
  const StreetSegmentScreen({
    required this.title,
    required this.lines,
    this.others = const <StreetLine>[],
    super.key,
  });

  final String title;
  final List<StreetLine> lines;

  /// Trechos já feitos da mesma rua (aparecem em verde claro, só para guiar).
  final List<StreetLine> others;

  @override
  ConsumerState<StreetSegmentScreen> createState() =>
      _StreetSegmentScreenState();
}

class _StreetSegmentScreenState extends ConsumerState<StreetSegmentScreen> {
  late final List<StreetLine> _lines = widget.lines
      .where((l) => l.length > 1)
      .toList(growable: false);
  final _map = AppMapController();
  SnapResult? _a;
  SnapResult? _b;
  String? _error;
  bool _locating = false;
  int _epoch = 0;
  gm.BitmapDescriptor? _iconA;
  gm.BitmapDescriptor? _iconB;

  @override
  void initState() {
    super.initState();
    unawaited(_loadIcons());
  }

  Future<void> _loadIcons() async {
    try {
      final a = await _pin('A', AppColors.primary);
      final b = await _pin('B', AppColors.mapDone);
      if (mounted) {
        setState(() {
          _iconA = a;
          _iconB = b;
        });
      }
    } on Object {
      // Sem ícone desenhado: ficam os marcadores padrão.
    }
  }

  SegmentCalc? get _calc {
    final a = _a;
    final b = _b;
    if (a == null || b == null) return null;
    final ini = a.m < b.m ? a.m : b.m;
    final fim = a.m < b.m ? b.m : a.m;
    return SegmentCalc(
      startM: ini.round(),
      endM: fim.round(),
      meters: (fim - ini).round(),
      totalM: 0,
      lines: cutStreet(_lines, ini, fim),
      a: a.point,
      b: b.point,
    );
  }

  /// Aplica a sequência do site: o primeiro ponto é A, o segundo é B, e um
  /// terceiro recomeça em A.
  void _place(LatLng at, {bool? asB}) {
    final g = snapToStreet(_lines, at.latitude, at.longitude);
    if (g == null || g.dist > segmentMaxSnapMeters) {
      setState(() {
        _error = g == null
            ? 'A rua não tem traçado no mapa.'
            : 'Toque sobre a rua (ou bem perto dela).';
        _epoch++;
      });
      return;
    }
    setState(() {
      _error = null;
      final putB = asB ?? (_a != null && _b == null);
      if (putB) {
        _b = g;
      } else {
        _a = g;
        _b = null;
      }
      final a = _a;
      final b = _b;
      if (a != null && b != null && (a.m - b.m).abs() < segmentMinMeters) {
        _b = null;
        _error = 'Os pontos ficaram muito perto. Toque em outro ponto B.';
      }
      _epoch++;
    });
  }

  void _drag(bool isB, gm.LatLng p) {
    final g = snapToStreet(_lines, p.latitude, p.longitude);
    if (g == null || g.dist > segmentMaxSnapMeters) {
      setState(() {
        _error = 'Solte o marcador sobre a rua (ou bem perto dela).';
        _epoch++;
      });
      return;
    }
    setState(() {
      _error = null;
      if (isB) {
        _b = g;
      } else {
        _a = g;
      }
      final a = _a;
      final b = _b;
      if (a != null && b != null && (a.m - b.m).abs() < segmentMinMeters) {
        if (isB) {
          _b = null;
        } else {
          _a = null;
        }
        _error = 'Os pontos ficaram muito perto. Escolha outro.';
      }
      _epoch++;
    });
  }

  Future<void> _here() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final p = await ref.read(currentPositionProvider).get();
      if (!mounted) return;
      final me = LatLng(p.latitude, p.longitude);
      final g = snapToStreet(_lines, me.latitude, me.longitude);
      if (g == null || g.dist > segmentMaxSnapMeters) {
        setState(() {
          _locating = false;
          _error = g == null
              ? 'A rua não tem traçado no mapa.'
              : 'Você está a ${formatSegmentMeters(g.dist)} da rua. '
                    'Chegue mais perto ou toque no mapa.';
        });
        return;
      }
      setState(() => _locating = false);
      _place(me);
      unawaited(_map.moveTo(g.point, zoom: 18));
    } on LocationFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _error = failure.message;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _error = 'Não foi possível saber onde você está. Tente de novo.';
      });
    }
  }

  void _redo() => setState(() {
    _a = null;
    _b = null;
    _error = null;
    _epoch++;
  });

  void _use() {
    final c = _calc;
    if (c == null) return;
    Navigator.of(context).pop(SegmentChoice(a: c.a, b: c.b, meters: c.meters));
  }

  @override
  Widget build(BuildContext context) {
    final calc = _calc;
    final all = [for (final l in _lines) ...l];
    final center = all.isEmpty
        ? const LatLng(-22.45, -43.1)
        : all[all.length ~/ 2];
    final polylines = <gm.Polyline>{
      for (var i = 0; i < widget.others.length; i++)
        if (widget.others[i].length > 1)
          gm.Polyline(
            polylineId: gm.PolylineId('o$i'),
            points: widget.others[i].map(toMap).toList(growable: false),
            color: AppColors.mapDone.withValues(alpha: .4),
            width: 8,
          ),
      for (var i = 0; i < _lines.length; i++)
        gm.Polyline(
          polylineId: gm.PolylineId('l$i'),
          points: _lines[i].map(toMap).toList(growable: false),
          color: AppColors.inkWeak.withValues(alpha: .9),
          width: 6,
          zIndex: 1,
        ),
      if (calc != null)
        for (var i = 0; i < calc.lines.length; i++)
          gm.Polyline(
            polylineId: gm.PolylineId('t$i'),
            points: calc.lines[i].map(toMap).toList(growable: false),
            color: AppColors.mapDone,
            width: 10,
            zIndex: 2,
          ),
    };
    final markers = <gm.Marker>{
      if (_a != null)
        gm.Marker(
          markerId: gm.MarkerId('A$_epoch'),
          position: toMap(_a!.point),
          draggable: true,
          anchor: const Offset(.5, .5),
          icon:
              _iconA ??
              gm.BitmapDescriptor.defaultMarkerWithHue(
                gm.BitmapDescriptor.hueAzure,
              ),
          infoWindow: const gm.InfoWindow(title: 'Começo (A)'),
          zIndexInt: 3,
          onDragEnd: (p) => _drag(false, p),
        ),
      if (_b != null)
        gm.Marker(
          markerId: gm.MarkerId('B$_epoch'),
          position: toMap(_b!.point),
          draggable: true,
          anchor: const Offset(.5, .5),
          icon:
              _iconB ??
              gm.BitmapDescriptor.defaultMarkerWithHue(
                gm.BitmapDescriptor.hueGreen,
              ),
          infoWindow: const gm.InfoWindow(title: 'Fim (B)'),
          zIndexInt: 3,
          onDragEnd: (p) => _drag(true, p),
        ),
    };
    final hint = _error != null
        ? _error!
        : calc != null
        ? 'Trecho de cerca de ${formatSegmentMeters(calc.meters)}. '
              'Confira e toque em Usar este trecho.'
        : _a != null
        ? 'Agora toque no ponto B, onde o trecho termina.'
        : 'Toque na rua, no ponto A, onde o trecho começa.';
    final failed = _error != null;

    return AppPage(
      title: widget.title,
      showBack: true,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: AppButton.secondary(
                  label: 'Estou aqui',
                  icon: AppIcons.localizacao,
                  loading: _locating,
                  onPressed: _here,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton.secondary(
                  label: 'Refazer',
                  onPressed: _a == null ? null : _redo,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AppButton.primary(
            key: const ValueKey('trecho-usar'),
            label: 'Usar este trecho',
            expand: true,
            onPressed: calc == null ? null : _use,
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: AppMap(
              initialTarget: center,
              fitTo: all,
              controller: _map,
              polylines: polylines,
              markers: markers,
              onTap: _place,
              padding: const EdgeInsets.only(top: 76),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: 12,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: failed ? AppColors.dangerSoft : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: failed
                        ? AppColors.danger.withValues(alpha: .4)
                        : AppColors.border,
                  ),
                  boxShadow: AppColors.cardShadow,
                ),
                child: Row(
                  children: [
                    if (calc != null) ...[
                      const AppIcon(
                        AppIcons.check,
                        size: 20,
                        color: AppColors.green,
                        strokeWidth: 2.4,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text(
                        hint,
                        key: const ValueKey('trecho-dica'),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: failed ? AppColors.danger : AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Marcador redondo com a letra, desenhado aqui (sem imagem no pacote).
Future<gm.BitmapDescriptor> _pin(String letter, Color color) async {
  const px = 3.0;
  const size = 34.0 * px;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const c = Offset(size / 2, size / 2);
  canvas.drawCircle(c, size / 2 - 2, Paint()..color = Colors.white);
  canvas.drawCircle(c, size / 2 - 2 - 3 * px, Paint()..color = color);
  final tp = TextPainter(
    text: TextSpan(
      text: letter,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 15 * px,
        fontWeight: FontWeight.w800,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  final image = await recorder.endRecording().toImage(
    size.toInt(),
    size.toInt(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return gm.BitmapDescriptor.bytes(
    Uint8List.view(data!.buffer),
    imagePixelRatio: px,
  );
}
