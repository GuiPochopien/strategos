import '../modelos.dart';

/// Erro devolvido pelo servidor, com código estável (ex.: `sem_imperio`, `round_encerrado`).
class ErroJogo implements Exception {
  const ErroJogo(this.codigo, this.mensagem);

  final String codigo;
  final String mensagem;

  @override
  String toString() => mensagem;
}

/// Texto para um pedido que o servidor não entendeu (app e servidor em versões diferentes).
const mensagemPedidoInvalido =
    'Atenção: o servidor não entendeu o pedido. O app e o servidor podem estar em versões diferentes: '
    'atualize os dois e tente de novo.';

/// Pedidos ao servidor do jogo. As telas só conhecem esta interface.
abstract interface class JogoApi {
  /// Round ativo, civilizações e se o jogador pode entrar.
  Future<InfoRound> round();

  Future<EstadoImperio> estado();

  /// Custo e resultado do lote, sem executar.
  Future<ResultadoAcao> previa(PedidoAcao pedido);

  /// Executa o lote (o servidor recalcula tudo e registra no histórico).
  Future<ResultadoAcao> acao(PedidoAcao pedido);

  /// Prévia de ataque, espionagem, trégua ou formação: só custos, nada sobre o alvo.
  Future<ResultadoCombate> previaCombate(PedidoCombate pedido);

  /// Executa a ação de combate (o servidor sorteia e resolve tudo).
  Future<ResultadoCombate> acaoCombate(PedidoCombate pedido);

  /// Prévia do tutorial: o que a recompensa (ou o pular) daria, sem receber.
  Future<ResultadoTutorial> previaTutorial(PedidoTutorial pedido);

  /// Recebe a recompensa de um passo cumprido, ou pula o tutorial (o servidor confere tudo).
  Future<ResultadoTutorial> acaoTutorial(PedidoTutorial pedido);

  /// Comprar ou usar estratagemas: prévia e confirmação.
  Future<ResultadoEstratagema> previaEstratagema(PedidoEstratagema pedido);

  Future<ResultadoEstratagema> acaoEstratagema(PedidoEstratagema pedido);

  /// Impérios que dá para espionar ou atacar, com o que é público.
  /// Sem [busca]: os mais perto no Domínio, no alcance, e os impérios de treino. Com [busca]: pelo nome, no round todo.
  Future<ListaAlvos> alvos({String? busca});

  /// Batalhas e espionagens recentes do jogador.
  Future<Relatorios> relatorios();

  /// Domínio e Estratego do round, com a posição do próprio império.
  Future<Ranking> ranking();

  /// O que aconteceu desde a última ação do jogador.
  Future<Ausencia> ausencia();

  /// Notícias do round, das mais recentes; com [imperio], só o histórico público dele.
  Future<List<Noticia>> noticias({String? imperio});

  /// A aliança do jogador (membros, convites, pedidos, inimigas, mural) ou, sem aliança, os convites dele.
  Future<PainelAlianca> alianca();

  /// Confere uma ação de aliança sem gravar.
  Future<ResultadoAlianca> previaAlianca(PedidoAlianca pedido);

  /// Executa a ação de aliança (o servidor confere cargo, limites e espera).
  Future<ResultadoAlianca> acaoAlianca(PedidoAlianca pedido);

  /// Resultado do último round terminado em que o jogador teve império; null se ainda não houve.
  Future<Encerramento?> encerramento();

  Future<void> entrar({String? nomeExibicao, required String nomeImperio, required String civilizacao});
}
