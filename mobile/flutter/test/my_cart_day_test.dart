import 'package:cartas/data/mobile_api.dart';
import 'package:cartas/models/my_cart_day.dart';
import 'package:cartas/screens/map_screen.dart';
import 'package:cartas/screens/my_cart_day_screen.dart';
import 'package:cartas/screens/my_cart_deliveries_screen.dart';
import 'package:cartas/screens/my_cart_identify_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Só nomes e telefones fictícios: o espelho deste app é público.

DioException _error(int status, Object? body, [String path = '/mobile/my-cart']) {
  final request = RequestOptions(path: path);
  return DioException(
    requestOptions: request,
    response: Response<Object?>(
      requestOptions: request,
      statusCode: status,
      data: body,
    ),
  );
}

Map<String, dynamic> _dayJson({
  String date = '2026-12-02',
  bool isToday = true,
  String? previous = '2026-12-01',
  String? next = '2026-12-03',
  bool empty = false,
}) => {
  'via': 'token',
  'person': {'first_name': 'Maria'},
  'congregation': {'id': 1, 'name': 'Congregação Teste', 'slug': 'teste'},
  'today': '2026-12-02',
  'date': date,
  'is_today': isToday,
  'previous_date': previous,
  'next_date': next,
  'holiday': isToday ? 'Dia de Teste' : null,
  'upcoming': [
    {
      'date': '2026-12-04',
      'start': '09:00',
      'end': '11:00',
      'spot': {'id': 1, 'name': 'Praça Central'},
    },
  ],
  'shifts': empty
      ? []
      : [
          {
            'spot': {
              'id': 1,
              'name': 'Praça Central',
              'address': 'Rua das Flores, 100',
            },
            'start': '09:00',
            'end': '11:00',
            'finished': false,
            'mine': true,
            'can_register': true,
            'deliveries_count': 2,
            'people': [
              {'first_name': 'Maria', 'me': true},
              {'first_name': 'Joana', 'me': false},
            ],
          },
          {
            'spot': {'id': 2, 'name': 'Rodoviária', 'address': null},
            'start': '14:00',
            'end': '16:00',
            'finished': true,
            'mine': false,
            'can_register': false,
            'deliveries_count': 0,
            'people': [
              {'first_name': 'Bia Exemplo', 'me': false},
            ],
          },
        ],
};

Map<String, dynamic> _pointJson() => {
  'date': '2026-12-02',
  'spot': {'id': 1, 'name': 'Praça Central', 'address': null},
  'shifts': [
    {'start': '09:00', 'end': '11:00', 'in_progress': true},
  ],
  'catalog': [
    {
      'key': 'k1',
      'title': 'Publicação Exemplo A',
      'code': 'pa',
      'type': 'brochure',
      'cover': null,
    },
    {
      'key': 'k2',
      'title': 'Publicação Exemplo B',
      'code': 'pb',
      'type': 'magazine',
      'cover': null,
    },
  ],
  'deliveries': [
    {
      'id': 7,
      'spot_id': 1,
      'date': '2026-12-02',
      'publication': 'k1',
      'title': 'Publicação Exemplo A',
      'quantity': 3,
      'note': 'Observação de teste',
      'registered_by': 'Maria',
      'can_edit': true,
      'created_at': '2026-12-02T09:30:00-03:00',
    },
    {
      'id': 8,
      'spot_id': 1,
      'date': '2026-12-02',
      'publication': 'k1',
      'title': 'Publicação Exemplo A',
      'quantity': 1,
      'note': null,
      'registered_by': 'Joana',
      'can_edit': false,
      'created_at': '2026-12-02T09:40:00-03:00',
    },
  ],
};

class _Fake extends MobileAppController {
  _Fake(
    this.initial, {
    this.days = const {},
    this.dayError,
    this.point,
    this.pointError,
    this.accessResults = const [],
    this.accessError,
  });

