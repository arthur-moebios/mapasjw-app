import 'package:cartas/screens/casa_map_screen.dart';
import 'package:cartas/screens/field_outings_screen.dart';
import 'package:cartas/screens/follow_up_screen.dart';
import 'package:cartas/screens/programacoes_screen.dart';
import 'package:cartas/shell/native_routes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// O que a tela mostra: o tipo e os parâmetros que mudam o conteúdo. Tela
/// nova com parâmetro precisa entrar aqui, senão duas rotas dela parecem iguais.
String _assinatura(Widget tela) => switch (tela) {
  FollowUpScreen(:final section) => 'FollowUpScreen/${section.name}',
  CasaMapScreen(:final showPoints) => 'CasaMapScreen/$showPoints',
  FieldOutingsScreen(:final initialView, :final initialSection) =>
    'FieldOutingsScreen/${initialView.name}/$initialSection',
  ProgramacoesScreen(:final initialType) => 'ProgramacoesScreen/$initialType',
  _ => tela.runtimeType.toString(),
};

void main() {
  // Itens do menu real do app, com os parâmetros que o servidor manda.
  const itens = <(String, Map<String, String>)>[
    ('cartas.index', {}),
    ('cartas.map', {}),
    ('cartas.designacoes.designados', {}),
    ('cartas.cec.aberto', {}),
    ('cartas.cec.ruas.index', {}),
    ('cartas.cec.mapa', {}),
    ('cartas.cec.calendario', {}),
    ('cartas.cec.saidas.index', {}),
    ('cartas.cec.s13', {}),
    ('cartas.cec.exportar', {}),
    ('cartas.cobertura.cec', {}),
    ('cartas.cec.pontos.index', {}),
    ('cartas.cec.locais.index', {}),
    ('cartas.tpl.index', {}),
    ('cartas.prog.index', {'tipo': 'reunioes'}),
    ('cartas.prog.index', {'tipo': 'cronometro'}),
    ('cartas.prog.index', {'tipo': 'ava'}),
    ('cartas.prog.index', {'tipo': 'weekend'}),
    ('cartas.prog.index', {'tipo': 'limpeza'}),
    ('cartas.assistencia.index', {}),
    ('cartas.pessoas.index', {}),
    ('cartas.pessoas.dirigentes', {}),
  ];

  test('itens do menu com tela nativa nunca repetem a mesma tela', () {
    final vistos = <String, String>{};
    for (final (rota, params) in itens) {
      final tela = nativeScreen(rota, params);
      if (tela == null) continue;
      final nome = params.isEmpty ? rota : '$rota $params';
      final assinatura = _assinatura(tela);
      final outro = vistos[assinatura];
      expect(
        outro,
        isNull,
        reason: '"$nome" abre a mesma tela de "$outro" ($assinatura)',
      );
      vistos[assinatura] = nome;
    }
    expect(vistos.length, greaterThan(15));
  });

  test('calendário, saídas e exportar abrem telas distintas', () {
    expect(
      _assinatura(nativeScreen('cartas.cec.calendario', {})!),
      isNot(_assinatura(nativeScreen('cartas.cec.saidas.index', {})!)),
    );
    expect(
      nativeScreen('cartas.cec.exportar', {})!.runtimeType,
      isNot(nativeScreen('cartas.cec.saidas.index', {})!.runtimeType),
    );
  });
}
