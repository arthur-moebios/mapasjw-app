import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Fala com `mobile/e2e/servidor.py`: comanda o aparelho e lê o que o app enviou.
class Host {
  static const _base = 'http://127.0.0.1:8099/__host';
  static final List<String> falhas = [];

  static Future<Map<String, dynamic>> pedir(
    String acao, [
    Map<String, Object?> corpo = const {},
  ]) async {
    final cliente = HttpClient();
    try {
      final pedido = await cliente.postUrl(Uri.parse('$_base/$acao'));
      final bytes = utf8.encode(jsonEncode(corpo));
      pedido.headers.contentType = ContentType.json;
      pedido.contentLength = bytes.length;
      pedido.add(bytes);
      final resposta = await pedido.close();
      final texto = await resposta.transform(utf8.decoder).join();
      return Map<String, dynamic>.from(jsonDecode(texto) as Map);
    } finally {
      cliente.close();
    }
  }

  static Future<void> foto(String nome) async {
    await pedir('foto', {'nome': nome});
  }

  /// Anota um passo: a falha não interrompe o roteiro, mas reprova no fim.
  static Future<bool> conferir(
    String nome,
    bool ok, [
    String detalhe = '',
  ]) async {
    if (!ok) falhas.add(detalhe.isEmpty ? nome : '$nome ($detalhe)');
    await pedir('passo', {'nome': nome, 'ok': ok, 'detalhe': detalhe});
    return ok;
  }

  static Future<int> pontosRecebidos() async =>
      (await pedir('recebidos'))['total'] as int;

  static Future<void> terminar() async {
    await pedir('resultado', {'ok': falhas.isEmpty, 'falhas': falhas});
  }
}

/// Avança quadros até achar [alvo] (ou desistir): não usa pumpAndSettle porque
/// indicadores animados nunca "assentam".
Future<bool> esperar(
  WidgetTester tester,
  Finder alvo, {
  Duration limite = const Duration(seconds: 30),
}) async {
  final fim = DateTime.now().add(limite);
  while (DateTime.now().isBefore(fim)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (alvo.evaluate().isNotEmpty) return true;
  }
  return false;
}

/// Deixa o tempo real passar com a tela viva.
Future<void> passar(WidgetTester tester, Duration tempo) async {
  final fim = DateTime.now().add(tempo);
  while (DateTime.now().isBefore(fim)) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}
