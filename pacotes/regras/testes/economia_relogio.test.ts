/** Economia pelo relógio (decisão 39): os casos de referência do documento do dono e as regras de falta. */
import { assert, assertEquals } from "@std/assert";
import { configRelogio, quase } from "./ajuda.ts";
import { criarImperio } from "../src/inicio.ts";
import type { Contexto, EstadoImperio } from "../src/estado.ts";
import {
  avancarEconomia,
  contaDoTurno,
  custoExplorarNovo,
  msPorTurnoEconomia,
  tetoArmazem,
  turnoRelogio,
} from "../src/economia_relogio.ts";
import { custoDoPedido, executarLote, limiteEspioes, limiteExercito, turnosTreino } from "../src/acoes.ts";
import { RECURSOS } from "../src/config.ts";
import { pib } from "../src/ranking.ts";

const config = configRelogio();
const ctx: Contexto = { horasDesdeEntrada: 1000, medianaProvincias: 20, diaDoRound: 0, clima: null };

/** Império sem bônus de economia nem de custo de obras (Bizâncio), com imposto padrão, sem muralha e sem espiões. */
function imperio(p: number, pop: number, construcoes: Record<string, number>, infantaria = 0): EstadoImperio {
  const r = criarImperio(config, { civilizacao: "bizancio", terreno: "planicie", horasDesdeInicioRound: 0 });
  if (!r.ok) throw new Error(r.mensagem);
  return {
    ...r.estado,
    provincias: p,
    provinciasMax: p,
    populacao: pop,
    construcoes,
    tropas: infantaria > 0 ? { infantaria } : {},
    recursos: { ouro: 1000, comida: 1000, pedra: 1000, ferro: 1000 },
  };
}

/** Saldo antes de arredondar: a soma das linhas da conta. */
function saldoBruto(e: EstadoImperio) {
  const { linhas } = contaDoTurno(config, e, ctx);
  return Object.fromEntries(RECURSOS.map((r) => [r, linhas[r].reduce((s, l) => s + l.valor, 0)]));
}

Deno.test("economia pelo relógio: os cinco casos de referência", () => {
  const casos: [EstadoImperio, number[]][] = [
    [imperio(20, 500, { mercado: 2, fazenda: 2, mina: 2 }), [39.61, 49.25, 23.68, 9.87]],
    [imperio(30, 600, { mercado: 30 }), [246.09, -90.0, 0, 0]],
    [imperio(37, 670, { mercado: 30, fazenda: 7 }), [228.83, 7.57, 0, 0]],
    [imperio(50, 800, { mercado: 30, fazenda: 15, mina: 5 }, 200), [80.21, 23.53, 19.35, 19.35]],
    [imperio(300, 4900, { mercado: 150, fazenda: 95, mina: 15, casa: 20 }, 400), [394.03, 223.0, 54.17, 62.5]],
  ];
  for (const [i, [e, esperado]] of casos.entries()) {
    const s = saldoBruto(e);
    RECURSOS.forEach((r, j) =>
      quase(s[r], esperado[j], `caso ${i + 1}, ${r}`, 0.005 / Math.max(1, Math.abs(esperado[j])))
    );
  }
});

Deno.test("explorar: ouro 30 + 2 × P^1,45 e 2 de comida por província, com P atual", () => {
  for (const [p, ouro] of [[20, 184], [50, 611], [100, 1618], [300, 7843], [600, 21377]]) {
    const c = custoExplorarNovo(config, { ...imperio(p, 500, {}), provinciasMax: p * 2 });
    assertEquals(c.ouro, ouro, `P ${p}`);
    assertEquals(c.comida, 2 * p);
  }
});

Deno.test("explorar gasta 1 turno por província (energia.acoes.explorar)", () => {
  const e = imperio(20, 500, {});
  const r = executarLote(config, e, ctx, { acao: "explorar", n: 2 });
  if (!r.ok) throw new Error(r.mensagem);
  assertEquals(r.turnosGastos, 2 * config.energia!.acoes["explorar"]);
  assertEquals(r.estado.turnos, e.turnos - r.turnosGastos);
});

