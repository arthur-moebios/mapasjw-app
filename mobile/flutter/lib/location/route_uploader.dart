import 'dart:math';

import 'package:dio/dio.dart';

import '../data/mobile_api.dart';
import '../data/pending_route_store.dart';

enum UploadFailureKind { unauthorized, forbidden, conflict, network, server }

class UploadFailure {
  const UploadFailure(
    this.kind,
    this.message, {
    this.scope,
    this.discarded = 0,
  });

  final UploadFailureKind kind;
  final String message;
  final RouteScope? scope;

  /// Pontos descartados por causa deste erro (o servidor nunca aceitaria).
  final int discarded;

  /// Vale tentar de novo mais tarde.
  bool get retryable =>
      kind == UploadFailureKind.network || kind == UploadFailureKind.server;
}

class UploadReport {
  UploadReport();

  int accepted = 0;
  int discarded = 0;
  final List<UploadFailure> failures = [];

  bool get unauthorized =>
      failures.any((failure) => failure.kind == UploadFailureKind.unauthorized);
  bool get retryable => failures.any((failure) => failure.retryable);
  bool get ok => failures.isEmpty;
  bool get offline =>
      failures.any((failure) => failure.kind == UploadFailureKind.network);
}

/// Envia a fila do usuário em lotes de até [batchSize], de todos os escopos
/// (cartão, território, automático), não só o da sessão atual.
class RouteUploader {
  RouteUploader({
    required this.api,
    required this.store,
    required this.readToken,
    this.batchSize = 100,
    this.requestBudget = 80,
  });

  final MobileApi api;
  final RouteStore store;
  final Future<String?> Function() readToken;
  final int batchSize;

  /// Teto de pedidos por rodada (a divisão de um lote ruim também conta).
  final int requestBudget;

  Future<UploadReport> run({required int userId}) async {
    final report = UploadReport();
    final token = await readToken();
    if (token == null || token.isEmpty) {
      report.failures.add(
        const UploadFailure(
          UploadFailureKind.unauthorized,
          'Sua sessão expirou. Entre de novo.',
        ),
      );
      return report;
    }

    var budget = requestBudget;
    final scopes = await store.scopes(userId: userId);
    for (final scope in scopes) {
      var scopeDone = false;
      String? previousFirst;
      while (!scopeDone) {
        final points = await store.pendingInScope(
          userId: userId,
          scope: scope,
          limit: batchSize,
        );
        if (points.isEmpty) break;
        final first = points.first['client_id'] as String?;
        if (first != null && first == previousFirst) {
          // O servidor respondeu 2xx sem reconhecer nada: evita laço eterno.
          report.failures.add(
            const UploadFailure(
              UploadFailureKind.server,
              'O servidor não confirmou o recebimento. Vamos tentar de novo.',
            ),
          );
          break;
        }
        previousFirst = first;
        if (budget <= 0) {
          return report;
        }
        final outcome = await _sendBatch(
          token: token,
          userId: userId,
          scope: scope,
          points: points,
          report: report,
          budget: () => budget,
          spend: () => budget--,
        );
        switch (outcome) {
          case _Outcome.progress:
            break;
          case _Outcome.scopeStopped:
            scopeDone = true;
          case _Outcome.abort:
            return report;
        }
      }
    }
    return report;
  }

