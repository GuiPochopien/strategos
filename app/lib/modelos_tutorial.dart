/// Tutorial em passos (no `/estado`) e os pedidos de receber recompensa e pular.
library;

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

Map<String, int> _inteiros(Object? v) => (v as Map<String, dynamic>? ?? {}).map((k, n) => MapEntry(k, _i(n)));

/// O que a recompensa de um passo dá (como no config do round).
class RecompensaTutorial {
  const RecompensaTutorial({
    this.recursos = const {},
    this.turnos = 0,
    this.tropas = const {},
    this.construcoes = const {},
    this.estratagemas = 0,
    this.energia = false,
  });

  final Map<String, int> recursos;
  final int turnos;

  /// Economia pelo relógio: os [turnos] da recompensa são energia.
  final bool energia;
  final Map<String, int> tropas;
  final Map<String, int> construcoes;
  final int estratagemas;

  bool get vazia => recursos.isEmpty && turnos == 0 && tropas.isEmpty && construcoes.isEmpty && estratagemas == 0;

  factory RecompensaTutorial.fromJson(Map<String, dynamic> j, {bool energia = false}) => RecompensaTutorial(
    energia: energia,
    recursos: _inteiros(j['recursos']),
    turnos: _i(j['turnos']),
    tropas: _inteiros(j['tropas']),
    construcoes: _inteiros(j['construcoes']),
    estratagemas: _i(j['estratagemas']),
  );
}

/// O que o jogador precisa fazer no passo (o servidor confere no histórico).
sealed class RequisitoTutorial {
  const RequisitoTutorial();

  factory RequisitoTutorial.fromJson(Map<String, dynamic> j) => switch (j['tipo']) {
    'construir' => RequisitoConstruir((j['construcoes'] as List).cast<String>()),
    'governar_lote' => RequisitoGovernarLote(_i(j['n'])),
    final String tipo => RequisitoSimples(tipo),
    _ => const RequisitoSimples('desconhecido'),
  };
}

class RequisitoConstruir extends RequisitoTutorial {
  const RequisitoConstruir(this.construcoes);

  final List<String> construcoes;
}

class RequisitoGovernarLote extends RequisitoTutorial {
  const RequisitoGovernarLote(this.n);

  final int n;
}

/// explorar, treinar, formacao_defesa, espionar_treino, composicao, atacar_treino.
class RequisitoSimples extends RequisitoTutorial {
  const RequisitoSimples(this.tipo);

  final String tipo;
}

class PassoTutorial {
  const PassoTutorial({
    required this.passo,
    required this.etapa,
    required this.requisito,
    required this.recompensa,
    required this.cumprido,
    required this.recebido,
  });

  final String passo;
  final int etapa;
  final RequisitoTutorial requisito;
  final RecompensaTutorial recompensa;
  final bool cumprido;
  final bool recebido;

  /// Cumprido e com a recompensa ainda por receber.
  bool get aReceber => cumprido && !recebido;

  factory PassoTutorial.fromJson(Map<String, dynamic> j, {bool energia = false}) => PassoTutorial(
    passo: j['passo'] as String,
    etapa: _i(j['etapa']),
    requisito: RequisitoTutorial.fromJson(j['requisito'] as Map<String, dynamic>),
    recompensa: RecompensaTutorial.fromJson(j['recompensa'] as Map<String, dynamic>, energia: energia),
    cumprido: j['cumprido'] as bool? ?? false,
    recebido: j['recebido'] as bool? ?? false,
  );
}

class Tutorial {
  const Tutorial({required this.passos, required this.estratagemas, this.obrigatorio = false});

  final List<PassoTutorial> passos;
  final int estratagemas;

  /// Enquanto o tutorial não termina (ou não é pulado), o servidor só aceita a ação do passo atual.
  final bool obrigatorio;

  int get recebidos => passos.where((p) => p.recebido).length;
  bool get concluido => passos.every((p) => p.recebido);

  /// O passo em que o jogador está: o primeiro ainda não recebido. O tutorial segue a ordem do config
  /// (o servidor só entrega a recompensa do passo atual).
  PassoTutorial? get atual => passos.where((p) => !p.recebido).firstOrNull;

  /// O passo atual já foi cumprido: falta receber a recompensa.
  bool get aReceber => atual?.cumprido ?? false;
  int get etapas => passos.fold(0, (m, p) => p.etapa > m ? p.etapa : m);

  /// A ação vale agora? Só para avisar antes de abrir a folha: quem decide é o servidor (regras
  /// `acaoPermitidaNoTutorial`). Sem [tipo] numa construção, vale se o passo pede alguma construção.
  bool permite(String acao, {String? tipo}) {
    final a = atual;
    if (!obrigatorio || a == null || acao == 'tutorial' || acao == 'pular_tutorial') return true;
    if (a.cumprido) return acao == 'explorar'; // espaço para a construção da recompensa
    return switch (a.requisito) {
      RequisitoConstruir(:final construcoes) => acao == 'construir' && (tipo == null || construcoes.contains(tipo)),
      RequisitoGovernarLote() => acao == 'governar',
      RequisitoSimples(tipo: 'explorar') => acao == 'explorar',
      RequisitoSimples(tipo: 'treinar') => acao == 'treinar',
      RequisitoSimples(tipo: 'formacao_defesa') => acao == 'formacao_defesa' || acao == 'predefinicao',
      RequisitoSimples(tipo: 'espionar_treino') => acao == 'espionar',
      RequisitoSimples(tipo: 'composicao') =>
        acao == 'atacar' || acao == 'espionar' || acao == 'treinar' || acao == 'predefinicao',
      RequisitoSimples(tipo: 'atacar_treino') => acao == 'atacar' || acao == 'espionar' || acao == 'predefinicao',
      RequisitoSimples() => true, // passo novo que o app não conhece: o servidor decide
    };
  }

  factory Tutorial.fromJson(Map<String, dynamic>? j) => Tutorial(
    passos: [
      for (final p in (j?['passos'] as List? ?? const []))
        PassoTutorial.fromJson(p as Map<String, dynamic>, energia: j?['energia'] as bool? ?? false),
    ],
    estratagemas: _i(j?['estratagemas']),
    obrigatorio: j?['obrigatorio'] as bool? ?? false,
  );
}

sealed class PedidoTutorial {
  const PedidoTutorial();

  Map<String, Object?> toJson();
}

class ReceberPasso extends PedidoTutorial {
  const ReceberPasso(this.passo);

  final String passo;

  @override
  Map<String, Object?> toJson() => {'acao': 'tutorial', 'passo': passo};
}

class PularTutorial extends PedidoTutorial {
  const PularTutorial();

  @override
  Map<String, Object?> toJson() => {'acao': 'pular_tutorial'};
}

sealed class ResultadoTutorial {
  const ResultadoTutorial();

  factory ResultadoTutorial.fromJson(Map<String, dynamic> j) => j['ok'] == true
      ? TutorialAceito(
          passos: (j['passos'] as List).cast<String>(),
          recompensa: RecompensaTutorial.fromJson(j['recompensa'] as Map<String, dynamic>),
        )
      : TutorialRecusado(motivo: j['motivo'] as String? ?? '', mensagem: j['mensagem'] as String? ?? '');
}

class TutorialAceito extends ResultadoTutorial {
  const TutorialAceito({required this.passos, required this.recompensa});

  final List<String> passos;
  final RecompensaTutorial recompensa;
}

class TutorialRecusado extends ResultadoTutorial {
  const TutorialRecusado({required this.motivo, required this.mensagem});

  final String motivo;
  final String mensagem;
}
