/// Modelos das respostas do servidor (Edge Function `jogo`).
///
/// O app não calcula nada de regra: todos os números (custos, produção, turnos)
/// chegam prontos do servidor e só são exibidos.
library;

import 'modelos_combate.dart';

export 'modelos_aliancas.dart';
export 'modelos_ausencia.dart';
export 'modelos_encerramento.dart';
export 'modelos_combate.dart';
export 'modelos_economia.dart';
export 'modelos_estratagemas.dart';
export 'modelos_noticias.dart';
export 'modelos_ranking.dart';
export 'modelos_tutorial.dart';

import 'modelos_aliancas.dart';
import 'modelos_economia.dart';
import 'modelos_estratagemas.dart';
import 'modelos_tutorial.dart';

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

Map<String, double> _mapaNumeros(Object? v) => (v as Map<String, dynamic>? ?? {}).map((k, n) => MapEntry(k, _d(n)));

/// Uma das listas de predefinições do /estado ({ataque: [...], defesa: [...]}); vazia se não veio
/// (servidor de outra versão).
List<Predefinicao?> _predefinicoes(Object? json, String papel) => switch (json is Map ? json[papel] : null) {
  final List lista => [for (final p in lista) p == null ? null : Predefinicao.fromJson(p as Map<String, dynamic>)],
  _ => const [],
};

Map<String, int> _mapaInteiros(Object? v) =>
    (v as Map<String, dynamic>? ?? {}).map((k, n) => MapEntry(k, (n as num).toInt()));

/// Ordem fixa de exibição dos recursos (nomes, não números de regra).
const recursos = ['ouro', 'comida', 'pedra', 'ferro'];

class Civilizacao {
  const Civilizacao({
    required this.id,
    required this.nome,
    required this.bonus,
    required this.penalidade,
    this.formacoes = const [],
    this.custoAtaque,
  });

  final String id;
  final String nome;

  /// Bônus e penalidades como estão no config do round.
  final Map<String, dynamic> bonus;
  final Map<String, dynamic> penalidade;

  /// Formações exclusivas desta civilização.
  final List<Formacao> formacoes;

  /// Turnos que um ataque gasta com esta civilização (servidor novo; null num servidor antigo).
  final int? custoAtaque;

  factory Civilizacao.fromJson(Map<String, dynamic> j) => Civilizacao(
    id: j['id'] as String,
    nome: j['nome'] as String,
    bonus: j['bonus'] as Map<String, dynamic>? ?? {},
    penalidade: j['penalidade'] as Map<String, dynamic>? ?? {},
    formacoes: [for (final f in j['formacoes'] as List? ?? const []) Formacao.fromJson(f as Map<String, dynamic>)],
    custoAtaque: (j['custoAtaque'] as num?)?.toInt(),
  );
}

/// Valores normais do config do round, para comparar com os das civilizações.
class Padroes {
  const Padroes({this.muralhaNivelMaximo, this.turnosAtaque});

  final int? muralhaNivelMaximo;
  final int? turnosAtaque;

  factory Padroes.fromJson(Map<String, dynamic>? j) => Padroes(
    muralhaNivelMaximo: (j?['muralhaNivelMaximo'] as num?)?.toInt(),
    turnosAtaque: (j?['turnosAtaque'] as num?)?.toInt(),
  );
}

class InfoRound {
  const InfoRound({
    required this.nome,
    required this.fim,
    required this.nomeExibicao,
    required this.temImperio,
    required this.podeEntrar,
    required this.civilizacoes,
    this.padroes = const Padroes(),
  });

  final String nome;
  final DateTime fim;

  /// Nome do jogador, ou null se ainda não tem perfil (primeira entrada).
  final String? nomeExibicao;
  final bool temImperio;
  final bool podeEntrar;
  final List<Civilizacao> civilizacoes;
  final Padroes padroes;

  factory InfoRound.fromJson(Map<String, dynamic> j) {
    final round = j['round'] as Map<String, dynamic>;
    final jogador = j['jogador'] as Map<String, dynamic>?;
    return InfoRound(
      nome: round['nome'] as String,
      fim: DateTime.parse(round['fim'] as String),
      nomeExibicao: jogador?['nomeExibicao'] as String?,
      temImperio: j['temImperio'] as bool,
      podeEntrar: j['podeEntrar'] as bool,
      civilizacoes: [for (final c in j['civilizacoes'] as List) Civilizacao.fromJson(c as Map<String, dynamic>)],
      padroes: Padroes.fromJson(j['padroes'] as Map<String, dynamic>?),
    );
  }
}

