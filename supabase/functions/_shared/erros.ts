/** Erro esperado do serviço, com código estável para o app e status HTTP. */
export class ErroServico extends Error {
  constructor(
    readonly codigo: string,
    readonly status: number,
    mensagem: string,
  ) {
    super(mensagem);
    this.name = "ErroServico";
  }
}

export const semImperio = () =>
  new ErroServico("sem_imperio", 404, "você não tem império no round ativo");
export const semRoundAtivo = () =>
  new ErroServico("sem_round_ativo", 404, "não há round ativo");
export const roundEncerrado = () =>
  new ErroServico("round_encerrado", 409, "o round já terminou");
export const pedidoInvalido = (mensagem: string) =>
  new ErroServico("pedido_invalido", 400, mensagem);
