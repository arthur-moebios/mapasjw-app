// Capturas das telas de consulta: reuniões, assistência, cronômetros, pessoas.
// fl.sh test tool/capturas/campo_reunioes_test.dart --dart-define=CAPTURAS=...
import 'package:cartas/models/attendance.dart';
import 'package:cartas/models/mobile_models.dart';
import 'package:cartas/models/programacoes.dart';
import 'package:cartas/screens/attendance_screen.dart';
import 'package:cartas/screens/people_screen.dart';
import 'package:cartas/screens/programacoes_screen.dart';
import 'package:cartas/screens/timers_screen.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'capturar.dart';

final _prog = <String, dynamic>{
  'month': '2026-11',
  'previous_month': '2026-10',
  'next_month': '2026-12',
  'meetings': [
    {
      'id': 1,
      'type': 'meio_semana',
      'date': '2026-11-11',
      'time': '19:30',
      'weekly_reading': 'Isaías 1',
      'textbook_available': true,
      'parts': [
        {
          'id': 9,
          'order': 0,
          'section': 'inicio',
          'title': 'Cântico 12 e oração',
          'minutes': 5,
        },
        {
          'id': 10,
          'order': 1,
          'section': 'Tesouros da Palavra de Deus',
          'number': 1,
          'title': 'Jeová cuida do seu povo',
          'minutes': 10,
        },
        {
          'id': 11,
          'order': 2,
          'section': 'Faça seu melhor no ministério',
          'number': 4,
          'title': 'Iniciando conversas',
          'minutes': 3,
        },
        {
          'id': 12,
          'order': 3,
          'section': 'Nossa Vida Cristã',
          'number': 6,
          'title': 'Necessidades da congregação',
          'minutes': 15,
        },
      ],
      'assignments': [
        {'id': 100, 'part_id': 10, 'person': 'Bruno Reis', 'order': 1},
        {
          'id': 101,
          'part_id': 11,
          'room': 'Principal',
          'person': 'Ana Lima',
          'second_person': 'Clara Souza',
          'order': 1,
        },
        {
          'id': 103,
          'part_id': 11,
          'room': 'Sala B',
          'person': 'DAVI MOTA',
          'second_person': 'ELISA RAMOS',
          'order': 2,
        },
        {
          'id': 102,
          'part_id': null,
          'label': 'Presidente',
          'person': 'Bruno Reis',
        },
      ],
      'outside_talks': [],
    },
  ],
  'ava': [],
  'cleaning': [],
};

final _att = <String, dynamic>{
  'month': '2026-10',
  'previous_month': '2026-09',
  'next_month': '2026-11',
  'averages': [
    {
      'type': 'meio_semana',
      'label': 'Meio de semana',
      'meetings': 4,
      'average': 65,
      'in_person': 55,
      'zoom': 10,
    },
    {
      'type': 'fim_semana',
      'label': 'Fim de semana',
      'meetings': 4,
      'average': 82,
      'in_person': 70,
      'zoom': 12,
    },
    {'type': 'outra', 'label': 'Outra reunião', 'meetings': 0, 'average': null},
  ],
  'records': [
    {
      'id': 1,
      'date': '2026-10-14',
      'type': 'meio_semana',
      'type_label': 'Meio de semana',
      'in_person': 50,
      'zoom': 10,
      'total': 60,
    },
    {
      'id': 2,
      'date': '2026-10-18',
      'type': 'fim_semana',
      'type_label': 'Fim de semana',
      'in_person': 71,
      'zoom': 12,
      'total': 83,
      'note': 'Discurso especial',
    },
  ],
};

final _tim = <String, dynamic>{
  'available': true,
  'page': 1,
  'has_more': true,
  'days': [
    {
      'date': '2026-11-11',
      'type_label': 'Meio de semana',
      'rooms': [
        {
          'room': 'main',
          'label': 'Salão Principal',
          'total_planned_s': 600,
          'total_used_s': 645,
          'difference_s': 45,
          'measured_parts': 2,
          'total_parts': 2,
          'parts': [
            {
              'section': 'TESOUROS DA PALAVRA DE DEUS',
              'title': 'Jeová cuida do seu povo',
              'assignee': 'Bruno Reis',
              'planned_s': 300,
              'used_s': 280,
              'difference_s': -20,
            },
            {
              'section': 'NOSSA VIDA CRISTÃ',
              'title': 'Necessidades da congregação',
              'assignee': 'Ana Lima',
              'assistant': 'Clara Souza',
              'planned_s': 300,
              'used_s': 365,
              'difference_s': 65,
            },
          ],
        },
      ],
    },
  ],
};

class _Fake extends MobileAppController {
  _Fake(this.initial);
  final MobileAppState initial;
  @override
  Future<MobileAppState> build() async => initial;
  @override
  Future<ProgramacoesMonth> loadProgramacoes({
    required String type,
    String? month,
  }) async => ProgramacoesMonth.fromJson(_prog);
  @override
  Future<AttendanceMonth> loadAttendance({String? month}) async =>
      AttendanceMonth.fromJson(_att);
  @override
  Future<TimersPage> loadTimers({int page = 1}) async =>
      TimersPage.fromJson(_tim);
  @override
  Future<List<MobilePerson>> loadNativePeople() async => const [
    MobilePerson(
      id: 1,
      name: 'Ana Lima',
      email: 'ana@exemplo.test',
      profile: 'Administradora',
      isActive: true,
      isSelf: true,
    ),
    MobilePerson(
      id: 2,
      name: 'Bruno Reis',
      email: 'bruno@exemplo.test',
      profile: 'Dirigente',
      isActive: true,
      isSelf: false,
    ),
    MobilePerson(
      id: 3,
      name: 'Clara Souza',
      email: 'clara@exemplo.test',
      profile: 'Publicadora',
      isActive: false,
      isSelf: false,
    ),
  ];
}

Widget _tela(Widget screen) => ProviderScope(
  overrides: [
    mobileAppControllerProvider.overrideWith(
      () => _Fake(
        MobileAppState(
          canViewProgramacoes: true,
          canViewAttendance: true,
          canViewPeople: true,
          selectedCongregationId: 1,
        ),
      ),
    ),
  ],
  child: Consumer(
    builder: (context, ref, _) => ref
        .watch(mobileAppControllerProvider)
        .when(
          data: (_) => screen,
          error: (e, s) => Text('$e'),
          loading: () => const SizedBox.shrink(),
        ),
  ),
);

void main() {
  final telas = <String, Widget>{
    'reunioes': const ProgramacoesScreen(),
    'assistencia': const AttendanceScreen(),
    'cronometros': const TimersScreen(),
    'pessoas': const PeopleScreen(),
  };
  for (final e in telas.entries) {
    testWidgets('captura ${e.key}', (tester) async {
      await capturar(
        tester,
        'campo/${e.key}-390',
        _tela(e.value),
        antes: (t) async => t.pump(const Duration(milliseconds: 300)),
      );
    });
    testWidgets('captura ${e.key} 320 e 1,3x', (tester) async {
      await capturar(
        tester,
        'campo/${e.key}-320',
        _tela(e.value),
        size: const Size(320, 700),
      );
      await capturar(
        tester,
        'campo/${e.key}-390-x13',
        _tela(e.value),
        textScale: 1.3,
      );
    });
  }
  testWidgets('captura perfil de pessoa', (tester) async {
    await capturar(
      tester,
      'campo/pessoas-perfil-390',
      _tela(const PeopleScreen()),
      antes: (t) async {
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.text('Bruno Reis'));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
  });
}
