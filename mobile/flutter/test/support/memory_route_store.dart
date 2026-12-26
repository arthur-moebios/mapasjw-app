import 'package:cartas/data/pending_route_store.dart';

/// Versão em memória do banco de trajetos, para os testes.
class MemoryRouteStore implements RouteStore {
  final List<Map<String, Object?>> points = [];
  Map<String, Object?>? session;
  final List<List<double>> trail = [];
  final Map<String, String> cache = {};

  RouteScope _scopeOf(Map<String, Object?> point) => RouteScope(
    congregationId: point['congregation_id']! as int,
    territoryId: point['territory_id']! as int,
    streetCardId: point['street_card_id'] as int?,
    isTest: point['is_test'] == 1,
  );

  @override
  Future<void> insert(Map<String, Object?> point) async {
    if (points.any((item) => item['client_id'] == point['client_id'])) return;
    points.add(Map<String, Object?>.from(point));
  }

  @override
  Future<List<RouteScope>> scopes({required int userId}) async {
    final result = <RouteScope>[];
    for (final point in points.where((item) => item['user_id'] == userId)) {
      final scope = _scopeOf(point);
      if (!result.contains(scope)) result.add(scope);
    }
    return result;
  }

  @override
  Future<List<Map<String, Object?>>> pendingInScope({
    required int userId,
    required RouteScope scope,
    int limit = 100,
  }) async => points
      .where((item) => item['user_id'] == userId && _scopeOf(item) == scope)
      .take(limit)
      .map(Map<String, Object?>.from)
      .toList();

  @override
  Future<int> count({required int userId, int? congregationId}) async => points
      .where(
        (item) =>
            item['user_id'] == userId &&
            (congregationId == null ||
                item['congregation_id'] == congregationId),
      )
      .length;

  @override
  Future<void> deleteClientIds(List<String> clientIds) async =>
      points.removeWhere((item) => clientIds.contains(item['client_id']));

  @override
  Future<int> deleteScope({
    required int userId,
    required RouteScope scope,
  }) async {
    final before = points.length;
    points.removeWhere(
      (item) => item['user_id'] == userId && _scopeOf(item) == scope,
    );
    return before - points.length;
  }

  @override
  Future<void> clearAll() async {
    points.clear();
    session = null;
    trail.clear();
    cache.clear();
  }

  @override
  Future<int> clearTestPoints({
    required int userId,
    required int congregationId,
    int? territoryId,
    int? streetCardId,
  }) async => 0;

  @override
  Future<Map<String, Object?>?> loadSession() async =>
      session == null ? null : Map<String, Object?>.from(session!);

  @override
  Future<void> saveSession(Map<String, Object?> value) async =>
      session = Map<String, Object?>.from(value);

  @override
  Future<void> clearSession() async => session = null;

  @override
  Future<void> appendTrail(double lat, double lng, int recordedAt) async =>
      trail.add([lat, lng]);

  @override
  Future<List<List<double>>> loadTrail() async => [
    for (final point in trail) [...point],
  ];

  @override
  Future<void> clearTrail() async => trail.clear();

  @override
  Future<String?> cacheGet(String key) async => cache[key];

  @override
  Future<void> cachePut(String key, String value) async => cache[key] = value;

  @override
  Future<void> cacheDelete(String key) async => cache.remove(key);

  @override
  Future<void> cacheClear() async => cache.clear();
}
