/// Modelos de combate (fase 3): alvos, ataque, espionagem, trégua e relatórios.
///
/// Como no resto do app, todos os números chegam prontos do servidor. A prévia de
/// ataque mostra só custos: nada sobre o alvo sai do servidor antes da batalha.
library;

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

Map<String, double> _numeros(Object? v) => (v as Map<String, dynamic>? ?? {}).map((k, n) => MapEntry(k, _d(n)));

Map<String, int> _inteiros(Object? v) => (v as Map<String, dynamic>? ?? {}).map((k, n) => MapEntry(k, _i(n)));

DateTime? _data(Object? v) => v == null ? null : DateTime.parse(v as String);

/// Formação do config com os efeitos como estão lá (para exibir).
class Formacao {
  const Formacao({
    required this.id,
    required this.civilizacao,
    required this.custoOuroPorSoldado,
    required this.efeitos,
    this.requisitos = const {},
    this.noAtaque = true,
    this.naDefesa = true,
  });

  /// Para que lado a formação serve (o servidor manda; sem a informação, os dois).
  final bool noAtaque;
  final bool naDefesa;

  final String id;

  /// Civilização dona da formação; null se é de todos.
  final String? civilizacao;
  final double custoOuroPorSoldado;
  final Map<String, double> efeitos;

  /// Fração mínima de cada tipo de tropa para a formação valer (ex.: testudo, infantaria 0,6).
  final Map<String, double> requisitos;

  /// As tropas dadas atendem aos requisitos (a mesma conta do servidor, só para avisar antes).
  bool atende(Map<String, int> tropas) {
    final total = tropas.entries.where((t) => t.key != 'espioes').fold(0, (s, t) => s + t.value);
    if (total == 0) return requisitos.isEmpty;
    return requisitos.entries.every((r) => (tropas[r.key] ?? 0) / total + 1e-9 >= r.value);
  }

  /// O que a formação pede para dar o bônus: os requisitos (uma tropa) e as condições de grupo do config
  /// ("se_infantaria_lanceiros_ao_menos": infantaria e lanceiros somados, como a Muralha hoplita).
  List<(List<String>, double)> get condicoes => [
    for (final r in requisitos.entries) ([r.key], r.value),
    for (final MapEntry(:key, :value) in efeitos.entries)
      if (key.startsWith('se_') && key.endsWith('_ao_menos'))
        (key.substring(3, key.length - '_ao_menos'.length).split('_'), value),
  ];

  /// Quantas unidades de cada tropa (ou grupo, "infantaria_lanceiros") faltam para o bônus, contando que as novas
  /// entram na formação (o total cresce junto). Vazio: as tropas já atendem. Decisão 48: o aviso diz quanto incluir.
  Map<String, int> falta(Map<String, int> tropas) {
    final t = {
      for (final MapEntry(:key, :value) in tropas.entries)
        if (key != 'espioes') key: value,
    };
    final faltas = <String, int>{};
    // mais de uma condição: incluir de uma pode desequilibrar outra, então repete até fechar
    for (var volta = 0; volta < 8; volta++) {
      var mudou = false;
      for (final (tipos, p) in condicoes) {
        final total = t.values.fold(0, (s, q) => s + q);
        final tem = tipos.fold(0, (s, tipo) => s + (t[tipo] ?? 0));
        if (p >= 1 || total > 0 && tem / total + 1e-9 >= p) continue;
        // (tem + n) / (total + n) >= p  →  n >= (p × total − tem) / (1 − p)
        final n = (((p * total - tem) / (1 - p)) - 1e-9).ceil().clamp(1, 1 << 30);
        t[tipos.first] = (t[tipos.first] ?? 0) + n;
        final chave = tipos.join('_');
        faltas[chave] = (faltas[chave] ?? 0) + n;
        mudou = true;
      }
      if (!mudou) break;
    }
    return faltas;
  }

  factory Formacao.fromJson(Map<String, dynamic> j) => Formacao(
    id: j['id'] as String,
    civilizacao: j['civilizacao'] as String?,
    custoOuroPorSoldado: _d(j['custoOuroPorSoldado']),
    efeitos: _numeros(j['efeitos']),
    requisitos: _numeros(j['requisitos']),
    noAtaque: j['ataque'] as bool? ?? true,
    naDefesa: j['defesa'] as bool? ?? true,
  );
}

