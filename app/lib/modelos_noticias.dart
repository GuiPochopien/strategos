/// Notícias do round (rota `/noticias`): o que é público e o que só o próprio império vê.
library;

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

/// Império citado numa notícia.
class Citado {
  const Citado({required this.id, required this.nome, required this.civilizacao, required this.civilizacaoNome});

  final String id;
  final String nome;
  final String civilizacao;
  final String civilizacaoNome;

  factory Citado.fromJson(Map<String, dynamic> j) => Citado(
    id: '${j['id']}',
    nome: j['nome'] as String,
    civilizacao: j['civilizacao'] as String,
    civilizacaoNome: j['civilizacaoNome'] as String? ?? j['civilizacao'] as String,
  );
}

sealed class Noticia {
  const Noticia({required this.id, required this.em});

  final String id;
  final DateTime em;

  /// Notícias de tipos que o app ainda não conhece voltam `null` e são ignoradas.
  static Noticia? fromJson(Map<String, dynamic> j) {
    final id = j['id'] as String;
    final em = DateTime.parse(j['em'] as String);
    Citado c(String chave) => Citado.fromJson(j[chave] as Map<String, dynamic>);
    return switch (j['tipo']) {
      'batalha' => NoticiaBatalha(
        id: id,
        em: em,
        atacante: c('atacante'),
        defensor: c('defensor'),
        tipoAtaque: j['tipoAtaque'] as String,
        atacanteVenceu: j['atacanteVenceu'] as bool,
        provinciasTomadas: _i(j['provinciasTomadas']),
        papel: j['papel'] as String?,
        prestigio: (j['prestigio'] as num?)?.toDouble(),
      ),
      'espionagem_sofrida' => NoticiaEspionagemSofrida(id: id, em: em, espiao: c('espiao')),
      'sabotagem_feita' => NoticiaSabotagemFeita(
        id: id,
        em: em,
        alvo: c('alvo'),
        sucesso: j['sucesso'] as bool,
        chance: (j['chance'] as num?)?.toDouble() ?? 0,
        corteProducao: (j['corteProducao'] as num?)?.toDouble(),
        sabotadaAte: j['sabotadaAte'] == null ? null : DateTime.parse(j['sabotadaAte'] as String),
        espioesPerdidos: _i(j['espioesPerdidos']),
      ),
      'espionagem_falhou' => NoticiaEspionagemFalhou(
        id: id,
        em: em,
        alvo: c('alvo'),
        chance: (j['chance'] as num?)?.toDouble() ?? 0,
        espioesPerdidos: _i(j['espioesPerdidos']),
      ),
      'sabotagem_sofrida' => NoticiaSabotagemSofrida(
        id: id,
        em: em,
        sucesso: j['sucesso'] as bool,
        sabotador: j['sabotador'] == null ? null : c('sabotador'),
      ),
      'entrada' => NoticiaEntrada(id: id, em: em, imperio: c('imperio')),
      'tregua' => NoticiaTregua(id: id, em: em, imperio: c('imperio')),
      _ => null,
    };
  }
}

class NoticiaBatalha extends Noticia {
  const NoticiaBatalha({
    required super.id,
    required super.em,
    required this.atacante,
    required this.defensor,
    required this.tipoAtaque,
    required this.atacanteVenceu,
    required this.provinciasTomadas,
    required this.papel,
    required this.prestigio,
  });

  final Citado atacante;
  final Citado defensor;
  final String tipoAtaque;
  final bool atacanteVenceu;
  final int provinciasTomadas;

  /// 'ataque' ou 'defesa' nas batalhas do próprio império; `null` nas dos outros.
  final String? papel;

  /// Prestígio ganho ou perdido pelo próprio império (só nas batalhas dele).
  final double? prestigio;

  /// Do ponto de vista do próprio império: venceu, perdeu, ou `null` se não lutou.
  bool? get venceu => switch (papel) {
    'ataque' => atacanteVenceu,
    'defesa' => !atacanteVenceu,
    _ => null,
  };
}

class NoticiaEspionagemSofrida extends Noticia {
  const NoticiaEspionagemSofrida({required super.id, required super.em, required this.espiao});

  final Citado espiao;
}

/// Só quem espionou vê: a própria espionagem que falhou.
class NoticiaEspionagemFalhou extends Noticia {
  const NoticiaEspionagemFalhou({
    required super.id,
    required super.em,
    required this.alvo,
    required this.chance,
    required this.espioesPerdidos,
  });

  final Citado alvo;
  final double chance;
  final int espioesPerdidos;
}

/// Só quem sabotou vê: a própria sabotagem, com o resultado.
class NoticiaSabotagemFeita extends Noticia {
  const NoticiaSabotagemFeita({
    required super.id,
    required super.em,
    required this.alvo,
    required this.sucesso,
    required this.chance,
    required this.corteProducao,
    required this.sabotadaAte,
    required this.espioesPerdidos,
  });

  final Citado alvo;
  final bool sucesso;
  final double chance;
  final double? corteProducao;
  final DateTime? sabotadaAte;
  final int espioesPerdidos;
}

/// Só o próprio império vê. Quem sabotou só aparece quando falhou.
class NoticiaSabotagemSofrida extends Noticia {
  const NoticiaSabotagemSofrida({required super.id, required super.em, required this.sucesso, this.sabotador});

  final bool sucesso;
  final Citado? sabotador;
}

class NoticiaEntrada extends Noticia {
  const NoticiaEntrada({required super.id, required super.em, required this.imperio});

  final Citado imperio;
}

class NoticiaTregua extends Noticia {
  const NoticiaTregua({required super.id, required super.em, required this.imperio});

  final Citado imperio;
}

List<Noticia> noticiasDoJson(Map<String, dynamic> j) => [
  for (final n in j['noticias'] as List) ?Noticia.fromJson(n as Map<String, dynamic>),
];
