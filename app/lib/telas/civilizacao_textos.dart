/// Bônus e penalidades das civilizações em português claro ("+12% ouro dos mercados"),
/// montados com os números do config que o servidor mandou. Só texto: nenhuma regra aqui.
library;

import '../formatos.dart';
import '../modelos.dart';

/// Uma linha de bônus ou de penalidade.
typedef Efeito = ({String texto, bool bonus});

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

/// Bônus primeiro, depois penalidades, na ordem do config.
List<Efeito> efeitosCivilizacao(Civilizacao c, Padroes padroes) => [
  for (final e in c.bonus.entries) (texto: descreverEfeitoCivilizacao(e.key, e.value, padroes), bonus: true),
  for (final e in c.penalidade.entries) (texto: descreverEfeitoCivilizacao(e.key, e.value, padroes), bonus: false),
];

/// Nome da formação exclusiva para a etiqueta ("Mercenários", "Carros de guerra").
String nomeFormacaoExclusiva(Formacao f) => rotuloRecurso(f.id);

String descreverEfeitoCivilizacao(String chave, Object? valor, Padroes padroes) {
  if (valor is Map) {
    // producao_inicial: { fator, horas }
    final fator = (valor['fator'] as num?)?.toDouble();
    final horas = (valor['horas'] as num?)?.toInt();
    if (chave == 'producao_inicial' && fator != null && horas != null) {
      return '${_pct(fator)} de produção nas primeiras $horas h';
    }
    return rotulo(chave);
  }
  final v = (valor as num).toDouble();
  String maisMenos(String coisa) => '$coisa ${_pctAbs(v)} ${v < 1 ? 'mais baratas' : 'mais caras'}';
  return switch (chave) {
    'ouro_mercados' => '${_pct(v)} ouro dos mercados',
    'custo_tropas' => maisMenos('tropas'),
    'custo_construcoes' => maisMenos('construções'),
    'defesa_infantaria' => '${_pct(v)} defesa da infantaria',
    'ataque_infantaria_lanceiros' => '${_pct(v)} de ataque da infantaria e dos lanceiros',
    'ataque' => '${_pct(v)} de ataque',
    'defesa' => '${_pct(v)} de defesa',
    'minas' => '${_pct(v)} das minas',
    'fazendas' => '${_pct(v)} das fazendas',
    'espionagem' => '${_pct(v)} na espionagem',
    'cavalaria' => '${_pct(v)} de cavalaria',
    'cerco' => '${_pct(v)} de cerco',
    'capacidade_populacao' => '${_pct(v)} de população máxima',
    'duracao_sabotagem' => 'sabotagem dura ${_pctAbs(v)} ${v >= 1 ? 'mais' : 'menos'}',
    // vale contra quem tem esta civilização: as muralhas do inimigo contam menos (ou mais)
    'efeito_muralha' => 'muralhas inimigas valem ${_pctAbs(v)} ${v < 1 ? 'menos' : 'mais'}',
    'moral' => '${v >= 0 ? '+' : '−'}${numeroCurto(v.abs())} de moral',
    'muralha_nivel_maximo' =>
      'muralha até o nível ${numeroCurto(v)}'
          '${padroes.muralhaNivelMaximo == null ? '' : ' (normal: ${padroes.muralhaNivelMaximo})'}',
    'turnos_ataque' =>
      'ataque gasta ${numeroCurto(v)} turnos'
          '${padroes.turnosAtaque == null ? '' : ' (normal: ${padroes.turnosAtaque})'}',
    _ => '${rotulo(chave)} ${_pct(v)}',
  };
}

/// 1,12 → "+12%"; 0,9 → "−10%".
String _pct(double fator) {
  final p = ((fator - 1) * 100).round();
  return '${p >= 0 ? '+' : '−'}${p.abs()}%';
}

/// 1,1 ou 0,9 → "10%".
String _pctAbs(double fator) => '${((fator - 1) * 100).round().abs()}%';
