import 'package:cartas/location/distance.dart';
import 'package:cartas/location/route_point_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

final _now = DateTime.utc(2026, 1, 1, 12);

GpsFix _fix(
  double lat, {
  double lng = -43.0,
  double accuracy = 10,
  int secondsAgo = 0,
}) => GpsFix(
  latitude: lat,
  longitude: lng,
  accuracy: accuracy,
  timestamp: _now.subtract(Duration(seconds: secondsAgo)),
);

void main() {
  group('RoutePointFilter', () {
    test('accepts the first point and accumulates distance', () {
      final filter = RoutePointFilter();
      expect(filter.evaluate(_fix(-22.0), _now).accepted, isTrue);
      final second = filter.evaluate(
        _fix(-22.0001).copyAt(_now.add(const Duration(seconds: 5))),
        _now.add(const Duration(seconds: 5)),
      );
      expect(second.accepted, isTrue);
      expect(second.addedMeters, closeTo(11.1, 0.5));
      expect(filter.meters, closeTo(11.1, 0.5));
    });

    test('rejects negative or NaN accuracy (iOS sends -1)', () {
      final filter = RoutePointFilter();
      expect(
        filter.evaluate(_fix(-22.0, accuracy: -1), _now).reason,
        PointRejection.invalidAccuracy,
      );
      expect(
        filter.evaluate(_fix(-22.0, accuracy: double.nan), _now).reason,
        PointRejection.invalidAccuracy,
      );
    });

    test('rejects accuracy above 80 m, stale readings and repeats', () {
      final filter = RoutePointFilter();
      expect(
        filter.evaluate(_fix(-22.0, accuracy: 81), _now).reason,
        PointRejection.lowAccuracy,
      );
      expect(
        filter.evaluate(_fix(-22.0, secondsAgo: 61), _now).reason,
        PointRejection.stale,
      );
      expect(filter.evaluate(_fix(-22.0), _now).accepted, isTrue);
      expect(
        filter.evaluate(_fix(-22.00001), _now).reason,
        PointRejection.repeated,
      );
    });

    test('rejects a jump above 55 m/s', () {
      final filter = RoutePointFilter();
      filter.evaluate(_fix(-22.0), _now);
      final later = _now.add(const Duration(seconds: 2));
      // ~1,1 km em 2 s
      final verdict = filter.evaluate(_fix(-22.01).copyAt(later), later);
      expect(verdict.reason, PointRejection.jump);
      expect(filter.meters, 0);
    });

    test('warns after 5 weak readings in a row and clears on a good point', () {
      final filter = RoutePointFilter();
      for (var i = 0; i < 4; i++) {
        filter.evaluate(_fix(-22.0, accuracy: 120), _now);
        expect(filter.isWeak, isFalse);
      }
      filter.evaluate(_fix(-22.0, accuracy: 120), _now);
      expect(filter.isWeak, isTrue);
      filter.evaluate(_fix(-22.0), _now);
      expect(filter.isWeak, isFalse);
    });

    test('warns after 30 s without a good point and clears afterwards', () {
      final filter = RoutePointFilter()..markStarted(_now);
      expect(filter.tick(_now.add(const Duration(seconds: 29))), isFalse);
      expect(filter.tick(_now.add(const Duration(seconds: 30))), isTrue);
      expect(filter.isWeak, isTrue);
      final later = _now.add(const Duration(seconds: 40));
      filter.evaluate(_fix(-22.0).copyAt(later), later);
      expect(filter.isWeak, isFalse);
    });

    test('a stationary repeat with good signal is not weak', () {
      final filter = RoutePointFilter()..markStarted(_now);
      filter.evaluate(_fix(-22.0), _now);
      final later = _now.add(const Duration(seconds: 25));
      filter.evaluate(_fix(-22.0).copyAt(later), later);
      expect(filter.tick(later.add(const Duration(seconds: 20))), isFalse);
    });

    test('breakLine does not add distance across a pause', () {
      final filter = RoutePointFilter();
      filter.evaluate(_fix(-22.0), _now);
      final later = _now.add(const Duration(minutes: 10));
      filter.breakLine(later);
      final verdict = filter.evaluate(_fix(-22.01).copyAt(later), later);
      expect(verdict.accepted, isTrue);
      expect(verdict.addedMeters, 0);
      expect(filter.meters, 0);
    });
  });

  group('distance', () {
    test('haversine, line length and formatting', () {
      expect(haversineMeters(-22, -43, -22.001, -43), closeTo(111.2, 0.5));
      expect(
        lineLengthMeters(const [
          LatLng(-22, -43),
          LatLng(-22.001, -43),
          LatLng(-22.002, -43),
        ]),
        closeTo(222.4, 1),
      );
      expect(formatDistance(350), '350 m');
      expect(formatDistance(42), '42 m');
      expect(formatDistance(1234), '1,2 km');
      expect(formatDistance(999.7), '1,0 km');
      expect(formatDistance(15200), '15 km');
    });

    test('sortByDistance orders near first and keeps unknowns last', () {
      const origin = LatLng(-22, -43);
      final items = [
        ('longe', const LatLng(-22.1, -43)),
        ('sem', null),
        ('perto', const LatLng(-22.001, -43)),
      ];
      final sorted = sortByDistance(items, origin, (item) => item.$2);
      expect(sorted.map((item) => item.$1), ['perto', 'longe', 'sem']);
    });
  });
}

extension on GpsFix {
  GpsFix copyAt(DateTime at) => GpsFix(
    latitude: latitude,
    longitude: longitude,
    accuracy: accuracy,
    timestamp: at,
  );
}