/// Números de combate do próprio império, calculados pelo servidor (vêm no estado).
class InfoCombate {
  const InfoCombate({
    required this.turnosAtaque,
    required this.turnosEspionar,
    this.turnosSabotar = 0,
    this.corteSabotagem = 0,
    this.duracaoSabotagemHoras = 0,
    required this.comidaMarchaPorSoldado,
    required this.formacoesAtaque,
    required this.formacoesDefesa,
    required this.custoTregua,
    required this.duracaoTreguaHoras,
  });

  final int turnosAtaque;
  final int turnosEspionar;
  final int turnosSabotar;

  /// Fração da produção que a sabotagem corta no alvo (0,2 = −20%).
  final double corteSabotagem;

  /// Horas que uma sabotagem deste império dura (a Pérsia sabota por mais tempo).
  final double duracaoSabotagemHoras;
  final double comidaMarchaPorSoldado;
  final List<Formacao> formacoesAtaque;
  final List<Formacao> formacoesDefesa;
  final Map<String, double> custoTregua;
  final double duracaoTreguaHoras;

  factory InfoCombate.fromJson(Map<String, dynamic> j) {
    final formacoes = j['formacoes'] as Map<String, dynamic>;
    final tregua = j['tregua'] as Map<String, dynamic>;
    final sabotagem = j['sabotagem'] as Map<String, dynamic>? ?? const {};
    List<Formacao> lista(Object? v) => [for (final f in v as List) Formacao.fromJson(f as Map<String, dynamic>)];
    return InfoCombate(
      turnosAtaque: _i(j['turnosAtaque']),
      turnosEspionar: _i(j['turnosEspionar']),
      turnosSabotar: _i(sabotagem['turnos']),
      corteSabotagem: _d(sabotagem['corteProducao']),
      duracaoSabotagemHoras: _d(sabotagem['duracaoHoras']),
      comidaMarchaPorSoldado: _d(j['comidaMarchaPorSoldado']),
      formacoesAtaque: lista(formacoes['ataque']),
      formacoesDefesa: lista(formacoes['defesa']),
      custoTregua: _numeros(tregua['custo']),
      duracaoTreguaHoras: _d(tregua['duracaoHoras']),
    );
  }
}

/// Império que pode ser espionado ou atacado: só o que é público, mais o relatório
/// de espionagem do próprio jogador, se ainda valer.
class Alvo {
  const Alvo({
    required this.id,
    required this.nome,
    required this.dono,
    required this.treino,
    required this.civilizacaoId,
    required this.civilizacao,
    required this.provincias,
    required this.prestigio,
    required this.noAlcance,
    required this.protegido,
    required this.emTregua,
    required this.espionagem,
    this.sigla,
    this.aliado = false,
    this.espioesAlcancam = true,
    this.forca,
    this.dominio,
    this.elo,
  });

  /// Os números públicos dos rankings (Domínio e Estratego), para ordenar a lista; null num servidor antigo.
  final int? dominio;
  final int? elo;

  /// A força do exército dele comparada com a sua: "mais_fraco", "parecido" ou "mais_forte" (o número é trabalho do
  /// espião); null num servidor de outra versão.
  final String? forca;

  /// "Mais fraco", "Parecido", "Mais forte".
  String? get forcaTexto => switch (forca) {
    'mais_fraco' => 'mais fraco',
    'parecido' => 'parecido',
    'mais_forte' => 'mais forte',
    _ => null,
  };

  final String id;
  final String nome;

  /// Os espiões chegam até ele (com `espionagem.so_no_alcance`, só os alvos no alcance).
  final bool espioesAlcancam;

  /// Dá para espionar ou sabotar (o servidor confere de novo).
  bool get espionavel => !aliado && espioesAlcancam;

  /// Nome do jogador; null nos impérios de treino.
  final String? dono;
  final bool treino;
  final String civilizacaoId;
  final String civilizacao;
  final int provincias;
  final int prestigio;
  final bool noAlcance;
  final bool protegido;
  final bool emTregua;
  final EspionagemValida? espionagem;

  /// Sigla da aliança do alvo (decisão 35), ou null.
  final String? sigla;

