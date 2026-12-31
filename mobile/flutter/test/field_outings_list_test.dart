import 'package:cartas/models/mobile_models.dart';
import 'package:cartas/screens/field_outings_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _saida(
  int id,
  String data,
  String hora,
  String local, {
  bool? podePedir,
}) => {
  'id': id,
  'date': data,
  'time': hora,
  'leader': 'Ana Lima',
  'notes': '',
  'all_groups': true,
  'groups': [],
  'location': {'id': id, 'name': local, 'address': 'Rua das Flores, 100'},
  'situation': {'slug': 'pendente', 'label': 'Pendente'},
  'territory_cards': [],
  'street_points': [],
  'can_request_report': ?podePedir,
};

FieldCalendarData _mes(String mes, List<Map<String, dynamic>> saidas) =>
    FieldCalendarData.fromJson({
      'month': mes,
      'outings': saidas,
      'patterns': [],
      'locations': [],
      'groups': [],
      'leaders': [],
      'permissions': {'can_manage': true, 'can_manage_locations': true},
    });

class _Fake extends MobileAppController {
  _Fake(this.meses);

  final Map<String, FieldCalendarData> meses;
  final pedidos = <String>[];

  /// Pedidos de dados ao dirigente: `true` quando foi com `forcar`.
  final relatorios = <bool>[];
  bool jaEnviado = false;

  /// Sem internet: o mês pedido não vem e fica o aviso de erro.
  bool offline = false;

  @override
  Future<Map<String, dynamic>> requestFieldOutingReport(
    int outingId, {
    bool force = false,
  }) async {
    relatorios.add(force);
    if (jaEnviado && !force) {
      final request = RequestOptions(path: '/x');
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.badResponse,
        response: Response<Map<String, dynamic>>(
          requestOptions: request,
          statusCode: 409,
          data: {'message': 'Já enviado a Ana Lima.'},
        ),
      );
    }
    return {'status': 'fila'};
  }

  @override
  Future<MobileAppState> build() async => MobileAppState(
    selectedCongregationId: 1,
    canViewFieldOutings: true,
    fieldCalendar: meses.values.first,
  );

  @override
  Future<void> refreshFieldCalendar({
    required String month,
    bool force = false,
  }) async {
    pedidos.add(month);
    if (offline) {
      state = AsyncData(
        state.requireValue.copyWith(fieldCalendarError: 'Sem internet.'),
      );
      return;
    }
    final dados = meses[month] ?? _mes(month, const []);
    state = AsyncData(
      state.requireValue.copyWith(
        fieldCalendar: dados,
        clearFieldCalendarError: true,
      ),
    );
  }
}

