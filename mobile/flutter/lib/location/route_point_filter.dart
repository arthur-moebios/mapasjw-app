import 'distance.dart';

/// Leitura de GPS sem dependência de plugin.
class GpsFix {
  const GpsFix({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.timestamp,
  });

  final double latitude;
  final double longitude;

  /// Metros. Negativo ou NaN significa "sem precisão válida" (o iOS usa -1).
  final double accuracy;
  final DateTime timestamp;
}

enum PointRejection { invalidAccuracy, lowAccuracy, stale, jump, repeated }

class FilterVerdict {
  const FilterVerdict.accepted(this.addedMeters) : reason = null;
  const FilterVerdict.rejected(this.reason) : addedMeters = 0;

  final PointRejection? reason;
  final double addedMeters;

  bool get accepted => reason == null;
}

/// Decide quais leituras viram ponto do trajeto. Classe pura, sem relógio
/// próprio: quem chama informa o "agora".
class RoutePointFilter {
  RoutePointFilter({
    this.maxAccuracyMeters = 80,
    this.maxAge = const Duration(seconds: 60),
    this.maxSpeedMetersPerSecond = 55,
    this.minStepMeters = 4,
    this.weakAfterRejections = 5,
    this.weakAfterSilence = const Duration(seconds: 30),
  });

  final double maxAccuracyMeters;
  final Duration maxAge;
  final double maxSpeedMetersPerSecond;
  final double minStepMeters;
  final int weakAfterRejections;
  final Duration weakAfterSilence;

  double _meters = 0;
  GpsFix? _last;
  int _accuracyRejections = 0;
  DateTime? _lastGoodAt;
  bool _weak = false;

  double get meters => _meters;
  bool get isWeak => _weak;

  /// Retoma a contagem (trajeto restaurado do banco).
  void seed({double meters = 0, GpsFix? last, DateTime? now}) {
    _meters = meters;
    _last = last;
    _accuracyRejections = 0;
    _lastGoodAt = now;
    _weak = false;
  }

  /// Depois de uma pausa o primeiro ponto não soma distância desde o anterior.
  void breakLine(DateTime now) {
    _last = null;
    _accuracyRejections = 0;
    _lastGoodAt = now;
    _weak = false;
  }

  /// Começa a contar o silêncio a partir de [now].
  void markStarted(DateTime now) => _lastGoodAt ??= now;

  FilterVerdict evaluate(GpsFix fix, DateTime now) {
    final accuracy = fix.accuracy;
    if (accuracy.isNaN || accuracy < 0) {
      return _reject(PointRejection.invalidAccuracy, countAsWeak: true);
    }
    if (accuracy > maxAccuracyMeters) {
      return _reject(PointRejection.lowAccuracy, countAsWeak: true);
    }
    if (now.difference(fix.timestamp) > maxAge) {
      return _reject(PointRejection.stale);
    }

    final last = _last;
    if (last != null) {
      final step = haversineMeters(
        last.latitude,
        last.longitude,
        fix.latitude,
        fix.longitude,
      );
      final seconds =
          fix.timestamp.difference(last.timestamp).inMilliseconds / 1000;
      final speed = step / (seconds < 1 ? 1 : seconds);
      if (speed > maxSpeedMetersPerSecond) {
        return _reject(PointRejection.jump);
      }
      if (step < minStepMeters) {
        // Parado, mas com sinal bom: não é "GPS fraco".
        _markGood(now);
        return const FilterVerdict.rejected(PointRejection.repeated);
      }
      _meters += step;
      _last = fix;
      _markGood(now);
      return FilterVerdict.accepted(step);
    }

    _last = fix;
    _markGood(now);
    return const FilterVerdict.accepted(0);
  }

  /// Chamado por um relógio (a cada poucos segundos). Devolve se o estado
  /// "GPS fraco" mudou.
  bool tick(DateTime now) {
    final lastGood = _lastGoodAt;
    if (!_weak &&
        lastGood != null &&
        now.difference(lastGood) >= weakAfterSilence) {
      _weak = true;
      return true;
    }
    return false;
  }

  void _markGood(DateTime now) {
    _accuracyRejections = 0;
    _lastGoodAt = now;
    _weak = false;
  }

  FilterVerdict _reject(PointRejection reason, {bool countAsWeak = false}) {
    if (countAsWeak) {
      _accuracyRejections++;
      if (_accuracyRejections >= weakAfterRejections) _weak = true;
    }
    return FilterVerdict.rejected(reason);
  }
}
