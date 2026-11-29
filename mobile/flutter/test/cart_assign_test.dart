import 'package:cartas/models/cart.dart';
import 'package:cartas/screens/cart_assign_screen.dart';
import 'package:cartas/screens/cart_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:cartas/theme/app_colors.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _dayJson({
  List<Map<String, dynamic>> seats = const [],
  int open = 2,
}) => {
  'date': '2026-12-05',
  'holiday': null,
  'filled': seats.length,
  'total': 4,
  'groups': [
    {
      'start': '08:30',
      'end': '10:30',
      'shifts': [
        {
          'spot_id': 1,
          'spot': 'Mirante 01',
          'start': '08:30',
          'end': '10:30',
          'capacity': 2,
          'occupied': seats.length,
          'open_slots': open,
          'past': false,
          'seats': seats,
        },
      ],
    },
  ],
};

const _ines = {
  'signup_id': 11,
  'petition_id': 5,
  'name': 'Clara Maria Teste Modelo',
  'initials': 'IL',
  'partner': null,
};

List<Map<String, dynamic>> _people() => [
  {
    'id': 7,
    'name': 'Ana Paula Souza',
    'initials': 'AS',
    'status': 'ok',
    'reason': null,
    'month_count': 0,
    'relation': null,
    'suggested': false,
  },
  {
    'id': 8,
    'name': 'Carla Dias',
    'initials': 'CD',
    'status': 'blocked',
    'reason': 'Já tem turno neste horário',
    'month_count': 2,
    'relation': null,
    'suggested': false,
  },
  {
    'id': 9,
    'name': 'Bruno Lima',
    'initials': 'BL',
    'status': 'outside',
    'reason': 'Fora da disponibilidade',
    'month_count': 1,
    'relation': 'spouse',
    'suggested': true,
    'confirm': null,
  },
];

class _Fake extends MobileAppController {
  _Fake(this.initial, {this.needsConfirm = false, this.reject = false});

  final MobileAppState initial;
  final bool needsConfirm;
  final bool reject;
  final saved = <Map<String, Object?>>[];
  final removed = <int>[];
  final candidateCalls = <int?>[];
  var _day = _dayJson();

  @override
  Future<MobileAppState> build() async => initial;

  @override
  Future<List<AssignDaySummary>> loadAssignDays() async => [
    AssignDaySummary.fromJson({
      'date': '2026-12-05',
      'filled': 0,
      'total': 4,
      'holiday': null,
    }),
    AssignDaySummary.fromJson({
      'date': '2026-12-06',
      'filled': 1,
      'total': 4,
      'holiday': 'Dia de Teste',
    }),
  ];

  @override
  Future<AssignDay> loadAssignDay(String date) async =>
      AssignDay.fromJson(_day);

  @override
  Future<List<AssignCandidate>> loadAssignCandidates({
    required int spotId,
    required String date,
    required String start,
    required String end,
    int? withPetitionId,
  }) async {
    candidateCalls.add(withPetitionId);
    return _people().map(AssignCandidate.fromJson).toList();
  }

  @override
  Future<AssignResult> assignCartPerson(Map<String, Object?> data) async {
    saved.add(data);
    if (reject) {
      throw DioException(
        requestOptions: RequestOptions(path: '/x'),
        response: Response(
          requestOptions: RequestOptions(path: '/x'),
          statusCode: 422,
          data: {'message': 'Bruno já tem designação nesse horário.'},
        ),
      );
    }
    if (needsConfirm && data['confirm_pair'] != true) {
      throw const AssignNeedsConfirmation(
        'Ana e Bruno não são do mesmo sexo. Confirme.',
      );
    }
    _day = _dayJson(
      open: 0,
      seats: [
        {
          ..._ines,
          'name': 'Ana Paula Souza',
          'initials': 'AS',
          'partner': 'Bruno',
        },
        {
          'signup_id': 12,
          'petition_id': 9,
          'name': 'Bruno Lima',
          'initials': 'BL',
          'partner': 'Ana',
        },
      ],
    );
    return AssignResult.fromJson({
      'message': 'Ana e Bruno designados.',
      'day': _day,
    });
  }

  @override
  Future<AssignResult> removeCartAssignment(int signupId) async {
    removed.add(signupId);
    _day = _dayJson();
    return AssignResult.fromJson({'message': 'Saiu do turno.', 'day': _day});
  }