Future<_Fake> _abrir(
  WidgetTester tester,
  Map<String, FieldCalendarData> meses, {
  OutingsView view = OutingsView.list,
  DateTime? hoje,
}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final fake = _Fake(meses);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [mobileAppControllerProvider.overrideWith(() => fake)],
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) => ref
              .watch(mobileAppControllerProvider)
              .when(
                data: (_) => FieldOutingsScreen(
                  initialView: view,
                  now: () => hoje ?? DateTime(2026, 12, 26),
                ),
                error: (e, _) => Text('$e'),
                loading: () => const SizedBox.shrink(),
              ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  final dezembro = _mes('2026-12', [
    _saida(1, '2026-12-19', '09:00', 'Praça do Sol'),
    _saida(2, '2026-12-22', '19:30', 'Casa de Marta Reis'),
    _saida(3, '2026-12-26', '08:30', 'Salão do Reino'),
    _saida(4, '2026-12-26', '16:00', 'Praça Central'),
    _saida(5, '2026-12-29', '09:00', 'Rua das Palmeiras'),
  ]);

  testWidgets('a lista começa por hoje e esconde os dias anteriores', (
    tester,
  ) async {
    await _abrir(tester, {'2026-12': dezembro});
    expect(find.text('Sábado, 26 de dezembro'), findsOneWidget);
    expect(find.text('2 saídas'), findsOneWidget);
    expect(find.text('Terça-feira, 29 de dezembro'), findsOneWidget);
    expect(find.text('Salão do Reino'), findsOneWidget);
    expect(find.text('Praça Central'), findsOneWidget);
    expect(find.text('Praça do Sol'), findsNothing);
    expect(find.text('Ver dias anteriores (2)'), findsOneWidget);

    await tester.tap(find.text('Ver dias anteriores (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Praça do Sol'), findsOneWidget);
    expect(find.text('Casa de Marta Reis'), findsOneWidget);
    expect(find.text('Ver dias anteriores (2)'), findsNothing);
  });

  testWidgets('a lista também aparece pelo filtro Lista', (tester) async {
    await _abrir(tester, {'2026-12': dezembro}, view: OutingsView.calendar);
    expect(find.text('Terça-feira, 29 de dezembro'), findsNothing);
    await tester.tap(find.text('Lista'));
    await tester.pumpAndSettle();
    expect(find.text('Terça-feira, 29 de dezembro'), findsOneWidget);
    await tester.tap(find.text('Calendário'));
    await tester.pumpAndSettle();
    expect(find.text('Terça-feira, 29 de dezembro'), findsNothing);
    expect(find.text('Nova saída'), findsOneWidget);
  });

  testWidgets('o botão do fim avança para o mês seguinte', (tester) async {
    final fake = await _abrir(tester, {
      '2026-12': dezembro,
      '2027-01': _mes('2027-01', [
        _saida(9, '2027-01-02', '09:00', 'Praça das Flores'),
      ]),
    });
    await tester.tap(find.text('Ver janeiro'));
    await tester.pumpAndSettle();
    expect(fake.pedidos.last, '2027-01');
    expect(find.text('Janeiro de 2027'), findsOneWidget);
    // Em outro mês a lista mostra tudo, sem "dias anteriores".
    expect(find.text('Sábado, 2 de janeiro'), findsOneWidget);
    expect(find.text('Praça das Flores'), findsOneWidget);
    expect(find.textContaining('Ver dias anteriores'), findsNothing);
    expect(find.text('Ver fevereiro'), findsOneWidget);
  });

  testWidgets('sem saídas: aviso do mês atual e dos outros meses', (
    tester,
  ) async {
    await _abrir(tester, {
      '2026-12': _mes('2026-12', [
        _saida(1, '2026-12-19', '09:00', 'Praça do Sol'),
      ]),
    });
    expect(find.text('Nenhuma saída até o fim do mês.'), findsOneWidget);
    expect(find.text('Ver dias anteriores (1)'), findsOneWidget);

    await tester.tap(find.text('Ver janeiro'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhuma saída neste mês.'), findsOneWidget);
  });

  for (final view in OutingsView.values) {
    testWidgets(
      'mês que não carregou não vira "nenhuma saída" (${view.name})',
      (tester) async {
        final fake = await _abrir(tester, {'2026-12': dezembro}, view: view);
        fake.offline = true;
        await tester.tap(find.byTooltip('Próximo mês'));
        await tester.pumpAndSettle();
        expect(find.text('Sem internet.'), findsOneWidget);
        expect(find.textContaining('Nenhuma saída'), findsNothing);
        expect(find.byType(LinearProgressIndicator), findsNothing);

        fake.offline = false;
        await tester.tap(find.text('Tentar de novo'));
        await tester.pumpAndSettle();
        expect(find.text('Sem internet.'), findsNothing);
        expect(find.textContaining('Nenhuma saída'), findsOneWidget);
      },
    );
  }

  testWidgets('Pedir dados no WhatsApp só aparece na saída que pode pedir', (
    tester,
  ) async {
    await _abrir(tester, {
      '2026-12': _mes('2026-12', [
        _saida(5, '2026-12-29', '09:00', 'Rua das Palmeiras', podePedir: true),
      ]),
    });
    await tester.tap(find.byTooltip('Opções da saída'));
    await tester.pumpAndSettle();
    expect(find.text('Pedir dados no WhatsApp'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _abrir(tester, {
      '2026-12': _mes('2026-12', [
        _saida(5, '2026-12-29', '09:00', 'Rua das Palmeiras'),
      ]),
    });
    await tester.tap(find.byTooltip('Opções da saída'));
    await tester.pumpAndSettle();
    expect(find.text('Pedir dados no WhatsApp'), findsNothing);
  });

  testWidgets('pedido já enviado pede confirmação antes de reenviar', (
    tester,
  ) async {
    final fake = await _abrir(tester, {
      '2026-12': _mes('2026-12', [
        _saida(5, '2026-12-29', '09:00', 'Rua das Palmeiras', podePedir: true),
      ]),
    });
    fake.jaEnviado = true;
    await tester.tap(find.byTooltip('Opções da saída'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedir dados no WhatsApp'));
    await tester.pumpAndSettle();
    expect(fake.relatorios, [false]);
    expect(find.text('Pedido já enviado'), findsOneWidget);
    expect(find.textContaining('Já enviado a Ana Lima.'), findsOneWidget);

    await tester.tap(find.text('Enviar de novo'));
    await tester.pumpAndSettle();
    expect(fake.relatorios, [false, true]);
    expect(find.text('Pedido enviado pelo WhatsApp.'), findsOneWidget);
  });

  test('can_request_report é opcional e falso em servidor antigo', () {
    final antigo = _saida(1, '2026-12-29', '09:00', 'Praça');
    final novo = _saida(1, '2026-12-29', '09:00', 'Praça', podePedir: true);
    expect(FieldOuting.fromJson(antigo).canRequestReport, isFalse);
    expect(FieldOuting.fromJson(novo).canRequestReport, isTrue);
  });
}
