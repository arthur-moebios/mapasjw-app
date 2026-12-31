import 'package:cartas/location/current_position.dart';
import 'package:cartas/location/location_access.dart';
import 'package:cartas/location/my_location.dart';
import 'package:cartas/location/ui/app_map.dart';
import 'package:cartas/models/field_public_view.dart';
import 'package:cartas/screens/field_public_view_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_geolocator.dart';

// Só nomes e endereços fictícios: o espelho deste app é público.

Map<String, dynamic> _outing(
  int id,
  String date, {
  String? time = '09:00',
  bool cancelled = false,
  bool withMap = true,
  String? link = 'https://www.google.com/maps?q=-22.5,-43.1',
  List<Map<String, dynamic>>? nearby,
}) => {
  'id': id,
  'date': date,
  'time': time,
  'cancelled': cancelled,
  'address': 'Rua das Flores, 100',
  'reference': 'Praça Fictícia',
  'latitude': withMap ? -22.5 : null,
  'longitude': withMap ? -43.1 : null,
  'maps_link': link,
  'leader': 'Irmão Fictício',
  'groups': ['Todos os grupos'],
  'note': 'Levar água',
  'nearby_points': ?nearby,
};

Map<String, dynamic> _point(
  String address,
  String type, {
  String color = '#b3261e',
  String? note,
}) => {
  'latitude': -22.501,
  'longitude': -43.101,
  'type': type,
  'color': color,
  'icon': null,
  'image_url': null,
  'address': address,
  'title': null,
  'note': note,
};

Map<String, dynamic> _view({
  bool notice = false,
  Map<String, dynamic>? featured,
  List<Map<String, dynamic>>? upcoming,
}) => {
  'congregation_id': 12,
  'today': '2026-12-02',
  'upcoming_notice': notice,
  'featured': featured,
  'upcoming': upcoming ?? [],
};

class _Fake extends MobileAppController {
  _Fake(this.json, {this.error});

  final Map<String, dynamic>? json;
  final Object? error;

  @override
  Future<MobileAppState> build() async =>
      MobileAppState(canViewFieldView: true, selectedCongregationId: 12);

  @override
  Future<void> ensureMapsConfigured() async {}

  @override
  Future<FieldPublicView> loadFieldPublicView() async {
    if (error != null) throw error!;
    return FieldPublicView.fromJson(json!);
  }
}

final _geo = FakeGeolocator();
final _access = LocationAccess(
  geolocator: _geo,
  isIOS: false,
  isAndroid: false,
  checkTimeout: const Duration(milliseconds: 80),
  requestTimeout: const Duration(milliseconds: 150),
);

