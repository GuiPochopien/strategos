/**
 * Fim do round: quem ganha medalha em cada ranking. Os primeiros (tantos quantas são as medalhas do config) levam a
 * medalha da posição e o título do ranking, mas só com valor acima de zero (ninguém é "Conquistador" sem conquistar).
 */
import type { Config } from "./config.ts";

/** Os rankings que dão medalha, na ordem da tela. */
export const RANKINGS_DO_ROUND = [
  "dominio",
  "estratego",
  "alianca",
  "arrasados",
  "defesas",
  "saque",
  "conquista",
  // inimigos abatidos: soldados inimigos mortos atacando ou defendendo (título provisório, a confirmar com o dono)
  "abatidos",
] as const;
export type RankingDoRound = typeof RANKINGS_DO_ROUND[number];

export interface Colocado {
  id: string;
  posicao: number;
  valor: number;
}

export interface Medalha {
  ranking: RankingDoRound;
  /** Império (ou aliança, no ranking das alianças). */
  id: string;
  posicao: number;
  valor: number;
  medalha: string;
  titulo: string;
}

/** Medalhas de todos os rankings; cada lista já vem em ordem de posição. */
export function medalhasDoRound(config: Config, rankings: Partial<Record<RankingDoRound, Colocado[]>>): Medalha[] {
  const { medalhas, titulos } = config.fimDoRound;
  const r: Medalha[] = [];
  for (const ranking of RANKINGS_DO_ROUND) {
    for (const c of rankings[ranking] ?? []) {
      if (c.posicao > medalhas.length || c.valor <= 0) continue;
      r.push({
        ranking,
        id: c.id,
        posicao: c.posicao,
        valor: c.valor,
        medalha: medalhas[c.posicao - 1],
        titulo: titulos[ranking] ?? ranking,
      });
    }
  }
  return r;
}
