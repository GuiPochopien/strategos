import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:strategos/api/demo.dart';
import 'package:strategos/app.dart';
import 'package:strategos/formatos.dart';
import 'package:strategos/modelos.dart';
import 'package:strategos/telas/ausencia_folha.dart';
import 'package:strategos/telas/clima_faixa.dart';
import 'package:strategos/telas/estratagemas_secao.dart';
import 'package:strategos/telas/combate_textos.dart';

import 'package:strategos/telas/noticias_tela.dart';
import 'package:strategos/telas/tutorial_cartao.dart';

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
    expect(find.text('Fundar império'), findsOneWidget);
  });

  testWidgets('entrada no round: nomes e civilização vão para o servidor', (tester) async {
    final api = await abrirLogado(tester, temImperio: false);
    expect(find.text('CHINA HAN'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Seu nome no jogo'), 'Ana');
    await tester.enterText(find.widgetWithText(TextFormField, 'Nome do império'), 'Império do Leste');
    await tester.tap(find.text('Fundar império'));
    await tester.pump();
    expect(find.text('Escolha uma civilização'), findsOneWidget);
    expect(api.entradas, isEmpty);

    // etiquetas de bônus, penalidade e formação montadas com os números do config
    expect(find.text('+12% ouro dos mercados'), findsOneWidget);
    expect(find.text('tropas 10% mais caras'), findsOneWidget);
    expect(find.text('Mercenários'), findsOneWidget);

    await tester.tap(find.text('CARTAGO'));
    await tester.pump();
    await tester.tap(find.text('Fundar império · CARTAGO'));
    await esperar(tester);
    expect(api.entradas, [
      {'nomeExibicao': 'Ana', 'nomeImperio': 'Império do Leste', 'civilizacao': 'cartago'},
    ]);
    expect(find.text('Império do Leste'), findsOneWidget); // título da tela do império
  });

  testWidgets('tela do império mostra os números do servidor', (tester) async {
    await abrirLogado(tester);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    expect(find.text('${e.turnos}/${e.turnosMaximo}', findRichText: true), findsOneWidget);
    expect(find.textContaining('+1 em'), findsOneWidget);
    expect(find.text(inteiro(e.recursos['ouro']!)), findsOneWidget); // ouro arredondado para baixo, com milhar
    expect(inteiro(e.recursos['ouro']!), contains('.'));
    expect(find.text('${inteiro(e.moral)}/${inteiro(e.moralMaximo)}', findRichText: true), findsOneWidget);
    expect(find.text(inteiro(e.riquezaPorTurno)), findsOneWidget);
    expect(find.textContaining('${e.civilizacao.toUpperCase()} · Dia '), findsOneWidget);
  });

  testWidgets('quadros: o toque explica o que é, como ganha e como perde; o ouro leva ao imposto', (tester) async {
    final api = await abrirLogado(tester);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    await tester.tap(find.text(inteiro(e.recursos['ouro']!))); // o quadro do ouro
    await tester.pumpAndSettle();
    expect(find.text('A moeda do império.'), findsOneWidget);
    expect(find.text('Ganha com'), findsOneWidget);
    expect(find.text('Perde com'), findsOneWidget);
    await tester.tap(find.text('Ajustar'));
    await tester.pumpAndSettle();
    expect(api.previas.last, {'acao': 'imposto', 'n': 15});
    await tester.tap(find.text('25%'));
    await tester.pumpAndSettle();
    expect(api.previas.last, {'acao': 'imposto', 'n': 25});
    expect(find.text('Mudar imposto para 25%'), findsOneWidget);
  });

  testWidgets('clima do dia: faixa no Império só com o de hoje; o toque mostra todos', (tester) async {
    await abrirLogado(tester);
    final clima = EstadoImperio.fromJson(respostaDemo('estado')).clima!;
    expect(find.text('Clima do dia: ${nomeClima(clima.hoje)}', findRichText: true), findsOneWidget);
    expect(find.textContaining('Amanhã'), findsNothing);
    await tester.tap(find.textContaining('Clima do dia:', findRichText: true));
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
    expect(find.text(primeiro.nome), findsOneWidget);
    expect(find.text(inteiro(primeiro.valor)), findsWidgets);
    expect(find.text('${r.dominio.voce!.nome} (você)'), findsOneWidget);

    await tester.tap(find.text('Estratego (ELO)'));
    await tester.pumpAndSettle();
    expect(find.text(inteiro(r.estratego.lista.first.valor)), findsWidgets);
    expect(find.textContaining('ELO das batalhas'), findsOneWidget);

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

  testWidgets('tutorial: receber a recompensa de um passo cumprido e pular', (tester) async {
    final api = await abrirLogado(tester);
    final t = EstadoImperio.fromJson(respostaDemo('estado')).tutorial;
    expect(find.text('${t.recebidos} de ${t.passos.length}'), findsOneWidget);
    final treinar = t.atual!;
    expect([treinar.passo, t.aReceber], ['treinar_tropas', isTrue]);
    // um passo de cada vez: os outros cumpridos não aparecem
    final formacao = t.passos.firstWhere((p) => p.passo == 'salvar_formacao');
    expect(find.text('Receber ${textoRecompensa(formacao.recompensa)}'), findsNothing);
    await tester.tap(find.text('Receber ${textoRecompensa(treinar.recompensa)}'));
    await tester.pumpAndSettle();
    expect(find.text('Você recebe'), findsOneWidget);
    expect(api.pedidosTutorial.last, {'rota': 'previa', 'acao': 'tutorial', 'passo': 'treinar_tropas'});
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(api.pedidosTutorial.last['rota'], 'acao');
    expect(find.text('Tutorial: ${textoRecompensa(treinar.recompensa)}.'), findsOneWidget);

    await tester.tap(find.text('Pular e receber tudo'));
    await tester.pumpAndSettle();
    expect(find.text('Pular o tutorial'), findsOneWidget);
    expect(api.pedidosTutorial.last, {'rota': 'previa', 'acao': 'pular_tutorial'});
  });

  testWidgets('ausência: ao abrir, o resumo do que aconteceu e o atalho para os relatórios', (tester) async {
    await abrirLogado(tester, comAusencia: true);
    await tester.pumpAndSettle();
    final a = Ausencia.fromJson(respostaDemo('ausencia'));
    expect(a.temNovidade, isTrue);
    expect(find.text('Enquanto você esteve fora'), findsOneWidget);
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
    expect(find.text('Enquanto você esteve fora'), findsNothing);
  });

  testWidgets('ação em lote: prévia, confirmação e recarga', (tester) async {
    final api = await abrirLogado(tester);
    final leituras = api.leiturasEstado;

    await tester.tap(find.text('Construir'));
    await esperar(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Mercado'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('quantidade')), '5');
    await tester.tap(find.text('Ver custo'));
    await esperar(tester);
    expect(api.previas, [
      {'acao': 'construir', 'tipo': 'mercado', 'n': 5},
    ]);
    // o custo vem do servidor (cresce com as construções do império do demo)
    expect(find.textContaining(RegExp(r'^ouro \d+, pedra \d+$')), findsOneWidget);

    // mudar a quantidade invalida a prévia
    await tester.enterText(find.byKey(const Key('quantidade')), '6');
    await tester.pump();
    expect(find.text('Confirmar'), findsNothing);

    await tester.enterText(find.byKey(const Key('quantidade')), '5');
    await tester.tap(find.text('Ver custo'));
    await esperar(tester);
    await tester.tap(find.text('Confirmar'));
    await esperar(tester);
    await tester.pump(const Duration(seconds: 1)); // animação de fechar a folha
    expect(api.acoes, [
      {'acao': 'construir', 'tipo': 'mercado', 'n': 5},
    ]);
    expect(api.leiturasEstado, greaterThan(leituras));
    expect(find.byKey(const Key('quantidade')), findsNothing); // a folha fechou
    expect(find.textContaining('Construiu 5 mercado · 5 turnos'), findsOneWidget);
  });

  testWidgets('lote recusado oferece o máximo possível', (tester) async {
    final api = await abrirLogado(tester);
    api.respostaPrevia = (p) => p.n > 3
        ? const AcaoRecusada(motivo: 'ouro_insuficiente', mensagem: 'falta ouro', maximoPossivel: 3)
        : previaDemo('construir');

    await tester.tap(find.text('Explorar'));
    await esperar(tester);
    await tester.enterText(find.byKey(const Key('quantidade')), '10');
    await tester.tap(find.text('Ver custo'));
    await esperar(tester);
    expect(find.text('Não dá: falta ouro'), findsOneWidget);

    await tester.tap(find.text('Usar o máximo: 3'));
    await tester.pump();
    await tester.tap(find.text('Ver custo'));
    await esperar(tester);
    expect(api.previas.last, {'acao': 'explorar', 'n': 3});
    expect(find.text('Confirmar'), findsOneWidget);
  });

  testWidgets('aba Império mostra muralha e o desgaste da próxima virada', (tester) async {
    await abrirLogado(tester);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    expect(find.text('Desgaste'), findsOneWidget);
    expect(find.textContaining('prestígio ${inteiro(e.prestigio)} →'), findsOneWidget);
    expect(find.textContaining('Nível ${e.muralha} · '), findsOneWidget);

    await tester.tap(find.text('Reforçar muralha'));
    await esperar(tester);
    expect(find.textContaining('Nível ${e.muralha} de ${e.militar.muralhaMaximo}'), findsOneWidget);
  });

  testWidgets('aba Exército: treinar com prévia e exercício', (tester) async {
    final api = await abrirLogado(tester);
    api.respostaPrevia = (_) => previaDemo('treinar');
    api.respostaAcao = (_) => previaDemo('treinar');
    final e = EstadoImperio.fromJson(respostaDemo('estado'));

    await tester.tap(find.text('Exército').last); // aba
    await tester.pump();
    expect(find.textContaining('${e.soldados} soldados · limite ${inteiro(e.militar.limiteExercito)}'), findsOneWidget);
    expect(find.text('Infantaria'), findsOneWidget);
    expect(find.text(nomeFormacao(e.formacaoDefesa)), findsOneWidget); // formação de defesa

    await tester.tap(find.byTooltip('Treinar infantaria'));
    await esperar(tester);
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Infantaria')).selected, isTrue);
    expect(find.textContaining('Cada unidade: 33 ouro, 5 ferro'), findsWidgets); // Cartago: 30 × 1,1
    await tester.enterText(find.byKey(const Key('quantidade')), '10');
    await tester.tap(find.text('Ver custo'));
    await esperar(tester);
    expect(api.previas.last, {'acao': 'treinar', 'tipo': 'infantaria', 'n': 10});
    await tester.tap(find.text('Confirmar'));
    await esperar(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(api.acoes.last, {'acao': 'treinar', 'tipo': 'infantaria', 'n': 10});
    expect(find.textContaining('Treinou 10 infantaria'), findsOneWidget);

    await tester.tap(find.text('Fazer exercício'));
    await esperar(tester);
    expect(find.text('Exercício militar'), findsWidgets);
    await tester.tap(find.text('Ver custo'));
    await esperar(tester);
    expect(api.previas.last, {'acao': 'exercicio', 'n': 1});
  });

  testWidgets('aba Exército: estratagemas (comprar e usar com prévia)', (tester) async {
    final api = await abrirLogado(tester);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    await tester.tap(find.text('Exército').last);
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Celeiros cheios'), 300);
    await tester.pump();
    expect(find.textContaining('Você tem ${e.estratagemas.disponiveis}.'), findsOneWidget);
    for (final tipo in tiposEstratagema) {
      expect(find.text(efeitoEstratagema(e.estratagemas, tipo)), findsOneWidget);
    }

    await tester.tap(find.widgetWithText(OutlinedButton, 'Usar').at(1)); // fortificar
    await esperar(tester);
    expect(api.pedidosEstratagema.last, {'rota': 'previa', 'acao': 'estratagema', 'tipo': 'fortificar'});
    expect(find.text('Dura até'), findsOneWidget);
    await tester.tap(find.text('Confirmar'));
    await esperar(tester);
    expect(api.pedidosEstratagema.last, {'rota': 'acao', 'acao': 'estratagema', 'tipo': 'fortificar'});
  });
}
