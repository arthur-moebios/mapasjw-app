import 'dart:convert';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

/// Grupo de pontos que vai para o mesmo endereço do servidor.
///
/// - `streetCardId != null`: trajeto do cartão de rua;
/// - `streetCardId == null` e `territoryId == 0`: associação automática;
/// - `streetCardId == null` e `territoryId > 0`: território (versões antigas).
class RouteScope {
  const RouteScope({
    required this.congregationId,
    required this.territoryId,
    required this.streetCardId,
    required this.isTest,
  });

  final int congregationId;
  final int territoryId;
  final int? streetCardId;
  final bool isTest;

  bool get isAutomatic => streetCardId == null && territoryId == 0;

  @override
  bool operator ==(Object other) =>
      other is RouteScope &&
      other.congregationId == congregationId &&
      other.territoryId == territoryId &&
      other.streetCardId == streetCardId &&
      other.isTest == isTest;

  @override
  int get hashCode =>
      Object.hash(congregationId, territoryId, streetCardId, isTest);

  @override
  String toString() =>
      'RouteScope(c$congregationId t$territoryId s$streetCardId test=$isTest)';
}

/// Tudo o que o gravador e o controlador precisam guardar no aparelho.
abstract class RouteStore {
  // Fila de pontos a enviar.
  Future<void> insert(Map<String, Object?> point);

  /// Escopos com pontos pendentes do usuário (de qualquer congregação).
  Future<List<RouteScope>> scopes({required int userId});

  Future<List<Map<String, Object?>>> pendingInScope({
    required int userId,
    required RouteScope scope,
    int limit = 100,
  });

  Future<int> count({required int userId, int? congregationId});

  Future<void> deleteClientIds(List<String> clientIds);

  /// Apaga todos os pendentes de um escopo. Devolve quantos.
  Future<int> deleteScope({required int userId, required RouteScope scope});

  Future<void> clearAll();

  Future<int> clearTestPoints({
    required int userId,
    required int congregationId,
    int? territoryId,
    int? streetCardId,
  });

  // Sessão ativa (sem token) e trilha desenhada no mapa.
  Future<Map<String, Object?>?> loadSession();
  Future<void> saveSession(Map<String, Object?> session);
  Future<void> clearSession();

  Future<void> appendTrail(double latitude, double longitude, int recordedAt);
  Future<List<List<double>>> loadTrail();
  Future<void> clearTrail();

  // Cache chave/valor (ex.: último bootstrap).
  Future<String?> cacheGet(String key);
  Future<void> cachePut(String key, String value);
  Future<void> cacheDelete(String key);
  Future<void> cacheClear();
}

/// Versão do banco e migrações, separadas do sqflite para poder ser testadas.
class RouteDatabaseSchema {
  const RouteDatabaseSchema._();

  static const int version = 4;

  static const List<String> _createV3 = [
    '''
CREATE TABLE pending_route_points (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  client_id TEXT NOT NULL UNIQUE,
  user_id INTEGER NOT NULL,
  congregation_id INTEGER NOT NULL,
  territory_id INTEGER NOT NULL,
  street_card_id INTEGER,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  accuracy REAL,
  recorded_at INTEGER NOT NULL,
  is_test INTEGER NOT NULL DEFAULT 0
)''',
    'CREATE INDEX pending_route_scope_idx ON pending_route_points(user_id, congregation_id, territory_id, id)',
    'CREATE INDEX pending_route_street_scope_idx ON pending_route_points(user_id, congregation_id, street_card_id, id)',
  ];

  static const List<String> _v4 = [
    'CREATE TABLE IF NOT EXISTS route_session (id INTEGER PRIMARY KEY CHECK (id = 1), data TEXT NOT NULL)',
    '''
CREATE TABLE IF NOT EXISTS route_trail (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  recorded_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE IF NOT EXISTS kv_cache (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at INTEGER NOT NULL
)''',
  ];

  /// Comandos que levam o banco de [from] até [to] (`from == 0`: banco novo).
  static List<String> statements(int from, int to) {
    final result = <String>[];
    if (from == 0) {
      result.addAll(_createV3);
      from = 3;
    }
    if (from < 2 && to >= 2) {
      result.add(
        'ALTER TABLE pending_route_points ADD COLUMN is_test INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (from < 3 && to >= 3) {
      result.add(
        'ALTER TABLE pending_route_points ADD COLUMN street_card_id INTEGER',
      );
      result.add(_createV3.last);
    }
    if (from < 4 && to >= 4) result.addAll(_v4);
    return result;
  }

  static Future<void> migrate(
    Future<void> Function(String sql) execute,
    int from,
    int to,
  ) async {
    for (final sql in statements(from, to)) {
      await execute(sql);
    }
  }
}

class PendingRouteStore implements RouteStore {
  PendingRouteStore._();

  static final PendingRouteStore instance = PendingRouteStore._();

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;

    final databasePath = path.join(
      await getDatabasesPath(),
      'mapasjw_routes.db',
    );
    _database = await openDatabase(
      databasePath,
      version: RouteDatabaseSchema.version,
      onCreate: (db, version) =>
          RouteDatabaseSchema.migrate(db.execute, 0, version),
      onUpgrade: (db, oldVersion, newVersion) =>
          RouteDatabaseSchema.migrate(db.execute, oldVersion, newVersion),
    );
    return _database!;
  }

