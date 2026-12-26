import 'package:cartas/data/mobile_api.dart';
import 'package:dio/dio.dart';

typedef UploadHandler = Future<Map<String, dynamic>> Function(
  String kind,
  int? id,
  List<Map<String, Object?>> points,
);

DioException httpError(int status, [String message = 'Erro do servidor.']) {
  final options = RequestOptions(path: '/mobile/route-points');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response<Map<String, dynamic>>(
      requestOptions: options,
      statusCode: status,
      data: {'message': message},
    ),
  );
}

DioException noNetwork() => DioException.connectionError(
  requestOptions: RequestOptions(path: '/mobile/route-points'),
  reason: 'sem rede',
);

/// API de trajeto falsa: registra cada lote e deixa o teste decidir a resposta.
class FakeRouteApi extends MobileApi {
  final List<({String kind, int? id, List<Map<String, Object?>> points})>
  requests = [];
  UploadHandler? handler;

  Future<Map<String, dynamic>> _send(
    String kind,
    int? id,
    List<Map<String, Object?>> points,
  ) async {
    requests.add((kind: kind, id: id, points: points));
    final custom = handler;
    if (custom != null) return custom(kind, id, points);
    return {
      'accepted_client_ids': [for (final point in points) point['client_id']],
      'discarded_client_ids': <String>[],
    };
  }

  @override
  Future<Map<String, dynamic>> uploadRoutePoints({
    required String token,
    required int congregationId,
    required int territoryId,
    required List<Map<String, Object?>> points,
  }) => _send('territory', territoryId, points);

  @override
  Future<Map<String, dynamic>> uploadStreetCardRoutePoints({
    required String token,
    required int congregationId,
    required int streetCardId,
    required List<Map<String, Object?>> points,
  }) => _send('card', streetCardId, points);

  @override
  Future<Map<String, dynamic>> uploadAutomaticRoutePoints({
    required String token,
    required int congregationId,
    required List<Map<String, Object?>> points,
  }) => _send('auto', null, points);
}