/// Tudo o que a tela do império mostra, já calculado pelo servidor.
class EstadoImperio {
  const EstadoImperio({
    required this.nome,
    required this.civilizacaoId,
    required this.civilizacao,
    required this.terreno,
    required this.roundNome,
    required this.roundInicio,
    required this.roundFim,
    required this.protegidoAte,
    required this.turnos,
    required this.turnosMaximo,
    required this.msAteProximoTurno,
    required this.provincias,
    required this.provinciasLivres,
    required this.recursos,
    required this.populacao,
    required this.capacidadePopulacao,
    required this.moral,
    required this.moralMaximo,
    required this.prestigio,
    required this.riquezaPorTurno,
    required this.construcoes,
    required this.tropas,
    required this.producaoPorTurno,
    required this.custoConstruir,
    required this.custoExplorar,
    required this.tiposConstrucao,
    required this.muralha,
    required this.desgaste,
    required this.militar,
    required this.treguaAte,
    this.sabotadaAte,
    required this.formacaoDefesa,
    required this.elo,
    required this.combate,
    this.tutorial = const Tutorial(passos: [], estratagemas: 0),
    this.estratagemas = const Estratagemas(),
    this.marchas = const [],
    this.ataquesSalvos = const [],
    this.defesasSalvas = const [],
    this.defesaAtiva,
    this.formacaoCivilizacao = (ataque: null, defesa: null),
    this.tropasCivilizacao = (ataque: const {}, defesa: const {}),
    this.formacoesGerais = false,
    this.alianca,
    this.tropasFora = const {},
    this.turnosPorHora = 3,
    this.imposto,
    this.clima,
    this.producaoDetalhada = const ProducaoDetalhada(fator: 1, linhas: {}),
    this.economia,
    this.energia,
    this.fracoAte,
  });

  /// Economia pelo relógio (decisão 39); null num round antigo (com turnos e Governar).
  final Economia? economia;

  /// Energia (decisão 40): no round novo, [turnos] é a energia; null num round antigo.
  final Energia? energia;

  /// Até quando o império parece fraco para os espiões (decisão 42), ou null.
  final DateTime? fracoAte;

  /// Round com a economia pelo relógio: sem Governar, a produção anda sozinha.
  bool get relogio => economia != null;

  final String nome;

  /// Chave da civilização no config (ex.: "china_han"); escolhe a casca visual.
  final String civilizacaoId;

  /// Nome de exibição da civilização (ex.: "China Han").
  final String civilizacao;
  final String terreno;
  final String roundNome;
  final DateTime roundInicio;
  final DateTime roundFim;
  final DateTime protegidoAte;
  final int turnos;
  final int turnosMaximo;

  /// Milissegundos até o próximo turno no momento da leitura; null se está no máximo.
  final int? msAteProximoTurno;
  final int provincias;
  final int provinciasLivres;

  /// Recursos arredondados para baixo, para exibir.
  final Map<String, int> recursos;
  final int populacao;
  final double capacidadePopulacao;
  final double moral;
  final double moralMaximo;
  final double prestigio;

  /// Riqueza bruta de um turno (pesos do config), calculada pelo servidor.
  final double riquezaPorTurno;
  final Map<String, int> construcoes;
  final Map<String, int> tropas;

  /// Produção líquida de um turno (pode ser negativa).
  final Map<String, double> producaoPorTurno;
  final Map<String, double> custoConstruir;
  final Map<String, double> custoExplorar;
  final List<String> tiposConstrucao;
  final int muralha;
  final ProximoDesgaste desgaste;
  final Militar militar;

  /// Fim da trégua, se há uma ativa.
  final DateTime? treguaAte;

  /// Até quando a produção está cortada por sabotagem (null se não está).
  final DateTime? sabotadaAte;

  /// Formação com que o império se defende; null = nenhuma.
  final String? formacaoDefesa;

  /// Estratego (Elo) do império.
  final double elo;
  final InfoCombate combate;

  /// Passos do tutorial e estratagemas ganhos.
  final Tutorial tutorial;

