import 'package:cartas/features/street_segment/segment_math.dart';
import 'package:cartas/features/street_segment/street_segment_screen.dart';
import 'package:cartas/location/current_position.dart';
import 'package:cartas/location/location_access.dart';
import 'package:cartas/location/my_location.dart';
import 'package:cartas/location/ui/app_map.dart';
import 'package:cartas/location/ui/map_placeholder.dart';
import 'package:cartas/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'support/feature_harness.dart';

final List<StreetLine> _rua = [
  [const LatLng(-22.430, -43.130), const LatLng(-22.430, -43.120)],
];

class _Here extends CurrentPosition {
  _Here(this.at) : super(access: LocationAccess());
  final LatLng at;

  @override
  Future<Position> get() async => Position(
    latitude: at.latitude,
    longitude: at.longitude,
    timestamp: DateTime(2026, 12, 25),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

class _Opener extends ConsumerWidget {
  const _Opener(this.result);
  final ValueNotifier<SegmentChoice?> result;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: TextButton(
      key: const ValueKey('abrir'),
      onPressed: () async {
        result.value = await showStreetSegmentScreen(
          context,
          title: 'Trecho de Rua das Flores',
          lines: _rua,
        );
      },
      child: const Text('Abrir'),
    ),
  );
}

void main() {
  appMapPlaceholder = true;

  Future<ValueNotifier<SegmentChoice?>> open(
    WidgetTester tester, {
    LatLng? me,
  }) async {
    final result = ValueNotifier<SegmentChoice?>(null);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      featureApp(
        FakeServer((r) => (200, <String, Object?>{})),
        _Opener(result),
        overrides: [
          if (me != null) currentPositionProvider.overrideWithValue(_Here(me)),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('abrir')));
    await tester.pumpAndSettle();
    return result;
  }

  void tap(WidgetTester tester, LatLng at) =>
      tester.widget<AppMap>(find.byType(AppMap)).onTap!(at);

  AppButton use(WidgetTester tester) =>
      tester.widget<AppButton>(find.byKey(const ValueKey('trecho-usar')));

  testWidgets('toque marca A, depois B, mostra os metros e devolve o trecho', (
    tester,
  ) async {
    final result = await open(tester);
    expect(
      find.text('Toque na rua, no ponto A, onde o trecho começa.'),
      findsOneWidget,
    );
    expect(use(tester).onPressed, isNull);

    tap(tester, const LatLng(-22.4301, -43.1280));
    await tester.pump();
    expect(
      find.text('Agora toque no ponto B, onde o trecho termina.'),
      findsOneWidget,
    );

    tap(tester, const LatLng(-22.4299, -43.1260));
    await tester.pump();
    expect(find.textContaining('Trecho de cerca de 206 m'), findsOneWidget);
    expect(use(tester).onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey('trecho-usar')));
    await tester.pumpAndSettle();
    expect(result.value!.meters, 206);
    expect(result.value!.a.longitude, closeTo(-43.128, 1e-6));
    expect(result.value!.b.longitude, closeTo(-43.126, 1e-6));
  });

  testWidgets('toque longe da rua avisa e não marca nada', (tester) async {
    await open(tester);
    tap(tester, const LatLng(-22.40, -43.10));
    await tester.pump();
    expect(find.text('Toque sobre a rua (ou bem perto dela).'), findsOneWidget);
    expect(use(tester).onPressed, isNull);
  });

  testWidgets('pontos muito perto: B é descartado com aviso', (tester) async {
    await open(tester);
    tap(tester, const LatLng(-22.430, -43.1280));
    tap(tester, const LatLng(-22.430, -43.12799));
    await tester.pump();
    expect(find.textContaining('muito perto'), findsOneWidget);
    expect(use(tester).onPressed, isNull);
  });

  testWidgets('Refazer limpa, e um terceiro toque recomeça em A', (
    tester,
  ) async {
    await open(tester);
    tap(tester, const LatLng(-22.430, -43.128));
    tap(tester, const LatLng(-22.430, -43.126));
    tap(tester, const LatLng(-22.430, -43.124));
    await tester.pump();
    expect(
      find.text('Agora toque no ponto B, onde o trecho termina.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Refazer'));
    await tester.pump();
    expect(
      find.text('Toque na rua, no ponto A, onde o trecho começa.'),
      findsOneWidget,
    );
  });

  testWidgets('"Estou aqui" usa a minha posição como A e depois como B', (
    tester,
  ) async {
    await open(tester, me: const LatLng(-22.4001, -43.1280));
    // Longe da rua: avisa a distância.
    await tester.tap(find.text('Estou aqui'));
    await tester.pumpAndSettle();
    expect(find.textContaining('da rua'), findsOneWidget);
  });

  testWidgets('"Estou aqui" na rua marca o ponto', (tester) async {
    await open(tester, me: const LatLng(-22.43005, -43.1280));
    await tester.tap(find.text('Estou aqui'));
    await tester.pumpAndSettle();
    expect(
      find.text('Agora toque no ponto B, onde o trecho termina.'),
      findsOneWidget,
    );
  });
}
