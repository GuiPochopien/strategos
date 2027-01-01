/** Energia, combate novo e engano (decisões 40 a 42). */
import { assert, assertEquals } from "@std/assert";
import { configRelogio } from "./ajuda.ts";
import { criarImperio, diaLimiteEntrada } from "../src/inicio.ts";
import { prepararAtaque, resolverBatalha, separarMarcha, type SituacaoAtaque, turnosAtaque } from "../src/combate.ts";
import { espionar } from "../src/espionagem.ts";
import { parecerFraco } from "../src/engano.ts";
import { aplicarDesgaste } from "../src/desgaste.ts";
import type { Contexto, EstadoImperio } from "../src/estado.ts";
import { criarSorteio, SORTEIO_NEUTRO } from "../src/sorteio.ts";

const config = configRelogio();
const ctx: Contexto = { horasDesdeEntrada: 1000, medianaProvincias: 20, diaDoRound: 3, clima: null };

function imperio(civilizacao: string, tropas: Record<string, number>, extra: Partial<EstadoImperio> = {}) {
  const r = criarImperio(config, { civilizacao, terreno: "planicie", horasDesdeInicioRound: 0 });
  if (!r.ok) throw new Error(r.mensagem);
  return { ...r.estado, tropas, populacao: 2000, ...extra };
}

function situacao(extra: Partial<SituacaoAtaque> = {}): SituacaoAtaque {
  const elo = { elo: 1000, batalhas: 0 };
  return {
    formacaoDefesa: null,
    atacanteEspionouAlvo: true,
    defensorEspionouAtacante: false,
    horasDesdeAtaqueAoDefensor: null,
    horasDesdeInvasaoAoAlvo: null,
    ataquesSofridosHoje: 0,
    atacanteProtegido: false,
    atacanteEmTregua: false,
    defensorProtegido: false,
    defensorEmTregua: false,
    elo: { atacante: elo, defensor: elo },
    ...extra,
  };
}

Deno.test("energia: começa com 100, recupera 15 por hora e o ataque gasta 10 (4 por turno somado ou tirado)", () => {
  assertEquals(config.turnos, { porHora: 15, maximoAcumulado: 100, iniciais: 100 });
  assertEquals(imperio("roma", {}).turnos, 100);
  assertEquals(turnosAtaque(config, "roma"), 10);
  assertEquals(turnosAtaque(config, "mongois"), 6); // 2 turnos no lugar de 3
  const a = imperio("roma", { infantaria: 100 });
  const d = imperio("roma", { infantaria: 10 });
  const r = prepararAtaque(config, a, ctx, d, situacao(), {
    tipo: "saque",
    tropas: { infantaria: 100 },
    formacao: null,
  });
  if (!r.ok) throw new Error(r.mensagem);
  assertEquals(r.turnosGastos, 10);
  assertEquals(r.atacante.turnos, 90);
  assertEquals(r.producao, { ouro: 0, comida: 0, pedra: 0, ferro: 0 }); // a energia não produz
  const montanha = prepararAtaque(config, a, { ...ctx, clima: "montanha" }, d, situacao(), {
    tipo: "saque",
    tropas: { infantaria: 100 },
    formacao: null,
  });
  if (!montanha.ok) throw new Error(montanha.mensagem);
  assertEquals(montanha.turnosGastos, 14);
  const cansado = prepararAtaque(config, { ...a, turnos: 5 }, ctx, d, situacao(), {
    tipo: "saque",
    tropas: { infantaria: 100 },
    formacao: null,
  });
  assertEquals(cansado.ok ? "" : cansado.mensagem, "faltam turnos: o ataque gasta 10, você tem 5");
});

Deno.test("5 ataques sofridos por dia (decisão 50), com a hora em que o alvo volta", () => {
  assertEquals(config.combate.limiteAtaquesSofridosPorDia, 5);
  const a = imperio("roma", { infantaria: 100 });
  const r = prepararAtaque(
    config,
    a,
    ctx,
    imperio("roma", {}),
    situacao({ ataquesSofridosHoje: 5, horasAteAmanha: 5.2 }),
    {
      tipo: "saque",
      tropas: { infantaria: 100 },
      formacao: null,
    },
  );
  assertEquals(r.ok ? "" : r.mensagem, "o alvo já sofreu 5 ataques hoje; volta a ficar disponível em 6 h");
});