  /// Estratagemas guardados e em efeito.
  final Estratagemas estratagemas;

  /// Exércitos voltando de ataques, do que chega antes ao que chega depois.
  final List<Marcha> marchas;

  /// Ataques montados pelo jogador (tropas e formação); null nas posições vazias.
  final List<Predefinicao?> ataquesSalvos;

  /// Defesas montadas pelo jogador (tropas e formação); null nas posições vazias.
  final List<Predefinicao?> defesasSalvas;

  /// Defesa em uso: null = todas as tropas, sem formação; [defesaDaCivilizacao] = todas com a formação da
  /// civilização; 0, 1… = a defesa salva nessa posição.
  final int? defesaAtiva;

  /// A formação própria da civilização para atacar e para defender (null se não tem ou não serve).
  final FormacaoCivilizacao formacaoCivilizacao;

  /// A montagem da civilização (decisão 34): as tropas em casa que entram no cartão dela, para atacar e defender.
  final ({Map<String, int> ataque, Map<String, int> defesa}) tropasCivilizacao;

  /// Se false (decisão 34), não há escolha de formação: a da civilização vale sozinha quando as tropas atendem.
  final bool formacoesGerais;

  /// A aliança do império (decisão 35), ou null.
  final AliancaResumo? alianca;

  /// A defesa salva em uso, se houver.
  Predefinicao? get defesa =>
      defesaAtiva == null || defesaAtiva! < 0 ? null : defesasSalvas.elementAtOrNull(defesaAtiva!);

  /// Tropas fora de casa (em marcha), por tipo: não defendem nem podem ser enviadas.
  final Map<String, int> tropasFora;

  /// Turnos que chegam por hora pelo relógio.
  final int turnosPorHora;

  /// Taxa de imposto e seus limites (null se o servidor não mandou).
  final Imposto? imposto;

  /// Clima de hoje (null se o round não tem climas).
  final ClimaDoDia? clima;

  /// A conta da produção de um turno, linha por linha.
  final ProducaoDetalhada producaoDetalhada;

  /// Soldados do exército (sem espiões), já somados pelo servidor.
  int get soldados => militar.soldados;

