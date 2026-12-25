/**
 * Imposto ajustável e deserção sem ouro (não existem no simulador; decididos pelo dono do projeto).
 */
import { assert, assertEquals } from "@std/assert";
import { custoTreino, executarLote, type Pedido, type Resultado, type ResultadoOk } from "../src/acoes.ts";
import { capacidadePopulacao, gastarTurnos, producaoBase, producaoDetalhada, producaoTurno } from "../src/economia.ts";
import type { Contexto, EstadoImperio } from "../src/estado.ts";
import { config, configInteiros, quase } from "./ajuda.ts";
import { REF } from "./referencia.ts";

const c = config();
const BASE: EstadoImperio = REF.sequencias.find((s) => s.estado.civilizacao === "roma")!.estado;
const CTX: Contexto = { horasDesdeEntrada: 10, medianaProvincias: 20, diaDoRound: 0 };

function ok(r: Resultado): ResultadoOk {
  if (!r.ok) throw new Error(`recusado: ${r.motivo} (${r.mensagem})`);
  return r;
}
const imposto = (n: number): Pedido => ({ acao: "imposto", n });

Deno.test("imposto: muda a taxa sem gastar turnos nem recursos", () => {
  const r = ok(executarLote(c, BASE, CTX, imposto(30)));
  assertEquals(r.estado.taxa, 0.3);
  assertEquals(r.turnosGastos, 0);
  assertEquals(r.estado.turnos, BASE.turnos);
  assertEquals(r.estado.recursos, BASE.recursos);
  // o imposto é população × taxa × fator: dobrar a taxa (15% → 30%) dobra essa parte do ouro
  const parte = BASE.populacao * 0.15 * c.populacao.impostoFator;
  quase(producaoBase(c, r.estado).ouro, producaoBase(c, BASE).ouro + parte, "ouro com 30%");
  quase(r.ouroPorTurnoDepois, producaoTurno(c, r.estado, CTX).liquida.ouro, "ouro por turno depois");
});

Deno.test("imposto: só de 5% a 40%, de 5 em 5", () => {
  for (const n of [0, 4, 45, 17]) {
    const r = executarLote(c, BASE, CTX, imposto(n));
    assert(!r.ok && r.motivo === (n === 0 ? "pedido_invalido" : "taxa_invalida"), `taxa ${n}`);
  }
  for (const n of [5, 15, 40]) ok(executarLote(c, BASE, CTX, imposto(n)));
});

Deno.test("imposto alto tira moral e freia a população; baixo, o contrário", () => {
  const e = { ...BASE, populacao: 100, moral: 50 }; // longe da capacidade
  const padrao = gastarTurnos(c, e, CTX, 10);
  const alto = gastarTurnos(c, { ...e, taxa: 0.4 }, CTX, 10);
  const baixo = gastarTurnos(c, { ...e, taxa: 0.05 }, CTX, 10);
  quase(padrao.moral, 50, "padrão não mexe na moral");
  quase(alto.moral, 50 - 10 * 0.25 * c.populacao.efeitoTaxa.moralPorTurnoPorPonto, "alto");
  quase(baixo.moral, 50 + 10 * 0.1 * c.populacao.efeitoTaxa.moralPorTurnoPorPonto, "baixo");
  assert(alto.populacao < padrao.populacao && padrao.populacao < baixo.populacao, "crescimento");
  assert(alto.recursos.ouro > padrao.recursos.ouro && padrao.recursos.ouro > baixo.recursos.ouro, "ouro");
});

Deno.test("deserção: turno que deixaria o ouro negativo zera o ouro e cada tropa perde 5%", () => {
  const e: EstadoImperio = {
    ...BASE,
    recursos: { ...BASE.recursos, ouro: 0 },
    tropas: { infantaria: 1000, cavalaria: 41, espioes: 3 },
  };
  assert(producaoTurno(c, e, CTX).liquida.ouro < 0);
  const depois = gastarTurnos(c, e, CTX, 1);
  assertEquals(depois.recursos.ouro, 0);
  assertEquals(depois.tropas, { infantaria: 950, cavalaria: 38, espioes: 2 });
  // a prévia avisa: o ouro por turno depois de treinar mais fica negativo
  const r = ok(executarLote(c, { ...BASE, tropas: { infantaria: 150 } }, CTX, { acao: "governar", n: 1 }));
  assert(r.ouroPorTurnoDepois < 0);
});

Deno.test("conta da produção: a soma das linhas é a produção líquida do turno", () => {
  const e: EstadoImperio = {
    ...BASE,
    construcoes: { mercado: 4, fazenda: 3, mina: 2, casa: 1 },
    tropas: { infantaria: 50, espioes: 2 },
    muralha: 3,
  };
  const { linhas } = producaoDetalhada(c, e, CTX);
  const liquida = producaoTurno(c, e, CTX).liquida;
  for (const rec of ["ouro", "comida", "pedra", "ferro"] as const) {
    quase(linhas[rec].reduce((s, l) => s + l.valor, 0), liquida[rec], rec);
  }
  assertEquals(linhas.ouro.map((l) => l.fonte), ["mercado", "provincias_livres", "imposto", "tropas"]);
  assertEquals(linhas.pedra.map((l) => l.fonte), ["mina", "provincias_livres", "muralha"]);
  assert(linhas.pedra.at(-1)!.valor < 0);
});

Deno.test("imposto acima do padrão: a população foge mesmo no máximo", () => {
  const e = { ...BASE, populacao: capacidadePopulacao(c, BASE), moral: 80 }; // no máximo
  const cap = gastarTurnos(c, e, CTX, 1).populacao; // no máximo, o padrão não muda
  const alto = gastarTurnos(c, { ...e, taxa: 0.4 }, CTX, 1);
  quase(alto.populacao, cap * (1 - 0.25 * c.populacao.efeitoTaxa.fugaPopulacaoPorPonto), "40%: foge 1%");
  quase(alto.moral, 80 - 0.25 * c.populacao.efeitoTaxa.moralPorTurnoPorPonto, "40%: −1 de moral");
});

Deno.test("números inteiros: produção, custos e saque arredondados para baixo", () => {
  const ci = configInteiros();
  const e: EstadoImperio = { ...BASE, construcoes: { mercado: 3, fazenda: 2, mina: 2 }, tropas: { infantaria: 7 } };
  const liquida = producaoTurno(ci, e, CTX).liquida;
  const fracionada = producaoTurno(c, e, CTX).liquida;
  for (const rec of ["ouro", "comida", "pedra", "ferro"] as const) {
    assert(Number.isInteger(liquida[rec]), rec);
    assertEquals(liquida[rec], Math.floor(fracionada[rec] + 1e-9), rec);
  }
  const cartago = { ...e, civilizacao: "cartago" };
  assertEquals(custoTreino(ci, cartago, "arqueiros").ouro, Math.floor(custoTreino(c, cartago, "arqueiros").ouro));
  const depois = gastarTurnos(ci, { ...e, recursos: { ouro: 100, comida: 100, pedra: 100, ferro: 100 } }, CTX, 5);
  for (const rec of ["ouro", "comida", "pedra", "ferro"] as const) assert(Number.isInteger(depois.recursos[rec]), rec);
});
