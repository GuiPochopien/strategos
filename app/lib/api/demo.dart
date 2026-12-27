import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../modelos.dart';
import 'jogo_api.dart';
import 'sessao.dart';

/// Modo demonstração: mostra as telas com respostas reais do servidor gravadas em
/// `assets/demo/` (geradas a partir do banco local). Nada é calculado nem gravado.
class DemoJogoApi implements JogoApi {
  DemoJogoApi({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  bool _entrou = false;

  static const _avisoAcao =
      'Modo demonstração: as ações não são executadas. Ligue o app a um servidor Supabase para jogar.';

  Future<Map<String, dynamic>> _ler(String nome) async =>
      jsonDecode(await _bundle.loadString('assets/demo/$nome.json')) as Map<String, dynamic>;

  @override
  Future<InfoRound> round() async => InfoRound.fromJson(await _ler(_entrou ? 'round' : 'round_sem_imperio'));

  @override
  Future<EstadoImperio> estado() async {
    final j = await _ler('estado');
    // as respostas gravadas são de outra hora: os exércitos em marcha do demo chegam sempre daqui a 12 min
    final chegada = DateTime.now().add(const Duration(minutes: 12)).toUtc().toIso8601String();
    // e o round acaba sempre daqui a 2 dias (as datas gravadas ficaram no passado)
    final fim = DateTime.now().add(const Duration(days: 2)).toUtc().toIso8601String();
    return EstadoImperio.fromJson({
      ...j,
      'round': {...j['round'] as Map<String, dynamic>, 'fim': fim},
      'marchas': [
        for (final m in j['marchas'] as List? ?? const []) {...m as Map<String, dynamic>, 'voltaEm': chegada},
      ],
    });
  }

  @override
  Future<ResultadoAcao> previa(PedidoAcao pedido) async =>
      ResultadoAcao.fromJson(await _previaGravada(pedido.toJson()));

  @override
  Future<ResultadoAcao> acao(PedidoAcao pedido) async => throw const ErroJogo('demo', _avisoAcao);

  @override
  Future<ResultadoCombate> previaCombate(PedidoCombate pedido) async =>
      ResultadoCombate.fromJson(await _previaGravada(pedido.toJson()));

  @override
  Future<ResultadoCombate> acaoCombate(PedidoCombate pedido) async => throw const ErroJogo('demo', _avisoAcao);

  @override
  Future<ResultadoTutorial> previaTutorial(PedidoTutorial pedido) async =>
      ResultadoTutorial.fromJson(await _previaGravada(pedido.toJson()));

  @override
  Future<ResultadoTutorial> acaoTutorial(PedidoTutorial pedido) async => throw const ErroJogo('demo', _avisoAcao);

  @override
  Future<ResultadoEstratagema> previaEstratagema(PedidoEstratagema pedido) async =>
      ResultadoEstratagema.fromJson(await _previaGravada(pedido.toJson()));

  @override
  Future<ResultadoEstratagema> acaoEstratagema(PedidoEstratagema pedido) async =>
      throw const ErroJogo('demo', _avisoAcao);

  @override
  Future<ListaAlvos> alvos({String? busca}) async {
    final lista = ListaAlvos.fromJson(await _ler('alvos'));
    if (busca == null || busca.isEmpty) return lista;
    // modo demonstração: a busca filtra a lista gravada pelo nome
    final b = busca.toLowerCase();
    return ListaAlvos(
      alcanceMin: lista.alcanceMin,
      alcanceMax: lista.alcanceMax,
      busca: busca,
      alvos: [
        for (final a in lista.alvos)
          if (a.nome.toLowerCase().contains(b)) a,
      ],
    );
  }

  @override
  Future<Relatorios> relatorios() async => Relatorios.fromJson(await _ler('relatorios'));

  @override
  Future<PainelAlianca> alianca() async => PainelAlianca.fromJson(await _ler('alianca'));

  @override
  Future<ResultadoAlianca> previaAlianca(PedidoAlianca pedido) async => const ResultadoAlianca(ok: true);

  @override
  Future<ResultadoAlianca> acaoAlianca(PedidoAlianca pedido) async => throw const ErroJogo('demo', _avisoAcao);

  @override
  // antes de fundar o império, nada de resultado (no demo o round "anterior" é o mesmo)
  Future<Encerramento?> encerramento() async => _entrou ? Encerramento.doJson(await _ler('encerramento')) : null;

  @override
  Future<Ranking> ranking() async => Ranking.fromJson(await _ler('ranking'));

  @override
  Future<Ausencia> ausencia() async => Ausencia.fromJson(await _ler('ausencia'));

  @override
  Future<List<Noticia>> noticias({String? imperio}) async {
    if (imperio == null) return noticiasDoJson(await _ler('noticias'));
    final todos = (await _ler('noticias_imperios'))['porImperio'] as Map<String, dynamic>;
    return noticiasDoJson(todos[imperio] as Map<String, dynamic>? ?? const {'noticias': []});
  }

  /// Resposta gravada para o mesmo pedido (a ordem das chaves não importa). Espionar e sabotar
  /// valem para qualquer alvo: a prévia delas só mostra o custo, que não depende do alvo.
  Future<Map<String, dynamic>> _previaGravada(Map<String, Object?> pedido) async {
    final gravadas = ((await _ler('previas'))['previas'] as List).cast<Map<String, dynamic>>();
    Map<String, Object?> chave(Map p) => {
      for (final MapEntry(:key, :value) in p.entries)
        if (!(key == 'alvo' && (p['acao'] == 'espionar' || p['acao'] == 'sabotar'))) '$key': value,
    };
    final quero = _canonico(chave(pedido));
    for (final p in gravadas) {
      if (_canonico(chave(p['pedido'] as Map)) == quero) return p['resposta'] as Map<String, dynamic>;
    }
    // só os exemplos da mesma ação, para a mensagem caber na folha
    final mesmos = [
      for (final p in gravadas)
        if ((p['pedido'] as Map)['acao'] == pedido['acao']) _descrever(p['pedido'] as Map),
    ];
    throw ErroJogo(
      'demo',
      mesmos.isEmpty
          ? 'Falta esta prévia no modo demonstração.'
          : 'Falta esta prévia no modo demonstração. Experimente: ${mesmos.join('; ')}.',
    );
  }

  static String _canonico(Object? v) => jsonEncode(_ordenado(v));

  static Object? _ordenado(Object? v) => switch (v) {
    final Map m => {for (final k in (m.keys.map((k) => '$k').toList()..sort())) k: _ordenado(m[k])},
    final List l => [for (final x in l) _ordenado(x)],
    _ => v,
  };

  static String _descrever(Map p) => switch (p) {
    {'acao': 'atacar', 'tropas': final Map t} => 'atacar com ${t.entries.map((e) => '${e.value} ${e.key}').join(', ')}',
    _ => [p['acao'], ?p['tipo'], ?p['n']].join(' '),
  };

  @override
  Future<void> entrar({String? nomeExibicao, required String nomeImperio, required String civilizacao}) async {
    _entrou = true;
  }
}

/// Sessão de demonstração: aceita qualquer e-mail e senha.
class DemoSessao implements Sessao {
  final _mudancas = StreamController<bool>.broadcast();
  bool _logado = false;

  @override
  bool get logado => _logado;

  @override
  Stream<bool> get mudancas => _mudancas.stream;

  void _definir(bool v) {
    _logado = v;
    _mudancas.add(v);
  }

  @override
  Future<void> entrar(String email, String senha) async => _definir(true);

  @override
  Future<bool> criarConta(String email, String senha) async {
    _definir(true);
    return true;
  }

  @override
  Future<void> sair() async => _definir(false);
}
