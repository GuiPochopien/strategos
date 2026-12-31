/// Bônus e penalidades das civilizações em português claro ("+12% ouro dos mercados"),
/// montados com os números do config que o servidor mandou. Só texto: nenhuma regra aqui.
library;

import '../formatos.dart';
import '../modelos.dart';

/// Uma frase curta de identidade por civilização (só apresentação).
const lemas = {
  'roma': 'Construtores e infantaria',
  'cartago': 'Comércio e mercenários',
  'egito': 'Construções baratas',
  'china_han': 'Minas e fazendas',
  'bizancio': 'Muralhas e defesa',
  'macedonia': 'A falange',
  'esparta': 'Guerreiros',
  'persia': 'Espiões',
  'mongois': 'Cavalaria',
};

/// Chaves que viram etiqueta (muralha máxima, turnos do ataque) e não linha de vantagem.
const _chavesEtiqueta = {'muralha_nivel_maximo', 'turnos_ataque'};

/// Vantagens (bônus do config), na ordem do config.
List<String> vantagensCivilizacao(Civilizacao c) => [
  for (final e in c.bonus.entries)
    if (!_chavesEtiqueta.contains(e.key)) descreverEfeitoCivilizacao(e.key, e.value),
];

/// Desvantagens (penalidades do config), na ordem do config.
List<String> desvantagensCivilizacao(Civilizacao c) => [
  for (final e in c.penalidade.entries)
    if (!_chavesEtiqueta.contains(e.key)) descreverEfeitoCivilizacao(e.key, e.value),
];

/// Etiquetas com o nível máximo da muralha e os turnos do ataque: o da civilização ou o normal.
List<String> etiquetasCivilizacao(Civilizacao c, Padroes padroes) {
  int? valor(String chave, int? normal) => (c.bonus[chave] ?? c.penalidade[chave]) is num
      ? ((c.bonus[chave] ?? c.penalidade[chave]) as num).toInt()
      : normal;
  final muralha = valor('muralha_nivel_maximo', padroes.muralhaNivelMaximo);
  // o servidor manda o custo do ataque já com a civilização; num servidor antigo, os turnos do config
  final turnos = c.custoAtaque ?? valor('turnos_ataque', padroes.turnosAtaque);
  return [
    if (muralha != null) 'Muralha até nível $muralha',
    if (turnos != null) 'Atacar custa $turnos ${turnos == 1 ? 'turno' : 'turnos'}',
  ];
}

/// Nome da formação exclusiva ("Mercenários", "Carros de guerra").
String nomeFormacaoExclusiva(Formacao f) => rotuloRecurso(f.id);

/// O que a formação exclusiva faz, uma linha por efeito, depois o que ela pede e para que lado serve.
List<String> linhasFormacaoExclusiva(Formacao f) {
  final frase = fraseFormacaoExclusiva(f);
  final efeitos = frase.isEmpty ? <String>[] : frase.substring(0, frase.length - 1).split(', ');
  // "Infantaria +30%" e "se ao menos 70% …" são uma ideia só: a condição fica na linha do efeito
  final linhas = <String>[];
  for (final e in efeitos) {
    if ((e.startsWith('se ') || e.startsWith('senão ')) && linhas.isNotEmpty) {
      linhas.last = '${linhas.last}, $e';
    } else {
      linhas.add(e[0].toUpperCase() + e.substring(1));
    }
  }
  return [
    ...linhas,
    if (f.requisitos.isNotEmpty) 'Precisa de ${textoRequisitosFormacao(f.requisitos)}',
    if (f.noAtaque && !f.naDefesa) 'Só no ataque',
    if (f.naDefesa && !f.noAtaque) 'Só na defesa',
  ];
}

/// {infantaria: 0,6} → "60% de infantaria"; vários tipos com "e".
String textoRequisitosFormacao(Map<String, double> requisitos) {
  final partes = [for (final MapEntry(:key, :value) in requisitos.entries) '${_pctFracao(value)} de ${rotulo(key)}'];
  return partes.length <= 1 ? partes.join() : '${partes.sublist(0, partes.length - 1).join(', ')} e ${partes.last}';
}