Deno.test("defesa vencida: 5% das tropas enviadas viram soldados do defensor e 5% do ouro passa a ele", () => {
  const a = imperio("roma", { infantaria: 200 }, { recursos: { ouro: 1000, comida: 5000, pedra: 0, ferro: 0 } });
  const d = imperio("roma", { infantaria: 2000 }, { populacao: 5000 });
  const p = prepararAtaque(config, a, ctx, d, situacao(), {
    tipo: "saque",
    tropas: { infantaria: 200 },
    formacao: null,
  });
  if (!p.ok) throw new Error(p.mensagem);
  const b = resolverBatalha(config, p, ctx, d, situacao(), {
    tipo: "saque",
    tropas: { infantaria: 200 },
    formacao: null,
  }, SORTEIO_NEUTRO);
  assertEquals(b.relatorio.atacanteVenceu, false);
  assertEquals(b.relatorio.prisioneiros, { infantaria: 10 });
  const ouro = Math.floor(p.atacante.recursos.ouro * 0.05);
  assertEquals(b.relatorio.ouroPremioDefesa, ouro);
  assertEquals(b.defensor.recursos.ouro, d.recursos.ouro + ouro);
  const mortosD = b.relatorio.perdas.defensor.infantaria;
  assertEquals(b.defensor.tropas.infantaria, 2000 - mortosD + 10);
  // o soldado conta na população: os mortos saem dela, os presos passam de um lado para o outro
  assertEquals(b.defensor.populacao, 5000 - mortosD + 10);
  assertEquals(b.atacante.populacao, 2000 - b.relatorio.perdas.atacante.infantaria - 10);
  // os presos não voltam na marcha
  const { marcha } = separarMarcha(config, b, { marchaForcada: false, alvoTreino: false });
  assertEquals(marcha.tropas.infantaria, 200 - b.relatorio.perdas.atacante.infantaria - 10);
});

function invadir(d: EstadoImperio, infantaria: number) {
  const a = imperio("roma", { infantaria }, { provincias: 200, moral: 50 });
  const pedido = { tipo: "invasao" as const, tropas: { infantaria }, formacao: null };
  const p = prepararAtaque(config, a, ctx, d, situacao(), pedido);
  if (!p.ok) throw new Error(p.mensagem);
  return resolverBatalha(config, p, ctx, d, situacao(), pedido, SORTEIO_NEUTRO);
}

Deno.test("invasão pela faixa (decisão 50): uma parte destruída, outra ao atacante, o resto fica; +2 de moral", () => {
  // defensor todo construído e vitória esmagadora: faixa de 15%, 10% dela destruída, 40% ao atacante
  const cheio = imperio("roma", { infantaria: 10 }, { provincias: 200, construcoes: { mercado: 100, fazenda: 100 } });
  const b = invadir(cheio, 3000);
  const g = b.relatorio.ganhos;
  assertEquals([g.provincias, g.provinciasArrasadas, g.provinciasPreservadas], [12, 0, 15]); // faixa de 30
  assertEquals(Object.values(g.construcoesRecebidas).reduce((s, n) => s + n, 0), 12);
  assertEquals(Object.values(g.construcoesDestruidas).reduce((s, n) => s + n, 0), 3);
  assertEquals(b.defensor.provincias, 188); // as destruídas ficam com ele, vazias
  assertEquals(b.defensor.construcoes.mercado + b.defensor.construcoes.fazenda, 200 - 12 - 3);
  assertEquals(b.atacante.provincias, 212);
  assertEquals(b.relatorio.moral.atacante, 2);

  // metade vazia: a parte destruída cresce (15%) e as vazias destruídas são arrasadas
  const meio = imperio("roma", { infantaria: 10 }, { provincias: 200, construcoes: { mercado: 100 } });
  const g2 = invadir(meio, 3000).relatorio.ganhos;
  assertEquals(g2.provincias, 12);
  assertEquals(Object.values(g2.construcoesRecebidas).reduce((s, n) => s + n, 0), 6); // metade das levadas
  assertEquals(Object.values(g2.construcoesDestruidas).reduce((s, n) => s + n, 0) + g2.provinciasArrasadas!, 5);
  assert(g2.provinciasArrasadas! > 0);
});

Deno.test("invasão pela faixa: vitória apertada atinge pouco e quase tudo fica com o defensor", () => {
  const d = imperio("roma", { infantaria: 1000 }, { provincias: 200, construcoes: { mercado: 200 } });
  const b = invadir(d, 2500);
  const r = b.relatorio;
  assert(r.atacanteVenceu && r.razao < 2, `razão ${r.razao}`);
  const faixa = Math.floor(200 * 0.05 * r.razao);
  assertEquals(r.ganhos.provincias, Math.round(faixa * (0.2 + 0.1 * (r.razao - 1))));
  assert(r.ganhos.provinciasPreservadas! > faixa / 2);
});