  final MobileAppState initial;
  final Map<String, Map<String, dynamic>> days;
  final Object? dayError;
  final Map<String, dynamic>? point;
  final Object? pointError;
  final List<MyCartAccessResult> accessResults;
  final Object? accessError;

  final requestedDates = <String?>[];
  final added = <List<Object?>>[];
  final deleted = <int>[];
  final accessCalls = <List<Object?>>[];
  final linkCalls = <List<Object?>>[];
  var signedOut = false;

  @override
  Future<MobileAppState> build() async => initial;

  @override
  Future<MyCartDay> loadMyCartDay({String? date}) async {
    requestedDates.add(date);
    if (dayError != null) throw dayError!;
    return MyCartDay.fromJson(days[date ?? 'now']!);
  }

  @override
  Future<MyCartPoint> loadMyCartPoint(int pointId) async {
    if (pointError != null) throw pointError!;
    return MyCartPoint.fromJson(point!);
  }

  @override
  Future<MyCartDelivery> addMyCartDelivery({
    required int pointId,
    required String publication,
    required int quantity,
    String? note,
  }) async {
    added.add([pointId, publication, quantity, note]);
    return const MyCartDelivery(id: 99);
  }

  @override
  Future<void> deleteMyCartDelivery(int deliveryId) async {
    deleted.add(deliveryId);
  }

  @override
  Future<MyCartAccessResult> accessMyCart({
    required String phone,
    required String name,
    int? congregationId,
  }) async {
    accessCalls.add([phone, name, congregationId]);
    if (accessError != null) throw accessError!;
    return accessResults[accessCalls.length - 1];
  }

  @override
  Future<MyCartLinkResult> linkMyCart({
    required String phone,
    required String name,
  }) async {
    linkCalls.add([phone, name]);
    if (accessError != null) throw accessError!;
    return const MyCartLinkResult(linked: true);
  }

  @override
  Future<void> signOutMyCart() async {
    signedOut = true;
  }
}

Widget _app(_Fake controller, Widget screen) => ProviderScope(
  key: UniqueKey(),
  overrides: [mobileAppControllerProvider.overrideWith(() => controller)],
  child: MaterialApp(
    home: Consumer(
      builder: (context, ref, child) => ref
          .watch(mobileAppControllerProvider)
          .when(
            data: (_) => screen,
            error: (error, stackTrace) => Text('$error'),
            loading: () => const SizedBox.shrink(),
          ),
    ),
  ),
);

