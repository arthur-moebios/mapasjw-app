/// Trecho de rua entre dois pontos (A → B), em geometria pura.
///
/// Porte em Dart de `public/assets/cec/trecho-2.js` e de
/// `App\Services\CasaEmCasa\TrechoDeRua` (o servidor refaz a conta e é quem
/// manda): a rua é uma cadeia de linhas, a posição de um ponto é a distância em
/// metros ao longo da cadeia, o toque "gruda" no ponto mais próximo (até 80 m)
/// e o trecho é a parte da cadeia entre as duas posições.
library;

import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Distância máxima (m) entre o toque e a rua.
const double segmentMaxSnapMeters = 80;

/// Trecho mínimo (m).
const double segmentMinMeters = 5;

/// Uma linha da rua, em [lat, lng].
typedef StreetLine = List<LatLng>;

/// Quantos trechos uma mesma rua aceita por registro.
const int maxSegmentsPerStreet = 6;

(double, double) _plane(double lat, double lng, double lat0, double lng0) => (
  (lng - lng0) * math.cos(lat0 * math.pi / 180) * 111320,
  (lat - lat0) * 110540,
);

double _dist(LatLng a, LatLng b) {
  final p = _plane(b.latitude, b.longitude, a.latitude, a.longitude);
  return math.sqrt(p.$1 * p.$1 + p.$2 * p.$2);
}

/// Ponto mais próximo da rua.
class SnapResult {
  const SnapResult({required this.m, required this.dist, required this.point});

  /// Posição (m) ao longo da cadeia.
  final double m;

  /// Distância (m) do toque até a rua.
  final double dist;
  final LatLng point;
}

SnapResult? snapToStreet(List<StreetLine> lines, double lat, double lng) {
  SnapResult? best;
  var base = 0.0;
  for (final line in lines) {
    for (var i = 1; i < line.length; i++) {
      final a = line[i - 1];
      final b = line[i];
      final pa = _plane(a.latitude, a.longitude, lat, lng);
      final pb = _plane(b.latitude, b.longitude, lat, lng);
      final dx = pb.$1 - pa.$1;
      final dy = pb.$2 - pa.$2;
      final len2 = dx * dx + dy * dy;
      final t = len2 > 0
          ? math.max(
              0.0,
              math.min(1.0, ((0 - pa.$1) * dx + (0 - pa.$2) * dy) / len2),
            )
          : 0.0;
      final d = math.sqrt(
        (pa.$1 + t * dx) * (pa.$1 + t * dx) +
            (pa.$2 + t * dy) * (pa.$2 + t * dy),
      );
      if (best == null || d < best.dist) {
        best = SnapResult(
          m: base + t * math.sqrt(len2),
          dist: d,
          point: LatLng(
            a.latitude + t * (b.latitude - a.latitude),
            a.longitude + t * (b.longitude - a.longitude),
          ),
        );
      }
      base += math.sqrt(len2);
    }
  }
  return best;
}

/// Comprimento total (m) da cadeia.
double streetLength(List<StreetLine> lines) {
  var total = 0.0;
  for (final line in lines) {
    for (var i = 1; i < line.length; i++) {
      total += _dist(line[i - 1], line[i]);
    }
  }
  return total;
}

/// Parte da rua entre as posições [m1] e [m2]: uma linha por segmento tocado.
List<StreetLine> cutStreet(List<StreetLine> lines, double m1, double m2) {
  if (m1 > m2) {
    final x = m1;
    m1 = m2;
    m2 = x;
  }
  final out = <StreetLine>[];
  var base = 0.0;
  for (final line in lines) {
    final pts = <LatLng>[];
    for (var i = 1; i < line.length; i++) {
      final len = _dist(line[i - 1], line[i]);
      final ini = base;
      final fim = base + len;
      base = fim;
      if (fim < m1 || ini > m2 || len <= 0) continue;
      final t1 = math.max(0.0, (m1 - ini) / len);
      final t2 = math.min(1.0, (m2 - ini) / len);
      final a = line[i - 1];
      final b = line[i];
      if (pts.isEmpty) {
        pts.add(
          LatLng(
            a.latitude + t1 * (b.latitude - a.latitude),
            a.longitude + t1 * (b.longitude - a.longitude),
          ),
        );
      }
      pts.add(
        LatLng(
          a.latitude + t2 * (b.latitude - a.latitude),
          a.longitude + t2 * (b.longitude - a.longitude),
        ),
      );
    }
    if (pts.length >= 2) out.add(pts);
  }
  return out;
}

