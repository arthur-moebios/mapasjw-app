/// Peças de dados comuns ao "Meu grupo" e ao "Onde foi trabalhado?".
library;

import 'package:latlong2/latlong.dart';

import '../street_segment/segment_math.dart';

/// Como a rua aparece no mapa e na lista.
enum StreetVisual { none, before, here }

/// Trecho A → B de uma rua (gravado ou recém-escolhido).
class WorkSegment {
  const WorkSegment({
    required this.a,
    required this.b,
    required this.meters,
    this.date,
    this.here = true,
    this.lines = const <StreetLine>[],
  });

  final LatLng a;
  final LatLng b;
  final int meters;

  /// "20/12": quando foi feito, se já estava gravado.
  final String? date;

  /// Gravado na saída/dia que está aberto (editável).
  final bool here;

  /// Linhas já cortadas pelo servidor; vazio = o app corta pela rua.
  final List<StreetLine> lines;

  static LatLng? _point(Object? raw) {
    if (raw is List && raw.length >= 2 && raw[0] is num && raw[1] is num) {
      return LatLng((raw[0] as num).toDouble(), (raw[1] as num).toDouble());
    }
    return null;
  }

  static List<StreetLine> parseLines(Object? raw) => (raw as List? ?? const [])
      .whereType<List>()
      .map(
        (line) => line
            .whereType<List>()
            .where((p) => p.length >= 2 && p[0] is num && p[1] is num)
            .map(
              (p) => LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
            )
            .toList(growable: false),
      )
      .where((line) => line.isNotEmpty)
      .toList(growable: false);

  static WorkSegment? fromJson(Map<String, dynamic> json) {
    final a = _point(json['a']);
    final b = _point(json['b']);
    if (a == null || b == null) return null;
    return WorkSegment(
      a: a,
      b: b,
      meters: (json['meters'] as num?)?.toInt() ?? 0,
      date: json['date'] as String?,
      here: json['here'] == true,
      lines: parseLines(json['lines']),
    );
  }

  /// Corpo de `segments[]` no POST.
  Map<String, Object?> toPayload(String street) => {
    'street': street,
    'a': [a.latitude, a.longitude],
    'b': [b.latitude, b.longitude],
  };

  /// Chave para comparar com o que estava salvo.
  String get signature =>
      '${a.latitude.toStringAsFixed(6)},${a.longitude.toStringAsFixed(6)}|'
      '${b.latitude.toStringAsFixed(6)},${b.longitude.toStringAsFixed(6)}';

  /// Linhas para desenhar sobre a rua.
  List<StreetLine> drawLines(List<StreetLine> street) =>
      lines.isNotEmpty ? lines : linesOfSegment(street, a, b).lines;
}
