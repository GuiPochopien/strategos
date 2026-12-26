/**
 * Ranking: Domínio (tamanho do império + prestígio) e a força bruta do exército que entra nele.
 * O Estratego é o ELO, atualizado a cada batalha (combate.ts).
 */
import { tiposSoldado } from "./combate.ts";
import type { Config } from "./config.ts";
import { riquezaBruta } from "./economia.ts";
import type { EstadoImperio } from "./estado.ts";

/** Força bruta do exército: soldados × média de ataque e defesa (Imperio.forca_bruta do simulador). */
export function forcaExercito(config: Config, e: EstadoImperio): number {
  return tiposSoldado(config).reduce(
    // as tropas em marcha continuam sendo do império
    (s, t) =>
      s + ((e.tropas[t] ?? 0) + (e.tropasFora?.[t] ?? 0)) * (config.tropas[t].ataque + config.tropas[t].defesa) / 2,
    0,
  );
}

/** Domínio: províncias, riqueza bruta, força do exército e prestígio, com os pesos do config. */
export function dominio(config: Config, e: EstadoImperio): number {
  const p = config.dominio;
  return e.provincias * p.provincias + riquezaBruta(config, e) * p.riquezaBruta +
    forcaExercito(config, e) * p.forcaExercito + e.prestigio * p.prestigio;
}

/**
 * Vitória arrasadora (ranking Arrasados): o defensor ficou sem soldados em casa (até `ranking.arrasado.soldados_max`)
 * e com ouro + comida + pedra + ferro até `recursos_max`. Recebe o estado do defensor depois da batalha.
 */
export function deixouArrasado(config: Config, defensorDepois: EstadoImperio): boolean {
  const { arrasadoSoldadosMax, arrasadoRecursosMax } = config.rankingBatalhas;
  const soldados = tiposSoldado(config).reduce((s, t) => s + (defensorDepois.tropas[t] ?? 0), 0);
  const r = defensorDepois.recursos;
  return soldados <= arrasadoSoldadosMax && r.ouro + r.comida + r.pedra + r.ferro <= arrasadoRecursosMax;
}
