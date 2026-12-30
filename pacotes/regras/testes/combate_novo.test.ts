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

Deno.test("energia: começa com 100, recupera 15 por hora e o ataque gasta 25 (8 por turno somado ou tirado)", () => {
  assertEquals(config.turnos, { porHora: 15, maximoAcumulado: 100, iniciais: 100 });
  assertEquals(imperio("roma", {}).turnos, 100);
  assertEquals(turnosAtaque(config, "roma"), 25);
  assertEquals(turnosAtaque(config, "mongois"), 17); // 2 turnos no lugar de 3
  const a = imperio("roma", { infantaria: 100 });
  const d = imperio("roma", { infantaria: 10 });
  const r = prepararAtaque(config, a, ctx, d, situacao(), {
    tipo: "saque",
    tropas: { infantaria: 100 },
    formacao: null,
  });
  if (!r.ok) throw new Error(r.mensagem);
  assertEquals(r.turnosGastos, 25);
  assertEquals(r.atacante.turnos, 75);
  assertEquals(r.producao, { ouro: 0, comida: 0, pedra: 0, ferro: 0 }); // a energia não produz
  const montanha = prepararAtaque(config, a, { ...ctx, clima: "montanha" }, d, situacao(), {
    tipo: "saque",
    tropas: { infantaria: 100 },
    formacao: null,
  });
  if (!montanha.ok) throw new Error(montanha.mensagem);
  assertEquals(montanha.turnosGastos, 33);
  const cansado = prepararAtaque(config, { ...a, turnos: 10 }, ctx, d, situacao(), {
    tipo: "saque",
    tropas: { infantaria: 100 },
    formacao: null,
  });
  assertEquals(cansado.ok ? "" : cansado.mensagem, "faltam turnos: o ataque gasta 25, você tem 10");
});

Deno.test("1 ataque sofrido por dia, com a hora em que o alvo volta", () => {
  const a = imperio("roma", { infantaria: 100 });
  const r = prepararAtaque(
    config,
    a,
    ctx,
    imperio("roma", {}),
    situacao({ ataquesSofridosHoje: 1, horasAteAmanha: 5.2 }),
    {
      tipo: "saque",
      tropas: { infantaria: 100 },
      formacao: null,
    },
  );
  assertEquals(r.ok ? "" : r.mensagem, "o alvo já sofreu 1 ataque hoje; volta a ficar disponível em 6 h");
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

Deno.test("invasão toma até 8% e a vitória dá +2 de moral", () => {
  const a = imperio("roma", { infantaria: 3000 }, { provincias: 200, moral: 50 });
  const d = imperio("roma", { infantaria: 10 }, { provincias: 200 });
  const pedido = { tipo: "invasao" as const, tropas: { infantaria: 3000 }, formacao: null };
  const p = prepararAtaque(config, a, ctx, d, situacao(), pedido);
  if (!p.ok) throw new Error(p.mensagem);
  const b = resolverBatalha(config, p, ctx, d, situacao(), pedido, SORTEIO_NEUTRO);
  assertEquals(b.relatorio.ganhos.provincias, 16);
  assertEquals(b.relatorio.moral.atacante, 2);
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

Deno.test("parecer fraco gasta 20 de energia e não renova enquanto vale", () => {
  const e = imperio("roma", {});
  const r = parecerFraco(config, e, 0, null);
  if (!r.ok) throw new Error(r.mensagem);
  assertEquals(r.estado.turnos, 80);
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
