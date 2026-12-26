// Capturas do Carrinho e do Meu dia.
// fl.sh test tool/capturas/campo_carrinho_test.dart --dart-define=CAPTURAS=...
import 'package:cartas/models/cart.dart';
import 'package:cartas/models/my_cart_day.dart';
import 'package:cartas/screens/cart_assign_screen.dart';
import 'package:cartas/screens/cart_screen.dart';
import 'package:cartas/screens/my_cart_day_screen.dart';
import 'package:cartas/screens/my_cart_deliveries_screen.dart';
import 'package:cartas/screens/my_cart_identify_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'capturar.dart';

Map<String, dynamic> _shift(
  String key,
  int spot,
  String spotName,
  String start,
  String end,
  List<String> people, {
  int capacity = 2,
  int? women,
}) => {
  'key': key,
  'spot_id': spot,
  'spot': spotName,
  'type': 'tpe',
  'date': '2026-12-25',
  'start': start,
  'end': end,
  'capacity': capacity,
  'occupied': people.length,
  'open_slots': capacity - people.length,
  'people': [
    for (final p in people) {'first_name': p},
  ],
  'women_only': ?women,
};

Map<String, dynamic> _calendar() => {
  'month': '2026-12',
  'previous_month': '2026-11',
  'next_month': '2027-01',
  'has_shifts': true,
  'spots': [
    {'id': 1, 'name': 'Praça Central', 'type': 'tpe'},
    {'id': 2, 'name': 'Jardim', 'type': 'tpe'},
    {'id': 3, 'name': 'Praça Central', 'type': 'tpl'},
  ],
  'days': [
    {
      'date': '2026-12-25',
      'in_month': true,
      'today': true,
      'holiday': 'Natal',
      'shifts': [
        _shift('a', 1, 'Praça Central', '08:00', '09:00', [], women: 0),
        _shift('b', 2, 'Jardim', '08:00', '09:00', ['Ana', 'Bia'], women: 2),
        _shift('c', 1, 'Praça Central', '09:00', '10:00', ['Bruno'], women: 0),
        _shift('d', 3, 'Praça Central', '10:00', '12:00', ['Clara'], women: 1),
      ],
    },
    {
      'date': '2026-12-26',
      'in_month': true,
      'shifts': [
        _shift('e', 2, 'Jardim', '09:00', '10:00', ['Bruno', 'Caio'], women: 0),
      ],
    },
  ],
};

class _Fake extends MobileAppController {
  _Fake({this.women = false});

  final bool women;

  @override
  Future<MobileAppState> build() async => MobileAppState(
    canViewCart: true,
    canManageCart: true,
    hasMyCartDay: true,
    selectedCongregationId: 17,
  );

  @override
  Future<CartCalendar> loadCartCalendar({String? month, int? spotId}) async =>
      CartCalendar.fromJson(_calendar());

  @override
  Future<bool> loadCartWomenOnly() async => women;

  @override
  Future<void> saveCartWomenOnly(bool enabled) async {}

  @override
  Future<CartMySignups> loadCartMySignups() async => CartMySignups.fromJson({
    'linked': true,
    'signups': [
      {
        'status': 'aprovada',
        'weekly': false,
        'date': '2026-12-27',
        'start': '08:00',
        'end': '10:00',
        'spot': {
          'id': 1,
          'name': 'Praça Central',
          'address': 'Rua das Flores, 100',
        },
        'partner': 'Bruno',
        'role': 'Titular',
      },
      {
        'status': 'pendente',
        'weekly': true,
        'when_label': 'Toda terça',
        'start': '14:00',
        'end': '16:00',
        'spot': {'id': 2, 'name': 'Jardim'},
      },
    ],
  });

  @override
  Future<List<AssignDaySummary>> loadAssignDays() async => [
    for (final (d, f) in [
      ('2026-12-21', 4),
      ('2026-12-22', 2),
      ('2026-12-24', 0),
      ('2026-12-25', 3),
      ('2026-12-26', 1),
      ('2026-12-28', 4),
    ])
      AssignDaySummary.fromJson({
        'date': d,
        'filled': f,
        'total': 4,
        'holiday': d == '2026-12-25' ? 'Natal' : null,
      }),
  ];