void _bigScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(430, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('modelos', () {
    test('analisa o dia com turnos, companhia e próximos', () {
      final day = MyCartDay.fromJson(_dayJson());
      expect(day.viaAccount, isFalse);
      expect(day.firstName, 'Maria');
      expect(day.congregation?.name, 'Congregação Teste');
      expect(day.isToday, isTrue);
      expect(day.previousDate, '2026-12-01');
      expect(day.nextDate, '2026-12-03');
      expect(day.holiday, 'Dia de Teste');
      expect(day.upcoming.single.spot?.name, 'Praça Central');
      expect(day.shifts, hasLength(2));
      final mine = day.shifts.first;
      expect(mine.mine, isTrue);
      expect(mine.canRegister, isTrue);
      expect(mine.deliveriesCount, 2);
      expect(mine.includesMe, isTrue);
      expect(mine.companions, ['Joana']);
      expect(day.shifts.last.finished, isTrue);
      expect(day.dateLabel, 'quarta-feira, 2 de dezembro de 2026');
    });

    test('tolera JSON vazio e via account', () {
      final empty = MyCartDay.fromJson(const {});
      expect(empty.shifts, isEmpty);
      expect(empty.upcoming, isEmpty);
      expect(empty.previousDate, isNull);
      expect(MyCartDay.fromJson(const {'via': 'account'}).viaAccount, isTrue);
      expect(MyCartPoint.fromJson(const {}).catalog, isEmpty);
    });

    test('analisa ponto, catálogo e entregas', () {
      final point = MyCartPoint.fromJson(_pointJson());
      expect(point.spot?.id, 1);
      expect(point.shifts.single.inProgress, isTrue);
      expect(point.catalog.map((c) => c.key), ['k1', 'k2']);
      expect(point.catalog.first.cover, isNull);
      expect(point.deliveries.first.canEdit, isTrue);
      expect(point.deliveries.last.canEdit, isFalse);
      expect(point.deliveries.first.note, 'Observação de teste');
      expect(point.deliveries.last.note, isNull);
      expect(point.totalQuantity, 4);
    });

    test('analisa o acesso com token e com escolha de congregação', () {
      final ok = MyCartAccessResult.fromJson({
        'status': 'ok',
        'token': 'mcd_abc123',
        'expires_at': '2027-03-01T00:00:00-03:00',
        'person': {'first_name': 'Maria'},
        'congregation': {'id': 1, 'name': 'Congregação Teste', 'slug': 'teste'},
      });
      expect(ok.isOk, isTrue);
      expect(ok.needsCongregation, isFalse);
      expect(ok.firstName, 'Maria');
      expect(ok.congregation?.slug, 'teste');

      final choose = MyCartAccessResult.fromJson({
        'status': 'choose_congregation',
        'congregations': [
          {'id': 1, 'name': 'Congregação Alfa', 'slug': 'alfa'},
          {'id': 2, 'name': 'Congregação Beta', 'slug': 'beta'},
        ],
      });
      expect(choose.isOk, isFalse);
      expect(choose.needsCongregation, isTrue);
      expect(choose.congregations.map((c) => c.id), [1, 2]);

      // Token sem o prefixo mcd_ não vale como acesso.
      expect(
        MyCartAccessResult.fromJson({'status': 'ok', 'token': 'xyz'}).isOk,
        isFalse,
      );
    });

    test('analisa a ligação da conta', () {
      final link = MyCartLinkResult.fromJson({
        'linked': true,
        'person': {'first_name': 'Maria'},
        'congregation': {'id': 1, 'name': 'Congregação Teste', 'slug': 'teste'},
      });
      expect(link.linked, isTrue);
      expect(link.firstName, 'Maria');
      expect(MyCartLinkResult.fromJson(const {'linked': false}).linked, isFalse);
    });

    test('resumo do bootstrap: próximo turno e turno hoje', () {
      final summary = MyCartDaySummary.fromJson({
        'first_name': 'Maria',
        'has_shift_today': false,
        'next_shift': {
          'date': '2026-12-03',
          'start': '09:00',
          'end': '11:00',
          'spot': 'Praça Central',
        },
      });
      expect(summary.subtitle, 'Próximo turno: qui, 3 dez · 09:00 · Praça Central');
      // O ponto também pode chegar como objeto.
      final asObject = MyCartDaySummary.fromJson({
        'next_shift': {
          'date': '2026-12-03',
          'start': '09:00',
          'spot': {'id': 1, 'name': 'Praça Central'},
        },
      });
      expect(asObject.nextShift?.spot, 'Praça Central');
      expect(
        MyCartDaySummary.fromJson({'has_shift_today': true}).subtitle,
        'Você tem turno hoje',
      );
      expect(const MyCartDaySummary().subtitle, 'Sem turnos marcados');
    });

    test('o ícone depende só de has_my_cart_day', () {
      expect(showMyCartDayEntry(hasMyCartDay: true), isTrue);
      expect(showMyCartDayEntry(hasMyCartDay: false), isFalse);
      expect(const MobileAppState().hasMyCartDay, isFalse);
      expect(
        const MobileAppState().copyWith(hasMyCartDay: true).hasMyCartDay,
        isTrue,
      );
      expect(
        const MobileAppState(isCartDayOnly: true).copyWith().isCartDayOnly,
        isTrue,
      );
    });

    test('classifica as falhas por status e code', () {
      MyCartFailureKind kind(int status, String? code) =>
          MobileApi.myCartFailure(
            _error(status, code == null ? {'message': 'x'} : {'message': 'x', 'code': code}),
          );
      expect(kind(401, 'unauthenticated'), MyCartFailureKind.unauthenticated);
      expect(kind(401, 'token_invalid'), MyCartFailureKind.tokenInvalid);
      expect(kind(403, 'not_linked'), MyCartFailureKind.notLinked);
      expect(kind(403, 'access_lost'), MyCartFailureKind.accessLost);
      expect(kind(403, 'account_pending'), MyCartFailureKind.accountPending);
      expect(kind(403, 'not_scheduled'), MyCartFailureKind.outOfShift);
      expect(kind(422, 'not_today'), MyCartFailureKind.outOfShift);
      expect(kind(422, 'not_found'), MyCartFailureKind.notFound);
      expect(kind(429, 'too_many_attempts'), MyCartFailureKind.tooManyAttempts);
      expect(kind(401, null), MyCartFailureKind.unauthenticated);
      expect(kind(500, null), MyCartFailureKind.other);
      expect(MobileApi.myCartFailure(StateError('x')), MyCartFailureKind.other);
    });

    test('erros de validação por campo e mensagem do servidor', () {
      final validation = _error(422, {
        'message': 'Dados inválidos.',
        'errors': {
          'phone': ['Informe um telefone válido.'],
          'name': ['Informe o nome.'],
        },
      });
      expect(MobileApi.fieldErrors(validation), {
        'phone': 'Informe um telefone válido.',
        'name': 'Informe o nome.',
      });
      expect(MobileApi.fieldErrors(StateError('x')), isEmpty);
      final notFound = _error(422, {
        'message': 'Não encontramos esse telefone na escala.',
        'code': 'not_found',
      });
      expect(
        MobileApi.messageForError(notFound),
        'Não encontramos esse telefone na escala.',
      );
      expect(MobileApi.fieldErrors(notFound), isEmpty);
    });

    test('capa relativa vira URL absoluta do servidor', () {
      expect(
        resolveCoverUrl('/capas/a.jpg', 'https://exemplo.test/api'),
        'https://exemplo.test/capas/a.jpg',
      );
      expect(
        resolveCoverUrl('https://cdn.exemplo.test/a.jpg', 'https://exemplo.test/api'),
        'https://cdn.exemplo.test/a.jpg',
      );
      expect(resolveCoverUrl(null, 'https://exemplo.test/api'), isNull);
      expect(deliveriesLabel(0), 'Sem entregas');
      expect(deliveriesLabel(1), '1 entrega');
      expect(deliveriesLabel(3), '3 entregas');
    });
  });

  group('tela Meu dia', () {
    testWidgets('mostra turnos, companhia e navega entre os dias', (tester) async {
      _bigScreen(tester);
      final fake = _Fake(
        const MobileAppState(),
        days: {
          'now': _dayJson(),
          '2026-12-03': _dayJson(
            date: '2026-12-03',
            isToday: false,
            previous: '2026-12-02',
            next: null,
            empty: true,
          ),
        },
      );
      await tester.pumpWidget(_app(fake, const MyCartDayScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Olá, Maria'), findsOneWidget);
      expect(find.text('Congregação Teste'), findsOneWidget);
      expect(find.text('hoje'), findsOneWidget);
      expect(find.text('Dia de Teste'), findsOneWidget);
      expect(find.text('Seus próximos turnos'), findsOneWidget);
      expect(find.text('Turnos de hoje'), findsOneWidget);
      // Ponto do próximo turno + ponto do turno do dia.
      expect(find.text('Praça Central'), findsNWidgets(2));
      expect(find.text('Rua das Flores, 100'), findsOneWidget);
      expect(find.text('você'), findsOneWidget);
      expect(find.text('Joana'), findsOneWidget);
      expect(find.text('Bia Exemplo'), findsOneWidget);
      expect(find.text('Seu turno'), findsOneWidget);
      expect(find.text('Finalizado'), findsOneWidget);
      expect(find.text('2 entregas'), findsOneWidget);
      // Só o turno com can_register tem o botão.
      expect(find.text('Registrar entregas'), findsOneWidget);
      // Sem "Sair" fora do modo restrito.
      expect(find.text('Sair'), findsNothing);

      await tester.tap(find.byTooltip('Próximo dia'));
      await tester.pumpAndSettle();
      expect(fake.requestedDates, [null, '2026-12-03']);
      expect(find.text('Sem turnos neste dia.'), findsOneWidget);
      expect(find.text('Voltar para hoje'), findsOneWidget);
      // Sem next_date o botão de avançar fica desligado.
      final next = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.chevron_right_rounded).first,
      );
      expect(next.onPressed, isNull);
    });

    testWidgets('conta ligada que saiu da escala oferece confirmar telefone', (
      tester,
    ) async {
      _bigScreen(tester);
      final fake = _Fake(
        const MobileAppState(isAuthenticated: true, hasMyCartDay: true),
        dayError: _error(403, {
          'message': 'Peça ao responsável para incluir você na escala.',
          'code': 'access_lost',
        }),
      );
      await tester.pumpWidget(_app(fake, const MyCartDayScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Você saiu da escala'), findsOneWidget);
      expect(
        find.text('Peça ao responsável para incluir você na escala.'),
        findsOneWidget,
      );
      expect(find.text('Confirmar telefone'), findsOneWidget);
      // A conta não é deslogada: nada de "Sair" nem de tela de entrada.
      expect(fake.signedOut, isFalse);
    });

    testWidgets('erro genérico mostra tentar novamente', (tester) async {
      _bigScreen(tester);
      final fake = _Fake(
        const MobileAppState(),
        dayError: _error(500, {'message': 'Falha no servidor.'}),
      );
      await tester.pumpWidget(_app(fake, const MyCartDayScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Não foi possível carregar'), findsOneWidget);
      expect(find.text('Falha no servidor.'), findsOneWidget);
      expect(find.text('Tentar novamente'), findsOneWidget);
    });

    testWidgets('modo restrito tem Sair com confirmação', (tester) async {
      _bigScreen(tester);
      final fake = _Fake(
        const MobileAppState(isCartDayOnly: true),
        days: {'now': _dayJson()},
      );
      await tester.pumpWidget(
        _app(fake, const MyCartDayScreen(restricted: true)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sair'), findsOneWidget);
      await tester.tap(find.text('Sair'));
      await tester.pumpAndSettle();
      expect(find.text('Sair do carrinho?'), findsOneWidget);
      expect(fake.signedOut, isFalse);

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sair'),
        ),
      );
      await tester.pumpAndSettle();
      expect(fake.signedOut, isTrue);
    });
  });

  group('entregas do ponto', () {
    testWidgets('lista entregas, edita só as próprias e registra nova', (
      tester,
    ) async {
      _bigScreen(tester);
      final fake = _Fake(const MobileAppState(), point: _pointJson());
      await tester.pumpWidget(
        _app(fake, const MyCartDeliveriesScreen(pointId: 1, spotName: 'Praça Central')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nova entrega'), findsOneWidget);
      expect(find.text('Entregas de hoje'), findsOneWidget);
      expect(find.text('4 no total'), findsOneWidget);
      expect(find.text('Observação de teste'), findsOneWidget);
      expect(find.text('por Joana'), findsOneWidget);
      // Só a entrega com can_edit tem menu de ações.
      expect(find.byType(PopupMenuButton<String>), findsOneWidget);

      final register = find.ancestor(
        of: find.text('Registrar'),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      );
      expect(tester.widget<FilledButton>(register).onPressed, isNull);

      await tester.tap(find.byKey(const ValueKey('pick-publication')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Publicação Exemplo B'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Aumentar'));
      await tester.pump();
      await tester.tap(find.byTooltip('Aumentar'));
      await tester.pump();
      expect(find.text('3'), findsWidgets);
      await tester.enterText(
        find.byKey(const ValueKey('delivery-note')),
        'Anotação fictícia',
      );
      expect(tester.widget<FilledButton>(register).onPressed, isNotNull);
      await tester.tap(register);
      await tester.pumpAndSettle();

      expect(fake.added, [
        [1, 'k2', 3, 'Anotação fictícia'],
      ]);
    });

    testWidgets('remove uma entrega depois de confirmar', (tester) async {
      _bigScreen(tester);
      final fake = _Fake(const MobileAppState(), point: _pointJson());
      await tester.pumpWidget(
        _app(fake, const MyCartDeliveriesScreen(pointId: 1, spotName: 'Praça Central')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remover'));
      await tester.pumpAndSettle();
      expect(find.text('Remover entrega?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Remover'),
        ),
      );
      await tester.pumpAndSettle();
      expect(fake.deleted, [7]);
    });

    testWidgets('fora do turno mostra a mensagem do servidor', (tester) async {
      _bigScreen(tester);
      final fake = _Fake(
        const MobileAppState(),
        pointError: _error(422, {
          'message': 'Só é possível registrar no dia do turno.',
          'code': 'not_today',
        }),
      );
      await tester.pumpWidget(
        _app(fake, const MyCartDeliveriesScreen(pointId: 1, spotName: 'Praça Central')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Fora do turno'), findsOneWidget);
      expect(
        find.text('Só é possível registrar no dia do turno.'),
        findsOneWidget,
      );
      expect(find.text('Tentar novamente'), findsNothing);
    });
  });

  group('identificação por telefone', () {
    Widget host(_Fake fake, MyCartIdentifyMode mode, ValueNotifier<bool?> result) =>
        _app(
          fake,
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () async =>
                          result.value = await openMyCartIdentify(context, mode),
                      child: const Text('abrir'),
                    ),
                    ValueListenableBuilder<bool?>(
                      valueListenable: result,
                      builder: (context, value, child) => Text('resultado: $value'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    Future<void> fill(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(const ValueKey('my-cart-phone')),
        '(21) 90000-0000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('my-cart-name')),
        'Maria Exemplo',
      );
    }

    testWidgets('valida os campos antes de chamar o servidor', (tester) async {
      _bigScreen(tester);
      final fake = _Fake(const MobileAppState());
      await tester.pumpWidget(
        host(fake, MyCartIdentifyMode.access, ValueNotifier<bool?>(null)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(find.text('Informe o telefone com DDD.'), findsOneWidget);
      expect(find.text('Informe seu nome.'), findsOneWidget);
      expect(fake.accessCalls, isEmpty);
    });

    testWidgets('pede a congregação e repete o acesso com a escolhida', (
      tester,
    ) async {
      _bigScreen(tester);
      final result = ValueNotifier<bool?>(null);
      final fake = _Fake(
        const MobileAppState(),
        accessResults: [
          MyCartAccessResult.fromJson({
            'status': 'choose_congregation',
            'congregations': [
              {'id': 1, 'name': 'Congregação Alfa', 'slug': 'alfa'},
              {'id': 2, 'name': 'Congregação Beta', 'slug': 'beta'},
            ],
          }),
          MyCartAccessResult.fromJson({
            'status': 'ok',
            'token': 'mcd_abc123',
            'expires_at': '2027-03-01T00:00:00-03:00',
            'person': {'first_name': 'Maria'},
            'congregation': {'id': 2, 'name': 'Congregação Beta', 'slug': 'beta'},
          }),
        ],
      );
      await tester.pumpWidget(host(fake, MyCartIdentifyMode.access, result));
      await tester.pumpAndSettle();
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await fill(tester);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(find.text('Escolha a congregação'), findsOneWidget);
      expect(find.text('Congregação Alfa'), findsOneWidget);
      await tester.tap(find.text('Congregação Beta'));
      await tester.pumpAndSettle();

      expect(fake.accessCalls, [
        ['(21) 90000-0000', 'Maria Exemplo', null],
        ['(21) 90000-0000', 'Maria Exemplo', 2],
      ]);
      expect(result.value, isTrue);
    });

    testWidgets('telefone fora da escala mostra a mensagem do servidor', (
      tester,
    ) async {
      _bigScreen(tester);
      final result = ValueNotifier<bool?>(null);
      final fake = _Fake(
        const MobileAppState(),
        accessError: _error(422, {
          'message': 'Não encontramos esse telefone na escala.',
          'code': 'not_found',
        }),
      );
      await tester.pumpWidget(host(fake, MyCartIdentifyMode.access, result));
      await tester.pumpAndSettle();
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await fill(tester);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(
        find.text('Não encontramos esse telefone na escala.'),
        findsOneWidget,
      );
      expect(result.value, isNull);
    });

    testWidgets('erro de validação aparece no campo', (tester) async {
      _bigScreen(tester);
      final fake = _Fake(
        const MobileAppState(),
        accessError: _error(422, {
          'message': 'Dados inválidos.',
          'errors': {
            'phone': ['Informe um telefone válido.'],
          },
        }),
      );
      await tester.pumpWidget(
        host(fake, MyCartIdentifyMode.access, ValueNotifier<bool?>(null)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await fill(tester);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(find.text('Informe um telefone válido.'), findsOneWidget);
    });

    testWidgets('conta logada liga o telefone e devolve sucesso', (tester) async {
      _bigScreen(tester);
      final result = ValueNotifier<bool?>(null);
      final fake = _Fake(const MobileAppState(isAuthenticated: true));
      await tester.pumpWidget(host(fake, MyCartIdentifyMode.link, result));
      await tester.pumpAndSettle();
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Participo do carrinho'), findsOneWidget);
      await fill(tester);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(fake.linkCalls, [
        ['(21) 90000-0000', 'Maria Exemplo'],
      ]);
      expect(result.value, isTrue);
    });
  });

  group('entradas na navegação', () {
    Future<void> pumpMap(WidgetTester tester, MobileAppState state) async {
      _bigScreen(tester);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            mobileAppControllerProvider.overrideWith(() => _Fake(state)),
          ],
          child: MaterialApp(
            theme: ThemeData(platform: TargetPlatform.android),
            home: Consumer(
              builder: (context, ref, child) => ref
                  .watch(mobileAppControllerProvider)
                  .when(
                    data: (_) => const Scaffold(body: MapScreen()),
                    error: (e, s) => Text('$e'),
                    loading: () => const SizedBox.shrink(),
                  ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('com has_my_cart_day o Início mostra o cartão e a Conta não oferece ligar', (
      tester,
    ) async {
      await pumpMap(
        tester,
        const MobileAppState(
          isAuthenticated: true,
          canViewPeople: true,
          selectedCongregationId: 17,
          hasMyCartDay: true,
          myCartDay: MyCartDaySummary(hasShiftToday: true),
        ),
      );
      expect(find.text('Meu dia no carrinho'), findsOneWidget);
      expect(find.text('Você tem turno hoje'), findsOneWidget);

      await tester.tap(find.text('Conta'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Participo do carrinho (TPE)'), findsNothing);
    });

    testWidgets('sem ligação não há cartão e a Conta oferece "Participo do carrinho"', (
      tester,
    ) async {
      await pumpMap(
        tester,
        const MobileAppState(
          isAuthenticated: true,
          canViewPeople: true,
          selectedCongregationId: 17,
        ),
      );
      expect(find.text('Meu dia no carrinho'), findsNothing);

      await tester.tap(find.text('Conta'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Participo do carrinho (TPE)'), findsOneWidget);
    });
  });
}
