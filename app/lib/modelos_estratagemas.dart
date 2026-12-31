/// Estratagemas: comprados com prestígio e usados sem gastar turnos (vêm em `/estado`).
library;

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

DateTime? _data(Object? v) => v == null ? null : DateTime.parse(v as String);

/// Os quatro estratagemas, na ordem da tela.
const tiposEstratagema = ['marcha_forcada', 'fortificar', 'espioes_duplos', 'celeiros_cheios'];

class Estratagemas {
  const Estratagemas({
    this.disponiveis = 0,
    this.custoPrestigio = 0,
    this.marchaForcada = false,
    this.espioesDuplos = false,
    this.fortificadoAte,
    this.celeirosAte,
    this.marchaForcadaTurnos = 0,
    this.muralhaTemporaria = 0,
    this.duracaoFortificarHoras = 0,
    this.manutencaoComida = 0,
    this.duracaoCeleirosHoras = 0,
    this.usosPor24h,
    this.usadosEm24h = 0,
    this.liberaEm,
  });

  /// Limite de usos nas últimas 24 horas, de qualquer tipo (decisão 48); null num servidor antigo (sem limite).
  final int? usosPor24h;
  final int usadosEm24h;

  /// Quando o próximo uso libera, se já chegou ao limite.
  final DateTime? liberaEm;

  /// Chegou ao limite das últimas 24 horas.
  bool get noLimite => usosPor24h != null && usadosEm24h >= usosPor24h!;

  /// Guardados para usar.
  final int disponiveis;
  final double custoPrestigio;

  /// Em efeito: a marcha e os espiões duplos ficam guardados até serem usados.
  final bool marchaForcada;
  final bool espioesDuplos;
  final DateTime? fortificadoAte;
  final DateTime? celeirosAte;

  /// Números do config, para descrever os efeitos.
  final int marchaForcadaTurnos;
  final int muralhaTemporaria;
  final double duracaoFortificarHoras;
  final double manutencaoComida;
  final double duracaoCeleirosHoras;

  /// O estratagema está em efeito (não dá para usar outro igual).
  bool ativo(String tipo) => switch (tipo) {
    'marcha_forcada' => marchaForcada,
    'espioes_duplos' => espioesDuplos,
    'fortificar' => fortificadoAte != null,
    'celeiros_cheios' => celeirosAte != null,
    _ => false,
  };

  factory Estratagemas.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const Estratagemas();
    final a = j['ativos'] as Map<String, dynamic>? ?? const {};
    final ef = j['efeitos'] as Map<String, dynamic>? ?? const {};
    final f = ef['fortificar'] as Map<String, dynamic>? ?? const {};
    final c = ef['celeirosCheios'] as Map<String, dynamic>? ?? const {};
    return Estratagemas(
      disponiveis: _i(j['disponiveis']),
      custoPrestigio: _d(j['custoPrestigio']),
      marchaForcada: a['marchaForcada'] as bool? ?? false,
      espioesDuplos: a['espioesDuplos'] as bool? ?? false,
      fortificadoAte: _data(a['fortificadoAte']),
      celeirosAte: _data(a['celeirosAte']),
      marchaForcadaTurnos: _i(ef['marchaForcadaTurnos']),
      muralhaTemporaria: _i(f['muralhaTemporaria']),
      duracaoFortificarHoras: _d(f['duracaoHoras']),
      manutencaoComida: _d(c['manutencaoComida']),
      duracaoCeleirosHoras: _d(c['duracaoHoras']),
      usosPor24h: (j['usosPor24h'] as num?)?.toInt(),
      usadosEm24h: _i(j['usadosEm24h']),
      liberaEm: _data(j['liberaEm']),
    );
  }
}

/// Pedido: só a intenção.
sealed class PedidoEstratagema {
  const PedidoEstratagema();

  Map<String, Object?> toJson();
}

class ComprarEstratagemas extends PedidoEstratagema {
  const ComprarEstratagemas(this.n);

  final int n;

  @override
  Map<String, Object?> toJson() => {'acao': 'comprar_estratagema', 'n': n};
}

class UsarEstratagema extends PedidoEstratagema {
  const UsarEstratagema(this.tipo);

  final String tipo;

  @override
  Map<String, Object?> toJson() => {'acao': 'estratagema', 'tipo': tipo};
}

sealed class ResultadoEstratagema {
  const ResultadoEstratagema();

  factory ResultadoEstratagema.fromJson(Map<String, dynamic> j) => j['ok'] == true
      ? EstratagemaAceito(
          n: _i(j['n']),
          custoPrestigio: _d(j['custoPrestigio']),
          duracaoHoras: (j['duracaoHoras'] as num?)?.toDouble(),
          ate: _data(j['ate']),
        )
      : EstratagemaRecusado(motivo: j['motivo'] as String, mensagem: j['mensagem'] as String);
}

class EstratagemaAceito extends ResultadoEstratagema {
  const EstratagemaAceito({this.n = 0, this.custoPrestigio = 0, this.duracaoHoras, this.ate});

  /// Na compra: quantos e por quanto prestígio.
  final int n;
  final double custoPrestigio;

  /// No uso de fortificar ou celeiros cheios: quanto dura e até quando.
  final double? duracaoHoras;
  final DateTime? ate;
}

class EstratagemaRecusado extends ResultadoEstratagema {
  const EstratagemaRecusado({required this.motivo, required this.mensagem});

  final String motivo;
  final String mensagem;
}
