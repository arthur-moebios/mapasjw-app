# Mapas JW mobile

O cliente móvel mantido está em `mobile/flutter` e é implementado em Flutter.
Ele consome a API Laravel em `https://mapasjw.com.br/api`; as telas de mapa,
territórios, Cartas, cartões de rua e conta são interfaces nativas do Flutter.
O identificador `br.com.mapasjw.cartas` permanece igual para preservar a
instalação existente e seus dados locais.

## Autenticação e localização

O login Google acontece no navegador do sistema e retorna ao app pelo deep link
PKCE. O token da API fica no armazenamento seguro do aparelho.

O app só solicita localização quando a pessoa toca no botão **onde estou** de um
mapa, usa "Estou aqui"/"Mais perto de mim" ou escolhe iniciar um trajeto. O registro em segundo plano exige confirmação e as
permissões correspondentes, verifica novamente no servidor se o território pode
ser trabalhado naquele horário e pode ser encerrado pelo usuário. Pontos
temporariamente sem conexão ficam numa fila local até o envio ser confirmado.

## Instalação e publicação

No iOS, adicione uma vez a fonte SideStore:

`https://app.moebiosenergy.com.br/sidestore/source.json`

No Android, o APK nativo Flutter assinado é publicado no endereço estável:

`https://app.moebiosenergy.com.br/sidestore/apps/android/br.com.mapasjw.cartas/latest.apk`

O workflow de release compila e publica somente o IPA por padrão. A versão
Android só é recompilada e publicada quando a execução manual de **Mapas JW
native mobile release** marca **Build completo**. Até lá, o endereço Android
continua apontando para a última publicação completa.

Para publicar, execute o workflow a partir de `master`, informe uma versão
`X.Y.Z` crescente e notas de atualização. Atualizações preservam o bundle
identifier; no SideStore, atualize a fonte para localizar a nova versão. A
publicação do IPA não renova sua assinatura no SideStore.

### Passo a passo de toda geração do app

O repositório principal é privado e não compila o app: os workflows ficam em
`mobile/ci/`, fora de `.github/workflows/`. Os builds rodam no espelho público
`arthur-moebios/mapasjw-app`. Por isso, toda mudança em `mobile/` segue sempre
este roteiro completo:

1. **Commit e push** no principal (`origin/master`).
2. **Espelhamento**: `./.github/scripts/publicar-repo-app.sh [ref]`. Ele copia
   `mobile/` e `.github/` do commit (não do working tree) para o espelho e
   recoloca os workflows em `.github/workflows/`.
3. **Checks**: o push no espelho dispara *Mapas JW Flutter checks* (format,
   analyze, testes) e os builds de teste Android/iOS. Acompanhe com
   `gh run list -R arthur-moebios/mapasjw-app` e só siga com tudo verde.
4. **Release (IPA + SideStore)**: veja a última versão publicada em
   `source.json` e dispare, no espelho,
   `gh workflow run mobile-release.yml -R arthur-moebios/mapasjw-app --ref master -f release_version=X.Y.Z -f release_notes="..."`.
   Acrescente `-f build_complete=true` para publicar também o APK Android.
5. **Conferência**: `source.json` deve listar a versão nova, e o pacote deve
   baixar por HTTPS com o tamanho e o SHA-256 informados pelo build.

Rollback: espelhe um `ref` anterior com o script e publique-o com uma versão
maior (a publicação rejeita versões fora de ordem).

## Casca nova (versão 2.0)

O app usa o mesmo layout do site no celular: barra Início · Módulos · centro (Novo ou Mapa) · vaga (Pendências, Mapa, Meu dia ou
Cartas) · Conta, módulos com folha de seções aberta pelo título, listas em cartão, chips de situação e folhas de baixo.

- **A casca vem do servidor** (`GET /api/mobile/shell`, montada por `App\Support\Novo\Casca`, a mesma do site). Módulo, seção ou ação que
  mudar no site muda no app sem versão nova. Cada item traz `route` (nome da rota do site), `params` e `url`.
- `lib/shell/native_routes.dart` liga rota → tela nativa. O que não está lá abre no navegador do aparelho. Para tornar uma seção
  nativa: criar a tela e registrar a rota ali.
- **Cada item do menu tem a sua tela.** `test/native_routes_test.dart` reprova dois itens que caiam na mesma. Calendário abre o mês,
  Saídas abre a mesma agenda em lista (`OutingsView`) e Exportar programação é tela própria (`field_schedule_export_screen.dart`).