  factory EstadoImperio.fromJson(Map<String, dynamic> j) {
    final imperio = j['imperio'] as Map<String, dynamic>;
    final round = j['round'] as Map<String, dynamic>;
    final estado = j['estado'] as Map<String, dynamic>;
    final derivados = j['derivados'] as Map<String, dynamic>;
    final exibir = j['exibir'] as Map<String, dynamic>;
    return EstadoImperio(
      nome: imperio['nome'] as String,
      civilizacaoId: imperio['civilizacao'] as String,
      civilizacao: imperio['civilizacaoNome'] as String? ?? imperio['civilizacao'] as String,
      terreno: imperio['terreno'] as String,
      roundNome: round['nome'] as String,
      roundInicio: DateTime.parse(round['inicio'] as String),
      roundFim: DateTime.parse(round['fim'] as String),
      protegidoAte: DateTime.parse(j['protegidoAte'] as String),
      turnos: (estado['turnos'] as num).toInt(),
      turnosMaximo: (derivados['turnosMaximo'] as num).toInt(),
      msAteProximoTurno: (derivados['msAteProximoTurno'] as num?)?.toInt(),
      provincias: (estado['provincias'] as num).toInt(),
      provinciasLivres: (derivados['provinciasLivres'] as num).toInt(),
      recursos: _mapaInteiros(exibir['recursos']),
      populacao: (exibir['populacao'] as num).toInt(),
      capacidadePopulacao: _d(derivados['capacidadePopulacao']),
      moral: _d(estado['moral']),
      moralMaximo: _d(derivados['moralMaximo']),
      prestigio: _d(estado['prestigio']),
      riquezaPorTurno: _d(derivados['riquezaPorTurno']),
      construcoes: _mapaInteiros(estado['construcoes']),
      tropas: _mapaInteiros(estado['tropas']),
      producaoPorTurno: _mapaNumeros(derivados['producaoPorTurno']),
      custoConstruir: _mapaNumeros(derivados['custoConstruir']),
      custoExplorar: _mapaNumeros(derivados['custoExplorar']),
      tiposConstrucao: _ordenar([for (final t in derivados['tiposConstrucao'] as List) t as String], ordemConstrucoes),
      muralha: (estado['muralha'] as num).toInt(),
      desgaste: ProximoDesgaste.fromJson(derivados['desgaste'] as Map<String, dynamic>),
      militar: Militar.fromJson(derivados['militar'] as Map<String, dynamic>),
      treguaAte: switch (j['treguaAte']) {
        final String t => DateTime.parse(t),
        _ => null,
      },
      sabotadaAte: switch (j['sabotadaAte']) {
        final String t => DateTime.parse(t),
        _ => null,
      },
      formacaoDefesa: j['formacaoDefesa'] as String?,
      elo: _d(j['elo']),
      combate: InfoCombate.fromJson(derivados['combate'] as Map<String, dynamic>),
      tutorial: Tutorial.fromJson(j['tutorial'] as Map<String, dynamic>?),
      estratagemas: Estratagemas.fromJson(j['estratagemas'] as Map<String, dynamic>?),
      marchas: [for (final m in j['marchas'] as List? ?? const []) Marcha.fromJson(m as Map<String, dynamic>)],
      ataquesSalvos: _predefinicoes(j['predefinicoes'], 'ataque'),
      defesasSalvas: _predefinicoes(j['predefinicoes'], 'defesa'),
      defesaAtiva: (j['defesaAtiva'] as num?)?.toInt(),
      formacaoCivilizacao: switch (j['formacaoCivilizacao']) {
        final Map<String, dynamic> f => (ataque: f['ataque'] as String?, defesa: f['defesa'] as String?),
        _ => (ataque: null, defesa: null),
      },
      tropasCivilizacao: switch (j['tropasCivilizacao']) {
        final Map<String, dynamic> t => (ataque: _mapaInteiros(t['ataque']), defesa: _mapaInteiros(t['defesa'])),
        _ => (ataque: const <String, int>{}, defesa: const <String, int>{}),
      },
      formacoesGerais: j['formacoesGerais'] as bool? ?? false,
      alianca: AliancaResumo.fromJson(j['alianca']),
      tropasFora: _mapaInteiros(estado['tropasFora']),
      turnosPorHora: (derivados['turnosPorHora'] as num?)?.toInt() ?? 3,
      imposto: switch (derivados['imposto']) {
        final Map<String, dynamic> i => Imposto.fromJson(i),
        _ => null,
      },
      clima: ClimaDoDia.fromJson(derivados['clima'] as Map<String, dynamic>?),
      producaoDetalhada: ProducaoDetalhada.fromJson(derivados['producaoDetalhada'] as Map<String, dynamic>?),
      economia: Economia.fromJson(derivados['economia']),
      energia: Energia.fromJson(derivados['energia']),
      fracoAte: switch (derivados['fracoAte']) {
        final String t => DateTime.parse(t),
        _ => null,
      },
    );
  }

  /// Dia do round (1 no primeiro dia) e total de dias, para o cabeçalho.
  /// "Round acaba em 3 dias" / "Último dia do round" / "Round encerrado" (pedido do dono, no lugar de "Dia X de Y").
  /// Produção para exibir: por hora no modo novo (a economia anda sozinha), por turno gasto no antigo.
  double porHora(double porTurno) => porTurno * (economia?.turnosPorHora ?? 1);

  /// "/h" no modo novo, "/turno" no antigo.
  String get sufixoProducao => relogio ? '/h' : '/turno';

  /// "por hora" no modo novo, "por turno" no antigo.
  String get porProducao => relogio ? 'por hora' : 'por turno';

  String fimDoRound(DateTime agora) {
    final horas = roundFim.difference(agora).inMinutes / 60;
    if (horas <= 0) return 'Round encerrado';
    final dias = (horas / 24).ceil();
    return dias <= 1 ? 'Último dia do round' : 'Round acaba em $dias dias';
  }

  (int, int) diaDoRound(DateTime agora) =>
      (agora.difference(roundInicio).inDays + 1, (roundFim.difference(roundInicio).inHours / 24).ceil());
}

/// Efeitos de um clima, como no config do round (neutro: multiplicadores 1 e 0 turnos).
class EfeitoClima {
  const EfeitoClima({
    this.ataqueTropa = const {},
    this.defesa = 1,
    this.producaoConstrucao = const {},
    this.turnosAtaque = 0,
  });

