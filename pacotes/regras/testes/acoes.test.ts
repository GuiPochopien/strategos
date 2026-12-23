import { assert, assertEquals } from "@std/assert";
import { executarLote, type Pedido, type Resultado, type ResultadoOk } from "../src/acoes.ts";
import { custoExplorar, provinciasLivres } from "../src/economia.ts";
import type { Contexto, EstadoImperio } from "../src/estado.ts";
import { config, quase } from "./ajuda.ts";
import { conferirEstado, REF } from "./referencia.ts";

const c = config();

function ok(r: Resultado): ResultadoOk {
  if (!r.ok) throw new Error(`recusado: ${r.motivo} (${r.mensagem})`);
  return r;
}

function pedido(acao: string, tipo: string | null, n: number): Pedido {
  if (acao === "construir") return { acao, tipo: tipo!, n };
  return { acao: acao as "governar" | "explorar", n };
}

Deno.test(`sequências de ações iguais ao simulador (${REF.sequencias.length} impérios, todas as civilizações)`, () => {
  for (const seq of REF.sequencias) {
    let e = seq.estado;
    for (const p of seq.passos) {
      e = ok(executarLote(c, e, seq.contexto, pedido(p.acao, p.tipo, p.n))).estado;
      conferirEstado(
        e,
        p.esperado,
        `${seq.estado.civilizacao}/${seq.estado.terreno} ${p.acao} ${p.tipo ?? ""} x${p.n}`,
      );
    }
  }
});

// Império inicial do simulador (Roma em planície), para os testes de lote.
const BASE: EstadoImperio = REF.sequencias.find((s) => s.estado.civilizacao === "roma")!.estado;
const CTX: Contexto = { horasDesdeEntrada: 10, medianaProvincias: 20, diaDoRound: 0 };

Deno.test("construir em lote: custo total = N × custo unitário com bônus da civilização", () => {
  const r = ok(executarLote(c, BASE, CTX, { acao: "construir", tipo: "mercado", n: 5 }));
  assertEquals(r.custo, { ouro: 5 * 80 * 0.9, comida: 0, pedra: 50, ferro: 0 });
  assertEquals(r.turnosGastos, 5);
  assertEquals(r.estado.construcoes.mercado, 5);
  assertEquals(r.estado.turnos, BASE.turnos - 5);
  assertEquals(r.estado.prestigio, BASE.prestigio + 5);
});

Deno.test("explorar em lote: o custo sobe a cada província", () => {
  const r = ok(executarLote(c, BASE, CTX, { acao: "explorar", n: 3 }));
  quase(r.custo.ouro, custoExplorar(c, 20) + custoExplorar(c, 21) + custoExplorar(c, 22), "custo");
  assertEquals(r.estado.provincias, 23);
  assertEquals(r.estado.provinciasMax, 23);
  assertEquals(r.turnosGastos, 6);
});

Deno.test("explorar usa o maior tamanho já alcançado", () => {
  const encolhido = { ...BASE, provincias: 15, provinciasMax: 40, construcoes: { mina: 2 } };
  const r = ok(executarLote(c, encolhido, CTX, { acao: "explorar", n: 1 }));
  quase(r.custo.ouro, custoExplorar(c, 40), "custo");
  assertEquals(r.estado.provinciasMax, 40);
});

Deno.test("balanço do lote fecha: recursos finais = iniciais − custo + produção", () => {
  const r = ok(executarLote(c, BASE, CTX, { acao: "governar", n: 7 }));
  assertEquals(r.custo, { ouro: 0, comida: 0, pedra: 0, ferro: 0 });
  for (const rec of ["ouro", "comida", "pedra", "ferro"] as const) {
    quase(r.estado.recursos[rec], BASE.recursos[rec] - r.custo[rec] + r.producao[rec], rec);
  }
});

Deno.test("prévia não altera o estado", () => {
  const antes = structuredClone(BASE);
  executarLote(c, BASE, CTX, { acao: "explorar", n: 4 });
  executarLote(c, BASE, CTX, { acao: "construir", tipo: "casa", n: 4 });
  assertEquals(BASE, antes);
});

Deno.test("lote é tudo ou nada e informa o máximo possível", () => {
  const pobre = { ...BASE, recursos: { ...BASE.recursos, ouro: 300 } };
  const r = executarLote(c, pobre, CTX, { acao: "explorar", n: 5 });
  assert(!r.ok);
  assertEquals(r.motivo, "ouro_insuficiente");
  assert(r.maximoPossivel >= 1 && r.maximoPossivel < 5);
  // o máximo informado cabe de fato
  ok(executarLote(c, pobre, CTX, { acao: "explorar", n: r.maximoPossivel }));
});

Deno.test("recusas: turnos, pedra, província livre, pedido inválido", () => {
  const r1 = executarLote(c, { ...BASE, turnos: 3 }, CTX, { acao: "governar", n: 4 });
  assert(!r1.ok && r1.motivo === "turnos_insuficientes" && r1.maximoPossivel === 3);

  // com 5 de pedra nem o primeiro passo cabe (depois dele, os turnos gastos produziriam pedra)
  const r2 = executarLote(c, { ...BASE, recursos: { ...BASE.recursos, pedra: 5 } }, CTX, {
    acao: "construir",
    tipo: "fazenda",
    n: 3,
  });
  assert(!r2.ok && r2.motivo === "pedra_insuficiente" && r2.maximoPossivel === 0);

  const cheio = { ...BASE, construcoes: { mina: 20 } };
  assertEquals(provinciasLivres(cheio), 0);
  const r3 = executarLote(c, cheio, CTX, { acao: "construir", tipo: "casa", n: 1 });
  assert(!r3.ok && r3.motivo === "sem_provincia_livre" && r3.maximoPossivel === 0);

  for (
    const p of [
      { acao: "governar", n: 0 },
      { acao: "governar", n: 2.5 },
      { acao: "construir", tipo: "templo", n: 1 },
      { acao: "atacar", n: 1 },
    ]
  ) {
    const r = executarLote(c, BASE, CTX, p as Pedido);
    assert(!r.ok && r.motivo === "pedido_invalido", JSON.stringify(p));
  }
});

Deno.test("ouro negativo não trava ações sem custo (governar)", () => {
  const e: EstadoImperio = { ...BASE, recursos: { ...BASE.recursos, ouro: -3 } };
  const r = executarLote(c, e, CTX, { acao: "governar", n: 2 });
  assert(r.ok, r.ok ? "" : r.mensagem);
  const construir = executarLote(c, e, CTX, { acao: "construir", tipo: "mercado", n: 1 });
  assertEquals(construir.ok ? null : construir.motivo, "ouro_insuficiente");
});
