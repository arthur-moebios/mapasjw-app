import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:cartas/features/street_work/work_models.dart';
import 'package:cartas/location/ui/map_placeholder.dart';
import 'package:cartas/screens/outing_work_screen.dart';
import 'package:cartas/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'support/feature_harness.dart';

import 'package:cartas/data/mobile_api.dart';
import 'package:cartas/models/mobile_models.dart';
import 'package:cartas/models/outing_work.dart';

Map<String, dynamic> _candidate(
  int id,
  List<String> streets, {
  Map<String, dynamic>? record,
  String coverage = 'em_andamento',
}) => {
  'card_id': id,
  'code': '4.00$id',
  'name': '',
  'coverage_state': coverage,
  'streets': [
    for (final name in streets)
      {
        'name': name,
        'meters': 300,
        'lines': [
          [
            [-22.4, -43.1],
            [-22.41, -43.11],
          ],
        ],
      },
  ],
  'record': record,
};

Map<String, dynamic> _payload() => {
  'outing': {
    'id': 7,
    'date': '2026-11-07',
    'location': {'id': 3, 'name': 'Salão', 'lat': -22.4, 'lng': -43.1},
  },
  'no_record_needed': false,
  'notice': null,
  'awaiting_migration': false,
  'candidates': [
    _candidate(1, ['Rua A', 'Rua B']),
    _candidate(
      2,
      ['Rua C'],
      record: {
        'id': 9,
        'date': '2026-11-01',
        'note': null,
        'streets': ['Rua C'],
        'completed': true,
      },
    ),
  ],
};