  final Map<String, double> ataqueTropa;
  final double defesa;
  final Map<String, double> producaoConstrucao;
  final int turnosAtaque;

  factory EfeitoClima.fromJson(Map<String, dynamic> j) => EfeitoClima(
    ataqueTropa: _mapaNumeros(j['ataqueTropa']),
    defesa: _d(j['defesa'] ?? 1),
    producaoConstrucao: _mapaNumeros(j['producaoConstrucao']),
    turnosAtaque: (j['turnosAtaque'] as num? ?? 0).toInt(),
  );
}

/// Clima do dia: o mesmo para todos os impérios; muda a cada dia do round.
class ClimaDoDia {
  const ClimaDoDia({required this.hoje, required this.efeitos});

  /// Só o clima de hoje: o de amanhã é surpresa.
  final String hoje;
  final Map<String, EfeitoClima> efeitos;

  EfeitoClima efeito(String clima) => efeitos[clima] ?? const EfeitoClima();

  /// null se o servidor não mandou clima (round sem climas ou servidor antigo).
  static ClimaDoDia? fromJson(Map<String, dynamic>? j) {
    final hoje = j?['hoje'];
    if (j == null || hoje is! String) return null;
    return ClimaDoDia(
      hoje: hoje,
      efeitos: (j['efeitos'] as Map<String, dynamic>? ?? {}).map(
        (k, v) => MapEntry(k, EfeitoClima.fromJson(v as Map<String, dynamic>)),
      ),
    );
  }
}

/// Taxa de imposto (frações: 0.25 = 25%) e o efeito de fugir da padrão, como no config do round.
class Imposto {
  const Imposto({
    required this.taxa,
    required this.padrao,
    required this.minima,
    required this.maxima,
    required this.passo,
    required this.ajustavel,
    required this.moralPorPonto,
    required this.crescimentoPorPonto,
    this.fugaPorPonto = 0,
    required this.fator,
  });

  final double taxa;
  final double padrao;
  final double minima;
  final double maxima;
  final double passo;
  final bool ajustavel;

  /// Com d = taxa − padrão: moral −d × [moralPorPonto] por turno; crescimento × (1 − d × [crescimentoPorPonto]).
  final double moralPorPonto;
  final double crescimentoPorPonto;

  /// Acima da padrão, a população encolhe d × [fugaPorPonto] por turno (o povo foge).
  final double fugaPorPonto;

  /// Fração da população que foge por turno com a taxa [t] (zero até a padrão).
  double fugaPorTurno(double t) => t > padrao ? (t - padrao) * fugaPorPonto : 0;

  /// Ouro por habitante por ponto de taxa (imposto = população × taxa × fator).
  final double fator;

  /// Moral por turno gasto com a taxa [t] (negativa acima da padrão).
  double moralPorTurno(double t) => -(t - padrao) * moralPorPonto;

  /// Multiplicador do crescimento da população com a taxa [t].
  double fatorCrescimento(double t) => (1 - (t - padrao) * crescimentoPorPonto).clamp(0, double.infinity);

  factory Imposto.fromJson(Map<String, dynamic> j) {
    final efeito = j['efeito'] as Map<String, dynamic>;
    return Imposto(
      taxa: _d(j['taxa']),
      padrao: _d(j['padrao']),
      minima: _d(j['minima']),
      maxima: _d(j['maxima']),
      passo: _d(j['passo']),
      ajustavel: j['ajustavel'] as bool,
      moralPorPonto: _d(efeito['moralPorTurnoPorPonto']),
      crescimentoPorPonto: _d(efeito['crescimentoPorPonto']),
      fugaPorPonto: _d(efeito['fugaPopulacaoPorPonto']),
      fator: _d(j['fator']),
    );
  }
}

/// Uma linha da conta de um recurso por turno: a fonte (tipo de construção, "provincias_livres", "imposto",
/// "tropas", "populacao" ou "muralha") e quanto ela soma (negativo: gasto).
typedef LinhaProducao = ({String fonte, double valor});

/// A conta da produção de um turno, por recurso; a soma de cada lista é a produção líquida.
class ProducaoDetalhada {
  const ProducaoDetalhada({required this.fator, required this.linhas});