Deno.test("moral: na virada do dia, abaixo de 60 volta 4, depois do desgaste de −1", () => {
  // dia 5, sem ação militar desde sempre: o desgaste de −1 vale
  const e = { ...imperio("roma", {}), moral: 40, desgasteDia: 5, diaAcaoMilitar: null };
  assertEquals(aplicarDesgaste(config, e, 6).moral, 43);
  assertEquals(aplicarDesgaste(config, { ...e, moral: 58 }, 6).moral, 60);
  assertEquals(aplicarDesgaste(config, { ...e, moral: 70 }, 6).moral, 69);
});

Deno.test("espionagem: erro extra de até 25% e parecer fraco mostra metade, menos para espiões fortes", () => {
  const espiao = imperio("roma", { espioes: 100, infantaria: 100 });
  const alvo = imperio("roma", { infantaria: 500, espioes: 0 });
  const forcas: number[] = [];
  for (let i = 0; i < 40; i++) {
    const r = espionar(config, espiao, ctx, alvo, null, criarSorteio(i));
    if (r.ok && r.relatorio.sucesso) forcas.push(r.relatorio.forcaDefesaEstimada!);
  }
  const min = Math.min(...forcas), max = Math.max(...forcas);
  assert(max / min > 1.3, "o erro extra espalha as estimativas");
  // espião forte (chance acima de 80%) vê a verdade e é avisado do engano
  const forte = espionar(config, espiao, ctx, alvo, null, criarSorteio(1), false, {
    parecendoFraco: true,
    treino: false,
  });
  if (!forte.ok) throw new Error();
  assert(forte.relatorio.chance >= 0.8);
  assertEquals(forte.relatorio.enganoDescoberto, true);
  assertEquals(forte.relatorio.enganado, undefined);
  // espião fraco cai no engano: a força vista é a metade
  const fraco = { ...espiao, tropas: { espioes: 1 } };
  const alvoComEspioes = { ...alvo, tropas: { infantaria: 500, espioes: 5 } };
  let visto = null;
  for (let i = 0; i < 200 && !visto; i++) {
    const r = espionar(config, fraco, ctx, alvoComEspioes, null, criarSorteio(i), false, {
      parecendoFraco: true,
      treino: false,
    });
    if (r.ok && r.relatorio.sucesso) visto = r.relatorio;
  }
  assertEquals(visto?.enganado, true);
  // contra império de treino, nem erro extra nem engano
  const treino = espionar(config, espiao, ctx, alvo, null, criarSorteio(1), false, {
    parecendoFraco: true,
    treino: true,
  });
  if (!treino.ok) throw new Error();
  assertEquals(treino.relatorio.enganado ?? treino.relatorio.enganoDescoberto, undefined);
  assertEquals(treino.relatorio.margemErro! < 0.25, true);
});

Deno.test("parecer fraco gasta 10 de energia e não renova enquanto vale", () => {
  const e = imperio("roma", {});
  const r = parecerFraco(config, e, 0, null);
  if (!r.ok) throw new Error(r.mensagem);
  assertEquals(r.estado.turnos, 90);
  assertEquals(r.horas, 24);
  assertEquals(parecerFraco(config, e, 0, 1000).ok, false);
  assertEquals(parecerFraco(config, { ...e, turnos: 5 }, 0, null).ok, false);
});

Deno.test("entrada tardia: até a metade do round, sem bônus, ouro ou energia extra", () => {
  assertEquals(diaLimiteEntrada(config, 120), 60);
  assertEquals(diaLimiteEntrada(config, 30), 15);
  const r = criarImperio(config, {
    civilizacao: "roma",
    terreno: "planicie",
    horasDesdeInicioRound: 24 * 10,
    diasDoRound: 30,
  });
  if (!r.ok) throw new Error(r.mensagem);
  assertEquals(r.estado.turnos, 100);
  assertEquals(r.estado.recursos.ouro, config.inicio.recursos.ouro);
  assertEquals(r.estado.bonusTardio, false);
  const tarde = criarImperio(config, {
    civilizacao: "roma",
    terreno: "planicie",
    horasDesdeInicioRound: 24 * 16,
    diasDoRound: 30,
  });
  assertEquals(tarde.ok, false);
});