/// O que a formação exclusiva faz, numa linha, com os números do config.
String fraseFormacaoExclusiva(Formacao f) {
  final e = f.efeitos;
  final partes = <String>[];
  for (final MapEntry(key: chave, value: v) in e.entries) {
    final frase = switch (chave) {
      'ataque' => 'Ataque ${_pct(v)}',
      'defesa' => 'Defesa ${_pct(v)}',
      'arqueiros' => 'Arqueiros ${_pct(v)}',
      'cavalaria' => 'Cavalaria ${_pct(v)}',
      'infantaria' => 'Infantaria ${_pct(v)}',
      'contra_arqueiros' => '${_pct(v)} contra arqueiros',
      'contra_cavalaria' => '${_pct(v)} contra cavalaria',
      'arqueiros_em_planicie' => 'Arqueiros ${_pct(v)} na planície',
      'destroi_cerco_inimigo' => 'Destrói ${_pctFracao(v)} do cerco inimigo antes da batalha',
      'perdas_no_ataque' => 'Perdas no ataque ${_pct(v)}',
      'se_infantaria_lanceiros_ao_menos' => 'se ao menos ${_pctFracao(v)} do exército for infantaria e lanceiros',
      'infantaria_lanceiros' when e['se_inimigo_cavalaria_acima'] != null =>
        'Infantaria e lanceiros ${_pct(v)} contra exércitos com até '
            '${_pctFracao(e['se_inimigo_cavalaria_acima']!)} de cavalaria',
      'infantaria_lanceiros' => 'Infantaria e lanceiros ${_pct(v)}',
      'cavalaria_se_defensor_nao_espionou_24h' =>
        'Cavalaria ${_pct(v)} se o defensor não espionou você nas últimas 24 h',
      // o "senão" do config vira uma frase própria, dizendo em que caso vale
      'senao' when e['se_inimigo_cavalaria_acima'] != null => 'Contra mais cavalaria que isso: ${_pct(v)}',
      'senao' when e['cavalaria_se_defensor_nao_espionou_24h'] != null => 'Se o defensor espionou: ${_pct(v)}',
      'senao' => 'Nos outros casos: ${_pct(v)}',
      'se_inimigo_cavalaria_acima' => null,
      _ => '${rotuloRecurso(chave)} ${_pct(v)}',
    };
    if (frase != null) partes.add(frase);
  }
  if (f.custoOuroPorSoldado > 0) partes.add('${qtd(f.custoOuroPorSoldado)} ouro por 100 soldados');
  final texto = partes.join(', ');
  return texto.isEmpty ? '' : '$texto.';
}

/// Um bônus ou penalidade no formato "Ataque +5%" (o nome primeiro, o número depois).
String descreverEfeitoCivilizacao(String chave, Object? valor) {
  if (valor is Map) {
    // producao_inicial: { fator, horas }
    final fator = (valor['fator'] as num?)?.toDouble();
    final horas = (valor['horas'] as num?)?.toInt();
    if (chave == 'producao_inicial' && fator != null && horas != null) {
      // 72 h → "nos 3 primeiros dias"; horas que não fecham um dia ficam em horas
      final quando = horas % 24 == 0
          ? (horas == 24 ? 'no primeiro dia' : 'nos ${horas ~/ 24} primeiros dias')
          : 'nas primeiras $horas h';
      return 'Produção ${_pct(fator)} $quando';
    }
    return rotuloRecurso(chave);
  }
  final v = (valor as num).toDouble();
  return switch (chave) {
    'ouro_mercados' => 'Ouro dos mercados ${_pct(v)}',
    'custo_tropas' => 'Custo das tropas ${_pct(v)}',
    'custo_construcoes' => 'Custo das construções ${_pct(v)}',
    'defesa_infantaria' => 'Defesa da infantaria ${_pct(v)}',
    'ataque_infantaria_lanceiros' => 'Ataque da infantaria e dos lanceiros ${_pct(v)}',
    'ataque' => 'Ataque ${_pct(v)}',
    'defesa' => 'Defesa ${_pct(v)}',
    'minas' => 'Produção das minas ${_pct(v)}',
    'fazendas' => 'Produção das fazendas ${_pct(v)}',
    'espionagem' => 'Espionagem ${_pct(v)}',
    'cavalaria' => 'Cavalaria ${_pct(v)}',
    'cerco' => 'Cerco ${_pct(v)}',
    'capacidade_populacao' => 'População máxima ${_pct(v)}',
    'duracao_sabotagem' => 'Duração da sabotagem ${_pct(v)}',
    // vale contra quem tem esta civilização: as muralhas do inimigo contam menos (ou mais)
    'efeito_muralha' => 'Muralhas inimigas valem ${_pct(v)}',
    'moral' => 'Moral ${v >= 0 ? '+' : '−'}${numeroCurto(v.abs())}',
    _ => '${rotuloRecurso(chave)} ${_pct(v)}',
  };
}

/// 0,7 → "70%".
String _pctFracao(double fracao) => '${(fracao * 100).round()}%';

/// 1,12 → "+12%"; 0,9 → "−10%".
String _pct(double fator) {
  final p = ((fator - 1) * 100).round();
  return '${p >= 0 ? '+' : '−'}${p.abs()}%';
}