/// Falha com mensagem pronta para a pessoa.
class SegmentException implements Exception {
  const SegmentException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Resultado de [calculateSegment].
class SegmentCalc {
  const SegmentCalc({
    required this.startM,
    required this.endM,
    required this.meters,
    required this.totalM,
    required this.lines,
    required this.a,
    required this.b,
  });

  final int startM;
  final int endM;
  final int meters;
  final int totalM;
  final List<StreetLine> lines;
  final LatLng a;
  final LatLng b;
}

/// Mesma conta do servidor a partir dos dois toques.
SegmentCalc calculateSegment(List<StreetLine> lines, LatLng a, LatLng b) {
  for (final p in [a, b]) {
    if (p.latitude.abs() > 90 || p.longitude.abs() > 180) {
      throw const SegmentException('Ponto do trecho inválido.');
    }
  }
  final ga = snapToStreet(lines, a.latitude, a.longitude);
  final gb = snapToStreet(lines, b.latitude, b.longitude);
  if (ga == null || gb == null) {
    throw const SegmentException('A rua não tem traçado no mapa.');
  }
  if (ga.dist > segmentMaxSnapMeters || gb.dist > segmentMaxSnapMeters) {
    throw const SegmentException(
      'Um dos pontos está longe da rua. Toque sobre a rua.',
    );
  }
  final ini = math.min(ga.m, gb.m);
  final fim = math.max(ga.m, gb.m);
  if (fim - ini < segmentMinMeters) {
    throw const SegmentException(
      'O trecho ficou curto demais: escolha pontos mais distantes.',
    );
  }
  return SegmentCalc(
    startM: ini.round(),
    endM: fim.round(),
    meters: (fim - ini).round(),
    totalM: streetLength(lines).round(),
    lines: cutStreet(lines, ini, fim),
    a: ga.point,
    b: gb.point,
  );
}

/// Linhas e metros de um trecho já escolhido, sem abrir o mapa
/// (`CecTrecho.linhasDoTrecho`).
({List<StreetLine> lines, int meters}) linesOfSegment(
  List<StreetLine> lines,
  LatLng a,
  LatLng b,
) {
  final ga = snapToStreet(lines, a.latitude, a.longitude);
  final gb = snapToStreet(lines, b.latitude, b.longitude);
  if (ga == null || gb == null) return (lines: const <StreetLine>[], meters: 0);
  final ini = math.min(ga.m, gb.m);
  final fim = math.max(ga.m, gb.m);
  return (lines: cutStreet(lines, ini, fim), meters: (fim - ini).round());
}

/// "220 m" ou "1,2 km".
String formatSegmentMeters(num meters) => meters >= 1000
    ? '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km'
    : '${meters.round()} m';

/// Quanto da rua os intervalos [início, fim] cobrem (união) e se isso basta:
/// completa quando falta no máximo max(15 m, 3% da rua).
({double covered, double total, bool complete}) segmentCoverage(
  double totalM,
  List<(double, double)> intervals,
) {
  final sorted = [...intervals]..sort((x, y) => x.$1.compareTo(y.$1));
  var covered = 0.0;
  double? currentEnd;
  double? currentStart;
  for (final (i, f) in sorted) {
    if (currentEnd == null || i > currentEnd) {
      if (currentEnd != null) covered += currentEnd - currentStart!;
      currentStart = i;
      currentEnd = f;
    } else {
      currentEnd = math.max(currentEnd, f);
    }
  }
  if (currentEnd != null) covered += currentEnd - currentStart!;
  covered = math.min(covered, totalM);
  return (
    covered: covered,
    total: totalM,
    complete: totalM > 0 && (totalM - covered) <= math.max(15, 0.03 * totalM),
  );
}
