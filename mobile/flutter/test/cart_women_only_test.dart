import 'package:cartas/models/cart.dart';
import 'package:cartas/screens/cart_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Só nomes fictícios: o espelho deste app é público.

Map<String, dynamic> _shift(
  String key,
  String name, {
  int? womenOnly,
  String start = '09:00',
}) => {
  'key': key,
  'spot_id': 1,
  'spot': 'Praça Central',
  'type': 'tpe',
  'date': '2026-12-02',
  'start': start,
  'end': '11:00',
  'capacity': 2,
  'occupied': 1,
  'open_slots': 0,
  'state': 'cheio',
  'pending': 0,
  'people': [
    {'first_name': name},
  ],
  'women_only': ?womenOnly,
};

Map<String, dynamic> _calendar({bool withField = true}) => {
  'month': '2026-12',
  'previous_month': '2026-11',
  'next_month': '2027-01',
  'is_current_month': true,
  'has_shifts': true,
  'spots': [
    {'id': 1, 'name': 'Praça Central', 'type': 'tpe'},
  ],
  'days': [
    {
      'date': '2026-12-02',
      'in_month': true,
      'today': true,
      'past': false,
      'open_slots': 0,
      'shifts': [
        _shift('a', 'Bia Exemplo', womenOnly: withField ? 2 : null),
        _shift(
          'b',
          'Caio Exemplo',
          womenOnly: withField ? 0 : null,
          start: '12:00',
        ),
        _shift('c', 'Joana', womenOnly: withField ? 1 : null, start: '15:00'),
      ],
    },
    {
      'date': '2026-12-03',
      'in_month': true,
      'today': false,
      'past': false,
      'open_slots': 0,
      'shifts': [_shift('d', 'Davi Exemplo', womenOnly: withField ? 0 : null)],
    },
  ],
};

class _Fake extends MobileAppController {
  _Fake({this.stored = false, this.withField = true});

  final bool stored;
  final bool withField;
  final saved = <bool>[];

  @override
  Future<MobileAppState> build() async =>
      MobileAppState(canViewCart: true, selectedCongregationId: 17);

  @override
  Future<CartCalendar> loadCartCalendar({String? month, int? spotId}) async =>
      CartCalendar.fromJson(_calendar(withField: withField));

  @override
  Future<bool> loadCartWomenOnly() async => stored;

  @override
  Future<void> saveCartWomenOnly(bool enabled) async {
    saved.add(enabled);
  }
}