  /// É da aliança do jogador: não dá para atacar, espionar nem sabotar.
  final bool aliado;

  /// "[LEG] Liga do Norte", ou só o nome.
  String get nomeComSigla => sigla == null ? nome : '[$sigla] $nome';

  /// Motivo para não dar para atacar agora (o servidor confere de novo ao atacar).
  String? get impedimento => aliado
      ? 'da sua aliança'
      : protegido
      ? 'sob proteção de iniciante'
      : emTregua
      ? 'em trégua'
      : noAlcance
      ? null
      : 'fora do seu alcance';

  /// Etiqueta curta do cartão na lista de alvos (pedido do dono: o texto longo apertava o cartão).
  String get etiqueta => aliado
      ? 'Aliado'
      : protegido
      ? 'Protegido'
      : emTregua
      ? 'Trégua'
      : !noAlcance
      ? 'Fora'
      : espionagem != null
      ? 'Espionado'
      : 'No alcance';

  factory Alvo.fromJson(Map<String, dynamic> j, {bool soNoAlcance = false}) => Alvo(
    id: j['id'] as String,
    nome: j['nome'] as String,
    dono: j['dono'] as String?,
    treino: j['treino'] as bool? ?? false,
    civilizacaoId: j['civilizacao'] as String,
    civilizacao: j['civilizacaoNome'] as String? ?? j['civilizacao'] as String,
    provincias: _i(j['provincias']),
    prestigio: _i(j['prestigio']),
    dominio: (j['dominio'] as num?)?.toInt(),
    elo: (j['elo'] as num?)?.toInt(),
    noAlcance: j['noAlcance'] as bool,
    protegido: j['protegido'] as bool,
    emTregua: j['emTregua'] as bool,
    sigla: j['sigla'] as String?,
    aliado: j['aliado'] as bool? ?? false,
    forca: j['forca'] as String?,
    espioesAlcancam: !soNoAlcance || (j['noAlcance'] as bool? ?? false),
    espionagem: switch (j['espionagem']) {
      final Map<String, dynamic> e => EspionagemValida.fromJson(e),
      _ => null,
    },
  );
}

class EspionagemValida {
  const EspionagemValida({required this.em, required this.validaAte, required this.relatorio, this.por});

  final DateTime em;
  final DateTime validaAte;
  final RelatorioEspionagem relatorio;

  /// Quem da aliança espionou (decisão 35: os relatórios são divididos); null se foi o próprio jogador.
  final String? por;

  factory EspionagemValida.fromJson(Map<String, dynamic> j) => EspionagemValida(
    por: j['por'] as String?,
    em: DateTime.parse(j['em'] as String),
    validaAte: DateTime.parse(j['validaAte'] as String),
    relatorio: RelatorioEspionagem.fromJson(j['relatorio'] as Map<String, dynamic>),
  );
}

class ListaAlvos {
  const ListaAlvos({required this.alcanceMin, required this.alcanceMax, required this.alvos, this.busca});

  final int alcanceMin;
  final int alcanceMax;
  final List<Alvo> alvos;

  /// O pedaço de nome buscado (a lista é do round todo), ou null (os mais perto no Domínio, no alcance).
  final String? busca;

  factory ListaAlvos.fromJson(Map<String, dynamic> j) {
    final alcance = j['alcance'] as Map<String, dynamic>;
    return ListaAlvos(
      alcanceMin: _i(alcance['min']),
      alcanceMax: _i(alcance['max']),
      busca: j['busca'] as String?,
      alvos: [
        for (final a in j['alvos'] as List)
          Alvo.fromJson(a as Map<String, dynamic>, soNoAlcance: j['espionagemSoNoAlcance'] as bool? ?? false),
      ],
    );
  }
}

class RelatorioEspionagem {
  const RelatorioEspionagem({
    required this.sucesso,
    required this.chance,
    required this.forcaDefesaEstimada,
    required this.margemErro,
    required this.composicao,
    required this.formacaoDefesa,
    required this.espioesPerdidos,
    this.emMarcha,
    this.resumo = false,
  });

  /// Decisão 50: relatório de um aliado, só com o resumo (a força da defesa), sem as tropas e a formação.
  final bool resumo;

  final bool sucesso;
  final double chance;