  Future<_Outcome> _sendBatch({
    required String token,
    required int userId,
    required RouteScope scope,
    required List<Map<String, Object?>> points,
    required UploadReport report,
    required int Function() budget,
    required void Function() spend,
  }) async {
    if (budget() <= 0) return _Outcome.abort;
    spend();
    try {
      final response = await _post(token, scope, points);
      final ids = _acknowledged(response, points);
      await store.deleteClientIds(ids.all);
      report.accepted += ids.accepted;
      report.discarded += ids.discarded;
      return _Outcome.progress;
    } on Object catch (error) {
      final status = error is DioException ? error.response?.statusCode : null;
      final message = MobileApi.messageForError(error);
      if (status == 401) {
        report.failures.add(
          const UploadFailure(
            UploadFailureKind.unauthorized,
            'Sua sessão expirou. Entre de novo.',
          ),
        );
        return _Outcome.abort;
      }
      if (status == 403 || status == 409) {
        // O servidor nunca vai aceitar o que sobrou neste grupo.
        final dropped = await store.deleteScope(userId: userId, scope: scope);
        report.discarded += dropped;
        report.failures.add(
          UploadFailure(
            status == 403
                ? UploadFailureKind.forbidden
                : UploadFailureKind.conflict,
            message,
            scope: scope,
            discarded: dropped,
          ),
        );
        return _Outcome.scopeStopped;
      }
      if (status == 422) {
        if (points.length == 1) {
          await store.deleteClientIds([points.single['client_id']! as String]);
          report.discarded += 1;
          return _Outcome.progress;
        }
        final middle = points.length ~/ 2;
        for (final half in [
          points.sublist(0, middle),
          points.sublist(middle),
        ]) {
          final outcome = await _sendBatch(
            token: token,
            userId: userId,
            scope: scope,
            points: half,
            report: report,
            budget: budget,
            spend: spend,
          );
          if (outcome != _Outcome.progress) return outcome;
        }
        return _Outcome.progress;
      }
      if (status == null || status >= 500 || status == 429 || status == 408) {
        report.failures.add(
          UploadFailure(
            status == null
                ? UploadFailureKind.network
                : UploadFailureKind.server,
            message,
            scope: scope,
          ),
        );
        return _Outcome.abort;
      }
      // Outro erro 4xx neste grupo: guarda e segue para os outros.
      report.failures.add(
        UploadFailure(UploadFailureKind.server, message, scope: scope),
      );
      return _Outcome.scopeStopped;
    }
  }

  Future<Map<String, dynamic>> _post(
    String token,
    RouteScope scope,
    List<Map<String, Object?>> points,
  ) {
    final body = points.map(apiPoint).toList(growable: false);
    if (scope.streetCardId != null) {
      return api.uploadStreetCardRoutePoints(
        token: token,
        congregationId: scope.congregationId,
        streetCardId: scope.streetCardId!,
        points: body,
      );
    }
    if (scope.isAutomatic) {
      return api.uploadAutomaticRoutePoints(
        token: token,
        congregationId: scope.congregationId,
        points: body,
      );
    }
    return api.uploadRoutePoints(
      token: token,
      congregationId: scope.congregationId,
      territoryId: scope.territoryId,
      points: body,
    );
  }

  /// Corpo de um ponto para o servidor. Precisão negativa (iOS) ou inválida
  /// vai como `null`, que o servidor entende como "sem precisão".
  static Map<String, Object?> apiPoint(Map<String, Object?> point) {
    final accuracy = point['accuracy'];
    final valid = accuracy is num && !accuracy.isNaN && accuracy >= 0;
    return {
      'client_id': point['client_id'],
      'latitude': point['latitude'],
      'longitude': point['longitude'],
      'accuracy': valid ? accuracy : null,
      'recorded_at': point['recorded_at'],
      'test_mode': point['is_test'] == 1 || point['is_test'] == true,
    };
  }

  _Acknowledged _acknowledged(
    Map<String, dynamic> response,
    List<Map<String, Object?>> sent,
  ) {
    final hasLists =
        response.containsKey('accepted_client_ids') ||
        response.containsKey('discarded_client_ids');
    if (!hasLists) {
      // Resposta sem listas: 2xx quer dizer que o lote inteiro foi aceito.
      final all = [for (final point in sent) point['client_id']! as String];
      return _Acknowledged(all, all.length, 0);
    }
    final accepted = _strings(response['accepted_client_ids']);
    final discarded = _strings(response['discarded_client_ids']);
    return _Acknowledged(
      [...accepted, ...discarded],
      accepted.length,
      discarded.length,
    );
  }

  static List<String> _strings(Object? value) =>
      value is List ? [for (final item in value) '$item'] : const [];

  static String newClientId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}

enum _Outcome { progress, scopeStopped, abort }

class _Acknowledged {
  const _Acknowledged(this.all, this.accepted, this.discarded);

  final List<String> all;
  final int accepted;
  final int discarded;
}
