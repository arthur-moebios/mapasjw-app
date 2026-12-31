import 'dart:io';

import 'package:cartas/location/distance.dart';
import 'package:cartas/location/my_location.dart';
import 'package:cartas/main.dart' as app;
import 'package:cartas/shell/app_shell.dart';
import 'package:cartas/state/mobile_app_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:latlong2/latlong.dart';

import 'host.dart';

Finder _chave(String k) => find.byKey(ValueKey(k));

/// O app inteiro num aparelho simulado: navegação do visual novo e todas as
/// interações com localização, com GPS em movimento e internet caindo.
Future<void> main() async {
  // Depois do roteiro, `e2e/depois.py` reabre o app sem o roteiro.
  final fase = (await Host.pedir('fase'))['fase'];
  if (fase == 'normal') return app.main();

  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('app inteiro', (tester) async {
    late ProviderContainer dados;
    MobileAppState estado() =>
        dados.read(mobileAppControllerProvider).requireValue;

    Future<bool> tocar(Finder alvo, String nome) async {
      if (!await esperar(tester, alvo, limite: const Duration(seconds: 15))) {
        await Host.conferir('achar $nome', false);
        await Host.foto('nao-achei-$nome');
        return false;
      }
      try {
        await tester.ensureVisible(alvo.last);
      } on Object {
        // Fora de lista rolável: já está à vista.
      }
      await passar(tester, const Duration(milliseconds: 500));
      await tester.tap(alvo.last, warnIfMissed: false);
      await passar(tester, const Duration(milliseconds: 1100));
      return true;
    }

    /// Desce a lista (pela margem, longe do mapa) até o alvo aparecer.
    Future<void> rolarAte(Finder alvo) async {
      for (var i = 0; i < 12 && alvo.evaluate().isEmpty; i++) {
        final tela = tester.view.physicalSize / tester.view.devicePixelRatio;
        await tester.dragFrom(
          Offset(6, tela.height * .62),
          const Offset(0, -260),
        );
        await passar(tester, const Duration(milliseconds: 500));
      }
    }

    Future<void> voltar() async {
      final botao = find.byTooltip('Voltar');
      if (botao.evaluate().isEmpty) return;
      await tester.tap(botao.last, warnIfMissed: false);
      await passar(tester, const Duration(seconds: 1));
    }

    Future<void> etapa(String nome, Future<void> Function() corpo) async {
      try {
        await corpo();
      } on Object catch (erro, pilha) {
        debugPrint('ETAPA $nome: $erro\n$pilha');
        await Host.conferir(
          '$nome sem exceção',
          false,
          '$erro'.split('\n').first,
        );
        await Host.foto('erro-$nome');
      }
    }

    Future<bool> iniciarTrajeto() async {
      await tocar(_chave('aba-centro'), 'botão Novo');
      await tocar(find.text('Registrar trajeto'), 'Registrar trajeto');
      await tocar(_chave('trajeto-iniciar'), 'Iniciar trajeto');
      final explicacao = _chave('trajeto-explicacao-seguir');
      if (explicacao.evaluate().isNotEmpty) {
        await Host.foto('12-trajeto-explicacao');
        await tocar(explicacao, 'seguir na explicação');
      }
      await esperar(
        tester,
        _chave('trajeto-encerrar'),
        limite: const Duration(seconds: 25),
      );
      return estado().isTracking;
    }

    try {
      await const FlutterSecureStorage().write(
        key: 'mapasjw_access_token',
        value: 'token-ficticio',
      );
      await Host.pedir('local', {'leste': 0, 'norte': 0});
      await app.main();

      await etapa('casca', () async {
        await Host.conferir(
          'casca nova abriu',
          await esperar(tester, _chave('aba-inicio')),
        );
        dados = ProviderScope.containerOf(
          tester.element(find.byType(AppShell)),
        );
        await passar(tester, const Duration(seconds: 4));
        await Host.foto('01-inicio');
        // Registrar trajeto em destaque, logo abaixo de Hoje.
        final trajeto = _chave('atalho-trajeto');
        for (var i = 0; i < 8 && trajeto.hitTestable().evaluate().isEmpty; i++) {
          await tester.drag(
            find.byType(Scrollable).hitTestable().first,
            const Offset(0, -180),
          );
          await passar(tester, const Duration(milliseconds: 400));
        }
        await Host.conferir(
          'trajeto em destaque no Início',
          trajeto.hitTestable().evaluate().isNotEmpty &&
              find.textContaining('Sua saída das 09:00').evaluate().isNotEmpty,
        );
        await Host.foto('01b-inicio-trajeto');
        await tocar(_chave('aba-modulos'), 'aba Módulos');
        await Host.foto('02-modulos');
        await tocar(_chave('aba-centro'), 'botão Novo');
        await Host.foto('03-novo');
        await tester.tapAt(const Offset(200, 80));
        await passar(tester, const Duration(seconds: 1));
        await tocar(_chave('aba-vaga'), 'aba Pendências');
        await Host.foto('04-pendencias');
        await tocar(_chave('aba-conta'), 'aba Conta');
        await Host.foto('05-conta');
      });

      await etapa('mapa', () async {
        await tocar(_chave('aba-modulos'), 'aba Módulos');
        await tocar(_chave('modulo-casa'), 'Casa em casa');
        await passar(tester, const Duration(seconds: 2));
        await Host.foto('06-casa-em-casa');
        await tocar(_chave('titulo-secao'), 'título da seção');
        await Host.foto('07-secoes');
        await tocar(_chave('secao-cartas.cec.mapa'), 'seção Mapa');
        await passar(tester, const Duration(seconds: 7));
        await Host.foto('08-mapa');
        await Host.pedir('local', {'leste': 210, 'norte': 60});
        await passar(tester, const Duration(seconds: 2));
        await tocar(_chave('mapa-localizar'), 'onde estou');
        await passar(tester, const Duration(seconds: 6));
        final onde = dados.read(myLocationProvider).position;
        await Host.conferir(
          'o mapa achou minha posição',
          onde != null && (onde.latitude + 15.78946).abs() < 0.001,
          '$onde',
        );
        await Host.foto('09-mapa-onde-estou');
        await Host.pedir('andar', {
          'velocidade': 6,
          'pontos': [
            [210, 60],
            [420, 60],
          ],
        });
        await passar(tester, const Duration(seconds: 16));
        final depois = dados.read(myLocationProvider).position;
        final gps = await Host.pedir('onde');
        final real = LatLng(
          (gps['lat'] as num).toDouble(),
          (gps['lng'] as num).toDouble(),
        );
        // O GPS segue andando entre a leitura e a pergunta: folga de 30 m.
        await Host.conferir(
          'a posição acompanha o movimento',
          onde != null &&
              depois != null &&
              distanceBetween(onde, depois) > 6 &&
              distanceBetween(depois, real) < 30,
          depois == null || onde == null
              ? 'sem posição'
              : 'andou ${distanceBetween(onde, depois).round()} m, '
                    'a ${distanceBetween(depois, real).round()} m do GPS',
        );
        await Host.foto('10-mapa-seguindo');
        await Host.pedir('parar');

        // Marca um ponto onde a pessoa está, logo depois de ela mudar de lugar.
        await Host.pedir('local', {'leste': 60, 'norte': 110});
        await passar(tester, const Duration(seconds: 5));
        await tocar(find.text('Marcar aqui'), 'Marcar aqui');
        await tocar(_chave('map-point-type-2'), 'tipo Casa vazia');
        await Host.foto('10b-marcar-aqui');
        await rolarAte(_chave('map-point-save'));
        await tocar(_chave('map-point-save'), 'salvar ponto');
        await passar(tester, const Duration(seconds: 3));
        final marcados =
            (await Host.pedir('recebidos'))['marcados'] as List<dynamic>;
        final ponto = marcados.isEmpty ? null : marcados.first as Map;
        // 1 m = 0,000009°: aceita até 20 m de folga.
        await Host.conferir(
          'Marcar aqui gravou onde eu estava',
          ponto != null &&
              ((ponto['latitude'] as num) + 15.789005).abs() < .0002 &&
              ((ponto['longitude'] as num) + 47.88944).abs() < .0002,
          '$ponto',
        );
        await Host.foto('10c-ponto-no-mapa');
      });

      // Cada item do menu tem a sua tela: Calendário, Saídas e Exportar
      // programação já caíram na mesma.
      await etapa('campo', () async {
        Future<void> secao(String rota, String foto) async {
          await tocar(_chave('titulo-secao'), 'título da seção');
          await tocar(_chave('secao-$rota'), 'seção $rota');
          await passar(tester, const Duration(seconds: 3));
          await Host.foto(foto);
        }

        final agora = DateTime.now().toIso8601String().substring(0, 10);
        final diaNoMes = _chave('dia-$agora');
        final exportar = find.text('Compartilhar PDF');
        await secao('cartas.cec.calendario', '10d-calendario');
        await Host.conferir(
          'Calendário abre o mês',
          diaNoMes.evaluate().isNotEmpty && exportar.evaluate().isEmpty,
        );
        await secao('cartas.cec.saidas.index', '10e-saidas');
        await Host.conferir(
          'Saídas abre em lista',
          diaNoMes.evaluate().isEmpty &&
              find.text('Praça Central').evaluate().isNotEmpty,
        );
        await secao('cartas.cec.exportar', '10f-exportar');
        await rolarAte(exportar);
        await Host.conferir(
          'Exportar programação abre a exportação',
          exportar.evaluate().isNotEmpty && diaNoMes.evaluate().isEmpty,
        );
        await Host.foto('10g-exportar-fim');
      });

      await etapa('grupo', () async {
        await tocar(_chave('aba-inicio'), 'aba Início');
        await tocar(_chave('atalho-grupo'), 'atalho do grupo');
        await passar(tester, const Duration(seconds: 5));
        await Host.foto('11a-meu-grupo');
        final rua = _chave('grupo-rua-11-0');
        await rolarAte(rua);
        await tocar(rua, 'rua 1 do cartão 11');
        await tocar(_chave('grupo-trecho-11-2'), 'trecho da rua 3');
        await passar(tester, const Duration(seconds: 5));
        // Ponto A e ponto B pela posição do aparelho: Travessa Azul (x=200).
        await Host.pedir('local', {'leste': 200, 'norte': 20});
        await passar(tester, const Duration(seconds: 5));
        await tocar(find.text('Estou aqui'), 'Estou aqui (A)');
        await passar(tester, const Duration(seconds: 4));
        await Host.foto('11aa-trecho-ponto-a');
        await Host.pedir('local', {'leste': 200, 'norte': 90});
        await passar(tester, const Duration(seconds: 5));
        await tocar(find.text('Estou aqui'), 'Estou aqui (B)');
        await passar(tester, const Duration(seconds: 6));
        await Host.foto('11b-trecho');
        await tocar(_chave('trecho-usar'), 'Usar este trecho');
        await Host.foto('11c-grupo-marcado');
        await tocar(_chave('grupo-salvar'), 'Salvar');
        await passar(tester, const Duration(seconds: 4));
        final gravou =
            (await Host.pedir('recebidos'))['gravacoes'] as List<dynamic>;
        final itens = gravou.isEmpty
            ? const <dynamic>[]
            : (gravou.last as Map)['items'] as List<dynamic>? ?? const [];
        final cartao = itens.cast<Map<dynamic, dynamic>>().where(
          (i) => i['card_id'] == 11,
        );
        await Host.conferir(
          'Meu grupo gravou a rua marcada',
          cartao.isNotEmpty &&
              (cartao.first['streets'] as List).contains('Rua das Flores'),
          '$itens',
        );
        await Host.conferir(
          'trecho A→B veio da minha posição',
          cartao.isNotEmpty &&
              ((cartao.first['segments'] as List?) ?? const []).any(
                (t) => (t as Map)['street'] == 'Travessa Azul',
              ),
        );
        await voltar();
      });

      await etapa('trajeto', () async {
        await Host.pedir('local', {'leste': 0, 'norte': 0});
        final comecou = await iniciarTrajeto();
        await Host.conferir(
          'gravando de verdade',
          comecou,
          estado().errorMessage ?? '',
        );
        await Host.pedir('andar', {
          'velocidade': 5,
          'pontos': [
            [0, 0],
            [420, 0],
            [420, 120],
            [0, 120],
            [0, 0],
            [420, 0],
            [420, 120],
            [0, 120],
            [0, 0],
          ],
        });
        await passar(tester, const Duration(seconds: 45));
        await Host.conferir(
          'as ruas aparecem na tela do trajeto',
          estado().streetCards.any((c) => c.streetLines.isNotEmpty),
        );
        await Host.foto('13-trajeto-gravando');
        final vista = await Host.pontosRecebidos();
        await Host.conferir(
          'pontos chegam com o app à vista',
          vista > 0,
          '$vista pontos',
        );
        // Ainda no primeiro lado (420 m), a tela tem de acompanhar o que o GPS
        // andou. Número fixo não serve: no iPhone simulado ele anda devagar. A
        // folga é o intervalo entre pontos: 5 s no Android, a 5 m/s, mais a
        // entrega (a pé são menos de 10 m).
        final naTela = estado().routeMeters;
        final gps = await Host.pedir('onde');
        final andou = distanceBetween(
          const LatLng(-15.79, -47.89),
          LatLng(
            (gps['lat'] as num).toDouble(),
            (gps['lng'] as num).toDouble(),
          ),
        );
        await Host.conferir(
          'a distância na tela acompanha a que o GPS andou',
          andou > 30 && naTela > andou * .5 && (naTela - andou).abs() < 45,
          '${naTela.round()} m na tela, ${andou.round()} m no GPS',
        );

        await Host.pedir('segundo-plano', {'por': 65});
        await Future<void>.delayed(const Duration(seconds: 60));
        final fundo = await Host.pontosRecebidos();
        await Future<void>.delayed(const Duration(seconds: 8));
        await passar(tester, const Duration(seconds: 4));
        await Host.conferir(
          'pontos chegam em segundo plano',
          fundo > vista,
          '${fundo - vista} pontos',
        );

        await Host.pedir('internet', {'ligada': false});
        await passar(tester, const Duration(seconds: 45));
        final guardados = estado().pendingRoutePoints;
        await Host.foto('14-trajeto-sem-internet');
        await Host.conferir(
          'sem internet guarda no aparelho',
          guardados > 0 && estado().isTracking,
          '$guardados guardados',
        );
        final antes = await Host.pontosRecebidos();
        await Host.pedir('internet', {'ligada': true});
        await tocar(_chave('trajeto-pausar'), 'Pausar');
        await passar(tester, const Duration(seconds: 10));
        final enviados = await Host.pontosRecebidos();
        await Host.conferir(
          'a internet volta e tudo sobe',
          enviados >= antes + guardados - 1 && estado().pendingRoutePoints == 0,
          '${enviados - antes} enviados, ${estado().pendingRoutePoints} na fila',
        );
        await Host.foto('15-trajeto-pausado');
        await Host.conferir('pausado', estado().isRoutePaused);
        final naPausa = await Host.pontosRecebidos();
        await passar(tester, const Duration(seconds: 15));
        await Host.conferir(
          'na pausa não grava',
          await Host.pontosRecebidos() == naPausa,
        );
        await tocar(_chave('trajeto-continuar'), 'Continuar');
        await passar(tester, const Duration(seconds: 20));

        await voltar();
        await tocar(_chave('aba-modulos'), 'aba Módulos');
        await Host.conferir(
          'faixa do trajeto nas outras telas',
          _chave('trajeto-faixa').evaluate().isNotEmpty,
        );
        await Host.foto('16-faixa');
        await tocar(_chave('trajeto-faixa'), 'faixa do trajeto');
        await tocar(_chave('trajeto-encerrar'), 'Encerrar');
        await tocar(find.text('Encerrar'), 'confirmar encerrar');
        await passar(tester, const Duration(seconds: 8));
        await Host.foto('17-trajeto-resumo');
        await Host.conferir('encerrou', !estado().isTracking);
        await Host.conferir(
          'nada ficou na fila',
          estado().pendingRoutePoints == 0,
          '${estado().pendingRoutePoints}',
        );
        await Host.pedir('parar');
        final total = await Host.pedir('recebidos');
        await Host.conferir(
          'envia em lotes',
          (total['envios'] as int) * 3 <= (total['total'] as int) + 12,
          '${total['total']} pontos em ${total['envios']} envios',
        );
        if (find.text('Fechar').evaluate().isNotEmpty) {
          await tocar(find.text('Fechar'), 'fechar resumo');
        }
        await voltar();
      });

      await etapa('cartas', () async {
        await tocar(_chave('aba-modulos'), 'aba Módulos');
        await tocar(_chave('aba-modulos'), 'aba Módulos');
        await tocar(_chave('modulo-territorios'), 'Cartas');
        await Host.conferir(
          'Condomínios abre com a lista',
          await esperar(tester, find.text('Residencial Ipê')),
        );
        await tocar(_chave('ordenar-condominios'), 'Ordenar');
        await tocar(find.text('Mais perto de mim'), 'Mais perto de mim');
        await passar(tester, const Duration(seconds: 2));
        await Host.foto('18-cartas');
        await tocar(find.text('Como chegar'), 'Como chegar');
        await Host.foto('18b-como-chegar');
        await tester.tapAt(const Offset(200, 80));
        await passar(tester, const Duration(seconds: 1));
        await tocar(_chave('titulo-secao'), 'título da seção');
        await tocar(_chave('secao-cartas.map'), 'seção Mapa');
        await passar(tester, const Duration(seconds: 7));
        await Host.foto('19-mapa-das-cartas');
      });

      // Este emulador não tem o leitor de QR do Google: o app precisa oferecer a câmera.
      if (Platform.isAndroid) {
        await etapa('qr', () async {
          await tocar(_chave('aba-conta'), 'aba Conta');
          await tocar(_chave('conta-qr'), 'Ler QR do cartão');
          await Host.conferir(
            'sem o leitor de QR, oferece a câmera',
            await esperar(
              tester,
              find.text('Abrir câmera'),
              limite: const Duration(seconds: 75),
            ),
          );
          await Host.foto('20-qr');
          await tocar(find.text('Agora não'), 'fechar aviso da câmera');
        });
      }

      // Deixa um trajeto ligado: `depois.py` fecha o app e confere de fora.
      await etapa('deixar gravando', () async {
        await Host.pedir('andar', {
          'velocidade': 5,
          'pontos': [
            [0, 0],
            [420, 0],
            [420, 120],
          ],
        });
        await Host.conferir('segundo trajeto começou', await iniciarTrajeto());
        await passar(tester, const Duration(seconds: 12));
      });
    } on Object catch (erro, pilha) {
      debugPrint('$erro\n$pilha');
      await Host.conferir(
        'roteiro sem exceção',
        false,
        '$erro'.split('\n').first,
      );
    } finally {
      await Host.terminar();
      // O app segue vivo até o `depois.py` fechá-lo.
      await Future<void>.delayed(const Duration(seconds: 30));
    }
  }, timeout: const Timeout(Duration(minutes: 16)));
}
