import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:strategos/modelos.dart';
import 'package:strategos/telas/exercito_tela.dart';
import 'package:strategos/telas/guia.dart';
import 'package:strategos/telas/painel_acao.dart';
import 'package:strategos/telas/tutorial_conclusao.dart';

import 'apoio.dart';

void main() {
  test('guia: recompensa a receber vem antes; depois o próximo passo e a aba dele', () {
    final g = GuiaControlador();
    final inicial = respostaDemo('estado');
    inicial['tutorial']['obrigatorio'] = true;
    g.atualizar(Tutorial.fromJson(inicial['tutorial'] as Map<String, dynamic>));
    expect(g.aReceber, isTrue);
    expect(g.abaGuiada, Aba.imperio);
    expect(g.requisito, isNull);

    final estado = respostaDemo('estado');
    guiado({'construir_mina', 'construir_fazenda_e_mercado', 'explorar', 'governar_em_lote_5'})(estado);
    g.atualizar(Tutorial.fromJson(estado['tutorial'] as Map<String, dynamic>));
    expect(g.aReceber, isFalse);
    expect(g.guiaAcao(TipoAcao.treinar), isTrue);
    expect(g.abaGuiada, Aba.exercito);

    g.oculto = true;
    expect([g.abaGuiada, g.requisito], [null, null]);
    expect(g.emAndamento, isTrue);
  });

  test('tutorial obrigatório: só a ação do passo atual (receber e pular sempre valem)', () {
    final estado = respostaDemo('estado');
    tutorialCom({})(estado);
    final livre = Tutorial.fromJson(estado['tutorial'] as Map<String, dynamic>);
    expect(livre.permite('explorar'), isTrue); // sem obrigatorio, o app não trava nada
    estado['tutorial']['obrigatorio'] = true;
    final t = Tutorial.fromJson(estado['tutorial'] as Map<String, dynamic>);
    expect(t.atual!.passo, 'construir_mina');
    expect(t.permite('construir', tipo: 'mina'), isTrue);
    expect(t.permite('construir'), isTrue);
    expect(t.permite('construir', tipo: 'casa'), isFalse);
    expect(t.permite('explorar'), isFalse);
    expect(t.permite('sabotar'), isFalse);
    expect([t.permite('governar'), t.permite('pular_tutorial'), t.permite('tutorial')], [false, true, true]);
  });

  testWidgets('boas-vindas do Velho General: três telas; pular abre a folha de pular o tutorial', (tester) async {
    final api = await abrirLogado(tester, ajustarEstado: guiado({}));
    await tester.pumpAndSettle();
    expect(find.textContaining('Salve, governante do'), findsOneWidget);
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Crescer'), findsOneWidget);
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Vou te ensinar o básico em'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Pular o tutorial')));
    await tester.pumpAndSettle();
    expect(find.text('PULAR O TUTORIAL'), findsOneWidget);
    expect(api.pedidosTutorial.last, {'rota': 'previa', 'acao': 'pular_tutorial'});
  });

  testWidgets('tela de celular: o guia aparece mesmo com o botão do passo abaixo da dobra', (tester) async {
    await abrirLogado(tester, ajustarEstado: guiado({}));
    tester.view.physicalSize = const Size(400, 860); // depois do abrirLogado, que abre em tela grande
    await passarBoasVindas(tester);
    expect(find.text('VELHO GENERAL'), findsOneWidget); // o balão do passo, com a fala do mentor
  });

  testWidgets('tela escurecida: só o botão do passo responde; pílula com o passo e Pular', (tester) async {
    final api = await abrirLogado(tester, ajustarEstado: guiado({}));
    await passarBoasVindas(tester);
    final t = EstadoImperio.fromJson(api.estadoJson()).tutorial;
    expect(find.text('TUTORIAL · PASSO 1 DE ${t.passos.length}'), findsWidgets); // pílula e cartão
    expect(find.text('Construa uma mina'), findsOneWidget); // título do balão
    expect(find.text('VELHO GENERAL'), findsOneWidget); // a fala do mentor no balão
    expect(find.textContaining('Todo império começa no chão que pisa'), findsOneWidget);
    // a recompensa no balão, um item por linha
    for (final (nome, n) in linhasRecompensa(t.atual!.recompensa)) {
      expect(find.text(nome), findsWidgets);
      expect(find.text('+$n'), findsWidgets);
    }
    // fora do alvo, o toque não chega: a folha de Explorar não abre
    await tester.tap(find.text('Explorar'), warnIfMissed: false);
    await esperar(tester);
    expect(api.previas, isEmpty);
    expect(find.byKey(const Key('quantidade')), findsNothing);

    await tester.tap(find.text('Construir'));
    await esperar(tester);
    await tester.pump(const Duration(seconds: 1));
    // a folha abre com a mina escolhida e o custo já calculado; o balão fica no alto, longe do custo
    expect(api.previas.last, {'acao': 'construir', 'tipo': 'mina', 'n': 1});
    expect(find.textContaining('Toque no botão para confirmar'), findsOneWidget);
    expect(find.text('Construir 1 mina'), findsOneWidget);
  });

  testWidgets('recompensa automática: o estado novo mostra "Passo concluído" e o próximo', (tester) async {
    final api = await abrirLogado(tester, ajustarEstado: guiado({}));
    await passarBoasVindas(tester);
    await tester.tap(find.text('Construir'));
    await esperar(tester);
    await tester.pump(const Duration(seconds: 1));
    api.ajustarEstado = guiado({'construir_mina'}); // o servidor entregou a recompensa com a ação
    await tester.tap(find.text('Construir 1 mina'));
    await esperar(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(api.acoes.last, {'acao': 'construir', 'tipo': 'mina', 'n': 1});
    final t = EstadoImperio.fromJson(api.estadoJson()).tutorial;
    expect(find.text('PASSO 1 DE ${t.passos.length} CONCLUÍDO'), findsOneWidget);
    expect(find.text('Mina construída'), findsOneWidget);
    expect(find.text('O VELHO GENERAL TE DEU'), findsOneWidget);
    expect(find.textContaining('Próximo: '), findsOneWidget);
    await tester.tap(find.text('Próximo passo'));
    await tester.pumpAndSettle();
    expect(find.text('TUTORIAL · PASSO 2 DE ${t.passos.length}'), findsWidgets);
  });

  testWidgets('pular nas boas-vindas: uma confirmação e uma tela "Tutorial pulado"', (tester) async {
    final api = await abrirLogado(tester, ajustarEstado: guiado({}));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Pular')));
    await tester.pumpAndSettle();
    expect(find.text('PULAR O TUTORIAL'), findsOneWidget);
    // como o servidor: depois de pular, todos os passos recebidos e o tutorial obrigatório continua marcado
    api.ajustarEstado = (e) {
      guiado({})(e);
      tutorialCom(null)(e);
    };
    await tester.tap(find.widgetWithText(FilledButton, 'Pular o tutorial'));
    await tester.pumpAndSettle();
    expect(api.pedidosTutorial.where((p) => p['rota'] == 'acao'), hasLength(1));
    expect(find.text('TUTORIAL PULADO'), findsOneWidget);
    await tester.tap(find.text('Começar a jogar'));
    await tester.pumpAndSettle();
    expect(find.text('TUTORIAL PULADO'), findsNothing);
    expect(find.text('PULAR O TUTORIAL'), findsNothing);
    expect(find.textContaining('Salve, governante'), findsNothing);
    // uma nova leitura do estado (turno, ação) não traz nada de novo
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atualizar'));
    await tester.pumpAndSettle();
    expect(find.text('TUTORIAL PULADO'), findsNothing);
  });

  testWidgets('pular pela pílula: confirmação e a tela "Tutorial pulado"', (tester) async {
    final api = await abrirLogado(tester, ajustarEstado: guiado({}));
    await passarBoasVindas(tester);
    await tester.tap(find.text('Pular o tutorial').last); // o da pílula (o do cartão fica na sombra)
    await tester.pumpAndSettle();
    expect(api.pedidosTutorial.last, {'rota': 'previa', 'acao': 'pular_tutorial'});
    api.ajustarEstado = tutorialCom(null);
    await tester.tap(find.widgetWithText(FilledButton, 'Pular o tutorial'));
    await tester.pumpAndSettle();
    expect(api.pedidosTutorial.last, {'rota': 'acao', 'acao': 'pular_tutorial'});
    expect(find.text('TUTORIAL PULADO'), findsOneWidget);
    expect(find.text('PRESENTES DO TREINO'), findsOneWidget);
    await tester.tap(find.text('Começar a jogar'));
    await tester.pumpAndSettle();
    expect(find.text('TUTORIAL PULADO'), findsNothing);
    expect(find.textContaining('TUTORIAL · PASSO'), findsNothing);
  });

  testWidgets('passo cumprido sem recompensa (sem província livre): o guia aponta Receber', (tester) async {
    final api = await abrirLogado(
      tester,
      ajustarEstado: (e) {
        guiado({'construir_mina', 'construir_fazenda_e_mercado', 'explorar', 'governar_em_lote_5'})(e);
        (e['tutorial']['passos'] as List)[4]['cumprido'] = true;
      },
    );
    expect(find.text('Recompensa do passo'), findsOneWidget);
    await tester.tap(find.textContaining('Receber +'));
    await tester.pumpAndSettle();
    expect(api.pedidosTutorial.last, {'rota': 'previa', 'acao': 'tutorial', 'passo': 'treinar_tropas'});
    await tester.tap(find.text('Receber a recompensa'));
    await tester.pumpAndSettle();
    expect(api.pedidosTutorial.last['rota'], 'acao');
  });

  testWidgets('guia: governar em lote já abre com a quantidade do passo', (tester) async {
    final api = await abrirLogado(
      tester,
      ajustarEstado: guiado({'construir_mina', 'construir_fazenda_e_mercado', 'explorar'}),
    );
    expect(find.textContaining('Toque em Governar'), findsOneWidget);
    await tester.tap(find.text('Governar'));
    await esperar(tester);
    expect(api.previas.last, {'acao': 'governar', 'n': 5});
    expect(find.text('Governar 5 turnos'), findsOneWidget);
  });

  testWidgets('guia: o passo de treinar leva a Treinar tropas, com uma tropa que o império não tem', (tester) async {
    await abrirLogado(
      tester,
      ajustarEstado: guiado({'construir_mina', 'construir_fazenda_e_mercado', 'explorar', 'governar_em_lote_5'}),
    );
    expect(find.text('Toque em Exército.'), findsOneWidget);
    await tester.tap(find.text('Exército').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Toque em Treinar tropas'), findsOneWidget);
    await tester.tap(find.text('Treinar tropas'));
    await tester.pumpAndSettle();
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    final sugerida = tipoDoTutorial(e)!;
    expect(e.tropas[sugerida] ?? 0, 0);
    expect(tester.widget<TextField>(find.byKey(Key('treinar_$sugerida'))).controller!.text, '1');
  });
}

/// Passa pelas três telas de boas-vindas do Velho General e começa o treino.
Future<void> passarBoasVindas(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.text('Continuar'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Continuar'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Começar o treino'));
  await tester.pumpAndSettle();
}
