import 'package:cartas/data/mobile_api.dart';
import 'package:cartas/models/my_cart_day.dart';
import 'package:cartas/screens/my_cart_day_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Só nomes fictícios: o espelho deste app é público.

Map<String, dynamic> _day({
  String? answer,
  bool canAnswer = true,
  bool withAbsence = false,
  bool toConfirm = true,
  bool canReport = true,
}) => {
  'via': 'token',
  'person': {'first_name': 'Ana'},
  'congregation': {'id': 1, 'name': 'Vila Nova', 'slug': 'vila-nova'},
  'today': '2026-12-02',
  'date': '2026-12-02',
  'is_today': true,
  'previous_date': null,
  'next_date': null,
  'upcoming': [],
  'to_confirm': toConfirm
      ? [
          {
            'shift_id': 41,
            'date': '2026-12-01',
            'start': '08:30',
            'end': '10:30',
            'spot': {'id': 1, 'name': 'Praça Central'},
            'presence': {
              'can_answer': true,
              'answer': null,
              'label': 'A confirmar',
            },
          },
        ]
      : [],
  'absences': withAbsence
      ? [
          {
            'id': 5,
            'from': '2026-12-20',
            'to': '2026-12-22',
            'label': '20/12 a 22/12',
            'reason': 'Viagem',
          },
        ]
      : [],
  'can_report_absence': canReport,
  'shifts': [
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
      'shift_id': 42,
      'can_register': false,
      'deliveries_count': 0,
      'presence': {
        'can_answer': canAnswer,
        'answer': answer,
        'label': answer == 'presente' ? 'Estive lá' : 'A confirmar',
      },
      'people': [
        {'first_name': 'Ana', 'me': true},
        {'first_name': 'Bruno', 'me': false},
      ],
    },
  ],
};

class _Fake extends MobileAppController {
  _Fake(this.day, {this.needsConfirm = false});

  Map<String, dynamic> day;
  final bool needsConfirm;
  final presence = <List<Object?>>[];
  final absences = <List<Object?>>[];
  final deleted = <int>[];

  @override
  Future<MobileAppState> build() async => const MobileAppState();

  @override
  Future<MyCartDay> loadMyCartDay({String? date}) async =>
      MyCartDay.fromJson(day);

  @override
  Future<MyCartPresence> setMyCartPresence(int signupId, String? answer) async {
    presence.add([signupId, answer]);
    return MyCartPresence(canAnswer: true, answer: answer);
  }

  @override
  Future<MyCartAbsenceResult> addMyCartAbsence({
    required String from,
    String? to,
    String? reason,
    bool confirm = false,
  }) async {
    absences.add([from, to, reason, confirm]);
    if (needsConfirm && !confirm) {
      throw const MyCartAbsenceNeedsConfirm([
        'Qua 02/12 · 09:00–11:00 · Praça Central',
      ]);
    }
    return const MyCartAbsenceResult(
      message: 'Ausência registrada. Obrigado por avisar!',
    );
  }

  @override
  Future<void> deleteMyCartAbsence(int absenceId) async {
    deleted.add(absenceId);
  }
}

Widget _app(_Fake controller) => ProviderScope(
  key: UniqueKey(),
  overrides: [mobileAppControllerProvider.overrideWith(() => controller)],
  child: MaterialApp(
    home: Consumer(
      builder: (context, ref, child) => ref
          .watch(mobileAppControllerProvider)
          .when(
            data: (_) => const MyCartDayScreen(restricted: true),
            error: (error, stackTrace) => Text('$error'),
            loading: () => const SizedBox.shrink(),
          ),
    ),
  ),
);

