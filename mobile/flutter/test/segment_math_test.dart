import 'package:cartas/features/street_segment/segment_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

// Valores de referência gerados por App\Services\CasaEmCasa\TrechoDeRua (PHP)
// com esta mesma rua fictícia, para provar que o app e o servidor concordam.
final List<StreetLine> _rua = [
  [
    const LatLng(-22.430, -43.130),
    const LatLng(-22.430, -43.125),
    const LatLng(-22.432, -43.122),
  ],
  [const LatLng(-22.434, -43.121), const LatLng(-22.438, -43.118)],
];

void main() {
  test('grudar dá a mesma posição, distância e ponto do servidor', () {
    final g = snapToStreet(_rua, -22.4302, -43.1272)!;
    expect(g.m, closeTo(288.1146537767509, 1e-6));
    expect(g.dist, closeTo(22.107999999948476, 1e-6));
    expect(g.point.latitude, closeTo(-22.43, 1e-9));
    expect(g.point.longitude, closeTo(-43.1272, 1e-9));

    final h = snapToStreet(_rua, -22.436, -43.1190)!;
    expect(h.m, closeTo(1193.2279900633057, 1e-6));
    expect(h.dist, closeTo(42.18413480994457, 1e-6));
    expect(h.point.latitude, closeTo(-22.436218449286727, 1e-9));
    expect(h.point.longitude, closeTo(-43.11933616303496, 1e-9));
  });

  test('toque longe da rua grudaria, mas passa de 80 m', () {
    final g = snapToStreet(_rua, -22.40, -43.10)!;
    expect(g.dist, closeTo(4194.2237822698635, 1e-6));
    expect(g.dist > segmentMaxSnapMeters, isTrue);
    expect(
      () => calculateSegment(
        _rua,
        const LatLng(-22.40, -43.10),
        const LatLng(-22.4302, -43.1272),
      ),
      throwsA(isA<SegmentException>()),
    );
  });

  test('comprimento total da rua', () {
    expect(streetLength(_rua), closeTo(1433.4385596756, 1e-6));
  });

  test(
    'calcular devolve metros, intervalo, linhas cortadas e pontos grudados',
    () {
      final c = calculateSegment(
        _rua,
        const LatLng(-22.4302, -43.1272),
        const LatLng(-22.436, -43.1190),
      );
      expect(c.startM, 288);
      expect(c.endM, 1193);
      expect(c.meters, 905);
      expect(c.totalM, 1433);
      expect(c.a.longitude, closeTo(-43.1272, 1e-9));
      expect(c.b.latitude, closeTo(-22.436218449286727, 1e-9));
      expect(c.lines, hasLength(2));
      expect(c.lines[0], hasLength(3));
      expect(c.lines[0][0].latitude, closeTo(-22.43, 1e-9));
      expect(c.lines[0][0].longitude, closeTo(-43.1272, 1e-9));
      expect(c.lines[1][0].latitude, closeTo(-22.434, 1e-9));
      expect(c.lines[1][1].latitude, closeTo(-22.436218449286727, 1e-9));
      expect(c.lines[1][1].longitude, closeTo(-43.11933616303496, 1e-9));
      expect(c.intervals, hasLength(1));
    },
  );

  test('cortar troca a ordem e corta no meio de um segmento', () {
    final a = cutStreet(_rua, 100, 700);
    final b = cutStreet(_rua, 700, 100);
    expect(a, hasLength(1));
    expect(a[0], hasLength(3));
    expect(a[0][0].longitude, closeTo(-43.12902816606903, 1e-9));
    expect(a[0][2].latitude, closeTo(-22.430977144723286, 1e-9));
    expect(a[0][2].longitude, closeTo(-43.12353428291507, 1e-9));
    expect(b[0][2].longitude, a[0][2].longitude);
  });

  test('trecho curto demais é recusado como no servidor', () {
    expect(
      () => calculateSegment(
        _rua,
        const LatLng(-22.4302, -43.1272),
        const LatLng(-22.4302, -43.12721),
      ),
      throwsA(
        isA<SegmentException>().having(
          (e) => e.message,
          'message',
          contains('curto demais'),
        ),
      ),
    );
  });

  test('linesOfSegment refaz as linhas de um trecho já escolhido', () {
    final r = linesOfSegment(
      _rua,
      const LatLng(-22.4302, -43.1272),
      const LatLng(-22.436, -43.1190),
    );
    expect(r.meters, 905);
    expect(r.lines, hasLength(2));
  });

  test('metros em texto', () {
    expect(formatSegmentMeters(219.6), '220 m');
    expect(formatSegmentMeters(1234), '1,2 km');
  });

  test('cobertura une intervalos e aceita falta pequena', () {
    final a = segmentCoverage(1000, [(0, 400), (300, 600), (900, 990)]);
    expect(a.covered, 690);
    expect(a.complete, isFalse);
    final b = segmentCoverage(1000, [(0, 500), (500, 990)]);
    expect(b.covered, 990);
    expect(b.complete, isTrue);
  });

  group('caminho pela rua (mesmos casos de CecTrechoTest)', () {
    // Segmentos gravados fora de ordem, um invertido e uma ramificação.
    const lng = -43.1270;
    final linhas = <StreetLine>[
      [const LatLng(-22.4230, lng), const LatLng(-22.4250, lng)],
      [const LatLng(-22.4190, lng), const LatLng(-22.4170, lng)],
      [const LatLng(-22.4190, lng), const LatLng(-22.4230, lng)],
      [const LatLng(-22.4210, lng), const LatLng(-22.4210, -43.1260)],
    ];

    test('segue a rua entre os pontos, não as pontas da cadeia', () {
      final c = calculateSegment(
        linhas,
        const LatLng(-22.4240, lng),
        const LatLng(-22.4180, lng),
      );
      expect(c.meters, closeTo(663, 3));
      expect(c.lines, hasLength(1));
      final lats = c.lines[0].map((p) => p.latitude);
      expect(
        lats.reduce((a, b) => a < b ? a : b),
        closeTo(-22.4240, 1e-5),
      );
      expect(
        lats.reduce((a, b) => a > b ? a : b),
        closeTo(-22.4180, 1e-5),
      );
      expect(c.startM, 0);
      expect(c.endM, 884);
      expect(c.intervals, hasLength(3));
      expect(
        segmentCoverage(c.totalM.toDouble(), c.intervals).complete,
        isFalse,
      );
    });

    test('trecho que entra pela ramificação', () {
      final c = calculateSegment(
        linhas,
        const LatLng(-22.4210, -43.1262),
        const LatLng(-22.4225, lng),
      );
      expect(c.meters, closeTo(82 + 166, 4));
      expect(c.lines, hasLength(1));
      expect(c.lines[0], hasLength(3));
      expect(c.startM, 663);
      expect(c.endM, 967);
    });

    test('dois trechos que se completam somam a rua sem contar em dobro', () {
      final tres = linhas.sublist(0, 3);
      final a = calculateSegment(
        tres,
        const LatLng(-22.4170, lng),
        const LatLng(-22.4212, lng),
      );
      final b = calculateSegment(
        tres,
        const LatLng(-22.4208, lng),
        const LatLng(-22.4250, lng),
      );
      final cob = segmentCoverage(a.totalM.toDouble(), [
        ...a.intervals,
        ...b.intervals,
      ]);
      expect(cob.complete, isTrue);
    });

    test('linesOfSegment usa o mesmo caminho', () {
      final r = linesOfSegment(
        linhas,
        const LatLng(-22.4240, lng),
        const LatLng(-22.4180, lng),
      );
      expect(r.meters, closeTo(663, 3));
      expect(r.lines, hasLength(1));
    });
  });
}
