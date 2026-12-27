/**
 * Parecer fraco (decisão 42): por `engano.horas`, o relatório de quem espiona o império mostra metade da força de
 * defesa (a batalha usa a força real). Gasta energia. Espiões com chance alta veem a verdade.
 */
import { type Config, textoFaltaContador } from "./config.ts";
import { clonar, type EstadoImperio } from "./estado.ts";

export type ResultadoParecerFraco =
  | { ok: true; estado: EstadoImperio; energiaGasta: number; horas: number }
  | { ok: false; motivo: "pedido_invalido" | "turnos_insuficientes" | "ja_ativo"; mensagem: string };

/** `ativoAte`: até quando o engano atual vale (ms), ou null. Um engano ativo não pode ser renovado antes do fim. */
export function parecerFraco(
  config: Config,
  estado: EstadoImperio,
  agora: number,
  ativoAte: number | null,
): ResultadoParecerFraco {
  const en = config.engano;
  const custo = config.energia?.acoes["parecer_fraco"];
  if (!en || custo === undefined) return { ok: false, motivo: "pedido_invalido", mensagem: "ação desconhecida" };
  if (ativoAte !== null && ativoAte > agora) {
    return { ok: false, motivo: "ja_ativo", mensagem: "você já está parecendo fraco" };
  }
  if (estado.turnos < custo) {
    return {
      ok: false,
      motivo: "turnos_insuficientes",
      mensagem: textoFaltaContador(config, "parecer fraco", custo, estado.turnos),
    };
  }
  const e = clonar(estado);
  e.turnos -= custo;
  return { ok: true, estado: e, energiaGasta: custo, horas: en.horas };
}