Deno.test("72 turnos de uma vez ou em várias leituras dão o mesmo resultado", () => {
  const e = imperio(20, 500, { mercado: 2, fazenda: 2, mina: 2 }, 30);
  const passo = msPorTurnoEconomia(config);
  const de = 0;
  const ate = 72 * passo + 123; // a sobra de minutos fica para a próxima conta
  const inteiro = avancarEconomia(config, e, de, ate, () => ctx);
  let parcial = { estado: e, em: de };
  for (const t of [passo * 0.5, passo * 7.2, passo * 30, passo * 30.1, ate]) {
    parcial = avancarEconomia(config, parcial.estado, parcial.em, t, () => ctx);
  }
  assertEquals(inteiro.em, 72 * passo);
  assertEquals(parcial.em, inteiro.em);
  assertEquals(parcial.estado, inteiro.estado);
});

Deno.test("armazém: acima do teto para de acumular sem perder nada", () => {
  const e = imperio(30, 600, { mercado: 30 });
  const teto = tetoArmazem(config, e, contaDoTurno(config, e, ctx).bruta);
  assertEquals(teto.pedra, 3000); // sem produção de pedra, vale o mínimo
  quase(teto.ouro, 108 * 246.09, "ouro: 108 turnos da produção bruta (mercados e imposto)", 1e-4);
  const cheio = turnoRelogio(config, { ...e, recursos: { ...e.recursos, ouro: teto.ouro - 10, pedra: 5000 } }, ctx);
  quase(cheio.recursos.ouro, teto.ouro, "ouro no teto");
  assertEquals(cheio.recursos.pedra, 5000);
});

Deno.test("sem comida: população, tropas e moral caem e as obras que mais comem fecham aos poucos", () => {
  let e: EstadoImperio = {
    ...imperio(30, 600, { mercado: 25, mina: 5 }, 400),
    recursos: { ouro: 9000, comida: 0, pedra: 0, ferro: 0 },
  };
  const pop = e.populacao;
  e = turnoRelogio(config, e, ctx);
  assertEquals(e.recursos.comida, 0);
  quase(e.populacao, pop * (1 - 0.003), "população −0,3%");
  assertEquals(e.tropas.infantaria, 398); // 0,5% de 400
  for (let i = 0; i < 20; i++) e = turnoRelogio(config, e, ctx);
  // 0,4% de 30 obras por turno: 21 turnos fecham 2 (2,52), primeiro os mercados
  assertEquals(e.construcoes, { mercado: 23, mina: 5 });
  assertEquals(e.recursos.ouro > 0, true);
});

Deno.test("sem ouro: as tropas desertam 0,5% por turno e o ouro fica em zero", () => {
  const e = turnoRelogio(config, {
    ...imperio(20, 500, { fazenda: 10 }, 1000),
    recursos: { ouro: 0, comida: 9000, pedra: 0, ferro: 0 },
  }, ctx);
  assertEquals(e.recursos.ouro, 0);
  assertEquals(e.tropas.infantaria, 995);
});

Deno.test("limite do exército: 10% da população mais 20 vagas por quartel", () => {
  assertEquals(limiteExercito(config, imperio(20, 500, { quartel: 3 })), 50 + 60);
});

