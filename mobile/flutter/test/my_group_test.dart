import 'package:cartas/data/mobile_api.dart';
import 'package:cartas/features/my_group/my_group_models.dart';
import 'package:cartas/features/my_group/my_group_screen.dart';
import 'package:cartas/features/street_work/work_models.dart';
import 'package:cartas/location/ui/map_placeholder.dart';
import 'package:cartas/ui/ui.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'support/feature_harness.dart';
import 'support/memory_route_store.dart';

const _line = [
  [-22.43, -43.13],
  [-22.43, -43.12],
];

Map<String, dynamic> _street(
  String name, {
  String state = 'none',
  String? date,
  bool locked = false,
  bool partial = false,
  List<Map<String, dynamic>> segments = const [],
}) => {
  'name': name,
  'key': name.toLowerCase(),
  'lines': [_line],
  'state': state,
  'date': date,
  'locked': locked,
  'partial': partial,
  'segments': segments,
};

Map<String, dynamic> _body({
  String selected = 's:12',
  bool withLocked = true,
  bool completedFirst = false,
}) => {
  'groups': [
    {'id': 4, 'name': 'Grupo Vila'},
    {'id': 5, 'name': 'Grupo Sul'},
  ],
  'group': {'id': 4, 'name': 'Grupo Vila'},
  'options': [
    {
      'value': 's:12',
      'date': '2026-12-20',
      'label': 'Domingo, 20/12',
      'detail': '09:00 · Praça',
      'by_outing': true,
    },
    {
      'value': 'd:2026-12-13',
      'date': '2026-12-13',
      'label': 'Domingo, 13/12',
      'detail': null,
      'by_outing': false,
    },
  ],
  'selected': selected,
  'summary': {
    'streets': 5,
    'here': 1,
    'done': 2,
    'cards': 2,
    'completed': 0,
    'percent': 40,
  },
  'cards': [
    {
      'id': 7,
      'code': '1.001',
      'name': 'Território Vila',
      'completed': completedFirst,
      'locked': false,
      'missing': 2,
      'note': null,
      'streets': [
        _street('Rua das Flores', state: 'here'),
        _street('Rua A', state: 'before', date: '07/12'),
        _street(
          'Rua do Sol',
          partial: true,
          segments: [
            {
              'lines': [_line],
              'meters': 120,
              'a': [-22.43, -43.128],
              'b': [-22.43, -43.126],
              'date': '10/12',
              'here': false,
            },
          ],
        ),
      ],
    },
    if (withLocked)
      {
        'id': 8,
        'code': '1.002',
        'name': 'Território Sul',
        'completed': false,
        'locked': true,
        'missing': 0,
        'note': null,
        'streets': [
          _street('Rua B', state: 'before', date: '01/12', locked: true),
          _street('Rua C', locked: true),
        ],
      },
  ],
};

String _resumo(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey('grupo-resumo')))
    .textSpan!
    .toPlainText();