Future<void> _pump(WidgetTester tester, _Fake fake) async {
  tester.view.physicalSize = const Size(430, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [mobileAppControllerProvider.overrideWith(() => fake)],
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, child) => ref
              .watch(mobileAppControllerProvider)
              .when(
                data: (_) => const CartScreen(),
                error: (error, stackTrace) => Text('$error'),
                loading: () => const SizedBox.shrink(),
              ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('modelo', () {
    test('assento vazio (nome nulo) não vira "Sem nome"', () {
      String names(List<String?> people) => shiftNames(
        CartShift.fromJson({
          ..._shift('x', ''),
          'people': [
            for (final name in people) {'first_name': name},
          ],
        }),
      );
      expect(names(['Bia', null]), 'Bia');
      expect(names([null, null]), '');
    });

    test('women_only ausente (servidor antigo) vale 0', () {
      expect(CartShift.fromJson(const {'key': 'x'}).womenOnly, 0);
      expect(
        CartShift.fromJson(const {'key': 'x', 'women_only': null}).womenOnly,
        0,
      );
      expect(
        CartShift.fromJson(const {'key': 'x', 'women_only': 2}).womenOnly,
        2,
      );
    });

    test('selo: sozinha ou N mulheres', () {
      expect(womenOnlyLabel(1), 'sozinha');
      expect(womenOnlyLabel(2), '2 mulheres');
      expect(womenOnlyLabel(3), '3 mulheres');
    });

    test('contagem no período só considera dias do mês', () {
      final calendar = CartCalendar.fromJson(_calendar());
      expect(countWomenOnlyShifts(calendar.days), 2);
      expect(
        countWomenOnlyShifts(
          CartCalendar.fromJson(_calendar(withField: false)).days,
        ),
        0,
      );
    });

    test('a chave começa desligada e desligar desfaz o recorte', () {
      const initial = WomenOnlyView();
      expect(initial.enabled, isFalse);
      expect(initial.onlyThose, isFalse);

      final women = CartShift.fromJson(
        _shift('a', 'Bia Exemplo', womenOnly: 2),
      );
      final mixed = CartShift.fromJson(
        _shift('b', 'Caio Exemplo', womenOnly: 0),
      );

      // Desligada: nada muda, nem com o recorte pedido.
      expect(initial.highlights(women), isFalse);
      expect(initial.shows(mixed), isTrue);
      expect(initial.withOnlyThose(true).onlyThose, isFalse);

      final on = initial.withEnabled(true);
      expect(on.highlights(women), isTrue);
      expect(on.highlights(mixed), isFalse);
      expect(on.shows(mixed), isTrue);

      final narrowed = on.withOnlyThose(true);
      expect(narrowed.shows(women), isTrue);
      expect(narrowed.shows(mixed), isFalse);

      final off = narrowed.withEnabled(false);
      expect(off.enabled, isFalse);
      expect(off.onlyThose, isFalse);
      expect(off.shows(mixed), isTrue);
    });
  });

  group('calendário do Carrinho', () {
    testWidgets('desligada, a tela não muda', (tester) async {
      final fake = _Fake();
      await _pump(tester, fake);

      expect(find.text('Só mulheres'), findsOneWidget);
      expect(
        tester
            .widget<Switch>(find.byKey(const ValueKey('women-only-switch')))
            .value,
        isFalse,
      );
      expect(find.text('2 mulheres'), findsNothing);
      expect(find.text('sozinha'), findsNothing);
      expect(find.byKey(const ValueKey('women-only-count')), findsNothing);
      expect(find.text('Bia Exemplo'), findsOneWidget);
      expect(find.text('Caio Exemplo'), findsOneWidget);
    });

    testWidgets('ligada, destaca, conta e permite mostrar só esses', (
      tester,
    ) async {
      final fake = _Fake();
      await _pump(tester, fake);

      await tester.tap(find.byKey(const ValueKey('women-only-switch')));
      await tester.pumpAndSettle();
      expect(fake.saved, [true]);
      expect(find.text('2 mulheres'), findsOneWidget);
      expect(find.text('sozinha'), findsOneWidget);
      expect(
        find.text('2 turnos só com mulheres neste período'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.female_rounded), findsWidgets);
      // Sem recorte, os outros turnos continuam na lista.
      expect(find.text('Caio Exemplo'), findsOneWidget);
      expect(find.text('Davi Exemplo'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('women-only-filter')));
      await tester.pumpAndSettle();
      expect(find.text('Bia Exemplo'), findsOneWidget);
      expect(find.text('Joana'), findsOneWidget);
      expect(find.text('Caio Exemplo'), findsNothing);
      expect(find.text('Davi Exemplo'), findsNothing);

      // Desligar a chave volta tudo e lembra a escolha.
      await tester.tap(find.byKey(const ValueKey('women-only-switch')));
      await tester.pumpAndSettle();
      expect(fake.saved, [true, false]);
      expect(find.text('Caio Exemplo'), findsOneWidget);
      expect(find.text('Davi Exemplo'), findsOneWidget);
      expect(find.text('2 mulheres'), findsNothing);
    });

    testWidgets('lembra a chave ligada no aparelho', (tester) async {
      await _pump(tester, _Fake(stored: true));

      expect(
        tester
            .widget<Switch>(find.byKey(const ValueKey('women-only-switch')))
            .value,
        isTrue,
      );
      expect(find.text('2 mulheres'), findsOneWidget);
    });

    testWidgets('servidor antigo sem o campo: ligada, nenhum destaque', (
      tester,
    ) async {
      final fake = _Fake(withField: false);
      await _pump(tester, fake);

      await tester.tap(find.byKey(const ValueKey('women-only-switch')));
      await tester.pumpAndSettle();
      expect(
        find.text('Nenhum turno só com mulheres neste período'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('women-only-filter')), findsNothing);
      expect(find.text('sozinha'), findsNothing);
    });
  });
}
