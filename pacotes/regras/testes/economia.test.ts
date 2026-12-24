import { assertEquals, assertThrows } from "@std/assert";
import { RECURSOS } from "../src/config.ts";
import {
  capacidadePopulacao,
  custoExplorar,
  eficiencia,
  gastarTurnos,
  producaoTurno,
  riquezaBruta,
} from "../src/economia.ts";
import type { EstadoImperio } from "../src/estado.ts";
import { configComTerreno, quase } from "./ajuda.ts";
import { conferirEstado, REF } from "./referencia.ts";

const c = configComTerreno(); // o simulador usa o terreno de cada império

Deno.test("custo de explorar com 20, 300 e 700 províncias", () => {
  quase(custoExplorar(c, 20), 128.2582, "20", 1e-6);
  quase(custoExplorar(c, 300), 3351.1434, "300", 1e-6);
  quase(custoExplorar(c, 700), 10022.1156, "700", 1e-6);
});

Deno.test("custo de explorar igual ao simulador", () => {
  for (const r of REF.explorar) quase(custoExplorar(c, r.provinciasMax), r.custo, `P=${r.provinciasMax}`);
});

Deno.test("eficiência igual ao simulador", () => {
  for (const r of REF.eficiencia) quase(eficiencia(c, r.provincias), r.eficiencia, `P=${r.provincias}`);
});

function imperio(civilizacao: string, provincias: number, casas: number): EstadoImperio {
  return {
    civilizacao,
    terreno: "planicie",
    provincias,
    provinciasMax: provincias,
    recursos: { ouro: 0, comida: 0, pedra: 0, ferro: 0 },
    populacao: 0,
    moral: 75,
    prestigio: 0,
    construcoes: { casa: casas },
    tropas: {},
    turnos: 0,
    bonusTardio: false,
    muralha: 0,
    desgasteDia: 0,
    diaAcaoMilitar: null,
    exercicios: null,
  };
}

Deno.test("capacidade inicial de população é 500", () => {
  assertEquals(capacidadePopulacao(c, imperio("roma", 20, 0)), 500);
});

Deno.test("capacidade de população igual ao simulador (todas as civilizações)", () => {
  for (const r of REF.capacidade) {
    quase(
      capacidadePopulacao(c, imperio(r.civilizacao, r.provincias, r.casas)),
      r.capacidade,
      `${r.civilizacao} P=${r.provincias} casas=${r.casas}`,
    );
  }
});

Deno.test(`produção de um turno igual ao simulador (${REF.producao.length} casos)`, () => {
  REF.producao.forEach((r, i) => {
    const { liquida, bonusTardio } = producaoTurno(c, r.estado, r.contexto);
    for (const rec of RECURSOS) quase(liquida[rec], r.esperado[rec], `caso ${i} ${r.estado.civilizacao} ${rec}`);
    assertEquals(bonusTardio, r.bonusTardioDepois, `caso ${i} bonusTardio`);
  });
});

Deno.test(`governar N turnos igual ao simulador, com e sem fome (${REF.governar.length} casos)`, () => {
  REF.governar.forEach((r, i) => {
    conferirEstado(
      gastarTurnos(c, r.estado, r.contexto, r.n),
      r.esperado,
      `caso ${i} ${r.estado.civilizacao} n=${r.n}`,
    );
  });
});

Deno.test("riqueza bruta: simulador + pedra das minas (divergência aprovada, ponto 3)", () => {
  // O simulador soma (pedra − ferro) + ferro×2 e deixa a pedra das minas de fora.
  // As regras seguem os pesos do config, em que a pedra das minas conta com peso 1.
  for (const r of REF.riqueza) {
    quase(riquezaBruta(c, r.estado), r.riquezaSimulador + r.pedraMinas * c.riquezaPesos.pedra, r.estado.civilizacao);
  }
});

Deno.test("gastar turnos não altera o estado original", () => {
  const r = REF.governar[0];
  const antes = structuredClone(r.estado);
  gastarTurnos(c, r.estado, r.contexto, r.n);
  assertEquals(r.estado, antes);
});

Deno.test("gastar mais turnos do que tem é recusado", () => {
  const e = { ...imperio("roma", 20, 0), turnos: 2 };
  assertThrows(
    () => gastarTurnos(c, e, { horasDesdeEntrada: 0, medianaProvincias: 20, diaDoRound: 0 }, 3),
    Error,
    "turnos insuficientes",
  );
});