Future<void> _pump(WidgetTester tester, _Fake fake) async {
  tester.view.physicalSize = const Size(430, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        mobileAppControllerProvider.overrideWith(() => fake),
        locationAccessProvider.overrideWithValue(_access),
        currentPositionProvider.overrideWithValue(
          CurrentPosition(access: _access, geolocator: _geo),
        ),
      ],
      child: MaterialApp(
        // Sem animações: o esqueleto do mapa pulsa para sempre e travaria o settle.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Consumer(
          builder: (context, ref, child) => ref
              .watch(mobileAppControllerProvider)
              .when(
                data: (_) => const Scaffold(body: FieldPublicViewScreen()),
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
    test('pontos perto: lê os válidos e tolera servidor antigo', () {
      final novo = FieldPublicOuting.fromJson(
        _outing(
          1,
          '2026-12-02',
          nearby: [
            _point('Rua do Sol, 6 - Centro', 'Não bater', note: 'Cão'),
            {'address': 'sem coordenadas', 'type': 'X'},
          ],
        ),
      );
      expect(novo.nearbyPoints, hasLength(1));
      expect(novo.nearbyPoints.single.type, 'Não bater');
      expect(novo.nearbyPoints.single.note, 'Cão');
      expect(novo.nearbyPoints.single.color, '#b3261e');
      expect(
        FieldPublicOuting.fromJson(_outing(2, '2026-12-02')).nearbyPoints,
        isEmpty,
      );
    });

    test('analisa a saída em destaque e as próximas', () {
      final view = FieldPublicView.fromJson(
        _view(
          featured: _outing(301, '2026-12-02'),
          upcoming: [_outing(301, '2026-12-02'), _outing(302, '2026-12-09')],
        ),
      );
      expect(view.congregationId, 12);
      expect(view.today, '2026-12-02');
      expect(view.upcomingNotice, isFalse);
      final featured = view.featured!;
      expect(featured.id, 301);
      expect(featured.time, '09:00');
      expect(featured.address, 'Rua das Flores, 100');
      expect(featured.reference, 'Praça Fictícia');
      expect(featured.leader, 'Irmão Fictício');
      expect(featured.groups, ['Todos os grupos']);
      expect(featured.note, 'Levar água');
      expect(featured.latitude, -22.5);
      expect(featured.cancelled, isFalse);
      expect(featured.dateLabel, 'Quarta-feira, 2 de dezembro de 2026');
      // A saída em destaque não se repete na lista.
      expect(view.others.map((o) => o.id), [302]);
    });

    test('tolera campos nulos, vazio e featured nulo', () {
      final empty = FieldPublicView.fromJson(_view());
      expect(empty.isEmpty, isTrue);
      expect(empty.others, isEmpty);
      expect(FieldPublicView.fromJson(const {}).isEmpty, isTrue);

      final bare = FieldPublicOuting.fromJson({
        'id': 1,
        'date': '2026-12-02',
        'time': null,
        'address': null,
        'groups': null,
      });
      expect(bare.time, isNull);
      expect(bare.address, isNull);
      expect(bare.groups, isEmpty);
      expect(bare.mapUri, isNull);
    });

    test('upcoming_notice marca a próxima saída futura', () {
      final view = FieldPublicView.fromJson(
        _view(notice: true, featured: _outing(310, '2026-12-16')),
      );
      expect(view.upcomingNotice, isTrue);
      expect(view.featured?.id, 310);
    });

    test('mapa: link do servidor, senão coordenadas, senão nada', () {
      final withLink = FieldPublicOuting.fromJson(_outing(1, '2026-12-02'));
      expect(
        withLink.mapUri.toString(),
        'https://www.google.com/maps?q=-22.5,-43.1',
      );

      final coordsOnly = FieldPublicOuting.fromJson(
        _outing(1, '2026-12-02', link: null),
      );
      expect(coordsOnly.mapUri?.host, 'www.google.com');
      expect(coordsOnly.mapUri?.queryParameters['query'], '-22.5,-43.1');

      // Link que não é web não é aberto; sem coordenadas, sem mapa.
      final unsafe = FieldPublicOuting.fromJson(
        _outing(1, '2026-12-02', link: 'javascript:alert(1)', withMap: false),
      );
      expect(unsafe.mapUri, isNull);
    });

    test('quem usa a tela só leitura', () {
      expect(
        usesFieldPublicView(canViewFieldView: true, canViewFieldOutings: false),
        isTrue,
      );
      expect(
        usesFieldPublicView(canViewFieldView: true, canViewFieldOutings: true),
        isFalse,
      );
      expect(
        usesFieldPublicView(
          canViewFieldView: false,
          canViewFieldOutings: false,
        ),
        isFalse,
      );
      expect(const MobileAppState().canViewFieldView, isFalse);
    });
  });

  group('tela Campo só leitura', () {
    testWidgets('mostra o destaque e as próximas saídas', (tester) async {
      final launched = <Uri>[];
      final previous = fieldMapLauncher;
      fieldMapLauncher = (uri) async {
        launched.add(uri);
        return true;
      };
      addTearDown(() => fieldMapLauncher = previous);

      await _pump(
        tester,
        _Fake(
          _view(
            featured: _outing(301, '2026-12-02', withMap: false),
            upcoming: [
              _outing(301, '2026-12-02', withMap: false),
              _outing(302, '2026-12-09', time: '08:30', cancelled: true),
            ],
          ),
        ),
      );

      expect(find.text('Quarta-feira, 2 de dezembro de 2026'), findsOneWidget);
      expect(find.text('09:00'), findsOneWidget);
      expect(find.text('Rua das Flores, 100'), findsOneWidget);
      expect(find.text('Ref.: Praça Fictícia'), findsOneWidget);
      // Dirigente do destaque e da saída da lista.
      expect(find.text('Irmão Fictício'), findsNWidgets(2));
      expect(find.text('Todos os grupos'), findsOneWidget);
      expect(find.text('Levar água'), findsOneWidget);
      expect(find.text('Próxima saída'), findsNothing);
      expect(find.text('PRÓXIMAS SAÍDAS'), findsOneWidget);
      // A saída cancelada da lista leva o selo, sem botão de mapa.
      expect(find.text('Cancelada'), findsOneWidget);

      await tester.tap(find.text('Como chegar'));
      await tester.pump();
      expect(
        launched.single.toString(),
        'https://www.google.com/maps?q=-22.5,-43.1',
      );
    });

    testWidgets('com posição mostra o mapa pequeno e o Como chegar', (
      tester,
    ) async {
      await _pump(
        tester,
        _Fake(
          _view(
            featured: _outing(301, '2026-12-02'),
            upcoming: [_outing(302, '2026-12-09')],
          ),
        ),
      );

      expect(find.byType(AppMap), findsOneWidget);
      // Destaque e saída da lista levam "Como chegar".
      expect(find.text('Como chegar'), findsOneWidget);
      expect(find.byTooltip('Como chegar'), findsOneWidget);
    });

    testWidgets('destaque lista os pontos marcados perto, com crachá', (
      tester,
    ) async {
      await _pump(
        tester,
        _Fake(
          _view(
            featured: _outing(
              301,
              '2026-12-02',
              nearby: [
                _point('Rua do Sol, 6 - Centro', 'Não bater', note: 'Cão'),
                _point('Rua da Lua, 7 - Centro', 'Salão do Reino'),
              ],
            ),
          ),
        ),
      );

      expect(find.text('MARCADOS PERTO DESTA SAÍDA'), findsOneWidget);
      expect(find.text('Rua do Sol, 6 - Centro'), findsOneWidget);
      expect(find.text('Cão'), findsOneWidget);
      expect(find.text('NÃO BATER'), findsOneWidget);
      expect(find.text('SALÃO DO REINO'), findsOneWidget);
    });

    testWidgets('mapa da saída seguinte só nasce ao tocar em Ver mapa', (
      tester,
    ) async {
      await _pump(
        tester,
        _Fake(
          _view(
            featured: _outing(301, '2026-12-02'),
            upcoming: [
              _outing(
                302,
                '2026-12-09',
                nearby: [_point('Rua da Lua, 7 - Centro', 'Não bater')],
              ),
            ],
          ),
        ),
      );

      expect(find.byType(AppMap), findsOneWidget);
      expect(find.text('Rua da Lua, 7 - Centro'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('ver-mapa-302')));
      await tester.pumpAndSettle();
      expect(find.byType(AppMap), findsNWidgets(2));
      expect(find.text('Rua da Lua, 7 - Centro'), findsOneWidget);
      expect(find.text('Ocultar mapa'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('ver-mapa-302')));
      await tester.pumpAndSettle();
      expect(find.byType(AppMap), findsOneWidget);
    });

    testWidgets('cancelada em destaque leva o selo e some o botão de mapa', (
      tester,
    ) async {
      await _pump(
        tester,
        _Fake(_view(featured: _outing(301, '2026-12-02', cancelled: true))),
      );

      expect(find.text('Cancelada'), findsOneWidget);
      expect(find.text('Como chegar'), findsNothing);
    });

    testWidgets('upcoming_notice mostra o aviso Próxima saída', (tester) async {
      await _pump(
        tester,
        _Fake(_view(notice: true, featured: _outing(310, '2026-12-16'))),
      );

      expect(find.text('Próxima saída'), findsOneWidget);
      expect(find.text('Quarta-feira, 16 de dezembro de 2026'), findsOneWidget);
    });

    testWidgets('sem saída mostra o estado vazio', (tester) async {
      await _pump(tester, _Fake(_view()));

      expect(
        find.text('Nenhuma saída marcada para esta semana'),
        findsOneWidget,
      );
      expect(find.text('Como chegar'), findsNothing);
    });

    testWidgets('erro 403 mostra a mensagem e tentar novamente', (
      tester,
    ) async {
      final request = RequestOptions(path: '/mobile/field-outings/public-view');
      await _pump(
        tester,
        _Fake(
          null,
          error: DioException(
            requestOptions: request,
            response: Response<Object?>(
              requestOptions: request,
              statusCode: 403,
              data: {'message': 'Você não tem acesso ao campo.'},
            ),
          ),
        ),
      );

      expect(find.text('Você não tem acesso ao campo.'), findsOneWidget);
      expect(find.text('Tentar de novo'), findsOneWidget);
    });
  });
}
