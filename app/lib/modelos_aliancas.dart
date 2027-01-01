/// Alianças (decisão 35): o painel da rota `/alianca` e os pedidos `{acao: "alianca", op, ...}`.
library;

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

DateTime _data(Object? v) => DateTime.parse(v as String);

List<T> _lista<T>(Object? v, T Function(Map<String, dynamic>) ler) => [
  for (final x in v as List? ?? const []) ler(x as Map<String, dynamic>),
];

/// Os cargos, do mais alto ao mais baixo.
enum Cargo {
  lider('Líder'),
  conselheiro('Conselheiro'),
  membro('Membro');

  const Cargo(this.rotulo);

  final String rotulo;

  static Cargo doJson(Object? v) => values.firstWhere((c) => c.name == v, orElse: () => membro);
}

/// A aliança do império em `/estado` (só o resumo).
class AliancaResumo {
  const AliancaResumo({required this.id, required this.nome, required this.sigla, required this.cargo});

  final String id;
  final String nome;
  final String sigla;
  final Cargo cargo;

  static AliancaResumo? fromJson(Object? j) => switch (j) {
    final Map<String, dynamic> m => AliancaResumo(
      id: m['id'] as String,
      nome: m['nome'] as String,
      sigla: m['sigla'] as String,
      cargo: Cargo.doJson(m['cargo']),
    ),
    _ => null,
  };
}

/// Uma aliança na lista pública do round.
class AliancaPublica {
  const AliancaPublica({
    required this.id,
    required this.nome,
    required this.sigla,
    required this.membros,
    required this.lider,
    this.dominioMinimo = 0,
  });

  /// Decisão 50: Domínio mínimo para pedir entrada (0 = aberta a todos).
  final int dominioMinimo;

  final String id;
  final String nome;
  final String sigla;
  final int membros;
  final String? lider;

  factory AliancaPublica.fromJson(Map<String, dynamic> j) => AliancaPublica(
    id: j['id'] as String,
    nome: j['nome'] as String,
    sigla: j['sigla'] as String,
    membros: _i(j['membros']),
    lider: j['lider'] as String?,
    dominioMinimo: _i(j['dominioMinimo']),
  );
}

/// Sigla e nome (inimigas, convites).
class AliancaCurta {
  const AliancaCurta({required this.id, required this.nome, required this.sigla});

  final String id;
  final String nome;
  final String sigla;

  factory AliancaCurta.fromJson(Map<String, dynamic> j) =>
      AliancaCurta(id: '${j['id']}', nome: j['nome'] as String? ?? '', sigla: j['sigla'] as String? ?? '');
}

class MembroAlianca {
  const MembroAlianca({
    required this.id,
    required this.nome,
    required this.civilizacao,
    required this.provincias,
    required this.prestigio,
    required this.cargo,
    required this.entrouEm,
    required this.eu,
  });

  final String id;
  final String nome;
  final String civilizacao;
  final int provincias;
  final int prestigio;
  final Cargo cargo;
  final DateTime entrouEm;

  /// É o próprio jogador.
  final bool eu;

  factory MembroAlianca.fromJson(Map<String, dynamic> j) => MembroAlianca(
    id: j['id'] as String,
    nome: j['nome'] as String,
    civilizacao: j['civilizacao'] as String,
    provincias: _i(j['provincias']),
    prestigio: _i(j['prestigio']),
    cargo: Cargo.doJson(j['cargo']),
    entrouEm: _data(j['entrouEm']),
    eu: j['eu'] as bool? ?? false,
  );
}

/// Convite enviado ou pedido recebido pela aliança (o outro lado é um império).
class ConviteDaAlianca {
  const ConviteDaAlianca({
    required this.id,
    required this.em,
    required this.imperioId,
    required this.nome,
    required this.provincias,
  });

  final String id;
  final DateTime em;
  final String imperioId;
  final String nome;
  final int provincias;

  factory ConviteDaAlianca.fromJson(Map<String, dynamic> j) {
    final i = j['imperio'] as Map<String, dynamic>;
    return ConviteDaAlianca(
      id: j['id'] as String,
      em: _data(j['em']),
      imperioId: i['id'] as String,
      nome: i['nome'] as String,
      provincias: _i(i['provincias']),
    );
  }
}