  @override
  Future<void> insert(Map<String, Object?> point) async {
    await (await database).insert(
      'pending_route_points',
      point,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  @override
  Future<List<RouteScope>> scopes({required int userId}) async {
    final rows = await (await database).rawQuery(
      'SELECT DISTINCT congregation_id, territory_id, street_card_id, is_test '
      'FROM pending_route_points WHERE user_id = ? ORDER BY congregation_id, territory_id, street_card_id, is_test',
      [userId],
    );
    return [
      for (final row in rows)
        RouteScope(
          congregationId: row['congregation_id']! as int,
          territoryId: row['territory_id']! as int,
          streetCardId: row['street_card_id'] as int?,
          isTest: row['is_test'] == 1,
        ),
    ];
  }

  @override
  Future<List<Map<String, Object?>>> pendingInScope({
    required int userId,
    required RouteScope scope,
    int limit = 100,
  }) async {
    final street = scope.streetCardId;
    return (await database).query(
      'pending_route_points',
      where: street == null
          ? 'user_id = ? AND congregation_id = ? AND territory_id = ? AND street_card_id IS NULL AND is_test = ?'
          : 'user_id = ? AND congregation_id = ? AND territory_id = ? AND street_card_id = ? AND is_test = ?',
      whereArgs: [
        userId,
        scope.congregationId,
        scope.territoryId,
        ?street,
        scope.isTest ? 1 : 0,
      ],
      orderBy: 'id ASC',
      limit: limit,
    );
  }

  @override
  Future<int> count({required int userId, int? congregationId}) async {
    final result = await (await database).rawQuery(
      congregationId == null
          ? 'SELECT COUNT(*) AS total FROM pending_route_points WHERE user_id = ?'
          : 'SELECT COUNT(*) AS total FROM pending_route_points WHERE user_id = ? AND congregation_id = ?',
      [userId, ?congregationId],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  @override
  Future<void> deleteClientIds(List<String> clientIds) async {
    if (clientIds.isEmpty) return;
    final db = await database;
    // O SQLite limita o número de variáveis por comando.
    for (var start = 0; start < clientIds.length; start += 500) {
      final chunk = clientIds.sublist(
        start,
        start + 500 > clientIds.length ? clientIds.length : start + 500,
      );
      await db.delete(
        'pending_route_points',
        where: 'client_id IN (${List.filled(chunk.length, '?').join(',')})',
        whereArgs: chunk,
      );
    }
  }

  @override
  Future<int> deleteScope({
    required int userId,
    required RouteScope scope,
  }) async {
    final street = scope.streetCardId;
    return (await database).delete(
      'pending_route_points',
      where: street == null
          ? 'user_id = ? AND congregation_id = ? AND territory_id = ? AND street_card_id IS NULL AND is_test = ?'
          : 'user_id = ? AND congregation_id = ? AND territory_id = ? AND street_card_id = ? AND is_test = ?',
      whereArgs: [
        userId,
        scope.congregationId,
        scope.territoryId,
        ?street,
        scope.isTest ? 1 : 0,
      ],
    );
  }

  @override
  Future<void> clearAll() async {
    final db = await database;
    await db.delete('pending_route_points');
    await db.delete('route_session');
    await db.delete('route_trail');
    await db.delete('kv_cache');
  }

  @override
  Future<int> clearTestPoints({
    required int userId,
    required int congregationId,
    int? territoryId,
    int? streetCardId,
  }) async {
    if (streetCardId == null) {
      if (territoryId == null) return 0;

      return (await database).delete(
        'pending_route_points',
        where: 'user_id = ? AND congregation_id = ? AND territory_id = ? AND street_card_id IS NULL AND is_test = 1',
        whereArgs: [userId, congregationId, territoryId],
      );
    }

    return (await database).delete(
      'pending_route_points',
      where: 'user_id = ? AND congregation_id = ? AND street_card_id = ? AND is_test = 1',
      whereArgs: [userId, congregationId, streetCardId],
    );
  }

  @override
  Future<Map<String, Object?>?> loadSession() async {
    final rows = await (await database).query('route_session', limit: 1);
    if (rows.isEmpty) return null;
    try {
      final decoded = jsonDecode(rows.first['data']! as String);
      return decoded is Map ? Map<String, Object?>.from(decoded) : null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> saveSession(Map<String, Object?> session) async {
    await (await database).insert('route_session', {
      'id': 1,
      'data': jsonEncode(session),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> clearSession() async {
    await (await database).delete('route_session');
  }

  @override
  Future<void> appendTrail(
    double latitude,
    double longitude,
    int recordedAt,
  ) async {
    await (await database).insert('route_trail', {
      'latitude': latitude,
      'longitude': longitude,
      'recorded_at': recordedAt,
    });
  }

  @override
  Future<List<List<double>>> loadTrail() async {
    final rows = await (await database).query(
      'route_trail',
      columns: ['latitude', 'longitude'],
      orderBy: 'id ASC',
    );
    return [
      for (final row in rows)
        [
          (row['latitude']! as num).toDouble(),
          (row['longitude']! as num).toDouble(),
        ],
    ];
  }

  @override
  Future<void> clearTrail() async {
    await (await database).delete('route_trail');
  }

  @override
  Future<String?> cacheGet(String key) async {
    final rows = await (await database).query(
      'kv_cache',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  @override
  Future<void> cachePut(String key, String value) async {
    await (await database).insert('kv_cache', {
      'key': key,
      'value': value,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> cacheDelete(String key) async {
    await (await database).delete(
      'kv_cache',
      where: 'key = ?',
      whereArgs: [key],
    );
  }

  @override
  Future<void> cacheClear() async {
    await (await database).delete('kv_cache');
  }
}
