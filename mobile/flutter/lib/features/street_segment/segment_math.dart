/// Trecho de rua entre dois pontos (A → B), em geometria pura.
///
/// Porte em Dart de `public/assets/cec/trecho-3.js` e de
/// `App\Services\CasaEmCasa\TrechoDeRua` (o servidor refaz a conta e é quem
/// manda): o toque "gruda" no ponto mais próximo da rua (até 80 m) e o trecho
/// é o caminho mais curto PELA RUA entre os dois pontos. As linhas da rua
/// podem estar fora de ordem, invertidas ou com ramificação: as pontas que
/// encostam em outra linha (até 12 m) se juntam, e o que sobrar solto se une
/// pela menor lacuna (lacuna não conta como rua percorrida).
library;

import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Distância máxima (m) entre o toque e a rua.
const double segmentMaxSnapMeters = 80;

/// Até esta distância (m) a ponta de uma linha conta como encostada em outra.
const double segmentJointMeters = 12;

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
  const SnapResult({
    required this.m,
    required this.dist,
    required this.point,
    this.line = 0,
    this.s = 0,
  });

  /// Posição (m) ao longo da cadeia (as linhas em sequência).
  final double m;

  /// Índice da linha em que o ponto caiu e metros dentro dela.
  final int line;
  final double s;

  /// Distância (m) do toque até a rua.
  final double dist;
  final LatLng point;
}

