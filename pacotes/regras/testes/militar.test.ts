import { assert, assertEquals } from "@std/assert";
import {
  custoTreino,
  descontoTropas,
  executarLote,
  type Pedido,
  type Resultado,
  type ResultadoOk,
  soldados,
} from "../src/acoes.ts";
import { aplicarDesgaste } from "../src/desgaste.ts";
import type { Contexto, EstadoImperio } from "../src/estado.ts";
import { configSimulador, quase } from "./ajuda.ts";
import { conferirEstado, REF } from "./referencia.ts";

// regras da muralha fora do simulador desligadas (ver muralha.test.ts)
const c = configSimulador();

function ok(r: Resultado): ResultadoOk {
  if (!r.ok) throw new Error(`recusado: ${r.motivo} (${r.mensagem})`);
  return r;
}

function pedido(acao: string, tipo: string | null, n: number): Pedido {
  switch (acao) {
    case "treinar":
      return { acao, tipo: tipo!, n };
    case "governar":
    case "reforcar_muralha":
    case "exercicio":
      return { acao, n };
  }
  throw new Error(`ação inesperada no roteiro: ${acao}`);
}

Deno.test(`treinar, muralha, exercício e desgaste iguais ao simulador (${REF.militar.length} impérios)`, () => {
  for (const caso of REF.militar) {
    let e = caso.estado;
    for (const p of caso.passos) {
      const ctx: Contexto = {
        horasDesdeEntrada: p.horas,
        medianaProvincias: caso.medianaProvincias,
        diaDoRound: p.dia,
      };
      e = p.acao === "desgaste"
        ? aplicarDesgaste(c, e, p.dia)
        : ok(executarLote(c, e, ctx, pedido(p.acao, p.tipo, p.n!))).estado;
      conferirEstado(
        e,
        p.esperado,
        `${caso.estado.civilizacao}/${caso.estado.terreno} dia ${p.dia} ${p.acao} ${p.tipo ?? ""}`,
      );
    }
  }
});

// Império inicial do simulador (Roma), com recursos de sobra.
const BASE: EstadoImperio = REF.militar.find((m) => m.estado.civilizacao === "roma")!.estado;
const CTX: Contexto = { horasDesdeEntrada: 10, medianaProvincias: 20, diaDoRound: 0 };

Deno.test("treinar: custo com fator da civilização; quartéis dão desconto decrescente", () => {
  const cartago = { ...BASE, civilizacao: "cartago" };
  quase(custoTreino(c, cartago, "infantaria").ouro, 30 * 1.1, "cartago sem quartel");
  const com = (n: number) => ({ ...cartago, construcoes: { quartel: n } });
  // 12% × n / (n + 14)
  quase(descontoTropas(c, com(1)), 0.12 / 15, "1 quartel");
  quase(descontoTropas(c, com(10)), 0.05, "10 quartéis");
  quase(descontoTropas(c, com(14)), 0.06, "metade do máximo");
  quase(descontoTropas(c, com(50)), 0.12 * 50 / 64, "50 quartéis");
  quase(descontoTropas(c, com(10), 1), 0.12 * 11 / 25, "com o próximo quartel");
  quase(custoTreino(c, com(10), "infantaria").ouro, 30 * 1.1 * 0.95, "10 quartéis no custo");
  // espiões: preço do config, sem fator nem quartel
  assertEquals(custoTreino(c, com(10), "espioes").ouro, 60);
  // cerco também custa pedra
  assertEquals(custoTreino(c, BASE, "cerco").pedra, 20);
});

Deno.test("treinar: um lote de turnos a cada 10% da população", () => {
  const e = { ...BASE, populacao: 500 }; // 50 por lote
  assertEquals(ok(executarLote(c, e, CTX, { acao: "treinar", tipo: "arqueiros", n: 50 })).turnosGastos, 1);
  assertEquals(ok(executarLote(c, e, CTX, { acao: "treinar", tipo: "arqueiros", n: 51 })).turnosGastos, 2);
  const r = ok(executarLote(c, e, CTX, { acao: "treinar", tipo: "cavalaria", n: 10 }));
  assertEquals(r.custo, { ouro: 900, comida: 0, pedra: 0, ferro: 150 });
  assertEquals(r.estado.tropas.cavalaria, 10);
});

Deno.test("treinar: exército limitado a 40% da população; espiões fora do limite", () => {
  const e = { ...BASE, populacao: 500, tropas: { infantaria: 180, espioes: 10 } }; // limite 200
  const r = executarLote(c, e, CTX, { acao: "treinar", tipo: "lanceiros", n: 25 });
  assert(!r.ok);
  assertEquals([r.motivo, r.maximoPossivel], ["limite_exercito", 20]);
  ok(executarLote(c, e, CTX, { acao: "treinar", tipo: "lanceiros", n: 20 }));
  ok(executarLote(c, e, CTX, { acao: "treinar", tipo: "espioes", n: 40 }));
  assertEquals(soldados(e), 180);
});

Deno.test("treinar: recusa por recurso e turnos com o máximo possível", () => {
  const pobre = { ...BASE, recursos: { ...BASE.recursos, ouro: 100 } };
  const r1 = executarLote(c, pobre, CTX, { acao: "treinar", tipo: "infantaria", n: 5 });
  assert(!r1.ok);
  assertEquals([r1.motivo, r1.maximoPossivel], ["ouro_insuficiente", 3]);

  const semTurnos = { ...BASE, populacao: 500, turnos: 1 };
  const r2 = executarLote(c, semTurnos, CTX, { acao: "treinar", tipo: "infantaria", n: 60 });
  assert(!r2.ok);
  assertEquals([r2.motivo, r2.maximoPossivel], ["turnos_insuficientes", 50]);

  const r3 = executarLote(c, BASE, CTX, { acao: "treinar", tipo: "catapulta", n: 1 });
  assert(!r3.ok);
  assertEquals(r3.motivo, "pedido_invalido");
});