void _big(WidgetTester tester) {
  tester.view.physicalSize = const Size(430, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int status = 200;
  Map<String, dynamic> body = const {};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      _json(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  String _json(Map<String, dynamic> m) => _encode(m);

  @override
  void close({bool force = false}) {}
}

String _encode(Object? v) {
  if (v is Map) {
    return '{${v.entries.map((e) => '"${e.key}":${_encode(e.value)}').join(',')}}';
  }
  if (v is List) return '[${v.map(_encode).join(',')}]';
  if (v is String) return '"$v"';
  return '$v';
}

void main() {
  group('modelos de presença e ausência', () {
    test('lê presence, to_confirm, absences e can_report_absence', () {
      final data = MyCartDay.fromJson(_day(withAbsence: true));
      final mine = data.shifts.single;
      expect(mine.shiftId, 42);
      expect(mine.presence?.canAnswer, isTrue);
      expect(mine.presence?.answer, isNull);
      expect(data.toConfirm.single.shiftId, 41);
      expect(data.toConfirm.single.spot?.name, 'Praça Central');
      expect(data.toConfirm.single.whenLabel, contains('08:30–10:30'));
      expect(data.absences.single.periodLabel, '20/12 a 22/12');
      expect(data.canReportAbsence, isTrue);
    });

    test('servidor antigo: sem os campos novos nada quebra', () {
      final data = MyCartDay.fromJson(const {'shifts': []});
      expect(data.toConfirm, isEmpty);
      expect(data.absences, isEmpty);
      expect(data.canReportAbsence, isFalse);
      final shift = MyCartShift.fromJson(const {'mine': true});
      expect(shift.presence, isNull);
      expect(shift.shiftId, isNull);
    });

    test('ponto lê lat/lng quando existem', () {
      final spot = MyCartSpot.fromJson(const {
        'id': 1,
        'name': 'Praça Central',
        'lat': -22.4,
        'lng': -43.1,
      });
      expect(spot.hasPosition, isTrue);
      expect(MyCartSpot.fromJson(const {'id': 2}).hasPosition, isFalse);
    });
  });

  group('API no modo só telefone (token mcd_)', () {
    test(
      'presença e ausência usam o token mcd_; 409 pede confirmação',
      () async {
        final adapter = _Adapter();
        final dio = Dio(BaseOptions(baseUrl: 'https://exemplo.test/api'))
          ..httpClientAdapter = adapter;
        final api = MobileApi(dio: dio);

        adapter.body = {
          'shift_id': 42,
          'presence': {
            'can_answer': true,
            'answer': 'presente',
            'label': 'Estive lá',
          },
        };
        final p = await api.myCartPresence(
          token: 'mcd_abc',
          signupId: 42,
          answer: 'presente',
        );
        expect(p.answer, 'presente');
        expect(
          adapter.requests.last.path,
          '/mobile/my-cart/signups/42/presence',
        );
        expect(
          adapter.requests.last.headers['Authorization'],
          'Bearer mcd_abc',
        );
        expect(adapter.requests.last.data, {'answer': 'presente'});

        adapter
          ..status = 409
          ..body = {
            'needs_confirm': true,
            'message': 'Confirma?',
            'shifts': ['Dom 22/11 · 08:00–09:00 · Pátio'],
          };
        await expectLater(
          api.myCartAddAbsence(
            token: 'mcd_abc',
            from: '2026-12-20',
            to: '2026-12-22',
          ),
          throwsA(
            isA<MyCartAbsenceNeedsConfirm>().having((e) => e.shifts, 'turnos', [
              'Dom 22/11 · 08:00–09:00 · Pátio',
            ]),
          ),
        );
        expect(
          adapter.requests.last.headers['Authorization'],
          'Bearer mcd_abc',
        );

        adapter
          ..status = 201
          ..body = {
            'message': 'Ausência registrada.',
            'released': 1,
            'absences': [],
          };
        final done = await api.myCartAddAbsence(
          token: 'mcd_abc',
          from: '2026-12-20',
          confirm: true,
        );
        expect(done.released, 1);
        expect(adapter.requests.last.data, {
          'from': '2026-12-20',
          'confirm': true,
        });

        adapter
          ..status = 200
          ..body = {'deleted': true};
        await api.myCartDeleteAbsence(token: 'mcd_abc', absenceId: 5);
        expect(adapter.requests.last.method, 'DELETE');
        expect(adapter.requests.last.path, '/mobile/my-cart/absences/5');
      },
    );
  });

  group('tela Meu dia: presença e ausência', () {
    testWidgets('confirma presença pendente e desmarca a do turno de hoje', (
      tester,
    ) async {
      _big(tester);
      final fake = _Fake(_day(answer: 'presente'));
      await tester.pumpWidget(_app(fake));
      await tester.pumpAndSettle();

      expect(find.text('Confirme sua presença'), findsOneWidget);
      expect(
        find.text(
          'Você tem 1 turno para confirmar. Só presença confirmada entra nas estatísticas.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('presence-presente-41')));
      await tester.pumpAndSettle();
      expect(fake.presence.last, [41, 'presente']);
      expect(find.text('Presença registrada. Obrigado!'), findsOneWidget);

      // A mesma resposta de novo limpa (null), como no site.
      await tester.tap(find.byKey(const ValueKey('presence-presente-42')));
      await tester.pumpAndSettle();
      expect(fake.presence.last, [42, null]);
      expect(find.text('Presença desmarcada.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('presence-falta-42')));
      await tester.pumpAndSettle();
      expect(fake.presence.last, [42, 'falta']);
    });

    testWidgets('turno que ainda não pode responder deixa os botões mudos', (
      tester,
    ) async {
      _big(tester);
      final fake = _Fake(_day(canAnswer: false, toConfirm: false));
      await tester.pumpWidget(_app(fake));
      await tester.pumpAndSettle();
      expect(find.text('Confirme sua presença'), findsNothing);
      // Sem resposta nem permissão, a área de presença nem aparece.
      expect(find.byKey(const ValueKey('presence-presente-42')), findsNothing);
    });

    testWidgets('avisar ausência pede confirmação quando há turnos (409)', (
      tester,
    ) async {
      _big(tester);
      final fake = _Fake(_day(toConfirm: false), needsConfirm: true);
      await tester.pumpWidget(_app(fake));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Avisar ausência'));
      await tester.pumpAndSettle();
      expect(find.text('Vou estar ausente'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('absence-from')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('absence-reason')),
        'Viagem',
      );
      await tester.tap(find.byKey(const ValueKey('absence-submit')));
      await tester.pumpAndSettle();

      expect(fake.absences.single, [
        '2026-12-02',
        '2026-12-02',
        'Viagem',
        false,
      ]);
      expect(find.text('Confirmar ausência'), findsOneWidget);
      expect(
        find.textContaining('Qua 02/12 · 09:00–11:00 · Praça Central'),
        findsOneWidget,
      );
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(fake.absences.last, ['2026-12-02', '2026-12-02', 'Viagem', true]);
      expect(find.text('Confirmar ausência'), findsNothing);
    });

    testWidgets('apaga uma ausência depois de confirmar', (tester) async {
      _big(tester);
      final fake = _Fake(_day(withAbsence: true, toConfirm: false));
      await tester.pumpWidget(_app(fake));
      await tester.pumpAndSettle();
      expect(find.text('20/12 a 22/12'), findsOneWidget);
      expect(find.text('Viagem'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('absence-delete-5')));
      await tester.pumpAndSettle();
      expect(find.text('Apagar esta ausência?'), findsOneWidget);
      expect(fake.deleted, isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Apagar'));
      await tester.pumpAndSettle();
      expect(fake.deleted, [5]);
    });

    testWidgets('sem petição aprovada não oferece avisar ausência', (
      tester,
    ) async {
      _big(tester);
      final fake = _Fake(_day(canReport: false, toConfirm: false));
      await tester.pumpWidget(_app(fake));
      await tester.pumpAndSettle();
      expect(find.text('Avisar ausência'), findsNothing);
      expect(find.text('Vou estar ausente'), findsNothing);
    });
  });
}