void main() {
  segmentTests();
  test('candidates JSON is parsed with streets, lines and record', () {
    final data = OutingWorkData.fromJson(_payload());

    expect(data.outingId, 7);
    expect(data.locationName, 'Salão');
    expect(data.locationPoint?.latitude, -22.4);
    expect(data.noRecordNeeded, isFalse);
    expect(data.candidates, hasLength(2));
    final first = data.candidates.first;
    expect(first.title, '4.001');
    expect(first.streets.map((s) => s.name), ['Rua A', 'Rua B']);
    expect(first.streets.first.lines.single, hasLength(2));
    expect(first.record, isNull);
    expect(data.candidates.last.record?.completed, isTrue);
  });

  test('where_worked vindo do servidor como lista não quebra a tela', () {
    final payload = _payload();
    final candidates = payload['candidates'] as List;
    (candidates.first as Map<String, dynamic>)['where_worked'] = [
      '16/11: Ruas: Rua E',
      '20/11: Ruas: Rua F',
    ];
    final data = OutingWorkData.fromJson(payload);
    expect(
      data.candidates.first.whereWorked,
      '16/11: Ruas: Rua E\n20/11: Ruas: Rua F',
    );
  });

  test('informational outing needs no record', () {
    final data = OutingWorkData.fromJson({
      'outing': {'id': 8, 'date': '2026-11-07', 'location': null},
      'no_record_needed': true,
      'candidates': const [],
    });

    expect(data.noRecordNeeded, isTrue);
    expect(data.locationPoint, isNull);
    expect(data.candidates, isEmpty);
  });

  test('all streets of a card complete it, partial only registers the day', () {
    final data = OutingWorkData.fromJson(_payload());
    final selection = OutingWorkSelection(data.candidates);
    final card = data.candidates.first;

    expect(selection.hasChanges, isFalse);
    selection.toggleStreet(card, card.streets.first);
    expect(selection.coverage(card), OutingWorkCoverage.partial);
    expect(selection.willComplete(card), isFalse);

    selection.toggleStreet(card, card.streets.last);
    expect(selection.coverage(card), OutingWorkCoverage.all);
    expect(selection.willComplete(card), isTrue);

    final payload = selection.payload(defaultDate: '2026-11-07');
    final items = payload['items'] as List;
    expect(items, hasLength(1));
    expect((items.first as Map)['card_id'], 1);
    expect((items.first as Map)['date'], '2026-11-07');
    expect((items.first as Map)['streets'], ['Rua A', 'Rua B']);
    // O registro já salvo do cartão 2 não mudou: não é reenviado nem removido.
    expect(payload.containsKey('remove'), isFalse);
  });

  test('editing a record that concluded the card reopens it', () {
    final data = OutingWorkData.fromJson(_payload());
    final selection = OutingWorkSelection(data.candidates);
    final card = data.candidates.last;

    // O registro já traz a rua marcada.
    expect(selection.coverage(card), OutingWorkCoverage.all);
    expect(selection.willComplete(card), isFalse);
    expect(selection.willReopen(card), isFalse);

    selection.setAll(card, false);
    expect(selection.willReopen(card), isTrue);
    final payload = selection.payload(defaultDate: '2026-11-07');
    expect(payload['remove'], [2]);
  });

  test('street keys ignore case and repeated spaces like the server', () {
    expect(streetKey('  Rua   Alfa '), streetKey('rua alfa'));
    expect(streetKey(''), 'sem nome');
  });

  test('save result lists concluded and reopened cards', () {
    final result = OutingWorkResult.fromJson({
      'created': 1,
      'updated': 0,
      'removed': 1,
      'completed_card_ids': [4],
      'reopened_card_ids': [5],
    });

    expect(result.completedCardIds, [4]);
    expect(result.reopenedCardIds, [5]);
  });

  test(
    'field models read the new backend fields and tolerate old payloads',
    () {
      final outing = FieldOuting.fromJson({
        'id': 1,
        'date': '2026-11-07',
        'informational': true,
        'situation': {'slug': 'pendente', 'label': 'Pendente'},
        'location': {
          'id': 2,
          'name': 'Zoom',
          'online': true,
          'active': true,
          'lat': null,
          'lng': null,
        },
      });
      expect(outing.informational, isTrue);
      expect(outing.location?.online, isTrue);
      expect(outing.location?.hasPoint, isFalse);

      final old = FieldOuting.fromJson({'id': 2, 'date': '2026-11-08'});
      expect(old.informational, isFalse);

      final location = FieldLocation.fromJson({
        'id': 3,
        'name': 'Salão',
        'lat': -22.4,
        'lng': -43.1,
      });
      expect(location.hasPoint, isTrue);
      expect(location.active, isTrue);
    },
  );

  test('congregation shows circuit and city when the server sends them', () {
    final congregation = Congregation.fromJson({
      'id': 1,
      'name': 'Central — Vila Nova',
      'slug': 'central',
      'circuit': 'RJ-14',
      'city': 'Campo Verde',
    });
    expect(congregation.subtitle, 'RJ-14 · Campo Verde');

    final old = Congregation.fromJson({'id': 2, 'name': 'X', 'slug': 'x'});
    expect(old.subtitle, isEmpty);
  });

  test('API calls the work endpoints with the congregation scope', () async {
    final requests = <RequestOptions>[];
    final api = MobileApi(
      dio: Dio(BaseOptions(baseUrl: 'https://unit.example'))
        ..httpClientAdapter = _JsonAdapter((request) {
          requests.add(request);
          return request.method == 'GET'
              ? _payload()
              : {
                  'created': 1,
                  'updated': 0,
                  'removed': 0,
                  'completed_card_ids': [1],
                  'reopened_card_ids': <int>[],
                };
        }),
    );

    final data = await api.outingWorkCandidates(
      token: 'tk',
      congregationId: 17,
      outingId: 7,
    );
    final result = await api.saveOutingWork(
      token: 'tk',
      congregationId: 17,
      outingId: 7,
      data: {
        'items': [
          {
            'card_id': 1,
            'streets': ['Rua A', 'Rua B'],
          },
        ],
      },
    );

    expect(data.candidates, hasLength(2));
    expect(result.completedCardIds, [1]);
    expect(requests.first.path, '/mobile/field-outings/7/work-candidates');
    expect(requests.last.path, '/mobile/field-outings/7/work-streets');
    expect(requests.last.method, 'POST');
    expect(requests.last.headers['X-Congregation-ID'], '17');
    expect(requests.last.headers['Authorization'], 'Bearer tk');
  });
}

