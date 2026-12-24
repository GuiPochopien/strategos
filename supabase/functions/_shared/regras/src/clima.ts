/**
 * Clima do dia: um por dia do round, o mesmo para todos os impérios, sorteado pela semente do
 * round e pelo número do dia. Como o sorteio é uma conta (e não um registro no banco), qualquer
 * leitura chega ao mesmo clima, sem tarefa agendada. Os efeitos vêm de `clima_do_dia` no config.
 */

import type { Config, ConfigClima } from "./config.ts";

const NEUTRO: ConfigClima = { ataqueTropa: {}, defesa: 1, producaoConstrucao: {}, turnosAtaque: 0 };

/** Mistura de 32 bits (splitmix32): espalha sementes vizinhas em números sem relação. */
function misturar(x: number): number {
  let z = (x + 0x9e3779b9) | 0;
  z = Math.imul(z ^ (z >>> 16), 0x85ebca6b);
  z = Math.imul(z ^ (z >>> 13), 0xc2b2ae35);
  return (z ^ (z >>> 16)) >>> 0;
}

/** Clima do `dia` (0 no primeiro dia) no round de semente `semente`; null se o config não tiver climas. */
export function climaDoDia(config: Config, semente: number, dia: number): string | null {
  // em ordem alfabética: o config guardado no banco (jsonb) não preserva a ordem das chaves
  const nomes = Object.keys(config.climaDoDia).sort();
  if (nomes.length === 0) return null;
  return nomes[misturar(misturar(semente) ^ Math.imul(dia + 1, 0x27d4eb2f)) % nomes.length];
}

/** Efeitos do clima (neutros sem clima ou com um nome que o config não tem). */
export function efeitoClima(config: Config, clima: string | null | undefined): ConfigClima {
  return (clima && config.climaDoDia[clima]) || NEUTRO;
}
