/// Relatório de ausência (rota `/ausencia`): o que aconteceu desde a última ação do jogador.
library;

import 'modelos_combate.dart';

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

class AtaqueSofrido {
  const AtaqueSofrido({
    required this.id,
    required this.em,
    required this.atacanteId,
    required this.atacante,
    required this.tipo,
    required this.venceu,
    required this.perdas,
    required this.levou,
    required this.prestigio,
  });

  final String id;
  final DateTime em;
  final String atacanteId;
  final String atacante;
  final String tipo;

  /// Se o próprio império (o defensor) venceu.
  final bool venceu;

  /// Tropas perdidas por tipo.
  final Map<String, int> perdas;

  /// O que o atacante levou: recursos (saque) e províncias (invasão).
  final Map<String, double> levou;
  final double prestigio;

  factory AtaqueSofrido.fromJson(Map<String, dynamic> j) {
    final atacante = j['atacante'] as Map<String, dynamic>;
    return AtaqueSofrido(
      id: '${j['id']}',
      em: DateTime.parse(j['em'] as String),
      atacanteId: '${atacante['id']}',
      atacante: atacante['nome'] as String,
      tipo: j['tipo'] as String,
      venceu: j['venceu'] as bool,
      perdas: (j['perdas'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, _i(v))),
      levou: (j['levou'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, _d(v))),
      prestigio: _d(j['prestigio']),
    );
  }
}

class Ausencia {
  const Ausencia({
    required this.desde,
    required this.horas,
    required this.turnosGanhos,
    required this.turnosPerdidos,
    required this.diasDesgaste,
    required this.desgaste,
    required this.ataques,
    required this.espioes,
    this.sabotagens = const [],
    this.voltas = const [],
    required this.protecaoAcabou,
    required this.treguaAcabou,
  });

  /// Nada a contar (resposta vazia, para a API falsa e o começo do jogo).
  static final nada = Ausencia(
    desde: DateTime.fromMillisecondsSinceEpoch(0),
    horas: 0,
    turnosGanhos: 0,
    turnosPerdidos: 0,
    diasDesgaste: 0,
    desgaste: const {},
    ataques: const [],
    espioes: const [],
    protecaoAcabou: false,
    treguaAcabou: false,
  );

  final DateTime desde;
  final double horas;
  final int turnosGanhos;
  final int turnosPerdidos;
  final int diasDesgaste;

  /// Variação de prestígio, muralha e moral pelo desgaste dos dias que viraram.
  final Map<String, double> desgaste;
  final List<AtaqueSofrido> ataques;

  /// Nome de quem espionou sem sucesso, um por tentativa.
  final List<String> espioes;

  /// Sabotagens sofridas (o nome de quem sabotou só nas que falharam).
  final List<SabotagemSofrida> sabotagens;

  /// Exércitos que voltaram de ataques (com o saque que trouxeram).
  final List<Marcha> voltas;
  final bool protecaoAcabou;
  final bool treguaAcabou;

  /// Algo que vale avisar ao abrir o jogo (turnos ganhos sozinhos não contam).
  bool get temNovidade =>
      ataques.isNotEmpty ||
      espioes.isNotEmpty ||
      sabotagens.isNotEmpty ||
      voltas.isNotEmpty ||
      turnosPerdidos > 0 ||
      diasDesgaste > 0 ||
      protecaoAcabou ||
      treguaAcabou;

  factory Ausencia.fromJson(Map<String, dynamic> j) {
    final turnos = j['turnos'] as Map<String, dynamic>? ?? const {};
    final desgaste = Map<String, dynamic>.of(j['desgaste'] as Map<String, dynamic>? ?? const {});
    final dias = _i(desgaste.remove('dias'));
    return Ausencia(
      desde: DateTime.parse(j['desde'] as String),
      horas: _d(j['horas']),
      turnosGanhos: _i(turnos['ganhos']),
      turnosPerdidos: _i(turnos['perdidos']),
      diasDesgaste: dias,
      desgaste: desgaste.map((k, v) => MapEntry(k, _d(v))),
      ataques: [for (final a in j['ataques'] as List? ?? const []) AtaqueSofrido.fromJson(a as Map<String, dynamic>)],
      espioes: [
        for (final e in j['espionagensSofridas'] as List? ?? const [])
          ((e as Map<String, dynamic>)['espiao'] as Map<String, dynamic>)['nome'] as String,
      ],
      sabotagens: [
        for (final s in j['sabotagensSofridas'] as List? ?? const [])
          SabotagemSofrida.fromJson(s as Map<String, dynamic>),
      ],
      voltas: [
        for (final m in j['exercitosVoltaram'] as List? ?? const [])
          Marcha.fromJson({...m as Map<String, dynamic>, 'voltaEm': m['em']}),
      ],
      protecaoAcabou: j['protecaoAcabou'] as bool? ?? false,
      treguaAcabou: j['treguaAcabou'] as bool? ?? false,
    );
  }
}
