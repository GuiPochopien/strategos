/// Ranking do round (rota `/ranking`): só os totais públicos de cada império.
library;

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

class LinhaRanking {
  const LinhaRanking({
    required this.posicao,
    required this.id,
    required this.nome,
    required this.dono,
    required this.treino,
    required this.civilizacao,
    required this.civilizacaoNome,
    required this.proprio,
    required this.valor,
  });

  final int posicao;
  final String id;
  final String nome;

  /// Nome de exibição do dono; `null` nos impérios de treino.
  final String? dono;
  final bool treino;
  final String civilizacao;
  final String civilizacaoNome;
  final bool proprio;

  /// Domínio ou ELO, conforme a lista.
  final int valor;

  factory LinhaRanking.fromJson(Map<String, dynamic> j) => LinhaRanking(
    posicao: _i(j['posicao']),
    id: '${j['id']}',
    nome: j['nome'] as String,
    dono: j['dono'] as String?,
    treino: j['treino'] as bool? ?? false,
    civilizacao: j['civilizacao'] as String,
    civilizacaoNome: j['civilizacaoNome'] as String? ?? j['civilizacao'] as String,
    proprio: j['proprio'] as bool? ?? false,
    valor: _i(j['valor']),
  );
}

/// Uma classificação: as primeiras posições e a linha do próprio império.
class Classificacao {
  const Classificacao({required this.lista, required this.voce});

  final List<LinhaRanking> lista;
  final LinhaRanking? voce;

  /// O próprio império ficou fora das primeiras posições.
  bool get voceForaDaLista => voce != null && !lista.any((l) => l.proprio);

  factory Classificacao.fromJson(Map<String, dynamic> j) => Classificacao(
    lista: [for (final l in j['lista'] as List) LinhaRanking.fromJson(l as Map<String, dynamic>)],
    voce: j['voce'] == null ? null : LinhaRanking.fromJson(j['voce'] as Map<String, dynamic>),
  );
}

class Ranking {
  const Ranking({
    required this.nomeRound,
    required this.dia,
    required this.dias,
    required this.total,
    required this.dominio,
    required this.estratego,
  });

  final String nomeRound;

  /// Dia do round contado a partir de 1.
  final int dia;
  final int dias;
  final int total;
  final Classificacao dominio;
  final Classificacao estratego;

  factory Ranking.fromJson(Map<String, dynamic> j) {
    final round = j['round'] as Map<String, dynamic>;
    return Ranking(
      nomeRound: round['nome'] as String,
      dia: _i(round['dia']),
      dias: _i(round['dias']),
      total: _i(j['total']),
      dominio: Classificacao.fromJson(j['dominio'] as Map<String, dynamic>),
      estratego: Classificacao.fromJson(j['estratego'] as Map<String, dynamic>),
    );
  }
}