  /// Só no sucesso: força de defesa do alvo, já com o erro sorteado.
  final double? forcaDefesaEstimada;

  /// Só no sucesso: 0,05 = ±5%.
  final double? margemErro;

  /// Só no sucesso: fração de cada tipo de soldado.
  final Map<String, double> composicao;

  /// Formação de defesa vista (a emboscada pode passar despercebida).
  final String? formacaoDefesa;
  final int espioesPerdidos;

  /// Só no sucesso: fração dos soldados do alvo fora de casa, voltando de um ataque.
  final double? emMarcha;

  factory RelatorioEspionagem.fromJson(Map<String, dynamic> j) => RelatorioEspionagem(
    sucesso: j['sucesso'] as bool,
    chance: _d(j['chance']),
    forcaDefesaEstimada: (j['forcaDefesaEstimada'] as num?)?.toDouble(),
    margemErro: (j['margemErro'] as num?)?.toDouble(),
    composicao: _numeros(j['composicao']),
    formacaoDefesa: j['formacaoDefesa'] as String?,
    espioesPerdidos: _i(j['espioesPerdidos']),
    emMarcha: (j['emMarcha'] as num?)?.toDouble(),
    resumo: j['resumo'] as bool? ?? false,
  );
}

/// Variação de um número para o atacante e para o defensor.
typedef ParDeVariacoes = ({double atacante, double defensor});

ParDeVariacoes _par(Object? v) {
  final m = v as Map<String, dynamic>? ?? {};
  return (atacante: _d(m['atacante']), defensor: _d(m['defensor']));
}

class RelatorioBatalha {
  const RelatorioBatalha({
    required this.tipo,
    required this.formacaoAtaque,
    required this.formacaoDefesa,
    required this.forcaAtaque,
    required this.forcaDefesa,
    required this.razao,
    required this.atacanteVenceu,
    required this.enviadas,
    required this.perdasAtacante,
    required this.perdasDefensor,
    required this.ganhos,
    required this.moral,
    required this.prestigio,
    required this.elo,
    this.muralha,
    this.prisioneiros = const {},
    this.ouroPremioDefesa = 0,
    this.enganoFuncionou = false,
  });

  /// Defesa vencida (decisão 41): tropas do atacante que viraram prisioneiras do defensor.
  final Map<String, int> prisioneiros;

  /// Defesa vencida: ouro que o atacante deixou para o defensor.
  final double ouroPremioDefesa;

  /// O atacante atacou com um relatório enganado pelo "parecer fraco" do defensor (decisão 42).
  final bool enganoFuncionou;

  final String tipo;
  final String? formacaoAtaque;
  final String? formacaoDefesa;
  final double forcaAtaque;
  final double forcaDefesa;

  /// R = força de ataque / força de defesa.
  final double razao;
  final bool atacanteVenceu;
  final Map<String, int> enviadas;
  final Map<String, int> perdasAtacante;
  final Map<String, int> perdasDefensor;
  final Ganhos ganhos;
  final ParDeVariacoes moral;
  final ParDeVariacoes prestigio;

  /// Variação do Estratego (Elo).
  final ParDeVariacoes elo;

  /// Muralha do defensor na batalha (null nos relatórios antigos, de antes do cerco derrubar muralha).
  final MuralhaBatalha? muralha;

  factory RelatorioBatalha.fromJson(Map<String, dynamic> j) {
    final perdas = j['perdas'] as Map<String, dynamic>;
    return RelatorioBatalha(
      tipo: j['tipo'] as String,
      formacaoAtaque: j['formacaoAtaque'] as String?,
      formacaoDefesa: j['formacaoDefesa'] as String?,
      forcaAtaque: _d(j['forcaAtaque']),
      forcaDefesa: _d(j['forcaDefesa']),
      razao: _d(j['razao']),
      atacanteVenceu: j['atacanteVenceu'] as bool,
      enviadas: _inteiros(j['enviadas']),
      perdasAtacante: _inteiros(perdas['atacante']),
      perdasDefensor: _inteiros(perdas['defensor']),
      ganhos: Ganhos.fromJson(j['ganhos'] as Map<String, dynamic>),
      moral: _par(j['moral']),
      prestigio: _par(j['prestigio']),
      elo: _par(j['elo']),
      muralha: switch (j['muralha']) {
        final Map<String, dynamic> m => (
          antes: _i(m['antes']),
          derrubadaCerco: _i(m['derrubadaCerco']),
          perdidaDerrota: _i(m['perdidaDerrota']),
          depois: _i(m['depois']),
        ),
        _ => null,
      },
      prisioneiros: _inteiros(j['prisioneiros']),
      ouroPremioDefesa: _d(j['ouroPremioDefesa']),
      enganoFuncionou: j['enganoFuncionou'] as bool? ?? false,
    );
  }
}

