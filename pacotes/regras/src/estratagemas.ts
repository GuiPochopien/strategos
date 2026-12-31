/**
 * Estratagemas: comprados com prestígio (`estratagemas.custo_prestigio`) e usados sem gastar
 * turnos. Decidido pelo dono do projeto: um de cada tipo ativo por vez; espiões duplos barram
 * a próxima espionagem ou sabotagem inimiga. Os efeitos ficam no servidor (o que está ativo e
 * até quando) e entram nas regras pelo Contexto (celeiros cheios), pela SituacaoAtaque
 * (marcha forçada, fortificar) e pelo parâmetro `espioesDuplos` da espionagem e da sabotagem.
 */
import type { Config } from "./config.ts";
import { clonar, type EstadoImperio } from "./estado.ts";

export const TIPOS_ESTRATAGEMA = ["marcha_forcada", "fortificar", "espioes_duplos", "celeiros_cheios"] as const;
export type TipoEstratagema = typeof TIPOS_ESTRATAGEMA[number];

/** Estratagemas guardados ou em efeito no império. */
export interface EstratagemasAtivos {
  /** Guardada até o próximo ataque. */
  marchaForcada: boolean;
  /** Guardados até a próxima espionagem ou sabotagem sofrida. */
  espioesDuplos: boolean;
  /** Fim do efeito (ms desde a época Unix), ou null. */
  fortificadoAte: number | null;
  celeirosAte: number | null;
}

export type ResultadoCompraEstratagema =
  | { ok: true; estado: EstadoImperio; custoPrestigio: number; n: number }
  | { ok: false; motivo: "pedido_invalido" | "prestigio_insuficiente"; mensagem: string };

/** Compra `n` estratagemas com prestígio. */
export function comprarEstratagemas(config: Config, estado: EstadoImperio, n: number): ResultadoCompraEstratagema {
  if (!Number.isInteger(n) || n < 1) {
    return { ok: false, motivo: "pedido_invalido", mensagem: "a quantidade deve ser um inteiro ≥ 1" };
  }
  const custo = config.estratagemas.custoPrestigio * n;
  if (estado.prestigio < custo) {
    return {
      ok: false,
      motivo: "prestigio_insuficiente",
      mensagem: `falta prestígio: ${n} custa ${custo}, você tem ${Math.floor(estado.prestigio)}`,
    };
  }
  const e = clonar(estado);
  e.prestigio -= custo;
  return { ok: true, estado: e, custoPrestigio: custo, n };
}

export type ResultadoUsoEstratagema =
  | { ok: true; ativos: EstratagemasAtivos; duracaoHoras: number | null }
  | {
    ok: false;
    motivo: "pedido_invalido" | "sem_estratagemas" | "ja_ativo" | "limite_estratagemas";
    mensagem: string;
  };

export function ativo(a: EstratagemasAtivos, tipo: TipoEstratagema, agora: number): boolean {
  switch (tipo) {
    case "marcha_forcada":
      return a.marchaForcada;
    case "espioes_duplos":
      return a.espioesDuplos;
    case "fortificar":
      return a.fortificadoAte !== null && agora < a.fortificadoAte;
    case "celeiros_cheios":
      return a.celeirosAte !== null && agora < a.celeirosAte;
  }
}

/**
 * Usa um estratagema guardado (`disponiveis` é quantos o império tem). `usadosEm24h`: quantos ele usou nas últimas
 * 24 horas, de qualquer tipo (até `usos_por_24h`, decisão 48).
 */
export function usarEstratagema(
  config: Config,
  ativos: EstratagemasAtivos,
  disponiveis: number,
  tipo: string,
  agora: number,
  usadosEm24h = 0,
): ResultadoUsoEstratagema {
  if (!(TIPOS_ESTRATAGEMA as readonly string[]).includes(tipo)) {
    return { ok: false, motivo: "pedido_invalido", mensagem: `estratagema desconhecido: ${tipo}` };
  }
  const t = tipo as TipoEstratagema;
  if (disponiveis < 1) {
    return { ok: false, motivo: "sem_estratagemas", mensagem: "você não tem estratagemas: compre com prestígio" };
  }
  if (ativo(ativos, t, agora)) {
    return { ok: false, motivo: "ja_ativo", mensagem: "esse estratagema já está ativo" };
  }
  const limite = config.estratagemas.usosPor24h;
  if (usadosEm24h >= limite) {
    return {
      ok: false,
      motivo: "limite_estratagemas",
      mensagem: `você já usou ${usadosEm24h} estratagema(s) nas últimas 24 horas (limite: ${limite})`,
    };
  }
  const a = { ...ativos };
  const horas = (h: number) => agora + h * 3_600_000;
  let duracaoHoras: number | null = null;
  switch (t) {
    case "marcha_forcada":
      a.marchaForcada = true;
      break;
    case "espioes_duplos":
      a.espioesDuplos = true;
      break;
    case "fortificar":
      duracaoHoras = config.estratagemas.fortificar.duracaoHoras;
      a.fortificadoAte = horas(duracaoHoras);
      break;
    case "celeiros_cheios":
      duracaoHoras = config.estratagemas.celeirosCheios.duracaoHoras;
      a.celeirosAte = horas(duracaoHoras);
      break;
  }
  return { ok: true, ativos: a, duracaoHoras };
}