  @override
  Future<CartCalendar> loadCartCalendar({String? month, int? spotId}) async =>
      CartCalendar.fromJson({
        'month': '2026-12',
        'has_shifts': true,
        'spots': [
          {'id': 1, 'name': 'Mirante 01', 'type': 'tpe'},
        ],
        'days': [
          {
            'date': '2026-12-05',
            'in_month': true,
            'open_slots': 1,
            'shifts': [
              {
                'key': 'a',
                'spot_id': 1,
                'spot': 'Mirante 01',
                'type': 'tpe',
                'date': '2026-12-05',
                'start': '08:30',
                'end': '10:30',
                'capacity': 2,
                'occupied': 1,
                'open_slots': 1,
                'people': [
                  {'first_name': 'Ines'},
                ],
              },
            ],
          },
        ],
      });

  @override
  Future<CartMySignups> loadCartMySignups() async =>
      CartMySignups.fromJson(const {'linked': true, 'signups': []});
}

Widget _app(_Fake fake, Widget screen) => ProviderScope(
  key: UniqueKey(),
  overrides: [mobileAppControllerProvider.overrideWith(() => fake)],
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

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

MobileAppState _manager() => MobileAppState(
  canViewCart: true,
  canManageCart: true,
  selectedCongregationId: 17,
);

Map<String, dynamic> _remSeat(int id, String name, String ini, String? url) => {
  'signup_id': id,
  'petition_id': id,
  'name': name,
  'initials': ini,
  'partner': null,
  'reminder': {
    'url': url,
    'text': 'Lembrete',
    'reason': url == null ? 'Sem número de telefone' : null,
  },
};

void main() {
  group('modelos do carrinho', () {
    test('campos novos são opcionais (servidor antigo)', () {
      final old = CartShift.fromJson(const {
        'key': 'x',
        'people': [
          {'first_name': 'Ines'},
        ],
      });
      expect(old.holiday, isNull);
      expect(old.people.single.partner, isNull);
      final day = CartDay.fromJson(const {'date': '2026-12-05'});
      expect(day.holiday, isNull);
      expect(day.opensAt, isNull);

      final novo = CartDay.fromJson(const {
        'date': '2026-12-25',
        'holiday': 'Natal',
        'opens_at': '2026-12-15',
        'shifts': [
          {
            'key': 'y',
            'holiday': 'Natal',
            'capacity': 2,
            'occupied': 1,
            'people': [
              {'first_name': 'Clara', 'partner': 'Joana'},
            ],
          },
        ],
      });
      expect(novo.holiday, 'Natal');
      expect(novo.opensAt, '2026-12-15');
      expect(novo.shifts.single.holiday, 'Natal');
      expect(novo.shifts.single.people.single.partner, 'Joana');
      expect(novo.filled, 1);
      expect(novo.total, 2);
    });

    test('dia da semana por extenso em marcações fixas', () {
      CartSignup weekly(Object? weekday) =>
          CartSignup.fromJson({'id': 1, 'weekly': true, 'weekday': weekday});
      expect(weekly(1).whenLabel, 'Toda segunda');
      expect(weekly(0).whenLabel, 'Toda domingo');
      expect(weekly(6).whenLabel, 'Toda sábado');
      expect(weekly('quarta-feira').whenLabel, 'Toda quarta');
      expect(weekly(null).whenLabel, 'Toda semana');
      expect(weekly(9).whenLabel, 'Toda semana');
      expect(CartSignup.fromJson(const {'id': 2}).partner, isNull);
      expect(
        CartSignup.fromJson(const {'id': 2, 'partner': 'Joana'}).partner,
        'Joana',
      );
    });

    test('busca ignora acento e exige todas as palavras', () {
      expect(matchesQuery('maria jose', 'Maria José da Silva'), isTrue);
      expect(matchesQuery('JOSÉ', 'maria jose'), isTrue);
      expect(matchesQuery('maria ana', 'Maria José'), isFalse);
      expect(matchesQuery('   ', 'qualquer'), isTrue);
      expect(foldText('Ângela Çaña'), 'angela cana');
    });

    test('nome em maiúsculas vira Title Case; o resto fica como veio', () {
      expect(titleCaseName('PEDRO T. DE EXEMPLO'), 'Pedro T. de Exemplo');
      expect(titleCaseName('JOSÉ EXEMPLO FILHO'), 'José Exemplo Filho');
      expect(titleCaseName('Maria de Fátima'), 'Maria de Fátima');
      expect(
        titleCaseName('Joana teste Exemplo modelo'),
        'Joana Teste Exemplo Modelo',
      );
      expect(titleCaseName('Ana DA Silva e souza'), 'Ana da Silva e Souza');
    });

    test('modelos de designar toleram campos ausentes', () {
      final day = AssignDay.fromJson(const {});
      expect(day.groups, isEmpty);
      expect(day.holiday, isNull);
      final parsed = AssignDay.fromJson(_dayJson(seats: [_ines]));
      final shift = parsed.groups.single.shifts.single;
      expect(shift.seats.single.initials, 'IL');
      expect(shift.seats.single.partner, isNull);
      expect(shift.openSlots, 2);
      final people = _people().map(AssignCandidate.fromJson).toList();
      expect(people[1].blocked, isTrue);
      expect(people[2].relation, 'spouse');
      expect(people[2].suggested, isTrue);
      expect(AssignCandidate.fromJson(const {'id': 1}).status, 'ok');
      expect(AssignResult.fromJson(const {}).day, isNull);
    });
  });

  group('selo do ponto', () {
    test('segue a ordem da lista spots, não o id', () {
      final order = spotOrderOf([5, 6]);
      expect(spotBadgeIndex(order, 5), 0);
      expect(spotBadgeIndex(order, 6), 1);
      expect(spotBadgeIndex(null, 6), 0);
    });

    testWidgets('ids 5 e 6 mostram círculo e triângulo', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Row(
            children: [
              SpotBadge(index: spotBadgeIndex(spotOrderOf([5, 6]), 5)),
              SpotBadge(index: spotBadgeIndex(spotOrderOf([5, 6]), 6)),
            ],
          ),
        ),
      );
      final icons = tester.widgetList<Icon>(find.byType(Icon)).toList();
      expect(icons[0].icon, Icons.circle);
      expect(icons[1].icon, Icons.change_history_rounded);
    });

    testWidgets('designar sem mapa usa a ordem de aparição', (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        _app(
          _Fake(_manager()),
          const CartAssignScreen(initialDate: '2026-12-05'),
        ),
      );
      await tester.pumpAndSettle();
      final badge = tester.widget<SpotBadge>(find.byType(SpotBadge).first);
      expect(badge.index, 0);
    });
  });

  group('lembretes no WhatsApp', () {
    setUp(() => sentReminders.value = {});

    test('modelo com e sem reminder', () {
      expect(AssignSeat.fromJson(_ines).reminder, isNull);
      final seat = AssignSeat.fromJson(
        _remSeat(1, 'Ana', 'A', 'https://wa.me/5511?text=x'),
      );
      expect(seat.reminder!.canSend, isTrue);
      expect(seat.reminder!.text, 'Lembrete');
      final sem = AssignSeat.fromJson(_remSeat(2, 'Bia', 'B', null));
      expect(sem.reminder!.canSend, isFalse);
      expect(sem.reminder!.reason, 'Sem número de telefone');
    });

    testWidgets('sem reminder em ninguém, o botão não aparece', (tester) async {
      _phone(tester);
      final fake = _Fake(_manager());
      fake._day = _dayJson(seats: [_ines], open: 1);
      await tester.pumpWidget(
        _app(fake, const CartAssignScreen(initialDate: '2026-12-05')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Lembretes'), findsNothing);
      await tester.tap(find.text('Clara Maria Teste Modelo'));
      await tester.pumpAndSettle();
      expect(find.text('Lembrar no WhatsApp'), findsNothing);
    });

    testWidgets('folha lista a dupla, abre urls distintas e marca enviado', (
      tester,
    ) async {
      _phone(tester);
      final opened = <Uri>[];
      reminderLauncher = (uri) async {
        opened.add(uri);
        return true;
      };
      addTearDown(() => reminderLauncher = (uri) async => false);
      final fake = _Fake(_manager());
      fake._day = _dayJson(
        open: 0,
        seats: [
          _remSeat(11, 'Ana Souza', 'AS', 'https://wa.me/551111?text=a'),
          _remSeat(12, 'Bruno Lima', 'BL', 'https://wa.me/552222?text=b'),
        ],
      );
      await tester.pumpWidget(
        _app(fake, const CartAssignScreen(initialDate: '2026-12-05')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lembretes (2)'), findsOneWidget);
      await tester.tap(find.text('Lembretes (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Souza'), findsWidgets);
      expect(find.text('Bruno Lima'), findsWidgets);
      expect(find.text('WhatsApp'), findsNWidgets(2));

      await tester.tap(find.text('WhatsApp').first);
      await tester.pumpAndSettle();
      expect(opened.single.toString(), 'https://wa.me/551111?text=a');
      // "Faltam": a linha enviada sai da lista; em "Todos" fica "Enviado".
      expect(find.text('WhatsApp'), findsOneWidget);
      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      expect(find.text('Enviado'), findsOneWidget);
      await tester.tap(find.text('WhatsApp'));
      await tester.pumpAndSettle();
      expect(opened.last.toString(), 'https://wa.me/552222?text=b');
      expect(opened.map((u) => u.toString()).toSet(), hasLength(2));
      expect(sentReminders.value, {11, 12});
    });

    testWidgets('sem número fica desabilitado com o motivo', (tester) async {
      _phone(tester);
      final fake = _Fake(_manager());
      fake._day = _dayJson(
        open: 1,
        seats: [_remSeat(11, 'Ana Souza', 'AS', null)],
      );
      await tester.pumpWidget(
        _app(fake, const CartAssignScreen(initialDate: '2026-12-05')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Souza'));
      await tester.pumpAndSettle();
      final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Lembrar no WhatsApp'),
      );
      expect(button.onPressed, isNull);
      expect(find.text('Sem número de telefone'), findsOneWidget);
    });

    testWidgets('falha ao abrir mostra mensagem e não marca enviado', (
      tester,
    ) async {
      _phone(tester);
      reminderLauncher = (uri) async => false;
      final fake = _Fake(_manager());
      fake._day = _dayJson(
        open: 1,
        seats: [_remSeat(11, 'Ana Souza', 'AS', 'https://wa.me/55?text=a')],
      );
      await tester.pumpWidget(
        _app(fake, const CartAssignScreen(initialDate: '2026-12-05')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Souza'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lembrar no WhatsApp'));
      await tester.pumpAndSettle();
      expect(find.text('Não foi possível abrir o WhatsApp.'), findsOneWidget);
      expect(sentReminders.value, isEmpty);
    });
  });

  group('botão Designar', () {
    testWidgets('flag ausente esconde o botão', (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        _app(
          _Fake(MobileAppState(canViewCart: true, selectedCongregationId: 17)),
          const CartScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Designar'), findsNothing);
      // Sem permissão, tocar no turno TPE também não abre nada.
      await tester.tap(find.text('Ines'));
      await tester.pumpAndSettle();
      expect(find.byType(CartAssignScreen), findsNothing);
    });

    testWidgets('com a flag, o botão e o turno TPE abrem a tela', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(_app(_Fake(_manager()), const CartScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Designar'), findsOneWidget);

      await tester.tap(find.text('Ines'));
      await tester.pumpAndSettle();
      expect(find.byType(CartAssignScreen), findsOneWidget);
      expect(find.text('Sábado, 5 de dezembro'), findsOneWidget);
    });
  });

  group('tela Designar por dia', () {
    testWidgets('faixa de dias com medidor e feriado, turno com vagas', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(
        _app(
          _Fake(_manager()),
          const CartAssignScreen(initialDate: '2026-12-05'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('SÁB'), findsOneWidget);
      expect(find.text('DOM'), findsOneWidget);
      expect(find.text('0/4'), findsWidgets);
      expect(find.text('1/4'), findsOneWidget);
      expect(find.text('08:30–10:30'), findsOneWidget);
      expect(find.text('MIRANTE 01'), findsOneWidget);
      expect(find.text('2 vagas'), findsOneWidget);
      expect(find.text('Adicionar'), findsOneWidget);
    });

    testWidgets('fluxo da dupla com 409 de confirmação', (tester) async {
      _phone(tester);
      final fake = _Fake(_manager(), needsConfirm: true);
      await tester.pumpWidget(
        _app(fake, const CartAssignScreen(initialDate: '2026-12-05')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Adicionar'));
      await tester.pumpAndSettle();
      // Passo 1: só os disponíveis; "Todos" mostra os demais e o bloqueado
      // fica desabilitado.
      expect(find.text('Ana Paula Souza'), findsOneWidget);
      expect(find.text('Carla Dias'), findsNothing);
      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      expect(find.text('Carla Dias'), findsOneWidget);
      expect(find.text('Fora da disponibilidade'), findsOneWidget);
      expect(find.text('2 no mês'), findsOneWidget);
      await tester.tap(find.text('Carla Dias'));
      await tester.pumpAndSettle();
      expect(fake.saved, isEmpty);
      expect(find.text('Acompanhante'), findsNothing);

      // Busca por nome sem acento.
      await tester.enterText(find.byType(TextField), 'ANA');
      await tester.pumpAndSettle();
      expect(find.text('Bruno Lima'), findsNothing);
      await tester.tap(find.text('Ana Paula Souza'));
      await tester.pumpAndSettle();

      // Passo 2: acompanhante opcional, sugestão com chip de relação.
      expect(find.text('Acompanhante'), findsOneWidget);
      expect(find.text('Sem acompanhante'), findsOneWidget);
      expect(fake.candidateCalls.last, 7);
      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(find.text('Cônjuge'), findsOneWidget);
      await tester.tap(find.text('Bruno Lima'));
      await tester.pumpAndSettle();

      // 409: aparece a confirmação, nada foi concluído.
      expect(
        find.text('Ana e Bruno não são do mesmo sexo. Confirme.'),
        findsOneWidget,
      );
      expect(find.text('Confirmar e designar'), findsOneWidget);
      expect(fake.saved.single['confirm_pair'], isNull);
      expect(fake.saved.single['petition_id'], 7);
      expect(fake.saved.single['companion_id'], 9);

      await tester.tap(find.text('Confirmar e designar'));
      await tester.pumpAndSettle();
      expect(fake.saved.last['confirm_pair'], isTrue);
      expect(fake.saved.last['spot_id'], 1);
      expect(fake.saved.last['date'], '2026-12-05');
      expect(fake.saved.last['start'], '08:30');
      expect(fake.saved.last['end'], '10:30');

      // A folha fecha e o dia vem da resposta, com a dupla e o medidor.
      expect(find.text('Acompanhante'), findsNothing);
      expect(find.text('Ana Paula Souza'), findsOneWidget);
      expect(find.text('com Bruno'), findsOneWidget);
      expect(find.text('2/2'), findsOneWidget);
      expect(find.text('2/4'), findsWidgets);
      expect(find.text('Ana e Bruno designados.'), findsOneWidget);
    });

    testWidgets('422 mostra o erro do servidor e mantém a folha', (
      tester,
    ) async {
      _phone(tester);
      final fake = _Fake(_manager(), reject: true);
      await tester.pumpWidget(
        _app(fake, const CartAssignScreen(initialDate: '2026-12-05')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adicionar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Paula Souza'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sem acompanhante'));
      await tester.pumpAndSettle();

      expect(
        find.text('Bruno já tem designação nesse horário.'),
        findsOneWidget,
      );
      expect(find.text('Sem acompanhante'), findsOneWidget);
      expect(fake.saved.single.containsKey('companion_id'), isFalse);
    });

    testWidgets('remover pede confirmação e usa o dia da resposta', (
      tester,
    ) async {
      _phone(tester);
      final fake = _Fake(_manager());
      fake._day = _dayJson(seats: [_ines], open: 1);
      await tester.pumpWidget(
        _app(fake, const CartAssignScreen(initialDate: '2026-12-05')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Clara Maria Teste Modelo'));
      await tester.pumpAndSettle();
      expect(find.text('Adicionar acompanhante'), findsOneWidget);
      await tester.tap(find.text('Remover'));
      await tester.pumpAndSettle();
      expect(find.text('Remover Clara Maria Teste Modelo?'), findsOneWidget);
      expect(fake.removed, isEmpty);
      await tester.tap(find.widgetWithText(TextButton, 'Remover'));
      await tester.pumpAndSettle();

      expect(fake.removed, [11]);
      expect(find.text('Clara Maria Teste Modelo'), findsNothing);
      expect(find.text('Saiu do turno.'), findsOneWidget);
    });

    testWidgets('quem está só ganha acompanhante sem duplicar a pessoa', (
      tester,
    ) async {
      _phone(tester);
      final fake = _Fake(_manager());
      fake._day = _dayJson(seats: [_ines], open: 1);
      await tester.pumpWidget(
        _app(fake, const CartAssignScreen(initialDate: '2026-12-05')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clara Maria Teste Modelo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adicionar acompanhante'));
      await tester.pumpAndSettle();

      expect(find.text('Acompanhante'), findsOneWidget);
      expect(fake.candidateCalls.last, 5);
      await tester.tap(find.text('Ana Paula Souza'));
      await tester.pumpAndSettle();
      expect(fake.saved.single['petition_id'], 5);
      expect(fake.saved.single['companion_id'], 7);
    });
  });
}