/// Convite recebido ou pedido feito pelo império (o outro lado é uma aliança).
class ConviteDoImperio {
  const ConviteDoImperio({required this.id, required this.em, required this.alianca});

  final String id;
  final DateTime em;
  final AliancaCurta alianca;

  factory ConviteDoImperio.fromJson(Map<String, dynamic> j) => ConviteDoImperio(
    id: j['id'] as String,
    em: _data(j['em']),
    alianca: AliancaCurta.fromJson(j['alianca'] as Map<String, dynamic>),
  );
}

class RecadoMural {
  const RecadoMural({
    required this.id,
    required this.texto,
    required this.em,
    required this.autorId,
    required this.autor,
  });

  final String id;
  final String texto;
  final DateTime em;
  final String autorId;
  final String autor;

  factory RecadoMural.fromJson(Map<String, dynamic> j) {
    final a = j['autor'] as Map<String, dynamic>;
    return RecadoMural(
      id: j['id'] as String,
      texto: j['texto'] as String,
      em: _data(j['em']),
      autorId: a['id'] as String,
      autor: a['nome'] as String,
    );
  }
}

/// O que cada cargo pode fazer (nomes do config: `aliancas.permissoes`).
enum PermissaoAlianca {
  convidar,
  responderPedido,
  expulsar,
  mudarCargo,
  inimigos,
  descricao,
  passarLideranca,
  dissolver,
  mural,
}

PermissaoAlianca? _permissao(Object? v) => switch (v) {
  'convidar' => .convidar,
  'responder_pedido' => .responderPedido,
  'expulsar' => .expulsar,
  'mudar_cargo' => .mudarCargo,
  'inimigos' => .inimigos,
  'descricao' => .descricao,
  'passar_lideranca' => .passarLideranca,
  'dissolver' => .dissolver,
  'mural' => .mural,
  _ => null,
};

class MinhaAlianca {
  const MinhaAlianca({
    required this.id,
    required this.nome,
    required this.sigla,
    required this.descricao,
    required this.criadaEm,
    required this.cargo,
    required this.permissoes,
    required this.membros,
    required this.convites,
    required this.pedidos,
    required this.inimigos,
    required this.inimigoDe,
    required this.mural,
    this.dominioMinimo = 0,
    this.semAlianca = const [],
  });

  final String id;
  final String nome;
  final String sigla;
  final String descricao;

  /// Decisão 50: Domínio mínimo para pedir entrada (0 = aberta a todos).
  final int dominioMinimo;

  /// Decisão 50: todos os impérios do round sem aliança (só para quem pode convidar).
  final List<ImperioSemAlianca> semAlianca;
  final DateTime criadaEm;
  final Cargo cargo;
  final Set<PermissaoAlianca> permissoes;
  final List<MembroAlianca> membros;
  final List<ConviteDaAlianca> convites;
  final List<ConviteDaAlianca> pedidos;
  final List<AliancaCurta> inimigos;

  /// Alianças que marcaram esta como inimiga.
  final List<AliancaCurta> inimigoDe;
  final List<RecadoMural> mural;

  bool pode(PermissaoAlianca p) => permissoes.contains(p);

  factory MinhaAlianca.fromJson(Map<String, dynamic> j) => MinhaAlianca(
    id: j['id'] as String,
    nome: j['nome'] as String,
    sigla: j['sigla'] as String,
    descricao: j['descricao'] as String? ?? '',
    criadaEm: _data(j['criadaEm']),
    cargo: Cargo.doJson(j['cargo']),
    permissoes: {for (final p in j['permissoes'] as List? ?? const []) ?_permissao(p)},
    membros: _lista(j['membros'], MembroAlianca.fromJson),
    convites: _lista(j['convites'], ConviteDaAlianca.fromJson),
    pedidos: _lista(j['pedidos'], ConviteDaAlianca.fromJson),
    inimigos: _lista(j['inimigos'], AliancaCurta.fromJson),
    inimigoDe: _lista(j['inimigoDe'], AliancaCurta.fromJson),
    mural: _lista(j['mural'], RecadoMural.fromJson),
    dominioMinimo: _i(j['dominioMinimo']),
    semAlianca: _lista(j['semAlianca'], ImperioSemAlianca.fromJson),
  );
}