  @override
  Future<AssignDay> loadAssignDay(String date) async => AssignDay.fromJson({
    'date': date,
    'holiday': 'Natal',
    'filled': 3,
    'total': 4,
    'groups': [
      {
        'start': '08:00',
        'end': '09:00',
        'shifts': [
          {
            'spot_id': 1,
            'spot': 'Praça Central',
            'start': '08:00',
            'end': '09:00',
            'capacity': 2,
            'occupied': 0,
            'open_slots': 2,
            'past': false,
            'seats': [],
          },
          {
            'spot_id': 2,
            'spot': 'Jardim',
            'start': '08:00',
            'end': '09:00',
            'capacity': 2,
            'occupied': 2,
            'open_slots': 0,
            'past': false,
            'seats': [
              {
                'signup_id': 1,
                'petition_id': 1,
                'name': 'Ana Lima',
                'initials': 'AL',
                'partner': 'Bia',
              },
              {
                'signup_id': 2,
                'petition_id': 2,
                'name': 'Bia Souza',
                'initials': 'BS',
                'partner': 'Ana',
              },
            ],
          },
        ],
      },
      {
        'start': '09:00',
        'end': '10:00',
        'shifts': [
          {
            'spot_id': 1,
            'spot': 'Praça Central',
            'start': '09:00',
            'end': '10:00',
            'capacity': 2,
            'occupied': 1,
            'open_slots': 1,
            'past': false,
            'seats': [
              {
                'signup_id': 3,
                'petition_id': 3,
                'name': 'Bruno Reis',
                'initials': 'BR',
                'partner': null,
              },
            ],
          },
        ],
      },
    ],
  });

  @override
  Future<List<AssignCandidate>> loadAssignCandidates({
    required int spotId,
    required String date,
    required String start,
    required String end,
    int? withPetitionId,
  }) async => [
    for (final (id, n, i, st, r, c) in [
      (7, 'Ana Lima', 'AL', 'ok', null, 0),
      (8, 'Clara Souza', 'CS', 'blocked', 'Já tem turno neste horário', 2),
      (9, 'Bruno Reis', 'BR', 'outside', 'Fora da disponibilidade', 1),
    ])
      AssignCandidate.fromJson({
        'id': id,
        'name': n,
        'initials': i,
        'status': st,
        'reason': r,
        'month_count': c,
        'relation': null,
        'suggested': false,
      }),
  ];

  @override
  Future<MyCartDay> loadMyCartDay({String? date}) async => MyCartDay.fromJson({
    'via': 'token',
    'person': {'first_name': 'Ana'},
    'congregation': {'id': 1, 'name': 'Vila Nova', 'slug': 'vila-nova'},
    'today': '2026-12-25',
    'date': '2026-12-25',
    'is_today': true,
    'previous_date': '2026-12-24',
    'next_date': '2026-12-26',
    'holiday': 'Natal',
    'upcoming': [
      {
        'date': '2026-12-27',
        'start': '08:00',
        'end': '10:00',
        'spot': {'id': 1, 'name': 'Praça Central'},
      },
    ],
    'to_confirm': [
      {
        'shift_id': 41,
        'date': '2026-12-23',
        'start': '08:30',
        'end': '10:30',
        'spot': {'id': 1, 'name': 'Praça Central'},
        'presence': {
          'can_answer': true,
          'answer': null,
          'label': 'A confirmar',
        },
      },
    ],
    'absences': [
      {
        'id': 5,
        'from': '2027-01-05',
        'to': '2027-01-08',
        'label': '05/01 a 08/01',
        'reason': 'Viagem',
      },
    ],
    'can_report_absence': true,
    'shifts': [
      {
        'spot': {
          'id': 1,
          'name': 'Praça Central',
          'address': 'Rua das Flores, 100',
          'lat': -22.43,
          'lng': -43.13,
        },
        'start': '09:00',
        'end': '11:00',
        'finished': false,
        'mine': true,
        'shift_id': 42,
        'can_register': true,
        'deliveries_count': 3,
        'presence': {
          'can_answer': true,
          'answer': 'presente',
          'label': 'Estive lá',
        },
        'people': [
          {'first_name': 'Ana', 'me': true},
          {'first_name': 'Bruno', 'me': false},
        ],
      },
      {
        'spot': {'id': 2, 'name': 'Jardim', 'address': null},
        'start': '14:00',
        'end': '16:00',
        'finished': false,
        'mine': false,
        'can_register': false,
        'deliveries_count': 0,
        'people': [
          {'first_name': 'Clara', 'me': false},
        ],
      },
    ],
  });