Map<String, dynamic> _withSegments() {
  final payload = _payload();
  final first = (payload['candidates'] as List).first as Map<String, dynamic>;
  (first['streets'] as List).first
    ..['partial'] = true
    ..['segments'] = [
      {
        'lines': [
          [
            [-22.4, -43.1],
            [-22.405, -43.105],
          ],
        ],
        'meters': 150,
        'a': [-22.4, -43.1],
        'b': [-22.405, -43.105],
        'date': '01/11',
        'here': false,
      },
    ];
  return payload;
}

void segmentTests() {
  group('trechos e observação', () {
    test('lê segments da rua e do registro, por rua', () {
      final payload = _withSegments();
      final second =
          (payload['candidates'] as List).last as Map<String, dynamic>;
      (second['record'] as Map<String, dynamic>)['segments'] = [
        {
          'street': 'Rua C',
          'lines': <Object>[],
          'meters': 90,
          'a': [-22.4, -43.1],
          'b': [-22.41, -43.11],
          'date': '01/11',
          'here': true,
        },
      ];
      final data = OutingWorkData.fromJson(payload);
      final street = data.candidates.first.streets.first;
      expect(street.partial, isTrue);
      expect(street.segments.single.meters, 150);
      expect(street.segments.single.here, isFalse);
      expect(
        data.candidates.last.record!.segments[streetKey('Rua C')],
        hasLength(1),
      );
    });

    test('trecho entra em segments e a rua deixa de ser inteira', () {
      final data = OutingWorkData.fromJson(_payload());
      final selection = OutingWorkSelection(data.candidates);
      final card = data.candidates.first;
      selection.toggleStreet(card, card.streets.first);
      selection.addSegment(
        card,
        card.streets.first,
        const WorkSegment(
          a: LatLng(-22.4, -43.1),
          b: LatLng(-22.401, -43.101),
          meters: 140,
        ),
      );
      expect(selection.isSelected(card, card.streets.first), isFalse);
      expect(selection.coverage(card), OutingWorkCoverage.partial);
      expect(selection.willComplete(card), isFalse);
      selection.setNote(card, 'Bloco B ficou para depois');
      final item =
          (selection.payload(defaultDate: '2026-11-07')['items'] as List).single
              as Map;
      expect(item['streets'], isEmpty);
      expect(item['note'], 'Bloco B ficou para depois');
      expect(item['segments'], [
        {
          'street': 'Rua A',
          'a': [-22.4, -43.1],
          'b': [-22.401, -43.101],
        },
      ]);
    });

    test('remover o único trecho de um registro limpa os segments', () {
      final payload = _payload();
      final first =
          (payload['candidates'] as List).first as Map<String, dynamic>;
      first['record'] = {
        'id': 3,
        'date': '2026-11-07',
        'note': null,
        'streets': ['Rua B'],
        'completed': false,
        'segments': [
          {
            'street': 'Rua A',
            'lines': <Object>[],
            'meters': 90,
            'a': [-22.4, -43.1],
            'b': [-22.401, -43.101],
            'here': true,
          },
        ],
      };
      final data = OutingWorkData.fromJson(payload);
      final selection = OutingWorkSelection(data.candidates);
      final card = data.candidates.first;
      expect(selection.hasChanges, isFalse);
      selection.removeSegment(card, card.streets.first, 0);
      expect(selection.hasChanges, isTrue);
      final item =
          (selection.payload(defaultDate: '2026-11-07')['items'] as List).single
              as Map;
      expect(item['segments'], isEmpty);
      expect(item['streets'], ['Rua B']);
    });

    testWidgets(
      'tela: marcar rua, ver "Vai concluir", salvar com confirmação',
      (tester) async {
        appMapPlaceholder = true;
        Map<String, Object?>? sent;
        await tester.binding.setSurfaceSize(const Size(390, 1800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          featureApp(
            FakeServer((r) => (200, <String, Object?>{})),
            OutingWorkScreen(
              outingId: 7,
              month: '2026-11',
              canSave: true,
              loader: (ref) async => OutingWorkData.fromJson(_withSegments()),
              saver: (ref, payload) async {
                sent = payload;
                return const OutingWorkResult(completedCardIds: [1]);
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Onde foi trabalhado?'), findsOneWidget);
        expect(find.text('Trecho ~150 m · 01/11'), findsOneWidget);
        final saveBefore = tester.widget<AppButton>(
          find.byKey(const ValueKey('trabalho-salvar')),
        );
        expect(saveBefore.onPressed, isNull);

        await tester.tap(find.byKey(const ValueKey('trabalho-todas-1')));
        await tester.pump();
        expect(find.text('Vai concluir'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('trabalho-salvar')));
        await tester.pumpAndSettle();
        expect(find.textContaining('serão CONCLUÍDOS'), findsOneWidget);
        await tester.tap(find.text('Salvar').last);
        await tester.pumpAndSettle();
        final items = sent!['items']! as List;
        expect((items.single as Map)['streets'], ['Rua A', 'Rua B']);
      },
    );

    test('cartão concluído traz aviso, fechamento e data mínima', () {
      final antigo = OutingWorkData.fromJson(_payload());
      expect(antigo.cardStatus, isNull);
      expect(antigo.completedAt, isNull);
      expect(antigo.minDate, isNull);

      final data = OutingWorkData.fromJson({
        ..._payload(),
        'notice': 'Concluído em 09/11/2026. Registrar agora começa uma nova '
            'volta.',
        'card_status': 'concluido',
        'completed_at': '2026-11-09',
        'min_date': '2026-11-10',
      });
      expect(data.cardStatus, 'concluido');
      expect(data.completedAt, '2026-11-09');
      expect(data.minDate, '2026-11-10');
    });

    testWidgets('cartão concluído: aviso de nova volta e data a partir do '
        'dia seguinte ao fechamento', (tester) async {
      appMapPlaceholder = true;
      await tester.binding.setSurfaceSize(const Size(390, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        featureApp(
          FakeServer((r) => (200, <String, Object?>{})),
          OutingWorkScreen(
            outingId: 0,
            month: '',
            canSave: true,
            title: 'Registrar trabalho',
            loader: (ref) async => OutingWorkData.fromJson({
              ..._payload(),
              'outing': {'id': 0, 'date': '2026-11-07'},
              'notice':
                  'Concluído em 09/11/2026. Registrar agora começa uma nova '
                  'volta.',
              'card_status': 'concluido',
              'completed_at': '2026-11-09',
              'min_date': '2026-11-10',
            }),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Concluído em 09/11/2026. Registrar agora começa uma nova volta.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('10/11/2026'), findsOneWidget);
      expect(find.textContaining('07/11/2026'), findsNothing);
    });

    testWidgets('saída informativa dispensa o registro', (tester) async {
      await tester.pumpWidget(
        featureApp(
          FakeServer((r) => (200, <String, Object?>{})),
          OutingWorkScreen(
            outingId: 8,
            month: '2026-11',
            canSave: true,
            loader: (ref) async => OutingWorkData.fromJson({
              'outing': {'id': 8, 'date': '2026-11-07'},
              'no_record_needed': true,
              'candidates': <Object>[],
            }),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('informativa ou online'), findsOneWidget);
      expect(find.byKey(const ValueKey('trabalho-salvar')), findsNothing);
    });
  });
}

class _JsonAdapter implements HttpClientAdapter {
  _JsonAdapter(this.respond);

  final Map<String, dynamic> Function(RequestOptions request) respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(
    utf8.encode(jsonEncode(respond(options))),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}
