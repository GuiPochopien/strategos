import { dominio, forcaExercito } from "../src/ranking.ts";
import { configComTerreno, quase } from "./ajuda.ts";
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