  @override
  Future<MyCartPoint> loadMyCartPoint(int pointId) async =>
      MyCartPoint.fromJson({
        'date': '2026-12-25',
        'spot': {'id': 1, 'name': 'Praça Central'},
        'shifts': [
          {'start': '09:00', 'end': '11:00', 'in_progress': true},
        ],
        'catalog': [
          {
            'key': 'k1',
            'title': 'Guia de estudo',
            'code': 'gu',
            'type': 'brochure',
          },
        ],
        'deliveries': [
          {
            'id': 7,
            'spot_id': 1,
            'date': '2026-12-25',
            'publication': 'k1',
            'title': 'Guia de estudo',
            'quantity': 3,
            'note': 'Praça movimentada',
            'registered_by': 'Ana',
            'can_edit': true,
          },
        ],
      });
}

Widget _tela(Widget screen, {bool women = false}) => ProviderScope(
  overrides: [
    mobileAppControllerProvider.overrideWith(() => _Fake(women: women)),
  ],
  child: Consumer(
    builder: (context, ref, child) => ref
        .watch(mobileAppControllerProvider)
        .when(
          data: (_) => screen,
          error: (e, s) => Text('$e'),
          loading: () => const SizedBox.shrink(),
        ),
  ),
);

Future<void> _assentar(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('carrinho', (tester) async {
    await capturar(tester, 'carrinho-calendario', _tela(const CartScreen()));
    await capturar(
      tester,
      'carrinho-calendario-320',
      _tela(const CartScreen()),
      size: const Size(320, 700),
    );
    await capturar(
      tester,
      'carrinho-calendario-escala13',
      _tela(const CartScreen()),
      textScale: 1.3,
    );
    await capturar(
      tester,
      'carrinho-so-mulheres',
      _tela(const CartScreen(), women: true),
    );
    await capturar(
      tester,
      'carrinho-ponto',
      _tela(const CartScreen()),
      antes: (t) async {
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.byKey(const ValueKey('cart-spot-picker')));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
    await capturar(
      tester,
      'carrinho-marcacoes',
      _tela(const CartScreen()),
      antes: (t) async {
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.text('Minhas marcações'));
        await _assentar(t);
      },
    );
  });

  testWidgets('designar', (tester) async {
    await capturar(
      tester,
      'designar-dia',
      _tela(const CartAssignScreen(initialDate: '2026-12-25')),
    );
    await capturar(
      tester,
      'designar-dia-320',
      _tela(const CartAssignScreen(initialDate: '2026-12-25')),
      size: const Size(320, 700),
    );
    await capturar(
      tester,
      'designar-adicionar',
      _tela(const CartAssignScreen(initialDate: '2026-12-25')),
      antes: (t) async {
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.text('2 vagas'));
        await t.pump(const Duration(milliseconds: 600));
      },
    );
  });

  testWidgets('meu dia', (tester) async {
    await capturar(
      tester,
      'meudia',
      _tela(const MyCartDayScreen(restricted: true)),
      size: const Size(390, 1500),
    );
    await capturar(
      tester,
      'meudia-320',
      _tela(const MyCartDayScreen(restricted: true)),
      size: const Size(320, 1700),
    );
    await capturar(
      tester,
      'meudia-escala13',
      _tela(const MyCartDayScreen(restricted: true)),
      size: const Size(390, 1900),
      textScale: 1.3,
    );
    await capturar(
      tester,
      'meudia-ausencia',
      _tela(const MyCartDayScreen(restricted: true)),
      size: const Size(390, 1700),
      antes: (t) async {
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.text('Avisar ausência'));
        await t.pump(const Duration(milliseconds: 600));
      },
    );
    await capturar(
      tester,
      'meudia-entregas',
      _tela(
        const MyCartDeliveriesScreen(pointId: 1, spotName: 'Praça Central'),
      ),
    );
    await capturar(
      tester,
      'meudia-identificar',
      _tela(const MyCartIdentifyScreen(mode: MyCartIdentifyMode.access)),
    );
  });
}