/// Níveis da muralha do defensor: antes, derrubados pelo cerco antes da batalha, perdidos na derrota e depois.
typedef MuralhaBatalha = ({int antes, int derrubadaCerco, int perdidaDerrota, int depois});

class Ganhos {
  const Ganhos({
    required this.fator,
    required this.provincias,
    required this.construcoesRecebidas,
    required this.construcoesDestruidas,
    required this.ouro,
    required this.comida,
    this.pedra = 0,
    this.ferro = 0,
    this.provinciasArrasadas,
    this.provinciasPreservadas,
  });

  /// Decisão 50: províncias vazias da faixa atingida que foram arrasadas (o defensor perde; ninguém ganha).
  final int? provinciasArrasadas;

  /// Decisão 50: províncias da faixa atingida que ficaram com o defensor, intactas.
  final int? provinciasPreservadas;

  /// Menor que 1 se o alvo foi atacado há pouco (ou tem bônus de entrada tardia).
  final double fator;
  final int provincias;
  final Map<String, int> construcoesRecebidas;
  final Map<String, int> construcoesDestruidas;
  final double ouro;
  final double comida;
  final double pedra;
  final double ferro;

  factory Ganhos.fromJson(Map<String, dynamic> j) => Ganhos(
    fator: _d(j['fator']),
    provincias: _i(j['provincias']),
    construcoesRecebidas: _inteiros(j['construcoesRecebidas']),
    construcoesDestruidas: _inteiros(j['construcoesDestruidas']),
    ouro: _d(j['ouro']),
    comida: _d(j['comida']),
    pedra: _d(j['pedra']),
    ferro: _d(j['ferro']),
    provinciasArrasadas: (j['provinciasArrasadas'] as num?)?.toInt(),
    provinciasPreservadas: (j['provinciasPreservadas'] as num?)?.toInt(),
  );
}

/// Batalha do jogador vista por ele: atacou ou defendeu.
class Batalha {
  const Batalha({
    required this.id,
    required this.em,
    required this.ataque,
    required this.oponente,
    required this.tipo,
    required this.venceu,
    required this.relatorio,
  });

  final String id;
  final DateTime em;

  /// true se o jogador atacou; false se defendeu.
  final bool ataque;
  final String oponente;
  final String tipo;
  final bool venceu;
  final RelatorioBatalha relatorio;

  factory Batalha.fromJson(Map<String, dynamic> j) => Batalha(
    id: j['id'] as String,
    em: DateTime.parse(j['em'] as String),
    ataque: j['papel'] == 'ataque',
    oponente: (j['oponente'] as Map<String, dynamic>)['nome'] as String,
    tipo: j['tipo'] as String,
    venceu: j['venceu'] as bool,
    relatorio: RelatorioBatalha.fromJson(j['relatorio'] as Map<String, dynamic>),
  );
}

class EspionagemFeita {
  const EspionagemFeita({required this.id, required this.em, required this.alvo, required this.relatorio});

  final String id;
  final DateTime em;
  final String alvo;
  final RelatorioEspionagem relatorio;

  factory EspionagemFeita.fromJson(Map<String, dynamic> j) => EspionagemFeita(
    id: j['id'] as String,
    em: DateTime.parse(j['em'] as String),
    alvo: (j['alvo'] as Map<String, dynamic>)['nome'] as String,
    relatorio: RelatorioEspionagem.fromJson(j['relatorio'] as Map<String, dynamic>),
  );
}

/// Tentativa de espionagem contra o jogador que falhou (as que deram certo ele não vê).
class EspionagemSofrida {
  const EspionagemSofrida({required this.id, required this.em, required this.espiao});

  final String id;
  final DateTime em;
  final String espiao;

