import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const double _earthRadiusMeters = 6371008.8;

/// Distância em metros entre dois pontos (fórmula de haversine).
double haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  double rad(double degrees) => degrees * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * _earthRadiusMeters * math.asin(math.min(1, math.sqrt(a)));
}

double distanceBetween(LatLng a, LatLng b) =>
    haversineMeters(a.latitude, a.longitude, b.latitude, b.longitude);

/// Comprimento de uma linha (soma dos trechos), em metros.
double lineLengthMeters(Iterable<LatLng> line) {
  var total = 0.0;
  LatLng? previous;
  for (final point in line) {
    if (previous != null) total += distanceBetween(previous, point);
    previous = point;
  }
  return total;
}

/// "350 m" ou "1,2 km". Abaixo de 100 m arredonda a 1 m; até 1 km, a 10 m.
String formatDistance(double meters) {
  if (meters.isNaN || meters < 0) return '—';
  if (meters < 100) return '${meters.round()} m';
  if (meters < 1000) {
    final rounded = (meters / 10).round() * 10;
    if (rounded < 1000) return '$rounded m';
  }
  final km = meters / 1000;
  if (km >= 10) return '${km.round()} km';
  return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
}

/// Ordena do mais perto para o mais longe. Itens sem posição vão para o fim,
/// mantendo a ordem original entre eles. Sem origem, devolve a lista como está.
List<T> sortByDistance<T>(
  Iterable<T> items,
  LatLng? origin,
  LatLng? Function(T item) positionOf,
) {
  final list = items.toList();
  if (origin == null) return list;
  final indexed = [
    for (var i = 0; i < list.length; i++)
      (
        item: list[i],
        index: i,
        meters: () {
          final position = positionOf(list[i]);
          return position == null
              ? double.infinity
              : distanceBetween(origin, position);
        }(),
      ),
  ];
  indexed.sort((a, b) {
    final byDistance = a.meters.compareTo(b.meters);
    return byDistance != 0 ? byDistance : a.index.compareTo(b.index);
  });
  return [for (final entry in indexed) entry.item];
}