/// Um império do round que ainda não está em aliança (para convidar).
class ImperioSemAlianca {
  const ImperioSemAlianca({required this.id, required this.nome, required this.civilizacao, required this.provincias});

  final String id;
  final String nome;
  final String civilizacao;
  final int provincias;

  factory ImperioSemAlianca.fromJson(Map<String, dynamic> j) => ImperioSemAlianca(
    id: j['id'] as String,
    nome: j['nome'] as String,
    civilizacao: j['civilizacao'] as String,
    provincias: _i(j['provincias']),
  );
}

/// Números do config que a tela mostra.
class LimitesAlianca {
  const LimitesAlianca({
    this.membrosMax = 0,
    this.conselheirosMax = 0,
    this.inimigosMax = 0,
    this.prestigioExtraContraInimigo = 0,
    this.esperaHorasAoSair = 0,
    this.nomeMin = 3,
    this.nomeMax = 24,
    this.siglaMin = 2,
    this.siglaMax = 4,
    this.textoMax = 280,
  });

  final int membrosMax;
  final int conselheirosMax;
  final int inimigosMax;
  final double prestigioExtraContraInimigo;
  final double esperaHorasAoSair;
  final int nomeMin;
  final int nomeMax;
  final int siglaMin;
  final int siglaMax;
  final int textoMax;

  factory LimitesAlianca.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const LimitesAlianca();
    final n = j['nomeLetras'] as Map<String, dynamic>? ?? const {};
    final s = j['siglaLetras'] as Map<String, dynamic>? ?? const {};
    return LimitesAlianca(
      membrosMax: _i(j['membrosMax']),
      conselheirosMax: _i(j['conselheirosMax']),
      inimigosMax: _i(j['inimigosMax']),
      prestigioExtraContraInimigo: _d(j['prestigioExtraContraInimigo']),
      esperaHorasAoSair: _d(j['esperaHorasAoSair']),
      nomeMin: _i(n['min']),
      nomeMax: _i(n['max']),
      siglaMin: _i(s['min']),
      siglaMax: _i(s['max']),
      textoMax: _i(j['textoMax']),
    );
  }
}

/// Resposta de `/alianca`: com aliança, o painel dela; sem, os convites recebidos e os pedidos feitos.
class PainelAlianca {
  const PainelAlianca({
    required this.alianca,
    required this.convites,
    required this.pedidos,
    required this.horasParaEntrar,
    required this.aliancas,
    required this.limites,
    this.meuDominio,
  });

  final MinhaAlianca? alianca;

  /// Sem aliança: o Domínio do império, para comparar com o mínimo de cada aliança (decisão 50).
  final int? meuDominio;

  /// Sem aliança: convites recebidos e pedidos de entrada feitos.
  final List<ConviteDoImperio> convites;
  final List<ConviteDoImperio> pedidos;

  /// Sem aliança: horas que faltam para poder entrar em outra (0 se já pode).
  final double horasParaEntrar;

  /// Alianças do round, das maiores para as menores.
  final List<AliancaPublica> aliancas;
  final LimitesAlianca limites;

  factory PainelAlianca.fromJson(Map<String, dynamic> j) => PainelAlianca(
    alianca: switch (j['alianca']) {
      final Map<String, dynamic> a => MinhaAlianca.fromJson(a),
      _ => null,
    },
    convites: _lista(j['convites'], ConviteDoImperio.fromJson),
    pedidos: _lista(j['pedidos'], ConviteDoImperio.fromJson),
    horasParaEntrar: _d(j['horasParaEntrar']),
    aliancas: _lista(j['aliancas'], AliancaPublica.fromJson),
    limites: LimitesAlianca.fromJson(j['limites'] as Map<String, dynamic>?),
    meuDominio: (j['meuDominio'] as num?)?.toInt(),
  );
}

/// Pedido: só a intenção. O servidor confere cargo, limites e espera.
sealed class PedidoAlianca {
  const PedidoAlianca();

  String get op;
  Map<String, Object?> get campos => const {};