void main() {
  appMapPlaceholder = true;
  group('modelo e seleção', () {
    test('lê grupos, dia, resumo e ruas com trecho', () {
      final data = MyGroupData.fromJson(_body());
      expect(data.groups, hasLength(2));
      expect(data.withOuting, isTrue);
      expect(data.option?.fullLabel, 'Domingo, 20/12 · 09:00 · Praça');
      expect(data.summary.percent, 40);
      final sun = data.cards.first.streets.last;
      expect(sun.partial, isTrue);
      expect(sun.segments.single.meters, 120);
      expect(sun.segments.single.here, isFalse);
      expect(data.cards.first.streets.first.visual, StreetVisual.here);
    });

    test(
      'marcar muda o resumo e o corpo do POST só leva o cartão alterado',
      () {
        final data = MyGroupData.fromJson(_body());
        final sel = MyGroupSelection(data.cards, withOuting: true);
        final card = data.cards.first;
        expect(sel.hasChanges, isFalse);
        expect(sel.progress.done, 3); // Flores (aqui), Rua A e Rua B (antes)
        sel.toggle(card, card.streets[2]);
        expect(sel.hasChanges, isTrue);
        expect(sel.progress.done, 4);
        final items = sel.payloadItems();
        expect(items, hasLength(1));
        expect(items.single['card_id'], 7);
        expect(items.single['streets'], ['Rua das Flores', 'Rua do Sol']);
        expect(items.single['segments'], isEmpty);
      },
    );

    test('rua travada e cartão travado não mudam', () {
      final data = MyGroupData.fromJson(_body());
      final sel = MyGroupSelection(data.cards, withOuting: true);
      final locked = data.cards.last;
      sel.toggle(locked, locked.streets.first);
      sel.toggle(locked, locked.streets.last);
      expect(sel.hasChanges, isFalse);
      expect(sel.isMarked(locked, locked.streets.last), isFalse);
    });

    test('trecho vira segments, desmarca a rua inteira e vale no máximo 6', () {
      final data = MyGroupData.fromJson(_body());
      final sel = MyGroupSelection(data.cards, withOuting: true);
      final card = data.cards.first;
      final street = card.streets.first; // marcada inteira
      sel.addSegment(
        card,
        street,
        const WorkSegment(
          a: LatLng(-22.43, -43.128),
          b: LatLng(-22.43, -43.126),
          meters: 180,
        ),
      );
      expect(sel.isMarked(card, street), isFalse);
      final item = sel.payloadItems().single;
      expect(item['streets'], isEmpty);
      final segs = item['segments']! as List;
      expect(segs.single, {
        'street': 'Rua das Flores',
        'a': [-22.43, -43.128],
        'b': [-22.43, -43.126],
      });
      // Marcar a rua inteira vence o trecho.
      sel.toggle(card, street);
      expect(sel.segmentsOf(card, street), isEmpty);
      for (var i = 0; i < 8; i++) {
        sel.addSegment(
          card,
          street,
          WorkSegment(
            a: LatLng(-22.43, -43.128 + i * .0001),
            b: const LatLng(-22.43, -43.12),
            meters: 100,
          ),
        );
      }
      expect(sel.segmentsOf(card, street), hasLength(6));
    });

    test('observação só vai junto de rua marcada', () {
      final data = MyGroupData.fromJson(_body());
      final sel = MyGroupSelection(data.cards, withOuting: true);
      final card = data.cards.first;
      sel.setNote(card, 'Bloco B ficou para depois');
      expect(sel.payloadItems().single['note'], 'Bloco B ficou para depois');
    });
  });

  group('tela', () {
    Future<(FakeServer, MemoryRouteStore)> open(
      WidgetTester tester, {
      FakeHandler? onPost,
    }) async {
      final store = MemoryRouteStore();
      late final FakeServer server;
      server = FakeServer((r) async {
        if (r.method == 'GET') return (200, _body());
        return onPost == null ? (200, _body()) : onPost(r);
      });
      await tester.binding.setSurfaceSize(const Size(390, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        featureApp(server, const MyGroupScreen(), store: store),
      );
      await tester.pumpAndSettle();
      return (server, store);
    }

    testWidgets('mostra resumo, cartões e ruas; Salvar começa desligado', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Grupo Vila'), findsOneWidget);
      expect(_resumo(tester), '3 de 5 ruas · 60% do território feito');
      expect(find.text('Cartão 1.001'), findsOneWidget);
      expect(find.text('Rua das Flores'), findsOneWidget);
      expect(find.text('Antes 07/12'), findsOneWidget);
      expect(find.text('Já registrada'), findsOneWidget);
      expect(find.text('Nada alterado'), findsOneWidget);
      final save = tester.widget<AppButton>(
        find.byKey(const ValueKey('grupo-salvar')),
      );
      expect(save.onPressed, isNull);
    });

    testWidgets(
      'tocar na rua marca, Salvar envia e a barra volta a "Nada alterado"',
      (tester) async {
        final (server, _) = await open(tester);
        await tester.tap(find.text('Rua do Sol'));
        await tester.pump();
        expect(_resumo(tester), '4 de 5 ruas · 80% do território feito');
        expect(find.textContaining('nesta saída'), findsWidgets);
        await tester.tap(find.byKey(const ValueKey('grupo-salvar')));
        await tester.pumpAndSettle();
        final post = server.seen.lastWhere((r) => r.method == 'POST');
        expect(post.path, '/mobile/my-group/work');
        final body = post.body! as Map;
        expect(body['group_id'], 4);
        expect(body['view'], 's:12');
        final item = (body['items'] as List).single as Map;
        expect(item['card_id'], 7);
        expect(item['streets'], ['Rua das Flores', 'Rua do Sol']);
        expect(find.text('Nada alterado'), findsOneWidget);
      },
    );

    testWidgets('rua travada não desmarca nem marca', (tester) async {
      await open(tester);
      await tester.tap(find.text('Rua C'));
      await tester.pump();
      expect(find.text('Nada alterado'), findsOneWidget);
      expect(find.byKey(const ValueKey('grupo-trecho-8-1')), findsNothing);
    });

    testWidgets('sem internet ao salvar guarda no aparelho e oferece enviar', (
      tester,
    ) async {
      final (server, store) = await open(
        tester,
        onPost: (r) => throw DioException.connectionError(
          requestOptions: RequestOptions(path: r.path),
          reason: 'sem rede',
        ),
      );
      await tester.tap(find.text('Rua do Sol'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('grupo-salvar')));
      await tester.pumpAndSettle();
      expect(store.cache.keys.single, startsWith('mg_draft:1:4:s:12'));
      expect(find.text('Registro guardado neste aparelho'), findsOneWidget);
      expect(find.text('Guardado no aparelho'), findsOneWidget);

      // A conexão volta: "Enviar agora" manda o mesmo corpo e limpa o rascunho.
      server.handler = (r) => (200, _body());
      await tester.tap(find.byKey(const ValueKey('grupo-enviar-guardado')));
      await tester.pumpAndSettle();
      expect(store.cache, isEmpty);
      expect(find.text('Registro guardado neste aparelho'), findsNothing);
      final posts = server.seen.where((r) => r.method == 'POST').toList();
      expect(posts, hasLength(2));
      expect(posts.last.body, posts.first.body);
    });

    testWidgets('Concluir cartão pede confirmação e chama /complete', (
      tester,
    ) async {
      final (server, _) = await open(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('grupo-concluir-7')),
      );
      await tester.tap(find.byKey(const ValueKey('grupo-concluir-7')));
      await tester.pumpAndSettle();
      expect(find.text('Concluir o cartão 1.001?'), findsOneWidget);
      await tester.tap(find.text('Concluir cartão').last);
      await tester.pumpAndSettle();
      final post = server.seen.lastWhere((r) => r.method == 'POST');
      expect(post.path, '/mobile/my-group/complete');
      expect((post.body! as Map)['card_id'], 7);
    });

    testWidgets(
      'sem permissão de grupo mostra uma frase, não um erro técnico',
      (tester) async {
        final server = FakeServer((r) => (403, {'message': 'Sem grupo.'}));
        await tester.pumpWidget(featureApp(server, const MyGroupScreen()));
        await tester.pumpAndSettle();
        expect(find.textContaining('responsável de um grupo'), findsOneWidget);
      },
    );

    testWidgets('sair com mudança pendente pergunta antes', (tester) async {
      await open(tester);
      await tester.tap(find.text('Rua do Sol'));
      await tester.pump();
      final popScope = tester.widget<PopScope>(
        find.byWidgetPredicate((w) => w is PopScope).first,
      );
      expect(popScope.canPop, isFalse);
    });
  });

  test('isOfflineError só vale sem resposta do servidor', () {
    expect(
      isOfflineError(
        DioException.connectionError(
          requestOptions: RequestOptions(path: '/x'),
          reason: 'x',
        ),
      ),
      isTrue,
    );
    expect(MobileApi.messageForError(Exception('x')), isNotEmpty);
  });
}