- `lib/ui/` tem as peças (`AppPage`, `AppListRow`, `AppSheet`, `AppDialog`, `AppStatusChip`…). Tela nova usa só essas peças; as regras
  de uso são as mesmas de `docs/cartas-app-ui.md`.
- `GET /home`, `/pending`, `/search`, `/profile`, `/my-group` alimentam Início, Pendências, busca, Meu perfil e Meu grupo. Contrato completo
  com exemplos em `docs/api-movel-casca.md`.
- Casca, Início e Pendências ficam guardados no aparelho: o app abre na hora e atualiza por trás. Sem internet, abre com o que
  estava salvo e avisa; o login nunca é apagado por falta de rede (só com 401).

## Localização e trajeto

- **Um mapa só**: `lib/location/ui/app_map.dart` (Google Maps, ponto azul, onde estou → seguir, satélite, enquadrar). Nenhuma tela usa
  `GoogleMap` direto. Abrir um mapa não pede permissão; quem pede é o botão.
- **Permissão** (`location_access.dart`, `ui/location_help.dart`): cada problema (GPS desligado, negada, bloqueada, só aproximada) tem uma folha
  com o botão que resolve. "Durante o uso" basta para gravar com a tela bloqueada; "Sempre" não é exigido.
- **Trajeto** (`route_recorder.dart`): motor único, no isolado principal no iPhone e no serviço em primeiro plano no Android. A sessão e a
  fila ficam no banco local: sobrevivem a falta de sinal, app fechado e reinício. Envia em lotes; ponto ruim é descartado com
  aviso de GPS fraco; queda do GPS pausa em vez de encerrar. Dá para pausar, continuar e retomar um trajeto interrompido.
- **Servidor**: ponto inválido volta em `discarded_client_ids` (não derruba o lote), a janela de horário vale pela hora do ponto e o que
  ficou sem sinal é aceito por até 72 h.
- **Como chegar** (`ui/directions.dart`): Google Maps, Waze e Mapas da Apple por link https; lembra a última escolha.
- **Trecho A→B** (`lib/features/street_segment`): mesmo cálculo do site; "Estou aqui" usa a posição como ponto A ou B.
- **Foto e QR**: canal nativo próprio (`PhotoAndQrChannel` em Swift e Kotlin), sem plugin. Os dois leem o QR dentro do app: o iPhone com o
  AVFoundation, o Android com o leitor do Google (`play-services-code-scanner`, aprovado em 26/12/2026), que roda no Play Services e não pede a
  permissão da câmera. O Play Services baixa o leitor na primeira vez (o app pede ao abrir e, se faltar, ao tocar). Sem ele, abre a câmera do celular.
- **Uma leitura de GPS por vez** (`position_hub.dart`): o plugin entrega a mesma leitura a quem pede depois. O hub deixa o gravador
  mandar (segundo plano) mesmo com um mapa aberto antes; mapas e "Estou aqui" recebem as mesmas posições. Não ouvir o plugin direto.

## Prova em iPhone e Android simulados

`mobile/ci/app-e2e.yml` roda no espelho: liga um iPhone simulado e um Android emulado, instala o app com o roteiro
`mobile/e2e/roteiro/app_test.dart` e um servidor falso (`mobile/e2e/servidor.py`, dados fictícios) que também comanda o
aparelho: move o GPS, manda o app para segundo plano, corta a internet e tira fotos da tela. Nada é publicado.

- Disparar: push num ramo `e2e/<nome>` do espelho ou `gh workflow run app-e2e.yml -R arthur-moebios/mapasjw-app`.
- No Android a chave do mapa é fictícia e o Google não desenha nada (fundo liso); os desenhos se conferem nas fotos do iPhone.
- O `integration_test` é acrescentado só na máquina de prova (`mobile/e2e/preparar.sh`): no pubspec do app ele iria ligado no IPA publicado.
- Ler: baixe os artefatos `e2e-ios` e `e2e-android` (`resultado.json`, fotos e log). Um passo reprovado reprova a execução.
- Versão de lançamento: `mobile/ci/app-lancamento.yml` (`gh workflow run app-lancamento.yml` no espelho). Rode antes de publicar: o serviço em
  segundo plano e os plugins ligados podem se comportar diferente da versão de depuração.
- QR: na versão de lançamento, `mobile/e2e/cena.sh` põe `qr-cartao.png` (endereço fictício) na frente da câmera de um emulador com Play Store, e o
  leitor do Google precisa lê-lo. Sem as regras de `android/app/proguard-rules.pro` ele só falha nessa versão. Se a Play Store atualizar o Play Services
  no meio, o Android encerra o app: repita a execução.
