import 'package:flutter_test/flutter_test.dart';
import 'package:strategos/formatos.dart';
import 'package:strategos/modelos.dart';
import 'package:strategos/telas/ausencia_folha.dart';
import 'package:strategos/telas/combate_textos.dart';
import 'package:strategos/telas/terreno_do_dia.dart';
import 'package:strategos/telas/noticias_tela.dart';
import 'package:strategos/telas/painel_acao.dart';
import 'package:strategos/telas/tutorial_cartao.dart';

import 'apoio.dart';

void main() {
  test('formação: quanto falta para o bônus, contando que as novas tropas entram (decisão 48)', () {
    const retirada = Formacao(
      id: 'retirada_fingida',
      civilizacao: 'mongois',
      custoOuroPorSoldado: 0,
      efeitos: {'cavalaria_se_defensor_nao_espionou_24h': 1.4, 'senao': 0.9},
      requisitos: {'cavalaria': 0.6},
    );
    // 10 de cavalaria em 70: faltam n com (10 + n) / (70 + n) >= 0,6 → n = 80
    expect(retirada.falta({'cavalaria': 10, 'infantaria': 60}), {'cavalaria': 80});
    expect(faltaParaFormacao(retirada, {'cavalaria': 10, 'infantaria': 60}), '8.000 de cavalaria (60%)');
    expect(retirada.falta({'cavalaria': 90, 'infantaria': 60}), isEmpty);
    expect(avisoFormacao(retirada, {'cavalaria': 90, 'infantaria': 60}), isNull);
    // a Muralha hoplita pede infantaria e lanceiros somados (condição de grupo do config)
    const hoplita = Formacao(
      id: 'muralha_hoplita',
      civilizacao: 'esparta',
      custoOuroPorSoldado: 0,
      efeitos: {'defesa': 1.35, 'se_infantaria_lanceiros_ao_menos': 0.7},
    );
    expect(hoplita.falta({'infantaria': 30, 'lanceiros': 10, 'arqueiros': 60}), {'infantaria_lanceiros': 100});
    expect(
      avisoFormacao(hoplita, {'infantaria': 30, 'lanceiros': 10, 'arqueiros': 60}),
      'Atenção: inclua mais 10.000 de infantaria ou lanceiros (70%) para ter o bônus da Muralha hoplita.',
    );
    // os espiões não contam
    expect(hoplita.falta({'infantaria': 70, 'arqueiros': 30, 'espioes': 500}), isEmpty);
  });

  test('tropas de 100 em 100: o campo arredonda para a centena mais próxima (decisão 49)', () {
    expect(arredondado('98')?.texto, '100');
    expect(arredondado('149')?.texto, '100');
    expect(arredondado('150')?.texto, '200');
    expect(arredondado('49')?.texto, '0');
    expect(arredondado('300'), isNull);
    expect(arredondado(''), isNull);
    // sem passar do máximo: arredonda para baixo
    expect(arredondado('180', maximo: 1)?.texto, '100');
    expect(arredondado('98')?.aviso, 'Atenção: 98 virou 100. As tropas vão de 100 em 100.');
  });

  test('tropas de 100 em 100: 98 e 101 ficam fora do passo', () {
    expect(
      [foraDoPasso('98'), foraDoPasso('101'), foraDoPasso('1.000'), foraDoPasso(''), foraDoPasso('300')],
      [true, true, false, false, false],
    );
  });

  test('lê as respostas reais do servidor', () {
    final round = InfoRound.fromJson(respostaDemo('round_sem_imperio'));
    expect(round.nome, 'Alfa 1');
    expect(round.temImperio, isFalse);
    expect(round.nomeExibicao, isNull);
    expect(round.civilizacoes.map((c) => c.nome), contains('China Han'));

    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    expect(e.nome, 'Império do Leste');
    expect([e.alianca?.sigla, e.alianca?.cargo], ['LEG', Cargo.lider]);
    expect(e.recursos.keys, containsAll(recursos));
    expect(e.tiposConstrucao, contains('mercado'));
    expect(e.tiposConstrucao.first, 'casa'); // ordem de exibição, não a do jsonb
    expect(e.militar.tiposTropa.first, 'infantaria');
    expect(e.militar.custoTreino['infantaria']!['ouro'], greaterThan(0));
    // as batalhas do demo são sorteadas: confere a soma, não um número fixo
    // os soldados contam também os que estão em marcha
    final todas = [...e.tropas.entries, ...e.tropasFora.entries].where((t) => t.key != 'espioes');
    expect(e.soldados, todas.fold(0, (a, t) => a + t.value));
    expect(e.marchas, hasLength(1));
    expect(e.marchas.first.soldados, e.tropasFora.values.fold(0, (a, b) => a + b));
    expect(e.marchas.first.saque['ouro'], greaterThan(0));
    expect(e.muralha, inInclusiveRange(1, 2)); // reforçada a 2; perde 1 se o saque do rival (sorteado) vencer
    expect(e.desgaste.algumEfeito, isTrue);

    // regras de dezembro: imposto, conta da produção, quartel e muralha
    // economia pelo relógio: o contador é a energia (15 por hora, até 100)
    expect([e.energia!.porHora, e.energia!.maximo], [15, 100]);
    expect(e.economia!.msPorTurno, 20 * 60 * 1000);
    expect(e.imposto!.taxa, 0.15);
    expect([e.imposto!.minima, e.imposto!.maxima, e.imposto!.passo], [0.05, 0.4, 0.05]);
    expect(e.imposto!.moralPorTurno(0.4), lessThan(0));
    expect(e.imposto!.fatorCrescimento(0.05), greaterThan(1));
    for (final r in recursos) {
      final soma = e.producaoDetalhada.linhas[r]!.fold(0.0, (s, l) => s + l.valor);
      expect((soma + 1e-9).floorToDouble(), e.producaoPorTurno[r], reason: r); // a produção do turno é inteira
    }
    expect(e.producaoDetalhada.linhas['ouro']!.map((l) => l.fonte), contains('imposto'));
    expect(e.militar.muralhaBonus, closeTo(0.02 * e.muralha, 1e-9));
    expect(e.militar.muralhaManutencaoPedra, greaterThan(0));
    // o desconto do quartel nas tropas saiu no round novo (decisão 7 substituída); o campo continua no estado
    expect(e.militar.descontoComMaisUmQuartel, greaterThanOrEqualTo(e.militar.descontoTropas));

    final p = previaDemo('construir');
    // construir gasta 1 turno por obra (decisão do dono), e a prévia traz o saldo por turno depois
    expect(p, isA<AcaoAceita>().having((a) => a.turnosGastos, 'turnos', greaterThan(0)));
    expect((p as AcaoAceita).saldoPorTurnoDepois, isNotNull);
  });

  test('lê alvos, relatórios e o combate do estado', () {
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    // decisão 34: sem formações gerais; Cartago só tem os mercenários, que atacam
    expect(e.formacaoDefesa, isNull);
    expect(e.formacoesGerais, isFalse);
    expect(e.tropasCivilizacao.ataque, isNotEmpty);
    expect(e.elo, greaterThan(0));
    expect(e.combate.turnosAtaque, greaterThan(0));
    expect(e.combate.formacoesAtaque.map((f) => f.id), ['mercenarios']);
    expect(e.combate.formacoesDefesa, isEmpty);
    expect(e.combate.custoTregua['ouro'], greaterThan(0));

    final lista = ListaAlvos.fromJson(respostaDemo('alvos'));
    expect(lista.alcanceMin, lessThan(lista.alcanceMax));
    final espionado = lista.alvos.firstWhere((a) => a.espionagem != null);
    expect(espionado.espionagem!.relatorio.sucesso, isTrue);
    expect(espionado.espionagem!.relatorio.composicao, isNotEmpty);
    expect(lista.alvos.where((a) => a.treino), isNotEmpty);
    expect(lista.alvos.where((a) => !a.noAlcance).map((a) => a.impedimento), everyElement('fora do seu alcance'));
    // espionar e sabotar só no alcance: os de fora ficam sem os botões
    expect(lista.alvos.where((a) => !a.noAlcance).every((a) => !a.espionavel), isTrue);
    expect(lista.alvos.where((a) => a.noAlcance && !a.aliado).every((a) => a.espionavel), isTrue);

    final r = Relatorios.fromJson(respostaDemo('relatorios'));
    expect(r.batalhas.map((b) => b.ataque), containsAll([true, false]));
    final ataque = r.batalhas.firstWhere((b) => b.ataque);
    expect(ataque.relatorio.enviadas.values.fold(0, (a, b) => a + b), greaterThan(0));
    expect(ataque.venceu, ataque.relatorio.atacanteVenceu);
    expect(r.espionagens.firstWhere((e) => e.relatorio.sucesso).alvo, espionado.nome);

    expect(
      previaCombateDemo('atacar'),
      isA<CombateAceito>()
          // 10 turnos (Cartago); o clima do dia do demo é sorteado e a montanha soma 4
          .having((a) => a.turnosGastos, 'energia', inInclusiveRange(10, 14))
          .having((a) => a.forcaAtaqueEstimada, 'força estimada', greaterThan(0)),
    );
    expect(previaCombateDemo('espionar'), isA<CombateAceito>());
  });

  test('lê o ranking com a linha do próprio império', () {
    final r = Ranking.fromJson(respostaDemo('ranking'));
    expect(r.total, greaterThan(1));
    for (final c in [r.dominio, r.estratego]) {
      expect([for (final l in c.lista) l.posicao], [for (var i = 1; i <= c.lista.length; i++) i]);
      for (var i = 1; i < c.lista.length; i++) {
        expect(c.lista[i - 1].valor, greaterThanOrEqualTo(c.lista[i].valor));
      }
      expect(c.voce!.proprio, isTrue);
      expect(c.lista.where((l) => l.treino).every((l) => l.dono == null), isTrue);
    }
    final fora = Classificacao.fromJson({
      'lista': [respostaDemo('ranking')['dominio']['lista'].firstWhere((l) => l['proprio'] != true)],
      'voce': respostaDemo('ranking')['dominio']['voce'],
    });
    expect(fora.voceForaDaLista, isTrue);
  });

  test('notícias: textos do ponto de vista de quem lê', () {
    final noticias = noticiasDoJson(respostaDemo('noticias'));
    expect(noticias, isNotEmpty);
    Citado c(String nome) => Citado(id: nome, nome: nome, civilizacao: 'roma', civilizacaoNome: 'Roma');
    NoticiaBatalha b({String? papel, bool venceu = true, String tipo = 'invasao', int prov = 3, double? prestigio}) =>
        NoticiaBatalha(
          id: 'x',
          em: DateTime(2026),
          atacante: c('A'),
          defensor: c('D'),
          tipoAtaque: tipo,
          atacanteVenceu: venceu,
          provinciasTomadas: prov,
          papel: papel,
          prestigio: prestigio,
        );
    expect(textoNoticia(b()), ('A invadiu D e tomou 3 províncias.', Tom.neutro));
    expect(textoNoticia(b(venceu: false, tipo: 'saque')).$1, 'D resistiu a um saque de A.');
    expect(textoNoticia(b(papel: 'defesa', venceu: false, tipo: 'saque', prestigio: 8.4)), (
      'Você resistiu a um saque de A. +8 prestígio.',
      Tom.bom,
    ));
    expect(textoNoticia(b(papel: 'defesa', prov: 1)), ('A invadiu você e tomou 1 província.', Tom.ruim));
    expect(textoNoticia(b(papel: 'ataque', venceu: false, prestigio: -3)).$2, Tom.ruim);
    expect(
      textoNoticia(NoticiaEspionagemSofrida(id: 'e', em: DateTime(2026), espiao: c('A'))).$1,
      'Espiões de A falharam ao espionar você.',
    );
  });

  test('tutorial: passos do estado, recompensas em texto e pedidos', () {
    final t = EstadoImperio.fromJson(respostaDemo('estado')).tutorial;
    // o passo de governar saiu (Pacote A): oito passos, e a recompensa de turnos vira energia
    expect(t.passos, hasLength(8));
    expect(t.passos.first.requisito, isA<RequisitoConstruir>());
    expect(t.passos.map((p) => p.requisito), isNot(contains(isA<RequisitoGovernarLote>())));
    expect(t.passos[2].recompensa.energia, isTrue);
    expect(t.passos.where((p) => p.recebido), isNotEmpty);
    expect(
      textoRecompensa(const RecompensaTutorial(construcoes: {'mina': 1}, recursos: {'comida': 300})),
      '+1 mina, +30.000 comida', // recursos e tropas ×100 na tela
    );
    expect(
      textoRecompensa(const RecompensaTutorial(tropas: {'espioes': 10}, estratagemas: 1)),
      '+1.000 espiões, +1 estratagema',
    );
    expect(textoRecompensa(const RecompensaTutorial()), 'sem recompensa');
    expect(instrucaoPasso(const RequisitoConstruir(['fazenda', 'mercado'])).$1, 'Construa uma fazenda e um mercado');
    expect(const ReceberPasso('explorar').toJson(), {'acao': 'tutorial', 'passo': 'explorar'});
    expect(const PularTutorial().toJson(), {'acao': 'pular_tutorial'});
  });

  test('sabotagem: resposta, relatórios, notícias e estado', () {
    final r = ResultadoCombate.fromJson({
      'ok': true,
      'turnosGastos': 2,
      'relatorio': {'sucesso': false, 'chance': 0.3, 'duracaoHoras': null, 'corteProducao': null, 'espioesPerdidos': 4},
    });
    // a sabotagem que falhou não traz corteProducao; a espionagem traz composicao
    expect((r as CombateAceito).espionagem, isNull);
    final aceito = ResultadoCombate.fromJson({
      'ok': true,
      'relatorio': {'sucesso': true, 'chance': 0.6, 'corteProducao': 0.2, 'sabotadaAte': '2026-12-05T11:50:00Z'},
    }) as CombateAceito;
    expect(aceito.sabotagem!.corteProducao, 0.2);
    expect(aceito.espionagem, isNull);

    final rel = Relatorios.fromJson(respostaDemo('relatorios'));
    expect(rel.sabotagens, isNotEmpty);
    expect(rel.sabotagensSofridas.where((s) => s.sucesso).every((s) => s.sabotador == null), isTrue);
    expect(rel.sabotagensSofridas.where((s) => !s.sucesso).every((s) => s.sabotador != null), isTrue);
    final e = EstadoImperio.fromJson(respostaDemo('estado'));
    expect(e.combate.turnosSabotar, greaterThan(0));
    expect(
      textoNoticia(NoticiaSabotagemSofrida(id: '1', em: DateTime(2026), sucesso: true)).$1,
      'Sua produção foi sabotada, e não se sabe por quem.',
    );
  });

  test('estratagemas: estado, pedidos e respostas', () {
    final e = EstadoImperio.fromJson(respostaDemo('estado')).estratagemas;
    expect(e.custoPrestigio, greaterThan(0));
    expect(e.marchaForcadaTurnos, lessThan(0));
    expect(const ComprarEstratagemas(2).toJson(), {'acao': 'comprar_estratagema', 'n': 2});
    expect(const UsarEstratagema('fortificar').toJson(), {'acao': 'estratagema', 'tipo': 'fortificar'});
    final ativo = Estratagemas.fromJson({
      'disponiveis': 1,
      'ativos': {'marchaForcada': true, 'espioesDuplos': false, 'fortificadoAte': '2026-12-05T11:50:00Z'},
    });
    expect([for (final t in tiposEstratagema) ativo.ativo(t)], [true, true, false, false]);
    final r = ResultadoEstratagema.fromJson({'ok': false, 'motivo': 'ja_ativo', 'mensagem': 'já está ativo'});
    expect((r as EstratagemaRecusado).motivo, 'ja_ativo');
  });

  test('ausência: novidades e textos', () {
    final a = Ausencia.fromJson(respostaDemo('ausencia'));
    expect(a.horas, greaterThan(0));
    expect(Ausencia.nada.temNovidade, isFalse);
    final b = Ausencia.fromJson({
      'desde': '2026-12-01T12:00:00Z',
      'horas': 30,
      'turnos': {'ganhos': 80, 'perdidos': 12},
      'desgaste': {'dias': 1, 'prestigio': -3.2, 'muralha': -1, 'moral': 0},
      'ataques': [
        {
          'id': '1',
          'em': '2026-12-01T20:00:00Z',
          'atacante': {'id': '9', 'nome': 'Esparta'},
          'tipo': 'invasao',
          'venceu': false,
          'perdas': {'infantaria': 12, 'arqueiros': 0},
          'levou': {'ouro': 0, 'comida': 0, 'provincias': 3},
          'prestigio': -5,
        },
      ],
      'espionagensSofridas': [
        {
          'id': '1',
          'em': '2026-12-01T19:00:00Z',
          'espiao': {'id': '9', 'nome': 'Esparta'},
        },
        {
          'id': '2',
          'em': '2026-12-01T19:30:00Z',
          'espiao': {'id': '9', 'nome': 'Esparta'},
        },
      ],
      'exercitosVoltaram': [
        {
          'id': '3',
          'em': '2026-12-01T21:00:00Z',
          'alvo': {'id': '5', 'nome': 'Tebas'},
          'tropas': {'cavalaria': 9, 'infantaria': 40},
          'saque': {'ouro': 120.7, 'comida': 30.2, 'pedra': 0, 'ferro': 0},
        },
      ],
      'protecaoAcabou': true,
      'treguaAcabou': false,
    });
    expect(b.temNovidade, isTrue);
    expect(linhasAusencia(b).map((l) => l.$1), [
      'Esparta venceu uma invasão contra você. Levou 3 províncias. Você perdeu 1.200 infantaria. -5 prestígio.',
      'Seu exército voltou do ataque a Tebas com 4.000 infantaria, 900 cavalaria, trazendo 12.000 ouro, 3.000 comida.', // o saque chega inteiro do servidor,
      'Espiões de Esparta falharam ao espionar você (2 vezes).',
      'Sua proteção de iniciante acabou: agora podem atacar você.',
      'Você perdeu 12 turnos por estar no máximo. Volte antes para não desperdiçar.',
      '+80 turnos pelo relógio.',
      'Desgaste de 1 dia: prestígio -3, muralha -1.',
    ]);
  });

  test('pedidos de combate levam só a intenção', () {
    expect(
      const Atacar(alvo: '7', tipo: 'saque', tropas: {'infantaria': 10, 'arqueiros': 0}, formacao: null).toJson(),
      {
        'acao': 'atacar',
        'alvo': '7',
        'tipo': 'saque',
        'tropas': {'infantaria': 10},
        'formacao': null,
      },
    );
    expect(const Espionar('3').toJson(), {'acao': 'espionar', 'alvo': '3'});
    expect(const Sabotar('3').toJson(), {'acao': 'sabotar', 'alvo': '3'});
    expect(const IniciarTregua().toJson(), {'acao': 'tregua'});
    expect(const EscolherDefesa(1).toJson(), {'acao': 'formacao_defesa', 'posicao': 1});
    expect(const EscolherDefesa(null).toJson(), {'acao': 'formacao_defesa', 'posicao': null});
    expect(const EscolherDefesa(defesaDaCivilizacao).toJson(), {'acao': 'formacao_defesa', 'posicao': 'civilizacao'});
    expect(
      ResultadoCombate.fromJson({'ok': false, 'motivo': 'alvo_protegido', 'mensagem': 'o alvo está protegido'}),
      isA<CombateRecusado>().having((r) => r.motivo, 'motivo', 'alvo_protegido'),
    );
  });

  test('pedidos levam só a intenção', () {
    expect(const Construir('mercado', 5).toJson(), {'acao': 'construir', 'tipo': 'mercado', 'n': 5});
    expect(const Explorar(2).comN(7).toJson(), {'acao': 'explorar', 'n': 7});
    expect(const Treinar('cavalaria', 3).toJson(), {'acao': 'treinar', 'tipo': 'cavalaria', 'n': 3});
    expect(const ReforcarMuralha(2).toJson(), {'acao': 'reforcar_muralha', 'n': 2});
    expect(const Exercicio(1).comN(1).toJson(), {'acao': 'exercicio', 'n': 1});
    expect(const DefinirImposto(25).toJson(), {'acao': 'imposto', 'n': 25});
    expect(
      ResultadoAcao.fromJson({
        'ok': false,
        'motivo': 'ouro_insuficiente',
        'mensagem': 'falta ouro',
        'maximoPossivel': 3,
      }),
      isA<AcaoRecusada>().having((r) => r.maximoPossivel, 'max', 3),
    );
  });

  test('números maiores: ×100 só na exibição; o campo de tropas anda de 100 em 100', () {
    expect(qtd(40.23), '4.023');
    expect(qtd(0.999), '99');
    expect(variacaoQtd(-12.5), '-1.250');
    expect(unidadesDoCampo('1.250'), 12); // o pedido vai em unidades do servidor, para baixo
    expect(unidadesDoCampo(''), 0);
    expect(campoDeUnidades(3), '300');
  });

  test('relatório: três linhas primeiro (o que aconteceu, por quê e o que fazer)', () {
    RelatorioBatalha rel({required bool venceu, bool engano = false, int prov = 0}) => RelatorioBatalha.fromJson({
      'tipo': prov > 0 ? 'invasao' : 'saque',
      'formacaoAtaque': null,
      'formacaoDefesa': null,
      'forcaAtaque': venceu ? 300 : 100,
      'forcaDefesa': venceu ? 100 : 300,
      'razao': venceu ? 3 : 1 / 3,
      'atacanteVenceu': venceu,
      'enviadas': {'infantaria': 10},
      'perdas': {
        'atacante': {'infantaria': 2},
        'defensor': {'infantaria': 5, 'espioes': 1},
      },
      'ganhos': {'fator': 0.1, 'provincias': prov, 'ouro': 0, 'comida': 0},
      'moral': {'atacante': 1, 'defensor': -1},
      'prestigio': {'atacante': 5, 'defensor': -5},
      'elo': {'atacante': 10, 'defensor': -10},
      'prisioneiros': venceu ? <String, int>{} : {'infantaria': 1},
      'enganoFuncionou': engano,
    });
    final invasao = resumoBatalha(rel(venceu: true, prov: 3), ataque: false);
    expect(invasao.aconteceu, 'Você perdeu 3 províncias e 500 soldados.'); // as perdas ×100, sem contar espiões
    expect(invasao.porque, startsWith('Por quê: o ataque foi 3,0 vezes'));
    expect(invasao.fazer, startsWith('Agora:'));
    final defesa = resumoBatalha(rel(venceu: false), ataque: false);
    expect(defesa.aconteceu, 'Você resistiu, matou 200 inimigos e fez 100 prisioneiros.');
    final enganado = resumoBatalha(rel(venceu: false, engano: true), ataque: true);
    expect(enganado.porque, contains('informação falsa'));
  });

  test('formatos no padrão brasileiro', () {
    expect(inteiro(1234567), '1.234.567');
    expect(inteiro(999), '999');
    expect(inteiro(-1500), '-1.500');
    expect(decimal(24.4079), '24,4');
    expect(decimal(1234.5, casas: 2), '1.234,50');
    expect(decimal(12.6, casas: 0), '13');
    expect(variacao(-3), '-3');
    expect(variacao(40.23), '+40'); // inteiros, arredondados para baixo
    expect(variacao(-0.4), '-1');
    expect(variacao(24.44, casas: 1), '+24,4');
    expect(duracao(const Duration(minutes: 13, seconds: 5)), '13 min 05 s');
    expect(duracao(const Duration(hours: 2, minutes: 3)), '2h03');
    expect(rotulo('ouro_mercados'), 'ouro mercados');
    expect(rotuloRecurso('mercenarios'), 'Mercenários');
    expect(rotulo('arqueiros_em_planicie'), 'arqueiros em planície');
  });

  test('terreno do dia: textos de cada efeito, com os números do servidor', () {
    final clima = EstadoImperio.fromJson(respostaDemo('estado')).clima!;
    expect(textosClima(clima.efeito('planicie')), ['Cavalaria ataca +20%']);
    expect(textosClima(clima.efeito('floresta')), ['Defesa +10%']);
    expect(textosClima(clima.efeito('colina')), ['Minas +50%']);
    expect(textosClima(clima.efeito('montanha')), ['Ataques +1 turno']);
    expect(ClimaDoDia.fromJson(null), isNull);
  });

  test('terreno do dia muda na próxima virada de dia do round', () {
    final inicio = DateTime.utc(2026, 12, 1, 10);
    expect(ateMudarTerreno(inicio, DateTime.utc(2026, 12, 1, 20)), const Duration(hours: 14));
    expect(ateMudarTerreno(inicio, DateTime.utc(2026, 12, 3, 9, 30)), const Duration(minutes: 30));
    expect(ateMudarTerreno(inicio, DateTime.utc(2026, 12, 3, 10)), const Duration(hours: 24));
  });

  test('recusa por falta de turnos ou de recursos diz o custo do pedido (checklist do reteste)', () {
    final r = ResultadoAcao.fromJson({
      'ok': false,
      'motivo': 'turnos_insuficientes',
      'mensagem': 'faltam turnos',
      'maximoPossivel': 2,
      'custoPedido': {
        'turnos': 12,
        'recursos': {'ouro': 30, 'comida': 0, 'pedra': 5, 'ferro': 0},
      },
    }) as AcaoRecusada;
    expect(r.custoTurnos, 12);
    expect(
      textoRecusa(r.motivo, r.mensagem, turnos: 8, custoTurnos: r.custoTurnos).$2,
      'Faltam turnos. Custa 12, você tem 8.',
    );
    expect(
      textoRecusa('ouro_insuficiente', '', recursos: {'ouro': 10}, custoRecursos: r.custoRecursos).$2,
      'Falta ouro. Custa 3.000, você tem 1.000.',
    );
    // servidor antigo, sem o custo: como antes
    expect(textoRecusa('turnos_insuficientes', '', turnos: 8).$2, 'Faltam turnos. Você tem 8.');
    expect(textoTrocaTerreno(const Duration(hours: 5, minutes: 40)), 'Troca em 5 h');
    expect(textoTrocaTerreno(const Duration(minutes: 40)), 'Troca em menos de 1 h');
  });
}
