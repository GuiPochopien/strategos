import 'dart:convert';
import 'dart:io';

import 'package:strategos/api/jogo_api.dart';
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

/// API falsa: devolve respostas fixas e registra o que o app pediu.
class ApiFalsa implements JogoApi {
  bool temImperio = false;
  ResultadoAcao Function(PedidoAcao) respostaPrevia = (_) => previaDemo('construir');
  ResultadoAcao Function(PedidoAcao) respostaAcao = (_) => previaDemo('construir');

  final previas = <Map<String, Object>>[];
  final acoes = <Map<String, Object>>[];
  final entradas = <Map<String, String?>>[];
  int leiturasEstado = 0;

  @override
  Future<InfoRound> round() async => InfoRound.fromJson(respostaDemo(temImperio ? 'round' : 'round_sem_imperio'));

  @override
  Future<EstadoImperio> estado() async {
    leiturasEstado++;
    return EstadoImperio.fromJson(respostaDemo('estado'));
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
  Future<void> entrar({String? nomeExibicao, required String nomeImperio, required String civilizacao}) async {
    entradas.add({'nomeExibicao': nomeExibicao, 'nomeImperio': nomeImperio, 'civilizacao': civilizacao});
    temImperio = true;
  }
}