Deno.test("construir gasta recursos (custo por tipo, +1% por obra) e 1 turno por obra; demolir devolve 70% sem turnos", () => {
  const e = imperio(20, 500, { mina: 1 });
  const r = executarLote(config, e, ctx, { acao: "construir", tipo: "mercado", n: 2 });
  if (!r.ok) throw new Error(r.mensagem);
  assertEquals(r.turnosGastos, 2);
  assertEquals(r.estado.turnos, e.turnos - 2);
  assertEquals(r.custo, {
    ouro: 0,
    comida: 0,
    pedra: Math.floor(60 * 1.01) + Math.floor(60 * 1.02),
    ferro: Math.floor(40 * 1.01) + Math.floor(40 * 1.02),
  });
  const d = executarLote(config, r.estado, ctx, { acao: "demolir", tipo: "mercado", n: 1 });
  if (!d.ok) throw new Error(d.mensagem);
  assertEquals(d.estado.construcoes.mercado, 1);
  assertEquals(d.estado.recursos.pedra - r.estado.recursos.pedra, Math.floor(Math.floor(60 * 1.02) * 0.7));
  assertEquals(d.turnosGastos, 0);
  // construir deu prestígio; demolir tira (decisão 48: construir e demolir não compra prestígio)
  assertEquals([r.estado.prestigio - e.prestigio, d.estado.prestigio - r.estado.prestigio], [2, -1]);
  const demais = executarLote(config, r.estado, ctx, { acao: "demolir", tipo: "casa", n: 1 });
  assertEquals(demais.ok ? null : demais.motivo, "sem_construcao");
  // sem turnos, nada feito: o pedido diz quantas cabem
  const semTurnos = executarLote(config, { ...e, turnos: 1 }, ctx, { acao: "construir", tipo: "mercado", n: 2 });
  assertEquals(semTurnos.ok ? null : [semTurnos.motivo, semTurnos.maximoPossivel], ["turnos_insuficientes", 1]);
});

Deno.test("treinar gasta 1 turno a cada `treino_por_turno` unidades (somando os tipos); dispensar não gasta", () => {
  const e = imperio(20, 2000, { quartel: 1 });
  const r = executarLote(config, e, ctx, { acao: "treinar", tropas: { infantaria: 12, arqueiros: 3 }, n: 15 });
  if (!r.ok) throw new Error(r.mensagem);
  assertEquals(r.turnosGastos, turnosTreino(config, e, 15));
  const d = executarLote(config, r.estado, ctx, { acao: "dispensar", tipo: "infantaria", n: 2 });
  assertEquals(d.ok ? d.turnosGastos : null, 0);
});

Deno.test("treino: os turnos crescem com o exército e dispensar para treinar nunca compensa (decisão 50)", () => {
  const L = config.energia!.treinoPorTurno!, S = config.energia!.treinoCrescimento!;
  const com = (soldados: number) => ({ ...imperio(20, 100000, {}), tropas: { infantaria: soldados } });
  assertEquals(turnosTreino(config, com(0), L), 1); // o primeiro lote custa como antes
  assertEquals(turnosTreino(config, com(0), 10 * L), 13); // 10 lotes: 10 + 0,05 × 45
  assertEquals(turnosTreino(config, com(S), L), 2); // exército de S: cada lote custa 2
  assertEquals(turnosTreino(config, com(5 * S), 10 * L), 63);
  // de 500 para 550: 63 turnos; dispensar tudo e voltar a 550: muito mais
  assert(turnosTreino(config, com(0), 5.5 * S) > 6 * turnosTreino(config, com(5 * S), 10 * L));
  // dividir em pedidos não barateia
  const meio = turnosTreino(config, com(5 * S), 5 * L) + turnosTreino(config, com(5 * S + 5 * L), 5 * L);
  assert(meio >= turnosTreino(config, com(5 * S), 10 * L));
  // o máximo oferecido cabe nos turnos
  const e = { ...com(5 * S), turnos: 30, recursos: { ouro: 1e7, comida: 1e7, pedra: 1e7, ferro: 1e7 } };
  const r = executarLote(config, e, ctx, { acao: "treinar", tipo: "infantaria", n: 1000 });
  if (r.ok) throw new Error("devia faltar turnos");
  assertEquals(r.motivo, "turnos_insuficientes");
  assert(turnosTreino(config, e, r.maximoPossivel) <= 30 && turnosTreino(config, e, r.maximoPossivel + 1) > 30);
});

