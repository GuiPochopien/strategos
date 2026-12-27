import 'package:supabase_flutter/supabase_flutter.dart';

import '../modelos.dart';
import 'jogo_api.dart';

/// Implementação real: chama a Edge Function `jogo` com o token da sessão.
class SupabaseJogoApi implements JogoApi {
  SupabaseJogoApi(this._cliente);

  final SupabaseClient _cliente;

  Future<Map<String, dynamic>> _chamar(String rota, [Map<String, Object?> corpo = const {}]) async {
    try {
      final resposta = await _cliente.functions.invoke('jogo/$rota', body: corpo);
      return resposta.data as Map<String, dynamic>;
    } on FunctionException catch (e) {
      final detalhes = e.details;
      if (detalhes is Map && detalhes['erro'] is String) {
        final codigo = detalhes['erro'] as String;
        // o pedido mal formado quase sempre é app e servidor em versões diferentes: a mensagem técnica
        // ("campo n deve ser um número inteiro") não ajuda o jogador
        if (codigo == 'pedido_invalido') throw const ErroJogo('pedido_invalido', mensagemPedidoInvalido);
        throw ErroJogo(codigo, detalhes['mensagem'] as String? ?? 'erro');
      }
      throw ErroJogo('erro_servidor', 'O servidor respondeu ${e.status}. Tente de novo.');
    }
  }

  @override
  Future<InfoRound> round() async => InfoRound.fromJson(await _chamar('round'));

  @override
  Future<EstadoImperio> estado() async => EstadoImperio.fromJson(await _chamar('estado'));

  @override
  Future<ResultadoAcao> previa(PedidoAcao pedido) async =>
      ResultadoAcao.fromJson(await _chamar('previa', pedido.toJson()));

  @override
  Future<ResultadoAcao> acao(PedidoAcao pedido) async => ResultadoAcao.fromJson(await _chamar('acao', pedido.toJson()));

  @override
  Future<ResultadoCombate> previaCombate(PedidoCombate pedido) async =>
      ResultadoCombate.fromJson(await _chamar('previa', pedido.toJson()));

  @override
  Future<ResultadoCombate> acaoCombate(PedidoCombate pedido) async =>
      ResultadoCombate.fromJson(await _chamar('acao', pedido.toJson()));

  @override
  Future<ResultadoTutorial> previaTutorial(PedidoTutorial pedido) async =>
      ResultadoTutorial.fromJson(await _chamar('previa', pedido.toJson()));

  @override
  Future<ResultadoTutorial> acaoTutorial(PedidoTutorial pedido) async =>
      ResultadoTutorial.fromJson(await _chamar('acao', pedido.toJson()));

  @override
  Future<ResultadoEstratagema> previaEstratagema(PedidoEstratagema pedido) async =>
      ResultadoEstratagema.fromJson(await _chamar('previa', pedido.toJson()));

  @override
  Future<ResultadoEstratagema> acaoEstratagema(PedidoEstratagema pedido) async =>
      ResultadoEstratagema.fromJson(await _chamar('acao', pedido.toJson()));

  @override
  Future<ListaAlvos> alvos({String? busca}) async =>
      ListaAlvos.fromJson(await _chamar('alvos', {if (busca != null && busca.isNotEmpty) 'busca': busca}));

  @override
  Future<Relatorios> relatorios() async => Relatorios.fromJson(await _chamar('relatorios'));

  @override
  Future<PainelAlianca> alianca() async => PainelAlianca.fromJson(await _chamar('alianca'));

  @override
  Future<ResultadoAlianca> previaAlianca(PedidoAlianca pedido) async =>
      ResultadoAlianca.fromJson(await _chamar('previa', pedido.toJson()));

  @override
  Future<ResultadoAlianca> acaoAlianca(PedidoAlianca pedido) async =>
      ResultadoAlianca.fromJson(await _chamar('acao', pedido.toJson()));

  @override
  Future<Encerramento?> encerramento() async => Encerramento.doJson(await _chamar('encerramento'));

  @override
  Future<Ranking> ranking() async => Ranking.fromJson(await _chamar('ranking'));

  @override
  Future<Ausencia> ausencia() async => Ausencia.fromJson(await _chamar('ausencia'));

  @override
  Future<List<Noticia>> noticias({String? imperio}) async =>
      noticiasDoJson(await _chamar('noticias', {'imperio': ?imperio}));

  @override
  Future<void> entrar({String? nomeExibicao, required String nomeImperio, required String civilizacao}) async {
    await _chamar('entrar', {'nomeExibicao': nomeExibicao, 'nomeImperio': nomeImperio, 'civilizacao': civilizacao});
  }
}