  factory EspionagemSofrida.fromJson(Map<String, dynamic> j) => EspionagemSofrida(
    id: j['id'] as String,
    em: DateTime.parse(j['em'] as String),
    espiao: (j['espiao'] as Map<String, dynamic>)['nome'] as String,
  );
}

class RelatorioSabotagem {
  const RelatorioSabotagem({
    required this.sucesso,
    required this.chance,
    required this.corteProducao,
    required this.sabotadaAte,
    required this.espioesPerdidos,
  });

  final bool sucesso;
  final double chance;

  /// Só no sucesso.
  final double? corteProducao;

  /// Só no sucesso: até quando a produção do alvo fica cortada.
  final DateTime? sabotadaAte;

  /// Só na falha.
  final int espioesPerdidos;

  factory RelatorioSabotagem.fromJson(Map<String, dynamic> j) => RelatorioSabotagem(
    sucesso: j['sucesso'] as bool,
    chance: _d(j['chance']),
    corteProducao: (j['corteProducao'] as num?)?.toDouble(),
    sabotadaAte: _data(j['sabotadaAte']),
    espioesPerdidos: _i(j['espioesPerdidos']),
  );
}

class SabotagemFeita {
  const SabotagemFeita({required this.id, required this.em, required this.alvo, required this.relatorio});

  final String id;
  final DateTime em;
  final String alvo;
  final RelatorioSabotagem relatorio;

  factory SabotagemFeita.fromJson(Map<String, dynamic> j) => SabotagemFeita(
    id: j['id'] as String,
    em: DateTime.parse(j['em'] as String),
    alvo: (j['alvo'] as Map<String, dynamic>)['nome'] as String,
    relatorio: RelatorioSabotagem.fromJson(j['relatorio'] as Map<String, dynamic>),
  );
}

/// Sabotagem contra o jogador: quem sabotou só aparece quando falhou.
class SabotagemSofrida {
  const SabotagemSofrida({required this.id, required this.em, required this.sucesso, this.sabotadaAte, this.sabotador});

  final String id;
  final DateTime em;
  final bool sucesso;
  final DateTime? sabotadaAte;
  final String? sabotador;

  factory SabotagemSofrida.fromJson(Map<String, dynamic> j) => SabotagemSofrida(
    id: j['id'] as String,
    em: DateTime.parse(j['em'] as String),
    sucesso: j['sucesso'] as bool,
    sabotadaAte: _data(j['sabotadaAte']),
    sabotador: (j['sabotador'] as Map<String, dynamic>?)?['nome'] as String?,
  );
}

class Relatorios {
  const Relatorios({
    required this.batalhas,
    required this.espionagens,
    required this.espionagensSofridas,
    this.sabotagens = const [],
    this.sabotagensSofridas = const [],
  });

  final List<Batalha> batalhas;
  final List<EspionagemFeita> espionagens;
  final List<EspionagemSofrida> espionagensSofridas;
  final List<SabotagemFeita> sabotagens;
  final List<SabotagemSofrida> sabotagensSofridas;

  factory Relatorios.fromJson(Map<String, dynamic> j) => Relatorios(
    batalhas: [for (final b in j['batalhas'] as List) Batalha.fromJson(b as Map<String, dynamic>)],
    espionagens: [for (final e in j['espionagens'] as List) EspionagemFeita.fromJson(e as Map<String, dynamic>)],
    espionagensSofridas: [
      for (final e in j['espionagensSofridas'] as List) EspionagemSofrida.fromJson(e as Map<String, dynamic>),
    ],
    sabotagens: [
      for (final s in j['sabotagens'] as List? ?? const []) SabotagemFeita.fromJson(s as Map<String, dynamic>),
    ],
    sabotagensSofridas: [
      for (final s in j['sabotagensSofridas'] as List? ?? const [])
        SabotagemSofrida.fromJson(s as Map<String, dynamic>),
    ],
  );
}

/// Pedido de combate: só a intenção (quem, que tropas, que formação), nunca números de regra.
sealed class PedidoCombate {
  const PedidoCombate();

  Map<String, Object?> toJson();
}

class Atacar extends PedidoCombate {
  const Atacar({required this.alvo, required this.tipo, required this.tropas, required this.formacao});

  final String alvo;

