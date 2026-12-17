import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:strategos/api/demo.dart';
import 'package:strategos/app.dart';
import 'package:strategos/formatos.dart';
import 'package:strategos/modelos.dart';

import 'apoio.dart';

/// Espera os futures da API falsa sem pumpAndSettle (a contagem de turnos tem um timer periódico).
Future<void> esperar(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Tela alta, para as listas montarem todos os itens.
void telaGrande(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<ApiFalsa> abrirLogado(WidgetTester tester, {bool temImperio = true}) async {
  telaGrande(tester);
  final api = ApiFalsa()..temImperio = temImperio;
  final sessao = DemoSessao();
  await sessao.entrar('a@b.c', 'senha123');
  await tester.pumpWidget(StrategosApp(sessao: sessao, api: api));
  await esperar(tester);
  return api;
}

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
    expect(find.text('China Han'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Seu nome no jogo'), 'Ana');
    await tester.enterText(find.widgetWithText(TextFormField, 'Nome do império'), 'Cartago Nova');
    await tester.tap(find.text('Fundar império'));
    await tester.pump();
    expect(find.text('Escolha uma civilização'), findsOneWidget);
    expect(api.entradas, isEmpty);

    await tester.tap(find.text('Cartago'));
    await tester.tap(find.text('Fundar império'));
    await esperar(tester);
    expect(api.entradas, [
      {'nomeExibicao': 'Ana', 'nomeImperio': 'Cartago Nova', 'civilizacao': 'cartago'},
    ]);
    expect(find.text('Cartago Nova'), findsOneWidget); // título da tela do império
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
    expect(find.textContaining('${e.civilizacao} · Dia '), findsOneWidget);
  });

  testWidgets('abas ainda sem regra mostram "em breve"', (tester) async {
    await abrirLogado(tester);
    await tester.tap(find.text('Ranking'));
    await tester.pump();
    expect(find.text('Em breve'), findsOneWidget);
    await tester.tap(find.text('Império'));
    await tester.pump();
    expect(find.text('Ações'), findsOneWidget);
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
    expect(find.text('ouro 400, pedra 50'), findsOneWidget);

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
}