SnapResult? snapToStreet(List<StreetLine> lines, double lat, double lng) {
  SnapResult? best;
  var base = 0.0;
  for (var n = 0; n < lines.length; n++) {
    final line = lines[n];
    final inicio = base;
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
          line: n,
          s: base + t * math.sqrt(len2) - inicio,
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

class _Node {
  const _Node(this.line, this.m, this.point);

  final int line;
  final double m;
  final LatLng point;
}

/// Caminho de A até B pela rua.
class SegmentPath {
  const SegmentPath({
    required this.lines,
    required this.meters,
    required this.intervals,
  });

  /// Linhas de A para B (uma nova a cada lacuna atravessada).
  final List<StreetLine> lines;

  /// Rua percorrida (m), sem contar lacunas.
  final double meters;

  /// Faixas da rua cobertas, em metros ao longo da cadeia (já unidas).
  final List<(double, double)> intervals;
}

/// Caminho mais curto pela rua entre dois pontos já grudados
/// ([snapToStreet]). Mesmo algoritmo de `TrechoDeRua::caminho`.
SegmentPath segmentPath(List<StreetLine> input, SnapResult a, SnapResult b) {
  final lines = input.toList(growable: false);
  final nodes = <_Node>[];
  final base = <double>[];
  final ends = <int>[];
  var acc = 0.0;
  for (var n = 0; n < lines.length; n++) {
    final l = lines[n];
    base.add(acc);
    var m = 0.0;
    for (var i = 0; i < l.length; i++) {
      if (i > 0) m += _dist(l[i - 1], l[i]);
      if (i == 0 || i == l.length - 1) ends.add(nodes.length);
      nodes.add(_Node(n, m, l[i]));
    }
    acc += m;
  }
  final gaps = <(int, int, double)>[];
  for (final e in ends) {
    final p = nodes[e].point;
    for (var n = 0; n < lines.length; n++) {
      if (n == nodes[e].line) continue;
      final g = snapToStreet([lines[n]], p.latitude, p.longitude);
      if (g != null && g.dist <= segmentJointMeters) {
        gaps.add((e, nodes.length, g.dist));
        nodes.add(_Node(n, g.s, g.point));
      }
    }
  }
  final ia = nodes.length;
  nodes.add(_Node(a.line, a.s, a.point));
  final ib = nodes.length;
  nodes.add(_Node(b.line, b.s, b.point));

  final neighbors = [
    for (var i = 0; i < nodes.length; i++) <(int, double, bool)>[],
  ];
  final group = [for (var i = 0; i < nodes.length; i++) i];
  int root(int x) {
    while (group[x] != x) {
      group[x] = group[group[x]];
      x = group[x];
    }
    return x;
  }

  void link(int x, int y, double cost, bool street) {
    neighbors[x].add((y, cost, street));
    neighbors[y].add((x, cost, street));
    group[root(x)] = root(y);
  }

  final byLine = <int, List<int>>{};
  for (var i = 0; i < nodes.length; i++) {
    byLine.putIfAbsent(nodes[i].line, () => <int>[]).add(i);
  }
  for (final ids in byLine.values) {
    ids.sort((x, y) => nodes[x].m.compareTo(nodes[y].m));
    for (var i = 1; i < ids.length; i++) {
      link(ids[i - 1], ids[i], nodes[ids[i]].m - nodes[ids[i - 1]].m, true);
    }
  }
  for (final (x, y, d) in gaps) {
    link(x, y, d, false);
  }
  // Pedaços ainda soltos: une pela menor lacuna.
  while (true) {
    (int, int, double)? best;
    for (final e in ends) {
      final re = root(e);
      for (var i = 0; i < nodes.length; i++) {
        if (re == root(i)) continue;
        final d = _dist(nodes[e].point, nodes[i].point);
        if (best == null || d < best.$3) best = (e, i, d);
      }
    }
    if (best == null) break;
    link(best.$1, best.$2, best.$3, false);
  }

  // Dijkstra de A até B.
  final dist = List<double>.filled(nodes.length, double.infinity);
  final from = <int, (int, bool)>{};
  final done = <int>{};
  dist[ia] = 0;
  while (true) {
    int? u;
    for (var i = 0; i < dist.length; i++) {
      if (!done.contains(i) &&
          dist[i] < double.infinity &&
          (u == null || dist[i] < dist[u])) {
        u = i;
      }
    }
    if (u == null || u == ib) break;
    done.add(u);
    for (final (v, c, street) in neighbors[u]) {
      if (dist[u] + c < dist[v]) {
        dist[v] = dist[u] + c;
        from[v] = (u, street);
      }
    }
  }

  final steps = <(int, int, bool)>[];
  var v = ib;
  while (v != ia) {
    final f = from[v];
    if (f == null) break;
    steps.insert(0, (f.$1, v, f.$2));
    v = f.$1;
  }
  var meters = 0.0;
  final parts = <StreetLine>[];
  final raw = <(double, double)>[];
  for (final (x, y, street) in steps) {
    if (!street) continue;
    final m = (nodes[y].m - nodes[x].m).abs();
    if (m <= 0) continue;
    meters += m;
    if (parts.isEmpty || _dist(parts.last.last, nodes[x].point) > 0.5) {
      parts.add(<LatLng>[nodes[x].point]);
    }
    parts.last.add(nodes[y].point);
    final off = base[nodes[x].line];
    raw.add((
      off + math.min(nodes[x].m, nodes[y].m),
      off + math.max(nodes[x].m, nodes[y].m),
    ));
  }
  raw.sort((x, y) => x.$1.compareTo(y.$1));
  final joined = <(double, double)>[];
  for (final i in raw) {
    if (joined.isNotEmpty && i.$1 - joined.last.$2 < 0.5) {
      joined[joined.length - 1] = (
        joined.last.$1,
        math.max(joined.last.$2, i.$2),
      );
    } else {
      joined.add(i);
    }
  }
  return SegmentPath(lines: parts, meters: meters, intervals: joined);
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
    this.intervals = const <(double, double)>[],
  });

  final int startM;
  final int endM;
  final int meters;
  final int totalM;
  final List<StreetLine> lines;
  final LatLng a;
  final LatLng b;

  /// Faixas da rua cobertas (m ao longo da cadeia), para a cobertura.
  final List<(double, double)> intervals;
}

/// Trecho entre dois pontos já grudados, sem validar distância nem tamanho
/// (quem valida é [calculateSegment]); serve para a prévia ao vivo.
SegmentCalc segmentFromSnaps(
  List<StreetLine> lines,
  SnapResult ga,
  SnapResult gb,
) {
  final path = segmentPath(lines, ga, gb);
  final ini = path.intervals.isEmpty
      ? math.min(ga.m, gb.m)
      : path.intervals.first.$1;
  final fim = path.intervals.isEmpty
      ? math.max(ga.m, gb.m)
      : path.intervals.map((i) => i.$2).reduce(math.max);
  return SegmentCalc(
    startM: ini.round(),
    endM: fim.round(),
    meters: path.meters.round(),
    totalM: streetLength(lines).round(),
    lines: path.lines,
    a: ga.point,
    b: gb.point,
    intervals: path.intervals,
  );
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
  final path = segmentPath(lines, ga, gb);
  if (path.meters < segmentMinMeters) {
    throw const SegmentException(
      'O trecho ficou curto demais: escolha pontos mais distantes.',
    );
  }
  return segmentFromSnaps(lines, ga, gb);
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
  final path = segmentPath(lines, ga, gb);
  return (lines: path.lines, meters: path.meters.round());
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