  /// Multiplicador do turno sobre as fontes (eficiência, sabotagem, bônus de entrada tardia).
  final double fator;
  final Map<String, List<LinhaProducao>> linhas;

  factory ProducaoDetalhada.fromJson(Map<String, dynamic>? j) => j == null
      ? const ProducaoDetalhada(fator: 1, linhas: {})
      : ProducaoDetalhada(
          fator: _d(j['fator']),
          linhas: (j['linhas'] as Map<String, dynamic>).map(
            (rec, ls) =>
                MapEntry(rec, [for (final l in ls as List) (fonte: l['fonte'] as String, valor: _d(l['valor']))]),
          ),
        );
}

/// O que a próxima virada de dia do round vai tirar (variações, já calculadas pelo servidor).
class ProximoDesgaste {
  ProximoDesgaste({required this.msAteVirada, required this.prestigio, required this.muralha, required this.moral})
    : viraEm = DateTime.now().add(Duration(milliseconds: msAteVirada));

  final int msAteVirada;

  /// Hora da virada (contada de quando o estado chegou), para a contagem regressiva.
  final DateTime viraEm;
  final double prestigio;
  final int muralha;
  final double moral;

  bool get algumEfeito => prestigio != 0 || muralha != 0 || moral != 0;

  factory ProximoDesgaste.fromJson(Map<String, dynamic> j) => ProximoDesgaste(
    msAteVirada: (j['msAteVirada'] as num).toInt(),
    prestigio: _d(j['prestigio']),
    muralha: (j['muralha'] as num).toInt(),
    moral: _d(j['moral']),
  );
}

/// Números militares calculados pelo servidor: custos de treino, limites, muralha, exercício.
class Militar {
  const Militar({
    required this.soldados,
    required this.limiteExercito,
    this.limiteEspioes,
    required this.tiposTropa,
    required this.custoTreino,
    required this.treinoPorLote,
    required this.turnosPorLote,
    required this.muralhaMaximo,
    required this.custoMuralha,
    required this.custoExercicio,
    required this.moralExercicio,
    required this.exerciciosRestantesHoje,
    this.descontoTropas = 0,
    this.descontoComMaisUmQuartel = 0,
    this.desercaoPorTurno = 0,
    this.muralhaBonus = 0,
    this.muralhaBonusProximo = 0,
    this.muralhaManutencaoPedra = 0,
    this.muralhaManutencaoPorNivel = 0,
    this.muralhaDerrotaPerde = 0,
  });

  final int soldados;
  final int limiteExercito;

  /// Limite próprio dos espiões (decisão 50); null num round antigo (sem limite).
  final int? limiteEspioes;
  final List<String> tiposTropa;

  /// Custo de uma unidade, por tipo de tropa.
  final Map<String, Map<String, double>> custoTreino;
  final int treinoPorLote;
  final int turnosPorLote;
  final int muralhaMaximo;

  /// Pedra e turnos do próximo nível da muralha.
  final Map<String, double> custoMuralha;

  /// Ouro e turnos de um exercício.
  final Map<String, double> custoExercicio;
  final double moralExercicio;
  final int exerciciosRestantesHoje;

  /// Desconto do quartel no ouro das tropas, agora e com mais um quartel (frações).
  final double descontoTropas;
  final double descontoComMaisUmQuartel;

  /// Fração de cada tropa que deserta por turno sem ouro.
  final double desercaoPorTurno;

  /// Bônus de defesa da muralha no nível atual e no próximo (frações).
  final double muralhaBonus;
  final double muralhaBonusProximo;

  /// Pedra por turno para manter a muralha, e quanto mais um nível somaria.
  final double muralhaManutencaoPedra;
  final double muralhaManutencaoPorNivel;

  /// Níveis que a muralha perde numa defesa perdida.
  final int muralhaDerrotaPerde;

