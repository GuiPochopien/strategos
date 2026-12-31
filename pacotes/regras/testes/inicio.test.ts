import { assert, assertEquals } from "@std/assert";
import { criarImperio } from "../src/inicio.ts";
import { config } from "./ajuda.ts";

const c = config();

Deno.test("império novo no primeiro dia usa o início do config", () => {
  const r = criarImperio(c, { civilizacao: "roma", terreno: "colina", horasDesdeInicioRound: 5 });
  assert(r.ok);
  assertEquals(r.estado, {
    civilizacao: "roma",
    terreno: "colina",
    provincias: 20,
    provinciasMax: 20,
    recursos: { ouro: 2000, comida: 1500, pedra: 200, ferro: 200 },
    populacao: 500,
    moral: 75,
    prestigio: 0,
    construcoes: {},
    tropas: {},
    turnos: 36,
    bonusTardio: false,
    muralha: 0,
    desgasteDia: 1, // entrou 5 h depois do início: o desgaste do dia 0 não vale para ele
    diaAcaoMilitar: null,
    exercicios: null,
  });
  assertEquals(r.elo, 1000); // decisão 48: todos começam com 1000
  assertEquals(r.protecaoHoras, 72);
});

Deno.test("Esparta começa com +15 de moral (igual ao simulador: 90)", () => {
  const r = criarImperio(c, { civilizacao: "esparta", terreno: "planicie", horasDesdeInicioRound: 0 });
  assert(r.ok);
  assertEquals(r.estado.moral, 90);
});

Deno.test("entrada tardia igual ao simulador (dias 1, 10 e 20)", () => {
  // valores do simulador: Imp(..., entrada=dia*24)
  for (const [dia, turnos, ouro] of [[1, 60, 2500], [10, 276, 7000], [20, 300, 12000]]) {
    const r = criarImperio(c, { civilizacao: "roma", terreno: "planicie", horasDesdeInicioRound: dia * 24 + 3 });
    assert(r.ok);
    assertEquals([r.estado.turnos, r.estado.recursos.ouro, r.estado.bonusTardio], [turnos, ouro, true], `dia ${dia}`);
  }
});

Deno.test("depois do dia limite não entra; civilização e terreno são conferidos", () => {
  const tarde = criarImperio(c, { civilizacao: "roma", terreno: "planicie", horasDesdeInicioRound: 21 * 24 });
  assert(!tarde.ok && tarde.motivo === "entrada_encerrada");
  const civ = criarImperio(c, { civilizacao: "atlantida", terreno: "planicie", horasDesdeInicioRound: 0 });
  assert(!civ.ok && civ.motivo === "civilizacao_desconhecida");
  const ter = criarImperio(c, { civilizacao: "roma", terreno: "lua", horasDesdeInicioRound: 0 });
  assert(!ter.ok && ter.motivo === "terreno_desconhecido");
});
