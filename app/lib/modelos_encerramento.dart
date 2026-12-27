/// Fim do round (rota `/encerramento`, decisão 37): os rankings no fim, as medalhas e o round seguinte.
library;

import 'modelos_ranking.dart';

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

/// Os rankings que dão medalha, na ordem do servidor e da tela.
const rankingsDoRound = ['dominio', 'estratego', 'alianca', 'arrasados', 'defesas', 'saque', 'conquista', 'abatidos'];

class MedalhaRound {
  const MedalhaRound({
    required this.ranking,
    required this.id,
    required this.posicao,
    required this.valor,
    required this.medalha,
    required this.titulo,
    required this.nome,
    this.sigla,
  });

  /// Um de [rankingsDoRound].
  final String ranking;

  /// Império, ou aliança no ranking das alianças.
  final String id;
  final int posicao;
  final int valor;

  /// Nome da medalha no config ("ouro", "prata", "bronze").
  final String medalha;

  /// Título do ranking ("Conquistador").
  final String titulo;
  final String nome;
  final String? sigla;

  String get nomeComSigla => sigla == null || ranking == 'alianca' ? nome : '[$sigla] $nome';

  factory MedalhaRound.fromJson(Map<String, dynamic> j) => MedalhaRound(
    ranking: j['ranking'] as String,
    id: '${j['id']}',
    posicao: _i(j['posicao']),
    valor: _i(j['valor']),
    medalha: j['medalha'] as String,
    titulo: j['titulo'] as String,
    nome: j['nome'] as String? ?? '',
    sigla: j['sigla'] as String?,
  );
}

/// O round já aberto depois do que acabou.
class ProximoRound {
  const ProximoRound({required this.nome, required this.inicio, required this.temImperio});

  final String nome;
  final DateTime inicio;
  final bool temImperio;

  factory ProximoRound.fromJson(Map<String, dynamic> j) => ProximoRound(
    nome: j['nome'] as String,
    inicio: DateTime.parse(j['inicio'] as String),
    temImperio: j['temImperio'] as bool? ?? false,
  );
}

class Encerramento {
  const Encerramento({
    required this.nomeRound,
    required this.inicio,
    required this.fim,
    required this.imperioId,
    required this.imperioNome,
    required this.civilizacao,
    required this.total,
    required this.rankings,
    required this.aliancas,
    required this.medalhas,
    required this.minhas,
    required this.proximo,
  });

  final String nomeRound;
  final DateTime inicio;
  final DateTime fim;
  final String imperioId;
  final String imperioNome;
  final String civilizacao;
  final int total;

  /// Os rankings de impérios (todos menos `alianca`), com a linha do próprio império.
  final Map<String, Classificacao> rankings;
  final RankingAliancas aliancas;

  /// Todos os pódios (os primeiros de cada ranking, só com valor acima de zero).
  final List<MedalhaRound> medalhas;

  /// As do próprio império (e da aliança dele).
  final List<MedalhaRound> minhas;
  final ProximoRound? proximo;

  /// O pódio de um ranking, do primeiro ao último.
  List<MedalhaRound> podio(String ranking) => [
    for (final m in medalhas)
      if (m.ranking == ranking) m,
  ]..sort((a, b) => a.posicao.compareTo(b.posicao));

  /// `null` quando o jogador ainda não teve um round terminado.
  static Encerramento? doJson(Map<String, dynamic> resposta) {
    final j = resposta['encerrado'];
    if (j is! Map<String, dynamic>) return null;
    final round = j['round'] as Map<String, dynamic>;
    final imp = j['imperio'] as Map<String, dynamic>;
    final r = j['rankings'] as Map<String, dynamic>;
    return Encerramento(
      nomeRound: round['nome'] as String,
      inicio: DateTime.parse(round['inicio'] as String),
      fim: DateTime.parse(round['fim'] as String),
      imperioId: '${imp['id']}',
      imperioNome: imp['nome'] as String,
      civilizacao: imp['civilizacao'] as String,
      total: _i(j['total']),
      rankings: {
        for (final k in rankingsDoRound)
          if (k != 'alianca') k: Classificacao.doJson(r[k]),
      },
      aliancas: RankingAliancas.doJson(r['alianca']),
      medalhas: [for (final m in j['medalhas'] as List? ?? const []) MedalhaRound.fromJson(m as Map<String, dynamic>)],
      minhas: [for (final m in j['minhas'] as List? ?? const []) MedalhaRound.fromJson(m as Map<String, dynamic>)],
      proximo: switch (j['proximo']) {
        final Map<String, dynamic> p => ProximoRound.fromJson(p),
        _ => null,
      },
    );
  }
}

/// Rankings contados em recursos ou soldados: o valor aparece ×100, como as outras quantidades (Pacote B).
const rankingsEmQuantidade = {'saque', 'abatidos'};