  factory Militar.fromJson(Map<String, dynamic> j) {
    final treino = j['treino'] as Map<String, dynamic>;
    final muralha = j['muralha'] as Map<String, dynamic>;
    final exercicio = j['exercicio'] as Map<String, dynamic>;
    return Militar(
      soldados: (j['soldados'] as num).toInt(),
      limiteExercito: (j['limiteExercito'] as num).toInt(),
      limiteEspioes: (j['limiteEspioes'] as num?)?.toInt(),
      tiposTropa: _ordenar([for (final t in j['tiposTropa'] as List) t as String], ordemTropas),
      custoTreino: (j['custoTreino'] as Map<String, dynamic>).map((k, v) => MapEntry(k, _mapaNumeros(v))),
      treinoPorLote: (treino['porLote'] as num).toInt(),
      turnosPorLote: (treino['turnos'] as num).toInt(),
      muralhaMaximo: (muralha['maximo'] as num).toInt(),
      custoMuralha: _mapaNumeros(muralha['custoProximo']),
      custoExercicio: _mapaNumeros(exercicio['custo']),
      moralExercicio: _d(exercicio['moral']),
      exerciciosRestantesHoje: (exercicio['restantesHoje'] as num).toInt(),
      descontoTropas: _d((j['descontoTropas'] as Map?)?['atual']),
      descontoComMaisUmQuartel: _d((j['descontoTropas'] as Map?)?['comMaisUm']),
      desercaoPorTurno: _d(j['desercaoPorTurno']),
      muralhaBonus: _d(muralha['bonus']),
      muralhaBonusProximo: _d(muralha['bonusProximo']),
      muralhaManutencaoPedra: _d(muralha['manutencaoPedra']),
      muralhaManutencaoPorNivel: _d(muralha['manutencaoPorNivel']),
      muralhaDerrotaPerde: (muralha['derrotaPerdeNiveis'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Ordem de exibição das tropas, como no protótipo (só nomes; tipos novos vão para o fim).
const ordemTropas = ['infantaria', 'lanceiros', 'arqueiros', 'cavalaria', 'cerco', 'espioes'];

/// Ordem de exibição das construções (só nomes; tipos novos vão para o fim).
const ordemConstrucoes = ['casa', 'fazenda', 'mercado', 'mina', 'quartel'];

/// O banco (jsonb) não guarda a ordem das chaves: o app ordena pelos nomes conhecidos.
List<String> _ordenar(List<String> tipos, List<String> ordem) {
  int pos(String t) => ordem.contains(t) ? ordem.indexOf(t) : ordem.length;
  return [...tipos]..sort((a, b) => pos(a).compareTo(pos(b)));
}

/// Pedido de ação em lote: o app manda só a intenção, nunca custos.
sealed class PedidoAcao {
  const PedidoAcao(this.n);

  final int n;

  Map<String, Object> toJson();

  /// O mesmo pedido com outra quantidade (ex.: usar o máximo possível).
  PedidoAcao comN(int n);
}

class Governar extends PedidoAcao {
  const Governar(super.n);

  @override
  Map<String, Object> toJson() => {'acao': 'governar', 'n': n};

  @override
  Governar comN(int n) => Governar(n);
}

class Construir extends PedidoAcao {
  const Construir(this.tipo, super.n);

  final String tipo;

  @override
  Map<String, Object> toJson() => {'acao': 'construir', 'tipo': tipo, 'n': n};

  @override
  Construir comN(int n) => Construir(tipo, n);
}

/// Demolir obras (decisão 41): devolve parte do custo e libera a província.
class Demolir extends PedidoAcao {
  const Demolir(this.tipo, super.n);

  final String tipo;

  @override
  Map<String, Object> toJson() => {'acao': 'demolir', 'tipo': tipo, 'n': n};

  @override
  Demolir comN(int n) => Demolir(tipo, n);
}

/// Dispensar tropas (decisão 41): na hora e sem custo; a manutenção delas acaba.
class Dispensar extends PedidoAcao {
  const Dispensar(this.tipo, super.n);

  final String tipo;

  @override
  Map<String, Object> toJson() => {'acao': 'dispensar', 'tipo': tipo, 'n': n};

  @override
  Dispensar comN(int n) => Dispensar(tipo, n);
}

class Explorar extends PedidoAcao {
  const Explorar(super.n);

  @override
  Map<String, Object> toJson() => {'acao': 'explorar', 'n': n};

  @override
  Explorar comN(int n) => Explorar(n);
}

class Treinar extends PedidoAcao {
  const Treinar(this.tipo, super.n);

  final String tipo;

  @override
  Map<String, Object> toJson() => {'acao': 'treinar', 'tipo': tipo, 'n': n};

  @override
  Treinar comN(int n) => Treinar(tipo, n);
}

/// Treino de vários tipos de tropa de uma vez ({acao: "treinar", tropas}); [n] é o total de unidades.
class TreinarTropas extends PedidoAcao {
  TreinarTropas(this.tropas) : super(tropas.values.fold(0, (s, q) => s + q));

  final Map<String, int> tropas;

  @override
  Map<String, Object> toJson() => {
    'acao': 'treinar',
    'tropas': {
      for (final MapEntry(:key, :value) in tropas.entries)
        if (value > 0) key: value,
    },
  };

  /// Com um tipo só, a mesma tropa com outra quantidade; com vários, o pedido não muda.
  @override
  TreinarTropas comN(int n) {
    final tipos = tropas.entries.where((e) => e.value > 0).toList();
    return tipos.length == 1 ? TreinarTropas({tipos.single.key: n}) : this;
  }
}

class ReforcarMuralha extends PedidoAcao {
  const ReforcarMuralha(super.n);

  @override
  Map<String, Object> toJson() => {'acao': 'reforcar_muralha', 'n': n};

  @override
  ReforcarMuralha comN(int n) => ReforcarMuralha(n);
}

class Exercicio extends PedidoAcao {
  const Exercicio(super.n);

  @override
  Map<String, Object> toJson() => {'acao': 'exercicio', 'n': n};

  @override
  Exercicio comN(int n) => Exercicio(n);
}

/// Taxa de imposto em pontos percentuais (ex.: 25 = 25%); não gasta turnos.
class DefinirImposto extends PedidoAcao {
  const DefinirImposto(super.n);

  @override
  Map<String, Object> toJson() => {'acao': 'imposto', 'n': n};

  @override
  DefinirImposto comN(int n) => DefinirImposto(n);
}

/// Resultado de prévia ou de ação confirmada.
sealed class ResultadoAcao {
  const ResultadoAcao();

  factory ResultadoAcao.fromJson(Map<String, dynamic> j) => j['ok'] == true
      ? AcaoAceita(
          custo: _mapaNumeros(j['custo']),
          producao: _mapaNumeros(j['producao']),
          turnosGastos: (j['turnosGastos'] as num).toInt(),
          ouroPorTurnoDepois: (j['ouroPorTurnoDepois'] as num?)?.toDouble(),
          saldoPorTurnoDepois: j['saldoPorTurnoDepois'] == null ? null : _mapaNumeros(j['saldoPorTurnoDepois']),
        )
      : AcaoRecusada(
          motivo: j['motivo'] as String,
          mensagem: j['mensagem'] as String,
          maximoPossivel: (j['maximoPossivel'] as num).toInt(),
          custoTurnos: ((j['custoPedido'] as Map<String, dynamic>?)?['turnos'] as num?)?.toInt(),
          custoRecursos: switch ((j['custoPedido'] as Map<String, dynamic>?)?['recursos']) {
            final Map<String, dynamic> m => _mapaNumeros(m),
            _ => const {},
          },
        );
}

class AcaoAceita extends ResultadoAcao {
  const AcaoAceita({
    required this.custo,
    required this.producao,
    required this.turnosGastos,
    this.ouroPorTurnoDepois,
    this.saldoPorTurnoDepois,
  });

  final Map<String, double> custo;

  /// Variação dos recursos causada pelos turnos gastos.
  final Map<String, double> producao;
  final int turnosGastos;

  /// Ouro por turno depois da ação; negativo quer dizer que as tropas vão desertar.
  final double? ouroPorTurnoDepois;

  /// Saldo de cada recurso por turno depois da ação (economia pelo relógio), para comparar com o de agora.
  final Map<String, double>? saldoPorTurnoDepois;
}

class AcaoRecusada extends ResultadoAcao {
  const AcaoRecusada({
    required this.motivo,
    required this.mensagem,
    required this.maximoPossivel,
    this.custoTurnos,
    this.custoRecursos = const {},
  });

  final String motivo;
  final String mensagem;

  /// Quantos passos do lote caberiam (0 se nem o primeiro).
  final int maximoPossivel;

  /// Quanto o pedido inteiro custaria, quando a recusa é por falta de turnos ou de recursos (null: o servidor não mandou).
  final int? custoTurnos;
  final Map<String, double> custoRecursos;
}
