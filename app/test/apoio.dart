import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:strategos/api/demo.dart';
import 'package:strategos/api/jogo_api.dart';
import 'package:strategos/app.dart';
import 'package:strategos/modelos.dart';

/// Respostas reais do servidor (as mesmas do modo demonstração), lidas de forma síncrona.
Map<String, dynamic> respostaDemo(String nome) =>
    jsonDecode(File('assets/demo/$nome.json').readAsStringSync()) as Map<String, dynamic>;

/// Prévia gravada no modo demonstração para a ação dada (ex.: 'construir').
ResultadoAcao previaDemo(String acao) {
  final previas = (respostaDemo('previas')['previas'] as List).cast<Map<String, dynamic>>();
  final p = previas.firstWhere((p) => (p['pedido'] as Map)['acao'] == acao);
  return ResultadoAcao.fromJson(p['resposta'] as Map<String, dynamic>);
}

/// Prévia de combate gravada no modo demonstração (ex.: 'atacar', 'tregua').
ResultadoCombate previaCombateDemo(String acao) {
  final previas = (respostaDemo('previas')['previas'] as List).cast<Map<String, dynamic>>();
  final p = previas.firstWhere((p) => (p['pedido'] as Map)['acao'] == acao);
  return ResultadoCombate.fromJson(p['resposta'] as Map<String, dynamic>);
}

/// Prévia de estratagema gravada no modo demonstração (comprar 1 ou usar cada tipo).
ResultadoEstratagema previaEstratagemaDemo(Map<String, Object?> pedido) {
  final previas = (respostaDemo('previas')['previas'] as List).cast<Map<String, dynamic>>();
  final p = previas.firstWhere((p) {
    final q = p['pedido'] as Map;
    return q['acao'] == pedido['acao'] && q['tipo'] == pedido['tipo'] && q['n'] == pedido['n'];
  });
  return ResultadoEstratagema.fromJson(p['resposta'] as Map<String, dynamic>);
}

/// Prévia do tutorial gravada no modo demonstração (`treinar_tropas` ou pular); outra dá "não cumprido".
ResultadoTutorial previaTutorialDemo(Map<String, Object?> pedido) {
  final previas = (respostaDemo('previas')['previas'] as List).cast<Map<String, dynamic>>();
  for (final p in previas) {
    final q = p['pedido'] as Map;
    if (q['acao'] == pedido['acao'] && q['passo'] == pedido['passo']) {
      return ResultadoTutorial.fromJson(p['resposta'] as Map<String, dynamic>);
    }
  }
  return const TutorialRecusado(motivo: 'nao_cumprido', mensagem: 'esse passo ainda não foi cumprido');
}

/// API falsa: devolve respostas fixas e registra o que o app pediu.
class ApiFalsa implements JogoApi {
  bool temImperio = false;
  ResultadoAcao Function(PedidoAcao) respostaPrevia = (_) => previaDemo('construir');
  ResultadoAcao Function(PedidoAcao) respostaAcao = (_) => previaDemo('construir');

  ResultadoCombate Function(PedidoCombate) respostaPreviaCombate = (p) =>
      previaCombateDemo(p.toJson()['acao']! as String);
  ResultadoCombate Function(PedidoCombate) respostaAcaoCombate = (p) =>
      previaCombateDemo(p.toJson()['acao']! as String);

  final previas = <Map<String, Object>>[];
  final pedidosCombate = <Map<String, Object?>>[];
  final acoes = <Map<String, Object>>[];
  final entradas = <Map<String, String?>>[];
  int leiturasEstado = 0;

  /// Muda o JSON do estado antes de devolver (ex.: o andamento do tutorial).
  void Function(Map<String, dynamic> estado)? ajustarEstado;

  @override
  Future<InfoRound> round() async => InfoRound.fromJson(respostaDemo(temImperio ? 'round' : 'round_sem_imperio'));

  @override
  Future<EstadoImperio> estado() async {
    leiturasEstado++;
    return EstadoImperio.fromJson(estadoJson());
  }

  /// O JSON do estado como a próxima leitura vai devolver.
  Map<String, dynamic> estadoJson() {
    final j = respostaDemo('estado');
    // as datas gravadas ficaram no passado: o round acaba daqui a 2 dias (como no modo demonstração)
    (j['round'] as Map<String, dynamic>)['fim'] = DateTime.now().add(const Duration(days: 2)).toUtc().toIso8601String();
    ajustarEstado?.call(j);
    return j;
  }

  @override
  Future<ResultadoAcao> previa(PedidoAcao pedido) async {
    previas.add(pedido.toJson());
    return respostaPrevia(pedido);
  }

  @override
  Future<ResultadoAcao> acao(PedidoAcao pedido) async {
    acoes.add(pedido.toJson());
    return respostaAcao(pedido);
  }

  @override
  Future<ResultadoCombate> previaCombate(PedidoCombate pedido) async {
    pedidosCombate.add({'rota': 'previa', ...pedido.toJson()});
    return respostaPreviaCombate(pedido);
  }

  @override
  Future<ResultadoCombate> acaoCombate(PedidoCombate pedido) async {
    pedidosCombate.add({'rota': 'acao', ...pedido.toJson()});
    return respostaAcaoCombate(pedido);
  }

  final pedidosTutorial = <Map<String, Object?>>[];

  @override
  Future<ResultadoTutorial> previaTutorial(PedidoTutorial pedido) async {
    pedidosTutorial.add({'rota': 'previa', ...pedido.toJson()});
    return previaTutorialDemo(pedido.toJson());
  }