- Tela sem aparelho: `flutter test tool/capturas/<area>_test.dart --dart-define=CAPTURAS=/pasta` desenha as telas em PNG.

## Carrinho: Meu dia, "Só mulheres" e Campo somente leitura

- **Meu dia no carrinho** (`/api/mobile/my-cart`): com `has_my_cart_day` no
  `bootstrap` o Início ganha o cartão "Meu dia no carrinho" (próximo turno ou
  "Você tem turno hoje"). Quem já tem o Carrinho (`tpl.view`) abre a mesma tela
  como seção **Meu dia** dentro dele; os demais abrem a tela própria. Sem
  ligação, **Conta (ou Módulos) → Participo do carrinho (TPE)** pede telefone e nome
  (`POST /link`) e atualiza o bootstrap. Sem conta, a tela de entrada tem
  **Sou do carrinho (TPE)** (`POST /access`, com escolha de congregação quando
  o telefone está em mais de uma): o token `mcd_...` (90 dias) fica no
  armazenamento seguro do aparelho (`mapasjw_cart_day_token`) e o app abre só a
  tela Meu dia, com **Sair** (`POST /logout` e apaga o token). `token_invalid`
  apaga o token e volta à entrada; `access_lost` de conta ligada oferece
  confirmar o telefone de novo sem deslogar a conta.
- **Só mulheres**: chave no calendário do Carrinho (desligada por padrão,
  lembrada no aparelho em `mapasjw_cart_women_only`). Ligada, destaca em roxo os
  turnos com `women_only > 0`, mostra o selo, a contagem do período e "Mostrar só
  esses". Servidor sem o campo vale 0.
- **Campo somente leitura** (`GET /api/mobile/field-outings/public-view`): quem
  tem `can_view_field_view` e não tem `can_view_field_outings` ganha a aba
  "Campo" com a saída em destaque, o aviso "Próxima saída" e a lista das
  próximas, com "Abrir no mapa". Quem tem as duas flags mantém a tela completa.

## Carrinho: Designar por dia e lembretes

Com `can_manage_cart` (`tpl.manage`) no bootstrap, a tela Carrinho ganha
**Designar**: faixa de dias, turnos do TPE e assentos, com pessoa e acompanhante
(`GET /api/mobile/cart/assign/{days,day,candidates}`, `POST /cart/assign`,
`DELETE /cart/assign/{id}`). A dupla de sexos diferentes sem casamento responde
409 com `confirm`; reenviar com `confirm_pair` autoriza o par. Cada assento traz
`reminder` com o link `wa.me` e o texto prontos (só para quem gerencia); o app
abre o WhatsApp e nada é enviado pelo servidor. Servidor sem esses campos
continua atendido.

## Saídas de campo, "Onde foi trabalhado?" e locais

O app segue o modelo unificado do sistema: só existem cartões de rua; os
polígonos apenas delimitam. Cartões arquivados e o limite da congregação não
aparecem. Em cada saída, **Onde foi trabalhado?** abre um mapa com as ruas
coloridas por cartão e a seleção por rua
(`GET /api/mobile/field-outings/{id}/work-candidates` e
`POST /api/mobile/field-outings/{id}/work-streets`, com a mesma regra do web:
todas as ruas de um cartão o concluem, parcial só registra o dia, e editar
pode reabrir). Saídas online/informativas dispensam o registro (campo
`informational`). Locais de saída trazem `lat`/`lng`, e o ponto pode ser
marcado ou ajustado no mapa (`PATCH /api/mobile/field-locations/{id}`); o
servidor mantém o link do Maps alinhado ao ponto. O `bootstrap` informa o
circuito e a cidade de cada congregação. As rotas e os campos antigos continuam
valendo para versões anteriores do app.

## Acompanhar: cobertura, cartões em aberto, S-13-T e dirigentes

A tela de acompanhamento, aberta nas seções de **Casa em casa** (Em aberto, Cobertura, S-13-T) e de **Pessoas** (Dirigentes)
(para quem vê cartões de rua; não é mais uma aba da barra inferior), reúne as visões de
acompanhamento do território, com os mesmos cálculos da web (serviços
compartilhados no Laravel) e só carrega quando é aberta:

