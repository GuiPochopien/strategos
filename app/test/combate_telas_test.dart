import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:strategos/formatos.dart';
import 'package:strategos/modelos.dart';
import 'package:strategos/telas/combate_textos.dart';
import 'package:strategos/telas/noticias_tela.dart';

import 'apoio.dart';

/// Espera também as animações de rota e de folha inferior.
Future<void> navegar(WidgetTester tester) async {
  await esperar(tester);
  await tester.pump(const Duration(seconds: 1));
}

Future<ApiFalsa> abrirAtacar(WidgetTester tester) async {
  final api = await abrirLogado(tester);
  await tester.tap(find.text('Atacar').last); // aba
  await esperar(tester);
  return api;
}

void main() {
  final alvos = ListaAlvos.fromJson(respostaDemo('alvos'));
  final espionado = alvos.alvos.firstWhere((a) => a.espionagem != null);
  final relatorios = Relatorios.fromJson(respostaDemo('relatorios'));

  testWidgets('aba Atacar: alcance, alvos com o que é público e a própria defesa', (tester) async {
    await abrirAtacar(tester);
    expect(
      find.text('Alcance: impérios de ${inteiro(alvos.alcanceMin)} a ${inteiro(alvos.alcanceMax)} províncias'),
      findsOneWidget,
    );
    for (final a in alvos.alvos) {
      expect(find.text(a.nomeComSigla), findsOneWidget);
    }
    expect(find.text('Espionado'), findsOneWidget); // etiquetas curtas, de largura fixa
    // Pacote B: só os mais perto no Domínio, no alcance; a força só como comparação; busca por nome
    expect(find.textContaining(RegExp('mais fraco|parecido|mais forte')), findsNothing);
    expect(find.byKey(const Key('buscaAlvo')), findsOneWidget);
    expect(find.text('Seus ataques'), findsOneWidget); // os ataques montados também na aba Atacar
    expect(find.byKey(const Key('ataque_todas')), findsOneWidget);
    expect(find.text('Escudos'), findsOneWidget); // a predefinição de defesa em uso
    // as tropas da defesa montada (números maiores: ×100)
    expect(find.textContaining('2.000 infantaria · 1.000 arqueiros'), findsOneWidget);
    expect(find.text('Pedir trégua'), findsOneWidget);
  });

  testWidgets('alvos: busca por nome no round todo', (tester) async {
    final api = await abrirAtacar(tester);
    expect(api.buscas.last, isNull); // ao abrir: os mais perto no Domínio
    await tester.enterText(find.byKey(const Key('buscaAlvo')), 'Liga');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await esperar(tester);
    expect(api.buscas.last, 'Liga');
  });

  testWidgets('parecer fraco: na aba Atacar, com o custo em energia ou até quando vale', (tester) async {
    await abrirAtacar(tester);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    await tester.scrollUntilVisible(find.text('Pedir trégua'), 200, scrollable: find.byType(Scrollable).first);
    if (e.fracoAte != null && DateTime.now().isBefore(e.fracoAte!)) {
      expect(find.textContaining('Contraespionagem ativa até'), findsOneWidget);
    } else {
      expect(find.text('Contraespionagem'), findsOneWidget);
      expect(find.text('${numeroCurto(e.energia!.acoes['parecer_fraco']!)}\u00A0turnos'), findsOneWidget);
    }
  });

  testWidgets('defesa em uso: um toque troca para todas as tropas, grava no servidor e recarrega', (tester) async {
    final api = await abrirAtacar(tester);
    api.respostaAcaoCombate = (_) => const CombateAceito();
    final leituras = api.leiturasEstado;

    await tester.tap(find.text('Escudos'));
    await navegar(tester);
    expect(find.text('DEFESA'), findsOneWidget);
    // as defesas montadas e os espaços livres
    final folha = find.byType(BottomSheet);
    expect(find.descendant(of: folha, matching: find.text('Espaço livre')), findsWidgets);
    await tester.tap(find.descendant(of: folha, matching: find.text('Defesa total')));
    await navegar(tester);
    expect(api.pedidosCombate.last, {'rota': 'acao', 'acao': 'formacao_defesa', 'posicao': null});
    expect(api.leiturasEstado, greaterThan(leituras));
    expect(find.text('Feito: agora defende com todas as tropas.'), findsOneWidget);
  });

  testWidgets('trégua: prévia do servidor e confirmação', (tester) async {
    final api = await abrirAtacar(tester);
    final previa = previaCombateDemo('tregua') as CombateAceito;
    api.respostaAcaoCombate = (_) => CombateAceito(
      custo: previa.custo,
      duracaoTreguaHoras: previa.duracaoTreguaHoras,
      treguaAte: DateTime.utc(2026, 12, 5, 6),
    );

    await tester.tap(find.text('Pedir trégua'));
    await navegar(tester);
    expect(api.pedidosCombate.last, {'rota': 'previa', 'acao': 'tregua'});
    // quadro de custo: um item por recurso, inteiro
    expect(find.text('Custo'), findsOneWidget);
    expect(find.text('•  ${qtd(previa.custo['ouro']!)} ouro'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Pedir trégua'));
    await navegar(tester);
    expect(api.pedidosCombate.last, {'rota': 'acao', 'acao': 'tregua'});
    expect(find.textContaining('Feito: trégua até'), findsOneWidget);
  });

  testWidgets('faixa da trégua no topo de todas as abas (decisão 50)', (tester) async {
    final fim = DateTime.now().add(const Duration(hours: 3));
    await abrirLogado(tester, ajustarEstado: (e) => e['treguaAte'] = fim.toUtc().toIso8601String());
    expect(find.text('Trégua até ${dataHora(fim)}: ninguém ataca você'), findsOneWidget);
    await tester.tap(find.text('Exército').last);
    await tester.pump();
    expect(find.byKey(const Key('faixa_protecao')), findsOneWidget);
  });

  testWidgets('oponente: relatório válido e espionar de novo', (tester) async {
    final api = await abrirAtacar(tester);
    final novo = RelatorioEspionagem.fromJson({
      'sucesso': true,
      'chance': 0.75,
      'forcaDefesaEstimada': 512.4,
      'margemErro': 0.1,
      'composicao': {'infantaria': 0.5, 'arqueiros': 0.5},
      'formacaoDefesa': null,
      'espioesPerdidos': 0,
    });
    api.respostaAcaoCombate = (_) => CombateAceito(turnosGastos: 1, espionagem: novo);

    await tester.tap(find.text(espionado.nome));
    await navegar(tester);
    expect(find.text('O que seus espiões sabem'), findsOneWidget);
    // o relatório do espião em linhas "rótulo … valor"
    expect(find.text('Força de defesa'), findsOneWidget);

    await tester.tap(find.text('Espionar'));
    await navegar(tester);
    expect(api.pedidosCombate.last, {'rota': 'previa', 'acao': 'espionar', 'alvo': espionado.id});
    await tester.tap(find.widgetWithText(FilledButton, 'Espionar ${espionado.nome}'));
    await navegar(tester);
    expect(api.pedidosCombate.last, {'rota': 'acao', 'acao': 'espionar', 'alvo': espionado.id});
    // o resultado abre numa folha, uma informação por linha
    expect(find.text('ESPIONAGEM FEITA'), findsOneWidget);
    expect(find.text('512 (±10%)'), findsWidgets);
    expect(find.text('75%'), findsWidgets);
  });

  testWidgets('oponente: a espionagem que falha aparece numa folha e no quadro do espião', (tester) async {
    final api = await abrirAtacar(tester);
    api.respostaAcaoCombate = (_) => CombateAceito(
      turnosGastos: 1,
      espionagem: RelatorioEspionagem.fromJson({'sucesso': false, 'chance': 0.54, 'espioesPerdidos': 2}),
    );
    await tester.tap(find.text(espionado.nome));
    await navegar(tester);
    await tester.tap(find.text('Espionar'));
    await navegar(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Espionar ${espionado.nome}'));
    await navegar(tester);
    expect(find.text('A ESPIONAGEM FALHOU'), findsOneWidget);
    expect(find.textContaining('você perdeu 200 espiões'), findsOneWidget);
    expect(find.text('Espiões perdidos'), findsOneWidget);
    await tester.tap(find.text('Voltar para ${espionado.nome}'));
    await navegar(tester);
    expect(find.textContaining('Última tentativa falhou'), findsOneWidget);
  });

  testWidgets('oponente: sabotar mostra a prévia e o resultado', (tester) async {
    final api = await abrirAtacar(tester);
    api.respostaAcaoCombate = (_) => CombateAceito(
      turnosGastos: 2,
      sabotagem: RelatorioSabotagem.fromJson({
        'sucesso': true,
        'chance': 0.6,
        'corteProducao': 0.2,
        'sabotadaAte': '2026-12-05T11:50:00Z',
        'espioesPerdidos': 0,
      }),
    );
    await tester.tap(find.text(espionado.nome));
    await navegar(tester);
    await tester.tap(find.text('Sabotar'));
    await navegar(tester);
    expect(find.text('SABOTAR ${espionado.nome.toUpperCase()}'), findsOneWidget);
    expect(api.pedidosCombate.last, {'rota': 'previa', 'acao': 'sabotar', 'alvo': espionado.id});
    await tester.tap(find.widgetWithText(FilledButton, 'Sabotar ${espionado.nome}'));
    await navegar(tester);
    expect(api.pedidosCombate.last, {'rota': 'acao', 'acao': 'sabotar', 'alvo': espionado.id});
    expect(find.text('Corte'), findsOneWidget);
    expect(find.text('−20%'), findsOneWidget);
  });

  testWidgets('ataque: tropas e formação escolhidas vão para o servidor; abre o relatório', (tester) async {
    final api = await abrirAtacar(tester);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    final batalha = relatorios.batalhas.firstWhere((b) => b.ataque);
    final chegada = DateTime.now().add(const Duration(minutes: 20));
    api.respostaAcaoCombate = (_) => CombateAceito(turnosGastos: 3, batalha: batalha.relatorio, voltaEm: chegada);

    await tester.tap(find.text(espionado.nome));
    await navegar(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Atacar'));
    await navegar(tester);
    expect(find.text('Atacar ${espionado.nome}'), findsOneWidget);
    expect(find.text('Cerco'), findsOneWidget); // ainda não existe: aparece apagado

    // ataque salvo (só cavalaria, que está em marcha no modo demonstração): um toque preenche as tropas,
    // limitadas ao que o império tem em casa
    await tester.tap(find.textContaining('Cavalaria · 1.000'));
    await tester.pump();
    expect(tester.widget<TextField>(find.byKey(const Key('tropa_infantaria'))).controller!.text, '0');
    if ((e.tropas['cavalaria'] ?? 0) > 0) {
      final campo = tester.widget<TextField>(find.byKey(const Key('tropa_cavalaria')));
      expect(campo.controller!.text, campoDeUnidades(e.tropas['cavalaria']!.clamp(0, 10)));
    }
    await tester.tap(find.text('Mandar todas'));
    await tester.pump();

    await tester.tap(find.text('Saque'));
    await tester.enterText(find.byKey(const Key('tropa_infantaria')), '1000'); // 10 unidades do servidor
    await tester.pump();
    final tropas = {
      for (final t in ['infantaria', 'lanceiros', 'arqueiros', 'cavalaria', 'cerco'])
        if ((e.tropas[t] ?? 0) > 0) t: t == 'infantaria' ? 10 : e.tropas[t]!,
    };
    // decisão 34: sem escolha de formação; a da civilização (os mercenários de Cartago) vale sozinha
    expect(find.textContaining('vale a Mercenários da sua civilização'), findsOneWidget);
    // decisão 50: o custo é pedido sozinho, um pouco depois da última mudança
    await tester.pump(const Duration(milliseconds: 400));
    await esperar(tester);
    expect(api.pedidosCombate.last, {
      'rota': 'previa',
      'acao': 'atacar',
      'alvo': espionado.id,
      'tipo': 'saque',
      'tropas': tropas,
      'formacao': null,
    });
    expect(find.text('Custo'), findsOneWidget);
    // força estimada pelo servidor, comparada com a defesa do relatório do espião
    final forca = (previaCombateDemo('atacar') as CombateAceito).forcaAtaqueEstimada!;
    expect(find.text('Força do seu ataque'), findsOneWidget);
    expect(find.text(inteiro(forca.round())), findsOneWidget);
    expect(find.text('Ataque ÷ defesa'), findsOneWidget);
    expect(find.textContaining('O ataque vence acima de 1'), findsOneWidget);
    // a volta das tropas, calculada pelo servidor
    final volta = (previaCombateDemo('atacar') as CombateAceito).minutosRetorno!;
    expect(find.textContaining('as tropas voltam em ${minutos(volta)}'), findsOneWidget);

    final total = tropas.values.fold(0, (a, b) => a + b);
    await tester.tap(find.text('Atacar com ${qtd(total)}'));
    await navegar(tester);
    expect(api.pedidosCombate.last['rota'], 'acao');
    expect(find.text(batalha.venceu ? 'Vitória' : 'Derrota'), findsOneWidget);
    expect(find.text('Forças'), findsOneWidget);
    expect(find.textContaining('as tropas chegam ${dataHora(chegada)}'), findsOneWidget);
  });

  testWidgets('relatórios: batalhas de ataque e de defesa e espionagens', (tester) async {
    await abrirAtacar(tester);
    await tester.tap(find.text('Relatórios'));
    await navegar(tester);
    final defesa = relatorios.batalhas.firstWhere((b) => !b.ataque);
    final linhaDefesa = find.textContaining('${nomeTipoAtaque(defesa.tipo)} de ${defesa.oponente}');
    expect(linhaDefesa, findsOneWidget);
    // a espionagem do demo é sorteada: pode haver falhas antes do sucesso
    final sucesso = relatorios.espionagens.firstWhere((e) => e.relatorio.sucesso);
    expect(find.textContaining('Sucesso · ${sucesso.alvo} ·'), findsWidgets);

    await tester.tap(linhaDefesa);
    await navegar(tester);
    expect(find.textContaining('contra você'), findsOneWidget);
    expect(find.text(defesa.venceu ? 'Vitória' : 'Derrota'), findsOneWidget);
  });

  testWidgets('oponente: histórico público com as batalhas dele', (tester) async {
    await abrirAtacar(tester);
    final rival = alvos.alvos.firstWhere((a) => a.nome == 'Liga do Norte');
    final historico = noticiasDoJson(
      (respostaDemo('noticias_imperios')['porImperio'] as Map<String, dynamic>)[rival.id] as Map<String, dynamic>,
    );
    // (o campo de busca também rola: a lista é o primeiro Scrollable)
    await tester.scrollUntilVisible(find.text(rival.nomeComSigla), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text(rival.nomeComSigla));
    await navegar(tester);
    await tester.scrollUntilVisible(find.text('Histórico público'), 200);
    for (final n in historico.whereType<NoticiaTregua>()) {
      expect(find.text(textoNoticia(n).$1), findsWidgets);
    }
    expect(historico, isNotEmpty);
  });
}