  @override
  Future<ResultadoTutorial> acaoTutorial(PedidoTutorial pedido) async {
    pedidosTutorial.add({'rota': 'acao', ...pedido.toJson()});
    return previaTutorialDemo(pedido.toJson());
  }

  final pedidosEstratagema = <Map<String, Object?>>[];

  @override
  Future<ResultadoEstratagema> previaEstratagema(PedidoEstratagema pedido) async {
    pedidosEstratagema.add({'rota': 'previa', ...pedido.toJson()});
    return previaEstratagemaDemo(pedido.toJson());
  }

  @override
  Future<ResultadoEstratagema> acaoEstratagema(PedidoEstratagema pedido) async {
    pedidosEstratagema.add({'rota': 'acao', ...pedido.toJson()});
    return previaEstratagemaDemo(pedido.toJson());
  }

  final pedidosAlianca = <Map<String, Object?>>[];

  /// Painel da aliança devolvido por /alianca (o do modo demonstração, se não for trocado).
  Map<String, dynamic> Function() painelAlianca = () => respostaDemo('alianca');

  /// Resposta das ações de aliança (aceita, se não for trocada).
  ResultadoAlianca Function(PedidoAlianca) respostaAlianca = (_) => const ResultadoAlianca(ok: true);

  @override
  Future<PainelAlianca> alianca() async => PainelAlianca.fromJson(painelAlianca());

  @override
  Future<ResultadoAlianca> previaAlianca(PedidoAlianca pedido) async {
    pedidosAlianca.add({'rota': 'previa', ...pedido.toJson()});
    return respostaAlianca(pedido);
  }

  @override
  Future<ResultadoAlianca> acaoAlianca(PedidoAlianca pedido) async {
    pedidosAlianca.add({'rota': 'acao', ...pedido.toJson()});
    return respostaAlianca(pedido);
  }

  /// Resposta de /encerramento (null: nenhum round terminado).
  Map<String, dynamic>? Function() respostaEncerramento = () => null;

  @override
  Future<Encerramento?> encerramento() async {
    final j = respostaEncerramento();
    return j == null ? null : Encerramento.doJson(j);
  }

  /// As buscas por nome que o app pediu (null: a lista dos mais perto).
  final buscas = <String?>[];

  @override
  Future<ListaAlvos> alvos({String? busca}) async {
    buscas.add(busca);
    return ListaAlvos.fromJson(respostaDemo('alvos'));
  }

  @override
  Future<Relatorios> relatorios() async => Relatorios.fromJson(respostaDemo('relatorios'));

  @override
  Future<Ranking> ranking() async => Ranking.fromJson(respostaDemo('ranking'));

  /// Desligado por padrão: a folha de ausência cobriria as outras telas nos testes.
  bool comAusencia = false;

  @override
  Future<Ausencia> ausencia() async => comAusencia ? Ausencia.fromJson(respostaDemo('ausencia')) : Ausencia.nada;

  @override
  Future<List<Noticia>> noticias({String? imperio}) async => imperio == null
      ? noticiasDoJson(respostaDemo('noticias'))
      : noticiasDoJson(
          (respostaDemo('noticias_imperios')['porImperio'] as Map<String, dynamic>)[imperio] as Map<String, dynamic>,
        );

  @override
  Future<void> entrar({String? nomeExibicao, required String nomeImperio, required String civilizacao}) async {
    entradas.add({'nomeExibicao': nomeExibicao, 'nomeImperio': nomeImperio, 'civilizacao': civilizacao});
    temImperio = true;
  }
}

/// Espera os futures da API falsa sem pumpAndSettle (a contagem de turnos tem um timer periódico).
/// Deixa passar respostas da API falsa e a espera da prévia automática (300 ms).
Future<void> esperar(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Tela alta, para as listas montarem todos os itens.
void telaGrande(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<ApiFalsa> abrirLogado(
  WidgetTester tester, {
  bool temImperio = true,
  bool comAusencia = false,
  void Function(Map<String, dynamic> estado)? ajustarEstado,
  Map<String, dynamic>? encerramento,
}) async {
  telaGrande(tester);
  final api = ApiFalsa()
    ..respostaEncerramento = (() => encerramento)
    ..temImperio = temImperio
    ..comAusencia = comAusencia
    ..ajustarEstado = ajustarEstado ?? tutorialCom(null);
  final sessao = DemoSessao();
  await sessao.entrar('a@b.c', 'senha123');
  await tester.pumpWidget(StrategosApp(sessao: sessao, api: api));
  await esperar(tester);
  return api;
}

/// Tutorial com os passos da lista já cumpridos e recebidos; os outros por fazer.
/// Com null, o tutorial inteiro já foi recebido (o guia não aparece).
void Function(Map<String, dynamic>) tutorialCom(Set<String>? feitos) => (estado) {
  for (final p in (estado['tutorial']['passos'] as List).cast<Map<String, dynamic>>()) {
    final feito = feitos == null || feitos.contains(p['passo']);
    p['cumprido'] = feito;
    p['recebido'] = feito;
  }
};

/// Tutorial obrigatório (com o guia e a tela escurecida), com os passos da lista já recebidos.
void Function(Map<String, dynamic>) guiado(Set<String> feitos) => (estado) {
  tutorialCom(feitos)(estado);
  estado['tutorial']['obrigatorio'] = true;
};