  Map<String, Object?> toJson() => {'acao': 'alianca', 'op': op, ...campos};
}

class CriarAlianca extends PedidoAlianca {
  const CriarAlianca({required this.nome, required this.sigla, this.descricao = ''});

  final String nome;
  final String sigla;
  final String descricao;

  @override
  String get op => 'criar';

  @override
  Map<String, Object?> get campos => {'nome': nome, 'sigla': sigla, 'descricao': descricao};
}

class ConvidarImperio extends PedidoAlianca {
  const ConvidarImperio(this.imperio);

  final String imperio;

  @override
  String get op => 'convidar';

  @override
  Map<String, Object?> get campos => {'imperio': imperio};
}

class PedirEntrada extends PedidoAlianca {
  const PedirEntrada(this.alianca);

  final String alianca;

  @override
  String get op => 'pedir';

  @override
  Map<String, Object?> get campos => {'alianca': alianca};
}

/// Decisão 50: o líder define o Domínio mínimo para pedir entrada (0 = aberta a todos).
class MudarMinimo extends PedidoAlianca {
  const MudarMinimo(this.dominio);

  final int dominio;

  @override
  String get op => 'minimo';

  @override
  Map<String, Object?> get campos => {'dominio': dominio};
}

class ResponderConvite extends PedidoAlianca {
  const ResponderConvite(this.convite, {required this.aceitar});

  final String convite;
  final bool aceitar;

  @override
  String get op => 'responder';

  @override
  Map<String, Object?> get campos => {'convite': convite, 'aceitar': aceitar};
}

class CancelarConvite extends PedidoAlianca {
  const CancelarConvite(this.convite);

  final String convite;

  @override
  String get op => 'cancelar';

  @override
  Map<String, Object?> get campos => {'convite': convite};
}

class SairDaAlianca extends PedidoAlianca {
  const SairDaAlianca();

  @override
  String get op => 'sair';
}

class ExpulsarMembro extends PedidoAlianca {
  const ExpulsarMembro(this.imperio);

  final String imperio;

  @override
  String get op => 'expulsar';

  @override
  Map<String, Object?> get campos => {'imperio': imperio};
}

class MudarCargo extends PedidoAlianca {
  const MudarCargo(this.imperio, this.cargo);

  final String imperio;

  /// conselheiro ou membro.
  final Cargo cargo;

  @override
  String get op => 'cargo';

  @override
  Map<String, Object?> get campos => {'imperio': imperio, 'cargo': cargo.name};
}

class PassarLideranca extends PedidoAlianca {
  const PassarLideranca(this.imperio);

  final String imperio;

  @override
  String get op => 'lideranca';

  @override
  Map<String, Object?> get campos => {'imperio': imperio};
}

class MudarDescricao extends PedidoAlianca {
  const MudarDescricao(this.texto);

  final String texto;

  @override
  String get op => 'descricao';

  @override
  Map<String, Object?> get campos => {'texto': texto};
}

class MarcarInimiga extends PedidoAlianca {
  const MarcarInimiga(this.alianca, {required this.inimiga});

  final String alianca;
  final bool inimiga;

  @override
  String get op => 'inimigo';

  @override
  Map<String, Object?> get campos => {'alianca': alianca, 'inimigo': inimiga};
}

class EscreverNoMural extends PedidoAlianca {
  const EscreverNoMural(this.texto);

  final String texto;

  @override
  String get op => 'mural';

  @override
  Map<String, Object?> get campos => {'texto': texto};
}

class DissolverAlianca extends PedidoAlianca {
  const DissolverAlianca();

  @override
  String get op => 'dissolver';
}

/// Resposta de uma ação de aliança: aceita, ou recusada com motivo e mensagem.
class ResultadoAlianca {
  const ResultadoAlianca({required this.ok, this.motivo, this.mensagem});

  final bool ok;
  final String? motivo;
  final String? mensagem;

  factory ResultadoAlianca.fromJson(Map<String, dynamic> j) => ResultadoAlianca(
    ok: j['ok'] as bool? ?? false,
    motivo: j['motivo'] as String?,
    mensagem: j['mensagem'] as String?,
  );
}
