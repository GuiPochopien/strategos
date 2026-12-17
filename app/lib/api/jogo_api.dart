import '../modelos.dart';

/// Erro devolvido pelo servidor, com código estável (ex.: `sem_imperio`, `round_encerrado`).
class ErroJogo implements Exception {
  const ErroJogo(this.codigo, this.mensagem);

  final String codigo;
  final String mensagem;

  @override
  String toString() => mensagem;
}

/// Pedidos ao servidor do jogo. As telas só conhecem esta interface.
abstract interface class JogoApi {
  /// Round ativo, civilizações e se o jogador pode entrar.
  Future<InfoRound> round();

  Future<EstadoImperio> estado();

  /// Custo e resultado do lote, sem executar.
  Future<ResultadoAcao> previa(PedidoAcao pedido);

  /// Executa o lote (o servidor recalcula tudo e registra no histórico).
  Future<ResultadoAcao> acao(PedidoAcao pedido);

  Future<void> entrar({String? nomeExibicao, required String nomeImperio, required String civilizacao});
}