- **Cobertura** (`GET /api/mobile/coverage?year=`): estado de cada cartão no
  **ano de serviço** (1º/set a 31/ago), lido do histórico: concluído (verde) =
  conclusão no ano e nenhum início depois; em andamento (laranja) = início sem
  conclusão ou passagens; pendente (vermelho) = nada no ano. Mostra o percentual
  por km, o quadro por regra (meio de semana, fim de semana, trabalho mais
  antigo, **iniciados sem finalizar**), as tabelas por grupo/tipo/bairro e um
  painel com os dados do cartão sem sair da cobertura.
- **Em aberto** (`GET /api/mobile/open-cards`): cartões não concluídos, com
  busca, filtros, ruas já trabalhadas e duas ações — **Registrar trabalho**
  (a mesma tela de mapa do "Onde foi trabalhado?", alimentada por
  `GET /api/mobile/street-cards/{id}/work-candidates` e gravada em
  `POST /api/mobile/street-cards/{id}/work-streets`) e **Concluir**, com
  confirmação. Marcar todas as ruas conclui o cartão; parcial só registra o dia.
  Exige `cec.cartoes.manage` para gravar.
- **S-13** (`GET /api/mobile/s13?year=`): a folha do S-13-T por ano de serviço.
- **Dirigentes** (`GET /api/mobile/leaders/availability` e
  `POST /api/mobile/leaders/{id}/availability`): disponibilidade por dia e
  período, uma cor por dia da semana; editar exige `cec.cartoes.manage`.

## Assistência e Cronômetros (consulta)

Duas telas somente de leitura em **Módulos → Reuniões**, visíveis com a
permissão `assistencia.view` (flag `can_view_attendance` no `bootstrap`):

- **Assistência** (`lib/screens/attendance_screen.dart`): navegação por mês,
  médias por tipo de reunião e registros (presencial, Zoom, total).
  `GET /api/mobile/attendance?month=YYYY-MM` devolve `month`, `previous_month`,
  `next_month` (`null` no mês atual), `averages[]` e `records[]`.
- **Cronômetros** (`lib/screens/timers_screen.dart`): dias mais recentes
  primeiro, com Salão Principal e Sala B, partes (previsto, usado, diferença),
  totais e "x de y partes medidas". `GET /api/mobile/timers?page=N` devolve
  `available`, `page`, `has_more` e `days[].rooms[].parts[]`; sem as tabelas do
  cronômetro responde lista vazia com `available: false`.

Os dois endpoints usam `ResolveMobileCartasCongregation:assistencia.view` (a
congregação vem do header `X-Congregation-ID` validado) e o mesmo cálculo da
web (`ConsultaDeAssistencia` e `ConsultaDeCronometro`). Não há edição no app.

## Cartas de condomínio: blocos, andares e QR

- A tela do condomínio (`CondominiumLettersScreen`) agrupa os apartamentos por
  bloco (ordem do número do bloco). Cada bloco é um card recolhível (toque no
  cabeçalho) com "N aptos · M andares" e a contagem por status em bolinhas
  coloridas. Dentro do bloco, cada andar é uma linha, do mais alto ao térreo
  ("5º", "Térreo" ou o nome do pavimento), com os apartamentos ao lado. Unidades
  avulsas ou sem bloco ficam em grupo próprio. O estado de recolhido fica na
  tela e é mantido ao recarregar; "Recolher/Expandir todos os blocos" aparece
  quando há mais de um grupo. A montagem do agrupamento está em
  `lib/models/letter_layout.dart`.
- "Gerar QR" no assistente de status (ao escrever a carta e ao reler um registro
  salvo) aparece quando alguma publicação citada tem link (o do assunto interno,
  senão o da publicação; no texto antigo, o link do tópico se o assunto bater).
  Com mais de uma opção, o publicador escolhe qual. O app chama
  `POST /api/mobile/publications/qr` e abre o compartilhamento nativo com o PDF.
  As regras de opções estão em `CitationRules.qrOptions`
  (`lib/models/publication_citation.dart`).
- `POST /api/mobile/publications/qr` (token com `cartas:read`, `X-Congregation-ID`
  e permissão `condominiums.view`) recebe `titulo` (obrigatório), `codigo`,
  `assunto` e `link` (obrigatório, https de `jw.org` ou subdomínio; outro host dá
  422). O servidor gera o QR (`QrCodeCartao`), reaproveita a view
  `cartas.publicacoes.qr-pdf` da web e devolve `application/pdf`
  (folha A4 com 12 cópias). A rota web `cartas.publicacoes.qr` não mudou.
  Teste: `tests/Feature/PublicationQrPdfMobileTest.php`.

