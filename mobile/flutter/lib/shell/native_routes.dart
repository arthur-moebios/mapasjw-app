/// Registro das telas nativas: rota do site -> tela do app. O que não está
/// aqui abre no navegador do aparelho.
library;

import 'package:flutter/widgets.dart';

import '../features/my_group/my_group_screen.dart';
import '../features/profile/profile_screen.dart';
import '../screens/attendance_screen.dart';
import '../screens/by_id_screens.dart';
import '../screens/cart_assign_screen.dart';
import '../screens/cart_screen.dart';
import '../screens/casa_map_screen.dart';
import '../screens/circuit_overview_screen.dart';
import '../screens/designations_screen.dart';
import '../screens/field_locations_screen.dart';
import '../screens/field_outings_screen.dart';
import '../screens/field_public_view_screen.dart';
import '../screens/field_schedule_export_screen.dart';
import '../screens/follow_up_screen.dart';
import '../screens/letters_map_screen.dart';
import '../screens/letters_screen.dart';
import '../screens/my_cart_day_screen.dart';
import '../screens/people_screen.dart';
import '../screens/programacoes_screen.dart';
import '../screens/street_cards_screen.dart';
import '../screens/timers_screen.dart';

typedef _Build = Widget? Function(Map<String, String> params);

int? _id(Map<String, String> p, List<String> keys) {
  for (final k in keys) {
    final v = int.tryParse(p[k] ?? '');
    if (v != null) return v;
  }
  for (final v in p.values) {
    final n = int.tryParse(v);
    if (n != null) return n;
  }
  return null;
}

Widget? _streetCards(Map<String, String> p) => const StreetCardsScreen();
Widget? _people(Map<String, String> p) => const PeopleScreen();

final Map<String, _Build> _native = {
  'cartas.index': (p) => const LettersScreen(),
  'cartas.map': (p) => const LettersMapScreen(),
  'cartas.designacoes.designados': (p) => const DesignationsScreen(),
  'cartas.condominiums.show': (p) {
    final id = _id(p, ['condominium', 'condominio', 'id']);
    return id == null ? null : CondominiumByIdScreen(id: id);
  },
  'cartas.cec.cartoes.index': _streetCards,
  'cartas.cec.ruas.index': _streetCards,
  'cartas.cec.ruas.show': (p) {
    final id = _id(p, ['ruaCartao', 'id']);
    return id == null ? null : StreetCardByIdScreen(id: id);
  },
  'cartas.cec.mapa': (p) => const CasaMapScreen(),
  'cartas.cec.pontos.index': (p) => const CasaMapScreen(showPoints: true),
  'cartas.cec.aberto': (p) =>
      const FollowUpScreen(section: FollowUpSection.openCards),
  'cartas.cobertura.cec': (p) =>
      const FollowUpScreen(section: FollowUpSection.coverage),
  'cartas.cec.s13': (p) => const FollowUpScreen(section: FollowUpSection.s13),
  'cartas.pessoas.dirigentes': (p) =>
      const FollowUpScreen(section: FollowUpSection.leaders),
  'cartas.cec.calendario': (p) => const FieldOutingsScreen(),
  'cartas.cec.saidas.index': (p) =>
      const FieldOutingsScreen(initialView: OutingsView.list),
  'cartas.cec.exportar': (p) => const FieldScheduleExportScreen(),
  'cartas.cec.locais.index': (p) => const FieldLocationsScreen(),
  'cartas.cec.meu-grupo': (p) => const MyGroupScreen(),
  'cartas.campo': (p) => const FieldPublicViewScreen(),
  'cartas.tpl.index': (p) => const CartScreen(),
  'cartas.tpl.designar.dia': (p) => CartAssignScreen(initialDate: p['dia']),
  'cartas.meu-carrinho.conta': (p) => const MyCartDayScreen(),
  'cartas.prog.index': (p) => p['tipo'] == 'cronometro'
      ? const TimersScreen()
      : ProgramacoesScreen(initialType: p['tipo'] ?? 'reunioes'),
  'cartas.assistencia.index': (p) => const AttendanceScreen(),
  'cartas.users.index': _people,
  'cartas.pessoas.index': _people,
  'cartas.perfil': (p) => const ProfileScreen(),
  'cartas.superadmin.index': (p) => const CircuitOverviewScreen(),
};

/// Tela nativa da rota, ou null quando só existe no site.
Widget? nativeScreen(String route, Map<String, String> params) =>
    _native[route]?.call(params);

bool hasNativeScreen(String route, Map<String, String> params) =>
    nativeScreen(route, params) != null;
