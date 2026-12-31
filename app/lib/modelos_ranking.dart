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
    this.sigla,
    this.noAlcance = false,
  });

  /// Dentro do seu alcance de ataque (o ranking leva à página dele para atacar).
  final bool noAlcance;

  final int posicao;
  final String id;
  final String nome;

  /// Nome de exibição do dono; `null` nos impérios de treino.
  final String? dono;
  final bool treino;
  final String civilizacao;
  final String civilizacaoNome;
  final bool proprio;

  /// Domínio, ELO ou o total de batalhas, conforme a lista.
  final int valor;

  /// Sigla da aliança do império, ou null.
  final String? sigla;

  /// "[LEG] Império do Leste", ou só o nome.
  String get nomeComSigla => sigla == null ? nome : '[$sigla] $nome';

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
    sigla: j['sigla'] as String?,
    noAlcance: j['noAlcance'] as bool? ?? false,
  );
}

/// Uma classificação: as primeiras posições e a linha do próprio império.
class Classificacao {
  const Classificacao({required this.lista, required this.voce});

  final List<LinhaRanking> lista;
  final LinhaRanking? voce;

  /// O próprio império ficou fora das primeiras posições.
  bool get voceForaDaLista => voce != null && !lista.any((l) => l.proprio);

  static const vazia = Classificacao(lista: [], voce: null);

  /// Lista que o servidor (de outra versão) não mandou: vazia.
  static Classificacao doJson(Object? j) => j is Map<String, dynamic> ? Classificacao.fromJson(j) : vazia;

  factory Classificacao.fromJson(Map<String, dynamic> j) => Classificacao(
    lista: [for (final l in j['lista'] as List) LinhaRanking.fromJson(l as Map<String, dynamic>)],
    voce: j['voce'] == null ? null : LinhaRanking.fromJson(j['voce'] as Map<String, dynamic>),
  );
}

/// Uma aliança no ranking: soma do Domínio dos membros, com a média do Estratego.
class LinhaAlianca {
  const LinhaAlianca({
    required this.posicao,
    required this.id,
    required this.nome,
    required this.sigla,
    required this.membros,
    required this.valor,
    required this.eloMedio,
    required this.propria,
  });

  final int posicao;
  final String id;
  final String nome;
  final String sigla;
  final int membros;
  final int valor;
  final int eloMedio;

  /// É a aliança do jogador.
  final bool propria;

  factory LinhaAlianca.fromJson(Map<String, dynamic> j) => LinhaAlianca(
    posicao: _i(j['posicao']),
    id: '${j['id']}',
    nome: j['nome'] as String,
    sigla: j['sigla'] as String,
    membros: _i(j['membros']),
    valor: _i(j['valor']),
    eloMedio: _i(j['eloMedio']),
    propria: j['propria'] as bool? ?? false,
  );
}

class RankingAliancas {
  const RankingAliancas({required this.lista, required this.voce});

  final List<LinhaAlianca> lista;
  final LinhaAlianca? voce;

  bool get voceForaDaLista => voce != null && !lista.any((l) => l.propria);

  static RankingAliancas doJson(Object? j) => switch (j) {
    final Map<String, dynamic> m => RankingAliancas(
      lista: [for (final l in m['lista'] as List? ?? const []) LinhaAlianca.fromJson(l as Map<String, dynamic>)],
      voce: m['voce'] == null ? null : LinhaAlianca.fromJson(m['voce'] as Map<String, dynamic>),
    ),
    _ => const RankingAliancas(lista: [], voce: null),
  };
}

class Ranking {
  const Ranking({
    required this.nomeRound,
    required this.dia,
    required this.dias,
    required this.total,
    required this.dominio,
    required this.estratego,
    this.arrasados = Classificacao.vazia,
    this.defesas = Classificacao.vazia,
    this.saque = Classificacao.vazia,
    this.conquista = Classificacao.vazia,
    this.abatidos = Classificacao.vazia,
    this.aliancas = const RankingAliancas(lista: [], voce: null),
  });

  final String nomeRound;

  /// Dia do round contado a partir de 1.
  final int dia;
  final int dias;
  final int total;
  final Classificacao dominio;
  final Classificacao estratego;

  /// Rankings de batalha (sem os impérios de treino): vitórias arrasadoras, ataques resistidos, recursos saqueados e
  /// províncias tomadas.
  final Classificacao arrasados;
  final Classificacao defesas;
  final Classificacao saque;
  final Classificacao conquista;

  /// Soldados inimigos mortos, atacando ou defendendo (Pacote B).
  final Classificacao abatidos;
  final RankingAliancas aliancas;

  factory Ranking.fromJson(Map<String, dynamic> j) {
    final round = j['round'] as Map<String, dynamic>;
    return Ranking(
      nomeRound: round['nome'] as String,
      dia: _i(round['dia']),
      dias: _i(round['dias']),
      total: _i(j['total']),
      dominio: Classificacao.fromJson(j['dominio'] as Map<String, dynamic>),
      estratego: Classificacao.fromJson(j['estratego'] as Map<String, dynamic>),
      arrasados: Classificacao.doJson(j['arrasados']),
      defesas: Classificacao.doJson(j['defesas']),
      saque: Classificacao.doJson(j['saque']),
      conquista: Classificacao.doJson(j['conquista']),
      abatidos: Classificacao.doJson(j['abatidos']),
      aliancas: RankingAliancas.doJson(j['aliancas']),
    );
  }
}
