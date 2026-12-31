import 'package:flutter_test/flutter_test.dart';
import 'package:strategos/modelos.dart';
import 'package:strategos/telas/civilizacao_textos.dart';

void main() {
  const padroes = Padroes(muralhaNivelMaximo: 20, turnosAtaque: 3);
  String t(String chave, Object valor) => descreverEfeitoCivilizacao(chave, valor);

  test('bônus e penalidades: o nome primeiro, o número depois', () {
    expect(t('ouro_mercados', 1.12), 'Ouro dos mercados +12%');
    expect(t('custo_construcoes', 0.9), 'Custo das construções −10%');
    expect(t('custo_tropas', 1.1), 'Custo das tropas +10%');
    expect(t('ataque', 0.85), 'Ataque −15%');
    expect(t('moral', 15), 'Moral +15');
    expect(t('capacidade_populacao', 0.9), 'População máxima −10%');
    expect(t('duracao_sabotagem', 1.5), 'Duração da sabotagem +50%');
    expect(t('efeito_muralha', 0.7), 'Muralhas inimigas valem −30%');
    expect(t('producao_inicial', {'fator': 0.9, 'horas': 72}), 'Produção −10% nos 3 primeiros dias');
  });

  test('chave nova do config ainda aparece, com o rótulo genérico', () {
    expect(t('ferro_minas', 1.2), 'Ferro minas +20%');
  });

  test('vantagens, desvantagens e etiquetas (muralha e turnos ficam nas etiquetas)', () {
    const egito = Civilizacao(
      id: 'egito',
      nome: 'Egito',
      bonus: {'custo_construcoes': 0.85},
      penalidade: {'ataque': 0.9},
    );
    expect(vantagensCivilizacao(egito), ['Custo das construções −15%']);
    expect(desvantagensCivilizacao(egito), ['Ataque −10%']);
    expect(etiquetasCivilizacao(egito, padroes), ['Muralha até nível 20', 'Atacar custa 3 turnos']);

    const bizancio = Civilizacao(
      id: 'bizancio',
      nome: 'Bizâncio',
      bonus: {'muralha_nivel_maximo': 25, 'defesa': 1.15},
      penalidade: {'ataque': 0.85},
    );
    expect(vantagensCivilizacao(bizancio), ['Defesa +15%']);
    expect(etiquetasCivilizacao(bizancio, padroes), ['Muralha até nível 25', 'Atacar custa 3 turnos']);
  });

  test('formação exclusiva numa linha', () {
    const hoplita = Formacao(
      id: 'muralha_hoplita',
      civilizacao: 'esparta',
      custoOuroPorSoldado: 0,
      efeitos: {'defesa': 1.35, 'se_infantaria_lanceiros_ao_menos': 0.7},
    );
    expect(nomeFormacaoExclusiva(hoplita), 'Muralha hoplita');
    expect(fraseFormacaoExclusiva(hoplita), 'Defesa +35%, se ao menos 70% do exército for infantaria e lanceiros.');
    const mercenarios = Formacao(
      id: 'mercenarios',
      civilizacao: 'cartago',
      custoOuroPorSoldado: 10,
      efeitos: {'ataque': 1.15},
    );
    expect(fraseFormacaoExclusiva(mercenarios), 'Ataque +15%, 1.000 ouro por 100 soldados.');
  });

  test('formação exclusiva em linhas: um efeito por linha, o que pede e para que lado serve', () {
    const testudo = Formacao(
      id: 'testudo',
      civilizacao: 'roma',
      custoOuroPorSoldado: 0,
      efeitos: {'contra_arqueiros': 1.3, 'contra_cavalaria': 0.85},
      requisitos: {'infantaria': 0.6},
      noAtaque: false,
    );
    expect(linhasFormacaoExclusiva(testudo), [
      '+30% contra arqueiros',
      '−15% contra cavalaria',
      'Precisa de 60% de infantaria',
      'Só na defesa',
    ]);
    const hoplita = Formacao(
      id: 'muralha_hoplita',
      civilizacao: 'esparta',
      custoOuroPorSoldado: 0,
      efeitos: {'defesa': 1.35, 'se_infantaria_lanceiros_ao_menos': 0.7},
      noAtaque: false,
    );
    expect(linhasFormacaoExclusiva(hoplita), [
      'Defesa +35%, se ao menos 70% do exército for infantaria e lanceiros',
      'Só na defesa',
    ]);
  });

  test('o "senão" vira uma linha que diz em que caso vale (Macedônia e Mongóis)', () {
    const falange = Formacao(
      id: 'falange',
      civilizacao: 'macedonia',
      custoOuroPorSoldado: 0,
      efeitos: {'infantaria_lanceiros': 1.3, 'se_inimigo_cavalaria_acima': 0.3, 'senao': 0.85},
      requisitos: {'lanceiros': 0.5},
      naDefesa: false,
    );
    expect(linhasFormacaoExclusiva(falange), [
      'Infantaria e lanceiros +30% contra exércitos com até 30% de cavalaria',
      'Contra mais cavalaria que isso: −15%',
      'Precisa de 50% de lanceiros',
      'Só no ataque',
    ]);
    const retirada = Formacao(
      id: 'retirada_fingida',
      civilizacao: 'mongois',
      custoOuroPorSoldado: 0,
      efeitos: {'cavalaria_se_defensor_nao_espionou_24h': 1.4, 'senao': 0.9},
      naDefesa: false,
    );
    expect(linhasFormacaoExclusiva(retirada), [
      'Cavalaria +40% se o defensor não espionou você nas últimas 24 h',
      'Se o defensor espionou: −10%',
      'Só no ataque',
    ]);
  });

  test('o custo do ataque que o servidor manda vale mais que os turnos do config', () {
    const mongois = Civilizacao(
      id: 'mongois',
      nome: 'Mongóis',
      bonus: {'turnos_ataque': 2},
      penalidade: {},
      custoAtaque: 6,
    );
    expect(etiquetasCivilizacao(mongois, padroes), ['Muralha até nível 20', 'Atacar custa 6 turnos']);
  });
}