Deno.test("muralha: custo crescente, limite de nível e Bizâncio com máximo próprio", () => {
  const r = ok(executarLote(c, { ...BASE, muralha: 8 }, CTX, { acao: "reforcar_muralha", n: 2 }));
  assertEquals(r.custo.pedra, 50 * 9 + 50 * 10);
  assertEquals(r.estado.muralha, 10);

  const rica = { ...BASE, recursos: { ...BASE.recursos, pedra: 1e6 }, turnos: 108 };
  const r2 = executarLote(c, { ...rica, muralha: 19 }, CTX, { acao: "reforcar_muralha", n: 2 });
  assert(!r2.ok);
  assertEquals([r2.motivo, r2.maximoPossivel], ["muralha_no_maximo", 1]);
  const biz = ok(executarLote(c, { ...rica, civilizacao: "bizancio", muralha: 19 }, CTX, {
    acao: "reforcar_muralha",
    n: 6,
  }));
  assertEquals(biz.estado.muralha, 25);
});

Deno.test("exercício: +moral até o máximo, uma vez por dia do round", () => {
  const e = { ...BASE, moral: 99, tropas: { infantaria: 100, espioes: 50 } };
  const r = ok(executarLote(c, e, CTX, { acao: "exercicio", n: 1 }));
  assertEquals(r.estado.moral, 100);
  quase(r.custo.ouro, 100 * 0.1, "ouro por soldado (sem espiões)");
  assertEquals(r.estado.diaAcaoMilitar, 0);

  const deNovo = executarLote(c, r.estado, CTX, { acao: "exercicio", n: 1 });
  assert(!deNovo.ok);
  assertEquals([deNovo.motivo, deNovo.maximoPossivel], ["limite_diario", 0]);
  const dois = executarLote(c, e, CTX, { acao: "exercicio", n: 2 });
  assert(!dois.ok);
  assertEquals(dois.maximoPossivel, 1);
  ok(executarLote(c, r.estado, { ...CTX, diaDoRound: 1 }, { acao: "exercicio", n: 1 }));
});

Deno.test("desgaste: nada muda antes de o dia acabar; aplica cada dia uma vez só", () => {
  const e = { ...BASE, prestigio: 100, muralha: 5, moral: 80, desgasteDia: 0, diaAcaoMilitar: null };
  assertEquals(aplicarDesgaste(c, e, 0), e);
  const tres = aplicarDesgaste(c, e, 3);
  quase(tres.prestigio, 100 * 0.97 ** 3, "prestígio");
  assertEquals(tres.muralha, 4); // só o dia 1 é ímpar
  assertEquals(tres.moral, 78); // dias 1 e 2 (sem ação militar desde sempre)
  assertEquals(aplicarDesgaste(c, tres, 3), tres);
  // em duas vezes dá o mesmo que de uma vez
  assertEquals(aplicarDesgaste(c, aplicarDesgaste(c, e, 1), 3), tres);
  // moral não passa do mínimo
  assertEquals(aplicarDesgaste(c, { ...e, moral: 0.5 }, 3).moral, 0);
});

Deno.test("treinar vários tipos de uma vez: custo somado e lotes de turnos pelo total", () => {
  const e = { ...BASE, populacao: 1000, recursos: { ...BASE.recursos, ouro: 20000, ferro: 5000 } }; // 100 por lote
  const t = (tropas: Record<string, number>) =>
    executarLote(c, e, CTX, { acao: "treinar", tropas, n: Object.values(tropas).reduce((s, q) => s + q, 0) });
  const r = ok(t({ lanceiros: 50, cavalaria: 60, espioes: 0 }));
  assertEquals(r.turnosGastos, 2); // 110 unidades, lotes de 100
  assertEquals(r.custo.ouro, 50 * 40 + 60 * 90);
  assertEquals(r.custo.ferro, 50 * 10 + 60 * 15);
  assertEquals([r.estado.tropas.lanceiros, r.estado.tropas.cavalaria], [50, 60]);
  // um tipo só é o treino de sempre (com o máximo possível na recusa)
  assertEquals(
    ok(t({ arqueiros: 10 })).custo,
    ok(executarLote(c, e, CTX, { acao: "treinar", tipo: "arqueiros", n: 10 })).custo,
  );
  const limite = t({ infantaria: 300, lanceiros: 200 }); // limite do exército: 400
  assert(!limite.ok);
  assertEquals(limite.motivo, "limite_exercito");
  const pobre = executarLote(c, { ...e, recursos: { ...e.recursos, ouro: 100 } }, CTX, {
    acao: "treinar",
    tropas: { infantaria: 2, lanceiros: 2 },
    n: 4,
  });
  assert(!pobre.ok);
  assertEquals(pobre.motivo, "ouro_insuficiente");
  const invalido = executarLote(c, e, CTX, { acao: "treinar", tropas: { infantaria: 2, catapulta: 1 }, n: 3 });
  assert(!invalido.ok);
  assertEquals(invalido.motivo, "pedido_invalido");
});
