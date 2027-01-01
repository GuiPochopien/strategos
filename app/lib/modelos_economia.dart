/// Economia pelo relógio e energia (decisões 39 e 40): o que o `/estado` traz em `derivados.economia` e
/// `derivados.energia`. Os números vêm prontos do servidor; o app só os exibe.
library;

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

Map<String, double> _numeros(Object? v) => (v as Map<String, dynamic>? ?? {}).map((k, n) => MapEntry(k, _d(n)));

/// A produção anda sozinha a cada [msPorTurno]: saldo por turno, teto do armazém, trabalhadores, o custo e o gasto
/// de cada obra e os avisos com prazo.
class Economia {
  const Economia({
    required this.saldoPorTurno,
    required this.teto,
    required this.msPorTurno,
    required this.msAteProximoTurno,
    required this.trabalho,
    required this.obras,
    required this.demolirDevolve,
    required this.avisos,
  });

  /// O que cada recurso ganha (ou perde) por turno, já com toda a manutenção.
  final Map<String, double> saldoPorTurno;

  /// Armazém: acima disto o recurso para de crescer (nada se perde).
  final Map<String, double> teto;
  final int msPorTurno;
  final int msAteProximoTurno;
  final Trabalho trabalho;

  /// Por tipo de construção: quanto custa a próxima, quanto uma devolve ao ser demolida, o que produz e o que gasta.
  final Map<String, Obra> obras;

  /// Fração do custo que volta ao demolir (ex.: 0,5).
  final double demolirDevolve;

  /// "Sua comida acaba em 7 horas", "Armazém de ouro cheio em 3 horas", do mais perto ao mais longe.
  final List<AvisoRecurso> avisos;

  /// Turnos de economia por hora.
  double get turnosPorHora => 3600000 / msPorTurno;

  static Economia? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    return Economia(
      saldoPorTurno: _numeros(json['saldoPorTurno']),
      teto: _numeros(json['teto']),
      msPorTurno: (json['msPorTurno'] as num).toInt(),
      msAteProximoTurno: (json['msAteProximoTurno'] as num?)?.toInt() ?? 0,
      trabalho: Trabalho.fromJson(json['trabalho'] as Map<String, dynamic>),
      obras: (json['obras'] as Map<String, dynamic>? ?? {}).map(
        (k, v) => MapEntry(k, Obra.fromJson(v as Map<String, dynamic>)),
      ),
      demolirDevolve: _d(json['demolirDevolve']),
      avisos: [for (final a in json['avisos'] as List? ?? const []) AvisoRecurso.fromJson(a as Map<String, dynamic>)],
    );
  }
}

/// Quem trabalha nas obras: a população menos os soldados, até as vagas das obras.
class Trabalho {
  const Trabalho({
    required this.vagas,
    required this.soldados,
    required this.trabalhadores,
    required this.fracao,
    required this.vagasSemGente,
  });

  final double vagas;
  final double soldados;
  final double trabalhadores;

  /// Fração das obras que tem gente (1 = todas): a produção das obras é multiplicada por ela.
  final double fracao;
  final int vagasSemGente;

  factory Trabalho.fromJson(Map<String, dynamic> j) => Trabalho(
    vagas: _d(j['vagas']),
    soldados: _d(j['soldados']),
    trabalhadores: _d(j['trabalhadores']),
    fracao: _d(j['fracao']),
    vagasSemGente: (j['vagasSemGente'] as num?)?.toInt() ?? 0,
  );
}

class Obra {
  const Obra({required this.custo, required this.devolve, required this.producao, required this.gasto});

  final Map<String, double> custo;
  final Map<String, double> devolve;
  final Map<String, double> producao;

  /// Manutenção por turno de uma obra deste tipo (já com o peso do tamanho do império).
  final Map<String, double> gasto;

  factory Obra.fromJson(Map<String, dynamic> j) => Obra(
    custo: _numeros(j['custo']),
    devolve: _numeros(j['devolve']),
    producao: _numeros(j['producao']),
    gasto: _numeros(j['gasto']),
  );
}

class AvisoRecurso {
  const AvisoRecurso({required this.recurso, required this.acaba, required this.msAte});

  final String recurso;

  /// true: o recurso acaba (saldo negativo); false: o armazém enche.
  final bool acaba;
  final int msAte;

  Duration get falta => Duration(milliseconds: msAte);

  factory AvisoRecurso.fromJson(Map<String, dynamic> j) =>
      AvisoRecurso(recurso: j['recurso'] as String, acaba: j['tipo'] == 'acaba', msAte: (j['msAte'] as num).toInt());
}

/// Energia (decisão 40): enche sozinha com o tempo e é gasta só por atacar, espionar, sabotar e parecer fraco.
class Energia {
  const Energia({
    required this.maximo,
    required this.porHora,
    required this.acoes,
    this.treinoPorTurno,
    this.treinoCrescimento,
  });

  final int maximo;
  final double porHora;

  /// Quanto cada ação gasta (atacar, sabotar, espionar, parecer_fraco).
  final Map<String, double> acoes;

  /// Unidades treinadas por turno gasto (unidades do servidor; o app mostra ×100), ou null sem lote.
  final double? treinoPorTurno;

  /// Decisão 50: a cada tantos soldados no exército, treinar custa +1 turno por lote (null = custo fixo).
  final double? treinoCrescimento;

  static Energia? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    return Energia(
      maximo: (json['maximo'] as num).toInt(),
      porHora: _d(json['porHora']),
      acoes: _numeros(json['acoes']),
      treinoPorTurno: (json['treinoPorTurno'] as num?)?.toDouble(),
      treinoCrescimento: (json['treinoCrescimento'] as num?)?.toDouble(),
    );
  }
}