  /// "invasao" ou "saque".
  final String tipo;
  final Map<String, int> tropas;
  final String? formacao;

  @override
  Map<String, Object?> toJson() => {
    'acao': 'atacar',
    'alvo': alvo,
    'tipo': tipo,
    'tropas': {
      for (final MapEntry(:key, :value) in tropas.entries)
        if (value > 0) key: value,
    },
    'formacao': formacao,
  };
}

class Espionar extends PedidoCombate {
  const Espionar(this.alvo);

  final String alvo;

  @override
  Map<String, Object?> toJson() => {'acao': 'espionar', 'alvo': alvo};
}

class Sabotar extends PedidoCombate {
  const Sabotar(this.alvo);

  final String alvo;

  @override
  Map<String, Object?> toJson() => {'acao': 'sabotar', 'alvo': alvo};
}

class IniciarTregua extends PedidoCombate {
  const IniciarTregua();

  @override
  Map<String, Object?> toJson() => {'acao': 'tregua'};
}

/// Parecer fraco (decisão 42): por algumas horas, quem espiona vê metade da sua força. Gasta energia.
class ParecerFraco extends PedidoCombate {
  const ParecerFraco();

  @override
  Map<String, Object?> toJson() => {'acao': 'parecer_fraco'};
}

/// Predefinição salva pelo jogador (ataque ou defesa): tropas por tipo e formação.
class Predefinicao {
  const Predefinicao({required this.nome, required this.tropas, required this.formacao, this.defesa = false});

  final String nome;

  /// De defesa (só as tropas dela defendem quando está em uso); senão, de ataque.
  final bool defesa;
  final Map<String, int> tropas;
  final String? formacao;

  int get soldados => tropas.values.fold(0, (s, q) => s + q);

  factory Predefinicao.fromJson(Map<String, dynamic> j) => Predefinicao(
    nome: j['nome'] as String,
    defesa: j['papel'] == 'defesa',
    tropas: {for (final MapEntry(:key, :value) in (j['tropas'] as Map).entries) '$key': (value as num).toInt()},
    formacao: j['formacao'] as String?,
  );
}

/// Salva um ataque ou uma defesa (conforme [defesa]) na posição [posicao], ou apaga a posição com
/// [predefinicao] null. Não gasta turnos.
class SalvarPredefinicao extends PedidoCombate {
  const SalvarPredefinicao({required this.defesa, required this.posicao, required this.predefinicao});

  final bool defesa;
  final int posicao;
  final Predefinicao? predefinicao;

  @override
  Map<String, Object?> toJson() => switch (predefinicao) {
    null => {'acao': 'predefinicao', 'papel': defesa ? 'defesa' : 'ataque', 'posicao': posicao, 'apagar': true},
    final p => {
      'acao': 'predefinicao',
      'papel': defesa ? 'defesa' : 'ataque',
      'posicao': posicao,
      'nome': p.nome,
      'tropas': {
        for (final MapEntry(:key, :value) in p.tropas.entries)
          if (value > 0) key: value,
      },
      'formacao': p.formacao,
    },
  };
}

/// Valor de [EstadoImperio.defesaAtiva] para "todas as tropas com a formação da civilização".
const defesaDaCivilizacao = -1;

/// Escolhe a defesa em uso: a salva na posição [posicao], todas as tropas com a formação da civilização
/// ([defesaDaCivilizacao]) ou todas sem formação (null). Não gasta turnos.
class EscolherDefesa extends PedidoCombate {
  const EscolherDefesa(this.posicao);

  final int? posicao;

  @override
  Map<String, Object?> toJson() => {
    'acao': 'formacao_defesa',
    'posicao': posicao == defesaDaCivilizacao ? 'civilizacao' : posicao,
  };
}

/// A formação própria da civilização para cada papel (null se ela não tem ou não serve para ele).
typedef FormacaoCivilizacao = ({String? ataque, String? defesa});

/// Resposta de prévia ou ação de combate.
sealed class ResultadoCombate {
  const ResultadoCombate();

