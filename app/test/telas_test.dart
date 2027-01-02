import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:strategos/api/demo.dart';
import 'package:strategos/app.dart';
import 'package:strategos/formatos.dart';
import 'package:strategos/modelos.dart';
import 'package:strategos/telas/imperio_tela.dart';
import 'package:strategos/telas/componentes.dart';
import 'package:strategos/telas/ausencia_folha.dart';
import 'package:strategos/telas/terreno_do_dia.dart';
import 'package:strategos/telas/estratagemas_secao.dart';

import 'package:strategos/telas/noticias_tela.dart';
import 'package:strategos/telas/tutorial_conclusao.dart';

import 'apoio.dart';

void main() {
  testWidgets('sem login mostra a tela de login e entra', (tester) async {
    telaGrande(tester);
    final sessao = DemoSessao();
    await tester.pumpWidget(StrategosApp(sessao: sessao, api: ApiFalsa()));
    expect(find.text('Entrar'), findsWidgets);

    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pump();
    expect(find.text('Informe um e-mail'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'E-mail'), 'ana@teste.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), 'segredo1');
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await esperar(tester);
    expect(sessao.logado, isTrue);
    expect(find.text('Criar império'), findsOneWidget);
  });

  testWidgets('entrada no round: só o nome do império (vale também como nome do jogador) e a civilização', (
    tester,
  ) async {
    final api = await abrirLogado(tester, temImperio: false);
    expect(find.text('CHINA HAN'), findsOneWidget);

    expect(find.widgetWithText(TextFormField, 'Seu nome no jogo'), findsNothing);
    await tester.enterText(find.widgetWithText(TextFormField, 'Nome do império'), 'Império do Leste');
    await tester.pump();
    expect(find.text('Até 16 letras. Os outros jogadores veem este nome.'), findsOneWidget);
    await tester.tap(find.text('Criar Império do Leste'));
    await tester.pump();
    expect(find.text('Falta escolher a civilização.'), findsOneWidget);
    expect(api.entradas, isEmpty);
    expect(find.text('VANTAGENS'), findsNothing); // os detalhes só aparecem na escolhida

    await tester.tap(find.text('CARTAGO'));
    await tester.pump();
    // vantagens, desvantagens e formação montadas com os números do config
    expect(find.text('Ouro dos mercados +12%'), findsOneWidget);
    expect(find.text('Custo das tropas +10%'), findsOneWidget);
    expect(find.text('FORMAÇÃO EXCLUSIVA'), findsOneWidget);
    expect(find.text('Mercenários'), findsOneWidget);
    expect(find.textContaining('Muralha até nível'), findsOneWidget);
    await tester.tap(find.text('Criar Império do Leste'));
    await esperar(tester);
    expect(api.entradas, [
      {'nomeExibicao': 'Império do Leste', 'nomeImperio': 'Império do Leste', 'civilizacao': 'cartago'},
    ]);
    expect(find.text('[LEG] Império do Leste'), findsOneWidget); // título da tela do império, com a sigla da aliança
  });

  testWidgets('tela do império mostra os números do servidor', (tester) async {
    await abrirLogado(tester);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    // economia pelo relógio: a energia, chamada de turnos no jogo, com a barra e quando enche
    expect(find.text('TURNOS'), findsOneWidget);
    expect(find.text('${e.turnos}/${e.energia!.maximo}', findRichText: true), findsOneWidget);
    // quando entra o próximo turno, numa linha curta (não quando enche)
    expect(find.textContaining(RegExp(r'^(\+1 em \d+:\d\d|no máximo)$')), findsOneWidget);
    expect(
      [relogio(const Duration(minutes: 3, seconds: 7)), relogio(const Duration(hours: 1, minutes: 5))],
      ['3:07', '1:05:00'],
    );
    // a produção aparece por hora
    final ouroHora = e.porHora(e.producaoPorTurno['ouro']!);
    expect(find.text('${variacaoQtd(ouroHora)}/h'), findsWidgets);
    // números maiores: recursos ×100, arredondados para baixo, com milhar
    expect(find.text(qtd(e.recursos['ouro']!)), findsOneWidget);
    expect(qtd(16.809), '1.680');
    expect(find.text('${inteiro(e.moral)}/${inteiro(e.moralMaximo)}', findRichText: true), findsOneWidget);
    expect(find.text(qtd(e.porHora(e.riquezaPorTurno))), findsOneWidget);
    expect(find.text('PIB/h'), findsOneWidget);
    // população e trabalho num quadro só
    expect(find.text('Trabalhando nas construções'), findsOneWidget);
    expect(find.text('No exército'), findsOneWidget);
    expect(find.text('Governar'), findsNothing); // a economia anda sozinha
    // o topo em duas linhas fixas
    expect(find.text('${e.civilizacao.toUpperCase()} · ${inteiro(e.provincias)} províncias'), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'^(Round acaba em \d+ dias|Último dia do round|Round encerrado)$')),
      findsOneWidget,
    );
  });

  testWidgets('quadros: o toque explica o que é, como ganha e como perde; o imposto tem quadro próprio', (
    tester,
  ) async {
    final api = await abrirLogado(tester);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    await tester.tap(find.text(qtd(e.recursos['ouro']!))); // o quadro do ouro
    await tester.pumpAndSettle();
    expect(find.text('A moeda do império.'), findsOneWidget);
    expect(find.text('Ganha com'), findsOneWidget);
    expect(find.text('Perde com'), findsOneWidget);
    // a conta do recurso: quem produz, quem gasta, o saldo e o teto do armazém
    expect(find.text('Saldo por hora'), findsOneWidget);
    expect(find.text('Armazém (máx.)'), findsOneWidget);
    expect(find.text('Ajustar'), findsNothing); // o imposto saiu da folha do ouro
    Navigator.of(tester.element(find.text('Ganha com'))).pop(); // fecha a folha
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(CartaoImposto));
    await tester.tap(find.byType(CartaoImposto));
    await tester.pumpAndSettle();
    expect(find.text('IMPOSTOS'), findsOneWidget);
    expect(api.previas.last, {'acao': 'imposto', 'n': 15});
    await tester.tap(find.text('25%'));
    await tester.pumpAndSettle();
    expect(api.previas.last, {'acao': 'imposto', 'n': 25});
    expect(find.text('Mudar imposto para 25%'), findsOneWidget);
    // o ouro por hora, agora → depois (a prévia do servidor)
    expect(find.text('Ouro por hora'), findsOneWidget);
    expect(find.textContaining(' → '), findsWidgets);
  });

  testWidgets('terreno do dia: quadro no Império só com o de hoje; o toque mostra todos', (tester) async {
    await abrirLogado(tester);
    final clima = EstadoImperio.fromJson(respostaDemo('estado')).clima!;
    final quadro = find.byType(CartaoTerreno);
    expect(find.descendant(of: quadro, matching: find.text('Terreno')), findsOneWidget);
    expect(find.descendant(of: quadro, matching: find.text(nomeClima(clima.hoje))), findsOneWidget);
    expect(find.descendant(of: quadro, matching: find.textContaining('Troca em')), findsOneWidget);
    await tester.tap(quadro);
    await tester.pumpAndSettle();
    for (final nome in clima.efeitos.keys) {
      expect(find.text(nomeClima(nome)), findsWidgets);
    }
    expect(find.text('Hoje'), findsOneWidget);
  });

  testWidgets('ranking: Domínio e Estratego, com o próprio império em destaque', (tester) async {
    await abrirLogado(tester);
    final r = Ranking.fromJson(respostaDemo('ranking'));
    await tester.tap(find.text('Ranking'));
    await tester.pumpAndSettle();
    expect(find.textContaining('dia ${r.dia} de ${r.dias} · ${r.total} impérios'), findsOneWidget);
    final primeiro = r.dominio.lista.first;
    expect(find.text(primeiro.proprio ? '${primeiro.nomeComSigla} (você)' : primeiro.nomeComSigla), findsOneWidget);
    expect(find.text(inteiro(primeiro.valor)), findsWidgets);
    expect(find.text('${r.dominio.voce!.nomeComSigla} (você)'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('ranking_estratego'))); // a faixa rola para o lado
    await tester.tap(find.byKey(const Key('ranking_estratego')));
    await tester.pumpAndSettle();
    expect(find.text(inteiro(r.estratego.lista.first.valor)), findsWidgets);
    expect(find.textContaining('ELO das batalhas'), findsOneWidget);

    // alianças: soma do Domínio dos membros, a própria em destaque
    await tester.ensureVisible(find.byKey(const Key('ranking_alianca'))); // a faixa rola para o lado
    await tester.tap(find.byKey(const Key('ranking_alianca')));
    await tester.pumpAndSettle();
    final legiao = r.aliancas.lista.firstWhere((a) => a.propria);
    expect(find.text('${legiao.nome} (sua)'), findsOneWidget);
    expect(find.text(inteiro(legiao.valor)), findsWidgets);

    // de batalha: sem os impérios de treino
    await tester.ensureVisible(find.byKey(const Key('ranking_defesas'))); // a faixa rola para o lado
    await tester.tap(find.byKey(const Key('ranking_defesas')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Batalhas contra impérios de treino não contam'), findsOneWidget);
    expect(r.defesas.lista.where((l) => l.treino), isEmpty);
    expect(find.text('${r.defesas.voce!.nomeComSigla} (você)'), findsOneWidget);

    await tester.tap(find.text('Império'));
    await tester.pump();
    expect(find.text('Ações'), findsOneWidget);
  });

  testWidgets('Império: notícias recentes e posição no ranking', (tester) async {
    await abrirLogado(tester);
    final noticias = noticiasDoJson(respostaDemo('noticias'));
    final r = Ranking.fromJson(respostaDemo('ranking'));
    await tester.scrollUntilVisible(find.text('Notícias'), 300);
    await tester.pumpAndSettle();
    expect(find.text('${r.dominio.voce!.posicao}º lugar'), findsOneWidget);
    for (final n in noticias.take(4)) {
      expect(find.text(textoNoticia(n).$1), findsWidgets);
    }
    if (noticias.length > 4) {
      await tester.tap(find.text('Ver todas'));
      await tester.pumpAndSettle();
      expect(find.byType(ItemNoticia), findsNWidgets(noticias.length));
    }
  });

  testWidgets('cartão do tutorial: o passo atual, a recompensa e o progresso', (tester) async {
    mostrarCartaoTutorial = true; // desligado no jogo (decisão 47); o cartão continua conferido
    addTearDown(() => mostrarCartaoTutorial = false);
    await abrirLogado(
      tester,
      ajustarEstado: (e) {
        tutorialCom({'construir_mina'})(e);
        e['tutorial']['obrigatorio'] = true;
      },
    );
    final t = EstadoImperio.fromJson(respostaDemo('estado')).tutorial;
    expect(find.text('TUTORIAL · PASSO 2 DE ${t.passos.length}'), findsOneWidget); // só o cartão (sem guia)
    expect(find.text('1 de ${t.passos.length} feitos'), findsOneWidget);
    final segundo = t.passos[1];
    for (final (nome, n) in linhasRecompensa(segundo.recompensa)) {
      expect(find.text(nome), findsWidgets);
      expect(find.text('+${inteiro(n)}'), findsWidgets);
    }
  });

  testWidgets('ausência: ao abrir, o resumo do que aconteceu e o atalho para os relatórios', (tester) async {
    await abrirLogado(tester, comAusencia: true);
    await tester.pumpAndSettle();
    final a = Ausencia.fromJson(respostaDemo('ausencia'));
    expect(a.temNovidade, isTrue);
    expect(find.text('ENQUANTO VOCÊ ESTEVE FORA'), findsOneWidget);
    for (final (texto, _) in linhasAusencia(a)) {
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text(texto)), findsWidgets);
    }
    if (a.ataques.isNotEmpty) {
      await tester.tap(find.text('Ver relatórios'));
      await tester.pumpAndSettle();
      expect(find.text('Relatórios'), findsWidgets);
    }
  });

  testWidgets('ausência sem novidade não abre nada', (tester) async {
    await abrirLogado(tester);
    await tester.pumpAndSettle();
    expect(find.text('ENQUANTO VOCÊ ESTEVE FORA'), findsNothing);
  });

  testWidgets('ação em lote: custo automático, confirmação e recarga', (tester) async {
    final api = await abrirLogado(tester);
    final leituras = api.leiturasEstado;

    await tester.tap(find.text('Construir'));
    await esperar(tester);
    expect(api.previas.last['acao'], 'construir'); // a folha já abre com o custo
    await tester.tap(find.bySemanticsLabel('Mercado'));
    await esperar(tester);
    await tester.enterText(find.byKey(const Key('quantidade')), '5');
    await esperar(tester);
    expect(api.previas.last, {'acao': 'construir', 'tipo': 'mercado', 'n': 5});
    // quadro: o custo (turnos e recursos) e a produção por hora antes e depois, sem "rendem" nem saldo repetido
    final p = previaDemo('construir') as AcaoAceita;
    expect(find.text('Custo'), findsOneWidget);
    expect(find.text('•  ${textoTurnos(p.turnosGastos)}'), findsOneWidget);
    expect(find.text('•  ${qtd(p.custo['pedra']!)} pedra'), findsOneWidget);
    expect(find.textContaining('rende'), findsNothing);
    expect(find.text('Produção por hora'), findsOneWidget);

    await tester.tap(find.text('5').last); // atalho
    await esperar(tester);
    await tester.tap(find.text('Construir 5 mercados'));
    await esperar(tester);
    await tester.pump(const Duration(seconds: 1)); // animação de fechar a folha
    expect(api.acoes, [
      {'acao': 'construir', 'tipo': 'mercado', 'n': 5},
    ]);
    expect(api.leiturasEstado, greaterThan(leituras));
    expect(find.byKey(const Key('quantidade')), findsNothing); // a folha fechou
    expect(find.textContaining('Feito: 5 mercados construídos'), findsOneWidget);
  });

  testWidgets('lote recusado oferece o máximo possível; Máx. pergunta ao servidor', (tester) async {
    final api = await abrirLogado(tester);
    api.respostaPrevia = (p) => p.n > 3
        ? const AcaoRecusada(motivo: 'ouro_insuficiente', mensagem: 'falta ouro', maximoPossivel: 3)
        : previaDemo('construir');

    await tester.tap(find.text('Explorar'));
    await esperar(tester);
    await tester.enterText(find.byKey(const Key('quantidade')), '10');
    await esperar(tester);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    expect(find.text('Falta ouro. Você tem ${qtd(e.recursos['ouro']!)}.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Explorar 10 províncias')).onPressed, isNull);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Explorar 3 províncias'));
    await esperar(tester);
    expect(api.previas.last, {'acao': 'explorar', 'n': 3});
    expect(find.text('Explorar 3 províncias'), findsOneWidget);

    await tester.tap(find.text('1'));
    await esperar(tester);
    await tester.tap(find.text('Máx.'));
    await esperar(tester);
    expect(api.previas.last, {'acao': 'explorar', 'n': 3}); // o servidor disse que cabem 3
  });

  testWidgets('aba Império mostra muralha e o desgaste da próxima virada', (tester) async {
    await abrirLogado(tester);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    // o tempo no título, contando para baixo; depois uma linha por efeito: "Prestígio −13", "Moral −1"
    expect(find.textContaining(RegExp(r'^Desgaste · em (\d+ h|menos de 1 h)$')), findsOneWidget);
    if (e.desgaste.prestigio != 0) expect(find.text('Prestígio ${variacao(e.desgaste.prestigio)}'), findsOneWidget);

    await tester.tap(find.text('Reforçar muralha'));
    await esperar(tester);
    expect(
      find.textContaining('Nível ${e.muralha} → ${e.muralha + 1} (máximo ${e.militar.muralhaMaximo})'),
      findsOneWidget,
    );
    expect(find.textContaining('Ao perder uma defesa'), findsOneWidget);
  });

  testWidgets('aba Exército: treinar com prévia e exercício', (tester) async {
    final api = await abrirLogado(tester);
    api.respostaPrevia = (_) => previaDemo('treinar');
    api.respostaAcao = (_) => previaDemo('treinar');
    final e = EstadoImperio.fromJson(respostaDemo('estado'));

    await tester.tap(find.text('Exército').last); // aba
    await tester.pump();
    expect(find.textContaining('${qtd(e.soldados)} / ${qtd(e.militar.limiteExercito)} soldados'), findsOneWidget);
    expect(find.text('Dispensar tropas'), findsOneWidget);
    expect(find.text('Infantaria'), findsWidgets);
    // a parte de cada tropa no exército, arredondada para baixo
    final parte = ((e.tropas['infantaria']! + (e.tropasFora['infantaria'] ?? 0)) * 100 / e.soldados + 1e-9).floor();
    expect(find.text('$parte%'), findsWidgets);
    expect(find.text('Vários tipos de uma vez'), findsNothing);
    // defesa: todas as tropas, as montadas e um espaço livre; ataque: o montado no modo demonstração
    expect(find.byKey(const Key('defesa_0')), findsOneWidget);
    expect(find.byKey(const Key('criar_defesa_1')), findsOneWidget);
    expect(find.byKey(const Key('ataque_0')), findsOneWidget);
    expect(find.byKey(const Key('criar_ataque_1')), findsOneWidget);
    // grade: um cartão "com todas" em cada papel (a formação da civilização entra nele, decisão 48) e o "+"
    expect(find.byKey(const Key('defesa_todas')), findsOneWidget);
    expect(find.text('Ataque total'), findsOneWidget);
    expect(find.byKey(const Key('ataque_civilizacao')), findsNothing);
    expect(find.byKey(const Key('defesa_civilizacao')), findsNothing);
    expect(find.text('Mais espaços · em breve'), findsNWidgets(2));

    // um botão só para treinar vários tipos de uma vez
    await tester.tap(find.text('Treinar tropas'));
    await esperar(tester);
    expect(find.text('TREINAR TROPAS'), findsOneWidget);
    // custo de 100 na tela (uma unidade do servidor), um recurso por linha (Cartago: 30 × 1,1 = 33 → 3.300)
    expect(find.text('3.300 ouro'), findsWidgets);
    expect(find.text('500 ferro'), findsWidgets);
    expect(find.textContaining('tem '), findsNothing);
    expect(api.previas, isNot(contains(containsPair('acao', 'treinar')))); // nada escolhido ainda
    // de 100 em 100 na tela; o pedido vai em unidades do servidor (1.000 → 10)
    // decisão 49: 980 vai para 1.000 quando o jogador termina de digitar (ok do teclado), com o aviso
    await tester.enterText(find.byKey(const Key('treinar_infantaria')), '980');
    await tester.pump();
    expect(find.textContaining('ao terminar de digitar'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await esperar(tester);
    expect(find.text('Atenção: 980 virou 1.000. As tropas vão de 100 em 100.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('treinar_infantaria'))).controller!.text, '1000');
    await tester.tap(find.bySemanticsLabel('Mais 100 arqueiros'));
    await esperar(tester);
    expect(api.previas.last, {
      'acao': 'treinar',
      'tropas': {'infantaria': 10, 'arqueiros': 1},
    });
    expect(find.text('Custo'), findsWidgets);
    await tester.tap(find.text('Treinar 1.100 tropas'));
    await esperar(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(api.acoes.last, {
      'acao': 'treinar',
      'tropas': {'infantaria': 10, 'arqueiros': 1},
    });
    expect(find.textContaining('Feito: treino de 1.000 infantaria, 100 arqueiros concluído'), findsOneWidget);

    // um exercício por dia: um toque faz, sem folha de quantidade
    await tester.tap(find.text('Fazer exercício'));
    await esperar(tester);
    expect(find.text('EXERCÍCIO MILITAR'), findsNothing);
    expect(api.acoes.last, {'acao': 'exercicio', 'n': 1});
    expect(find.textContaining('Feito: exercício militar'), findsOneWidget);
  });

  testWidgets('predefinição de defesa: a montagem é só de tropas (decisão 34)', (tester) async {
    final api = await abrirLogado(tester);
    api.respostaAcaoCombate = (_) => const CombateAceito();
    await tester.tap(find.text('Exército').last);
    await tester.pump();
    final editar = find.descendant(of: find.byKey(const Key('defesa_0')), matching: find.text('Editar'));
    await tester.scrollUntilVisible(editar, 200);
    await tester.tap(editar);
    await esperar(tester);
    expect(find.text('MONTAR DEFESA'), findsOneWidget);
    expect(find.textContaining('só estas tropas defendem'), findsOneWidget);
    // sem a lista de formações: só as tropas
    expect(find.text('Formação'), findsNothing);
    expect(find.text('Muralha de escudos'), findsNothing);

    final salvar = find.widgetWithText(FilledButton, 'Salvar Escudos');
    // decisão 49: só com o que há em casa (o modo demonstração tem 1.000 de infantaria e nenhum arqueiro)
    await tester.enterText(find.byKey(const Key('predefinicao_infantaria')), '3000');
    await tester.pump();
    expect(find.text('Falta tropa: você tem 1.000 de infantaria em casa.'), findsOneWidget);
    expect(tester.widget<FilledButton>(salvar).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('predefinicao_infantaria')), '1000');
    await tester.pump();
    await tester.ensureVisible(salvar);
    await tester.tap(salvar);
    await esperar(tester);
    expect(api.pedidosCombate.last, {
      'rota': 'acao',
      'acao': 'predefinicao',
      'papel': 'defesa',
      'posicao': 0,
      'nome': 'Escudos',
      'tropas': {'infantaria': 10},
      'formacao': null,
    });
    expect(find.text('Feito: Escudos salvo.'), findsOneWidget);
  });

  testWidgets('aba Exército: exército em marcha com o tempo que falta, as tropas e o saque', (tester) async {
    final chegada = DateTime.now().add(const Duration(minutes: 15, seconds: 30));
    await abrirLogado(
      tester,
      ajustarEstado: (j) {
        tutorialCom(null)(j);
        for (final m in j['marchas'] as List) {
          (m as Map<String, dynamic>)['voltaEm'] = chegada.toUtc().toIso8601String();
        }
      },
    );
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    final m = e.marchas.single;
    await tester.tap(find.text('Exército').last);
    await tester.pump();
    expect(find.text('Em marcha'), findsOneWidget);
    expect(find.text('Voltando: Saque a ${m.alvo}'), findsOneWidget);
    expect(find.text('chega em 15 min'), findsOneWidget);
    expect(find.text('Saque a caminho'), findsOneWidget);
    // uma linha por recurso do saque
    expect(find.text('+${qtd(m.saque['ouro']!)}'), findsOneWidget);
    // na linha da tropa, as que estão fora
    expect(find.text('+${qtd(e.tropasFora['infantaria']!)} em marcha'), findsOneWidget);
  });

  testWidgets('aba Exército: estratagemas (comprar e usar com prévia)', (tester) async {
    final api = await abrirLogado(tester);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    await tester.tap(find.text('Exército').last);
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Celeiros cheios'), 300);
    await tester.pump();
    expect(find.text('${e.estratagemas.disponiveis} estratagemas'), findsOneWidget);
    expect(find.text('${inteiro(e.estratagemas.custoPrestigio.round())} de prestígio'), findsOneWidget);
    for (final tipo in tiposEstratagema) {
      expect(find.text(efeitoEstratagema(e.estratagemas, tipo)), findsOneWidget);
    }

    await tester.tap(find.widgetWithText(FilledButton, 'Usar').at(1)); // fortificar (aceso, decisão 50)
    await esperar(tester);
    expect(api.pedidosEstratagema.last, {'rota': 'previa', 'acao': 'estratagema', 'tipo': 'fortificar'});
    expect(find.text('Dura até'), findsOneWidget);
    await tester.tap(find.text('Usar Fortificar'));
    await esperar(tester);
    expect(api.pedidosEstratagema.last, {'rota': 'acao', 'acao': 'estratagema', 'tipo': 'fortificar'});
  });

  testWidgets('demolir sem nenhuma construção fica apagado, com o motivo', (tester) async {
    await abrirLogado(
      tester,
      ajustarEstado: (e) {
        tutorialCom(null)(e);
        e['estado']['construcoes'] = <String, dynamic>{};
      },
    );
    await tester.ensureVisible(find.text('Demolir'));
    await tester.tap(find.text('Demolir'));
    await esperar(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Nada para demolir'), findsOneWidget);
    expect(find.text('DEMOLIR'), findsNothing); // a folha não abriu
  });
}
