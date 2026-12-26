import { assert, assertEquals } from "@std/assert";
import { TIPO_ESPIAO } from "../src/config.ts";
import { producaoTurno } from "../src/economia.ts";
import { chanceEspionagem, espionar } from "../src/espionagem.ts";
import type { Contexto } from "../src/estado.ts";
import { criarImperio } from "../src/inicio.ts";
import { chanceSabotagem, duracaoSabotagem, sabotar } from "../src/sabotagem.ts";
import type { Sorteio } from "../src/sorteio.ts";
import { config, quase } from "./ajuda.ts";

const c = config();
const ctx: Contexto = { horasDesdeEntrada: 100, medianaProvincias: 20, diaDoRound: 4 };
const novo = (civilizacao: string, espioes: number) => {
  const r = criarImperio(c, { civilizacao, terreno: "planicie", horasDesdeInicioRound: 1 });
  if (!r.ok) throw new Error(r.mensagem);
  r.estado.tropas[TIPO_ESPIAO] = espioes;
  return r.estado;
};
const fixo = (v: number): Sorteio => ({ uniforme: () => v, normal: () => 0 });

Deno.test("sabotagem: chance como a da espionagem, com o peso do defensor da sabotagem", () => {
  const a = novo("roma", 100);
  const d = novo("egito", 100);
  // forças iguais: a / (a + peso × a) = 1 / (1 + peso)
  quase(chanceSabotagem(c, a, d), 1 / (1 + c.espionagem.sabotagem.pesoDefensor));
  assert(chanceSabotagem(c, a, d) < chanceEspionagem(c, a, d));
  assertEquals(chanceSabotagem(c, novo("roma", 0), d), c.espionagem.chanceMin);
});

Deno.test("sabotagem: sucesso dura o config (Pérsia mais) e corta a produção do alvo", () => {
  const r = sabotar(c, novo("roma", 100), ctx, novo("egito", 10), fixo(0));
  if (!r.ok) throw new Error(r.mensagem);
  assert(r.relatorio.sucesso);
  assertEquals(r.turnosGastos, c.acoesTurnos.sabotar);
  assertEquals(r.relatorio.duracaoHoras, c.espionagem.sabotagem.duracaoHoras);
  assertEquals(r.relatorio.espioesPerdidos, 0);
  assertEquals(r.sabotador.tropas[TIPO_ESPIAO], 100);
  quase(
    duracaoSabotagem(c, novo("persia", 1)),
    c.espionagem.sabotagem.duracaoHoras * c.civilizacoes.persia.valores["duracao_sabotagem"],
  );

  const alvo = novo("egito", 0);
  const normal = producaoTurno(c, alvo, ctx).liquida;
  const cortada = producaoTurno(c, alvo, { ...ctx, sabotado: true }).liquida;
  assert(cortada.ouro < normal.ouro);
  assert(cortada.pedra < normal.pedra);
});

Deno.test("sabotagem: a falha perde espiões; sem espiões ou turnos é recusada", () => {
  const r = sabotar(c, novo("roma", 100), ctx, novo("egito", 100), fixo(0.999));
  if (!r.ok) throw new Error(r.mensagem);
  assertEquals(r.relatorio.sucesso, false);
  assertEquals(r.relatorio.duracaoHoras, null);
  assertEquals(r.relatorio.espioesPerdidos, Math.round(100 * c.espionagem.falhaPerdeEspioes));
  assertEquals(r.sabotador.tropas[TIPO_ESPIAO], 100 - r.relatorio.espioesPerdidos);

  const sem = sabotar(c, novo("roma", 0), ctx, novo("egito", 1), fixo(0));
  assertEquals(sem.ok ? null : sem.motivo, "sem_espioes");
  const cansado = novo("roma", 10);
  cansado.turnos = c.acoesTurnos.sabotar - 1;
  const t = sabotar(c, cansado, ctx, novo("egito", 1), fixo(0));
  assertEquals(t.ok ? null : t.motivo, "turnos_insuficientes");
});

Deno.test("espionar e sabotar só no alcance do ataque", () => {
  const eu = novo("roma", 50);
  const longe = novo("egito", 1);
  longe.provincias = eu.provincias * 10;
  const e = espionar(c, eu, ctx, longe, null, fixo(0));
  const s = sabotar(c, eu, ctx, longe, fixo(0));
  assertEquals([e.ok ? "" : e.motivo, s.ok ? "" : s.motivo], ["fora_do_alcance", "fora_do_alcance"]);
  assert(sabotar(c, eu, ctx, novo("egito", 1), fixo(0)).ok);
});
