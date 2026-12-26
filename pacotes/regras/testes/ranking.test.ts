import { assert, assertFalse } from "@std/assert";
import { deixouArrasado, dominio, forcaExercito } from "../src/ranking.ts";
import type { EstadoImperio } from "../src/estado.ts";
import { configComTerreno, configJogo, quase } from "./ajuda.ts";
import { REF } from "./referencia.ts";

const c = configComTerreno(); // o simulador usa o terreno de cada império

Deno.test(`força do exército igual à força bruta do simulador (${REF.riqueza.length} casos)`, () => {
  for (const r of REF.riqueza) quase(forcaExercito(c, r.estado), r.forcaBruta, r.estado.civilizacao);
});

Deno.test("domínio: simulador + a pedra das minas na riqueza (divergência aprovada, ponto 3)", () => {
  for (const r of REF.riqueza) {
    const pedraMinas = r.pedraMinas * c.riquezaPesos.pedra * c.dominio.riquezaBruta;
    quase(dominio(c, r.estado), r.dominioSimulador + pedraMinas, r.estado.civilizacao);
  }
});

Deno.test("arrasado: sem soldados em casa e quase sem recursos (limites do config)", () => {
  const c = configJogo();
  const max = c.rankingBatalhas.arrasadoRecursosMax;
  const defensor = (tropas: Record<string, number>, ouro: number) =>
    ({ tropas, recursos: { ouro, comida: 0, pedra: 0, ferro: 0 } }) as unknown as EstadoImperio;
  assert(deixouArrasado(c, defensor({ espioes: 50 }, max))); // espiões não contam
  assertFalse(deixouArrasado(c, defensor({}, max + 1)));
  assertFalse(deixouArrasado(c, defensor({ infantaria: c.rankingBatalhas.arrasadoSoldadosMax + 1 }, 0)));
});