  factory ResultadoCombate.fromJson(Map<String, dynamic> j) => j['ok'] == true
      ? CombateAceito(
          custo: _numeros(j['custo']),
          producao: _numeros(j['producao']),
          turnosGastos: _i(j['turnosGastos']),
          encerraProtecao: j['encerraProtecao'] as bool? ?? false,
          encerraTregua: j['encerraTregua'] as bool? ?? false,
          forcaAtaqueEstimada: (j['forcaAtaqueEstimada'] as num?)?.toDouble(),
          batalha: switch (j['relatorio']) {
            final Map<String, dynamic> r when j.containsKey('batalhaId') => RelatorioBatalha.fromJson(r),
            _ => null,
          },
          espionagem: switch (j['relatorio']) {
            final Map<String, dynamic> r when r.containsKey('composicao') => RelatorioEspionagem.fromJson(r),
            _ => null,
          },
          sabotagem: switch (j['relatorio']) {
            final Map<String, dynamic> r when r.containsKey('corteProducao') => RelatorioSabotagem.fromJson(r),
            _ => null,
          },
          treguaAte: _data(j['treguaAte']),
          duracaoTreguaHoras: (j['duracaoHoras'] as num?)?.toDouble(),
          minutosRetorno: (j['minutosRetorno'] as num?)?.toDouble(),
          voltaEm: _data(j['voltaEm']),
          fracoAte: _data(j['fracoAte']),
        )
      : CombateRecusado(motivo: j['motivo'] as String, mensagem: j['mensagem'] as String);
}

class CombateAceito extends ResultadoCombate {
  const CombateAceito({
    this.custo = const {},
    this.producao = const {},
    this.turnosGastos = 0,
    this.encerraProtecao = false,
    this.encerraTregua = false,
    this.forcaAtaqueEstimada,
    this.batalha,
    this.espionagem,
    this.sabotagem,
    this.treguaAte,
    this.duracaoTreguaHoras,
    this.minutosRetorno,
    this.voltaEm,
    this.fracoAte,
  });

  /// Só no parecer fraco: até quando.
  final DateTime? fracoAte;

  final Map<String, double> custo;

  /// Variação dos recursos nos turnos gastos.
  final Map<String, double> producao;
  final int turnosGastos;

  /// A ação tira a proteção de iniciante do próprio império (atacar, espionar ou sabotar um jogador).
  final bool encerraProtecao;

  /// Espionar ou sabotar um jogador encerra a trégua do próprio império.
  final bool encerraTregua;

  /// Só no ataque: força do próprio ataque, estimada pelo servidor só com o que o
  /// atacante sabe (as próprias tropas e o relatório do espião dele).
  final double? forcaAtaqueEstimada;

  /// Só no ataque confirmado.
  final RelatorioBatalha? batalha;

  /// Só na espionagem confirmada.
  final RelatorioEspionagem? espionagem;

  /// Só na sabotagem confirmada.
  final RelatorioSabotagem? sabotagem;

  /// Só na trégua.
  final DateTime? treguaAte;
  final double? duracaoTreguaHoras;

  /// Só no ataque: minutos até as tropas que sobreviverem voltarem para casa (com o saque).
  final double? minutosRetorno;

  /// Só no ataque confirmado: quando as tropas chegam.
  final DateTime? voltaEm;
}

/// Tropas voltando de um ataque com o saque (de `/estado`).
class Marcha {
  const Marcha({
    required this.id,
    required this.voltaEm,
    required this.tropas,
    required this.saque,
    this.alvo,
    this.tipo,
  });

  final String id;
  final DateTime voltaEm;
  final Map<String, int> tropas;
  final Map<String, double> saque;

  /// Nome do império atacado.
  final String? alvo;

  /// "invasao" ou "saque".
  final String? tipo;

  int get soldados => tropas.values.fold(0, (a, b) => a + b);

  factory Marcha.fromJson(Map<String, dynamic> j) => Marcha(
    id: '${j['id']}',
    voltaEm: DateTime.parse(j['voltaEm'] as String),
    tropas: (j['tropas'] as Map<String, dynamic>? ?? const {}).map((k, v) => MapEntry(k, _i(v))),
    saque: _numeros(j['saque']),
    alvo: (j['alvo'] as Map<String, dynamic>?)?['nome'] as String?,
    tipo: j['tipo'] as String?,
  );
}

class CombateRecusado extends ResultadoCombate {
  const CombateRecusado({required this.motivo, required this.mensagem});

  final String motivo;
  final String mensagem;
}
