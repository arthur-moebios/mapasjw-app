/// Mapa de mentira para teste e captura: o mapa nativo não desenha fora de um
/// aparelho, então, com [appMapPlaceholder] ligado, o [AppMap] mostra este
/// retângulo claro com as linhas, áreas e pontos desenhados a partir dos
/// dados (projeção simples).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart' show LatLng;

import '../../theme/app_colors.dart';

/// Só para testes e capturas. Nunca ligue em código de produção.
bool appMapPlaceholder = false;

class MapPlaceholder extends StatelessWidget {
  const MapPlaceholder({
    required this.center,
    required this.fit,
    required this.polylines,
    required this.polygons,
    required this.markers,
    required this.circles,
    required this.me,
    required this.meAccuracy,
    this.padding = EdgeInsets.zero,
    this.satellite = false,
    super.key,
  });

  final LatLng center;
  final List<LatLng> fit;
  final Set<gm.Polyline> polylines;
  final Set<gm.Polygon> polygons;
  final Set<gm.Marker> markers;
  final Set<gm.Circle> circles;
  final LatLng? me;
  final double? meAccuracy;
  final EdgeInsets padding;
  final bool satellite;

  @override
  Widget build(BuildContext context) => CustomPaint(
    key: const ValueKey('mapa-simulado'),
    painter: _PlaceholderPainter(this),
    child: const SizedBox.expand(),
  );
}

class _PlaceholderPainter extends CustomPainter {
  _PlaceholderPainter(this.m);

  final MapPlaceholder m;

  LatLng _p(gm.LatLng p) => LatLng(p.latitude, p.longitude);

  @override
  void paint(Canvas canvas, Size size) {
    final land = m.satellite ? AppColors.mapDone : AppColors.primarySoft;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = Color.alphaBlend(
          land.withValues(alpha: m.satellite ? .35 : .45),
          AppColors.graySoft,
        ),
    );

    final points = <LatLng>[
      ...m.fit,
      for (final line in m.polylines) ...line.points.map(_p),
      for (final area in m.polygons) ...area.points.map(_p),
      for (final marker in m.markers) _p(marker.position),
      for (final circle in m.circles) _p(circle.center),
      ?m.me,
    ];
    if (points.isEmpty) points.add(m.center);

    var south = 90.0, north = -90.0, west = 180.0, east = -180.0;
    for (final p in points) {
      south = math.min(south, p.latitude);
      north = math.max(north, p.latitude);
      west = math.min(west, p.longitude);
      east = math.max(east, p.longitude);
    }
    final midLat = (south + north) / 2;
    final kx = math.cos(midLat * math.pi / 180);
    var spanX = (east - west) * kx;
    var spanY = north - south;
    const minSpan = 0.002;
    spanX = math.max(spanX, minSpan);
    spanY = math.max(spanY, minSpan);

    final area = Rect.fromLTWH(
      m.padding.left + 28,
      m.padding.top + 28,
      math.max(40, size.width - m.padding.horizontal - 56),
      math.max(40, size.height - m.padding.vertical - 56),
    );
    final scale = math.min(area.width / spanX, area.height / spanY);
    final cx = (west + east) / 2;

    Offset project(LatLng p) => Offset(
      area.center.dx + (p.longitude - cx) * kx * scale,
      area.center.dy - (p.latitude - midLat) * scale,
    );

    // Quadras de mentira: uma grade bem leve.
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: .8)
      ..strokeWidth = 10;
    for (var x = -size.width; x < size.width * 2; x += 96) {
      canvas.drawLine(Offset(x, 0), Offset(x + 40, size.height), grid);
    }
    for (var y = 20.0; y < size.height; y += 120) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - 18), grid);
    }

    for (final polygon in m.polygons) {
      final path = Path()
        ..addPolygon([for (final p in polygon.points) project(_p(p))], true);
      canvas
        ..drawPath(path, Paint()..color = polygon.fillColor)
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1, polygon.strokeWidth.toDouble())
            ..color = polygon.strokeColor,
        );
    }
    for (final circle in m.circles) {
      final c = project(_p(circle.center));
      final r = circle.radius / 111000 * scale;
      canvas
        ..drawCircle(c, r, Paint()..color = circle.fillColor)
        ..drawCircle(
          c,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = circle.strokeColor,
        );
    }
    for (final line in m.polylines) {
      final path = Path();
      var first = true;
      for (final p in line.points) {
        final o = project(_p(p));
        if (first) {
          path.moveTo(o.dx, o.dy);
          first = false;
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      final width = math.max(2.0, line.width.toDouble());
      canvas
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = width + 2
            ..color = Colors.white.withValues(alpha: .9),
        )
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = width
            ..color = line.color,
        );
    }
    for (final marker in m.markers) {
      final o = project(_p(marker.position));
      canvas
        ..drawCircle(
          o.translate(0, 2),
          9,
          Paint()..color = Colors.black.withValues(alpha: .18),
        )
        ..drawCircle(o, 9, Paint()..color = AppColors.danger)
        ..drawCircle(o, 3.5, Paint()..color = Colors.white);
    }
    final me = m.me;
    if (me != null) {
      final o = project(me);
      final accuracy = m.meAccuracy;
      if (accuracy != null) {
        final r = math.min(60.0, math.max(16.0, accuracy / 111000 * scale));
        canvas.drawCircle(
          o,
          r,
          Paint()..color = AppColors.blue.withValues(alpha: .16),
        );
      }
      canvas
        ..drawCircle(o, 9, Paint()..color = Colors.white)
        ..drawCircle(o, 6.5, Paint()..color = AppColors.blue);
    }
  }

  @override
  bool shouldRepaint(_PlaceholderPainter old) => true;
}