Deno.test("espiões: fora do limite do exército, com limite próprio (decisão 50)", () => {
  const e = { ...imperio(20, 1000, {}), recursos: { ouro: 100000, comida: 10000, pedra: 0, ferro: 10000 } };
  const limite = limiteEspioes(config, e);
  assertEquals(limite, 1000 * config.economiaRelogio!.espioes.fracaoPopulacao);
  const demais = executarLote(config, e, ctx, { acao: "treinar", tipo: "espioes", n: Math.floor(limite) + 1 });
  assertEquals(demais.ok ? null : [demais.motivo, demais.maximoPossivel], ["limite_espioes", Math.floor(limite)]);
  const juntos = executarLote(config, e, ctx, {
    acao: "treinar",
    tropas: { espioes: Math.floor(limite) + 1 },
    n: Math.floor(limite) + 1,
  });
  assertEquals(juntos.ok ? null : juntos.motivo, "limite_espioes");
  assertEquals(executarLote(config, e, ctx, { acao: "treinar", tipo: "espioes", n: Math.floor(limite) }).ok, true);
});

Deno.test("dispensar: na hora, sem custo e sem devolução; governar não existe mais", () => {
  const e = imperio(20, 500, {}, 40);
  const r = executarLote(config, e, ctx, { acao: "dispensar", tipo: "infantaria", n: 15 });
  if (!r.ok) throw new Error(r.mensagem);
  assertEquals(r.estado.tropas.infantaria, 25);
  assertEquals(r.estado.recursos, e.recursos);
  const g = executarLote(config, e, ctx, { acao: "governar", n: 1 });
  assertEquals(g.ok ? null : g.motivo, "pedido_invalido");
});

Deno.test("população: cresce 0,4% + 1 por turno e cai 1% por turno acima da capacidade", () => {
  const e = { ...imperio(20, 400, { fazenda: 5 }), recursos: { ouro: 1000, comida: 5000, pedra: 0, ferro: 0 } };
  quase(turnoRelogio(config, e, ctx).populacao, 400 * 1.004 + 1, "crescimento");
  const cheio = { ...e, populacao: 1000 }; // capacidade 300 + 10 × 20 = 500
  quase(turnoRelogio(config, cheio, ctx).populacao, 990, "excesso");
});

Deno.test("PIB: o saldo líquido de um turno em valor de ouro (manutenção descontada, sem clima nem sabotagem)", () => {
  const e = imperio(20, 500, { mina: 2, mercado: 2, fazenda: 2 }, 30);
  const { saldo } = contaDoTurno(config, e, ctx);
  const esperado = RECURSOS.reduce((s, r) => s + saldo[r] * config.riquezaPesos[r], 0);
  assertEquals(pib(config, e), esperado);
  // o mesmo império com tropas a pagar tem PIB menor
  assertEquals(pib(config, { ...e, tropas: { infantaria: 300 } }) < esperado, true);
  // o clima do dia e a sabotagem não mexem no PIB (só a produção do momento)
  assertEquals(
    pib(config, e) === esperado && contaDoTurno(config, e, { ...ctx, sabotado: true }).saldo.ouro < saldo.ouro,
    true,
  );
});

Deno.test("custoDoPedido: o custo do pedido inteiro, para a recusa dizer quanto custa (checklist do reteste)", () => {
  const e = { ...imperio(50, 5000, { casa: 5 }), turnos: 2 };
  const pedido = { acao: "construir" as const, tipo: "mina", n: 5 };
  const recusa = executarLote(config, e, ctx, pedido);
  assert(!recusa.ok && recusa.motivo === "turnos_insuficientes");
  const c = custoDoPedido(config, e, ctx, pedido);
  assert(c !== null);
  // com turnos à vontade, o mesmo pedido gasta o que a recusa vai mostrar
  const farto = executarLote(
    config,
    { ...e, turnos: 100, recursos: { ouro: 1e9, comida: 1e9, pedra: 1e9, ferro: 1e9 } },
    ctx,
    pedido,
  );
  assert(farto.ok);
  assertEquals(c.turnos, farto.turnosGastos);
  assertEquals(c.recursos, farto.custo);
  // recusa por outro motivo (sem província livre) não tem custo
  const cheio = { ...e, provincias: 5, provinciasMax: 5 };
  assertEquals(custoDoPedido(config, cheio, ctx, pedido), null);
});
