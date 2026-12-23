import { assert, assertEquals } from "@std/assert";
import { TIPO_ESPIAO } from "../src/config.ts";
import { chanceEspionagem, espionar, margemErro } from "../src/espionagem.ts";
import type { EstadoImperio } from "../src/estado.ts";
import type { Sorteio } from "../src/sorteio.ts";
import { custoTregua, iniciarTregua, type SituacaoTregua } from "../src/tregua.ts";
import { configSimulador, quase } from "./ajuda.ts";
import { REF } from "./referencia.ts";

// regras da muralha fora do simulador desligadas (ver muralha.test.ts)
const c = configSimulador();

/** Sorteio que devolve os números dados, na ordem (os mesmos que o simulador recebeu). */
function sequencia(valores: number[]): Sorteio {
  const fila = [...valores];
  return {
    uniforme: () => {
      const v = fila.shift();
      if (v === undefined) throw new Error("sorteio esgotado");
      return v;
    },
    normal: () => 0,
  };
}

Deno.test(`espionagem igual ao simulador (${REF.espionagem.length} casos)`, () => {
  let sucessos = 0;
  for (const [n, caso] of REF.espionagem.entries()) {
    const rotulo = `caso ${n}`;
    const esp = caso.esperado;
    quase(chanceEspionagem(c, caso.espiao, caso.alvo), esp.chance, `${rotulo} chance`);
    const r = espionar(c, caso.espiao, caso.contexto, caso.alvo, caso.formacaoDefesa, sequencia(caso.sorteio));
    if (!r.ok) throw new Error(`${rotulo}: recusado (${r.mensagem})`);
    const rel = r.relatorio;
    assertEquals(rel.sucesso, esp.sucesso, `${rotulo} sucesso`);
    for (const k of ["turnos", "prestigio", "moral"] as const) quase(r.espiao[k], esp.espiao[k], `${rotulo} ${k}`);
    for (const [k, v] of Object.entries(esp.espiao.recursos)) {
      quase(r.espiao.recursos[k as keyof typeof r.espiao.recursos], v, `${rotulo} ${k}`);
    }
    // o simulador perde espiões fracionários; aqui a perda é arredondada
    assert(Math.abs(r.espiao.tropas[TIPO_ESPIAO] - esp.espiao.tropas[TIPO_ESPIAO]) <= 0.5 + 1e-9, `${rotulo} espiões`);
    if (esp.sucesso) {
      sucessos++;
      quase(rel.forcaDefesaEstimada!, esp.forcaDefesa!, `${rotulo} força estimada`);
      for (const [t, v] of Object.entries(esp.composicao!)) quase(rel.composicao![t], v, `${rotulo} composição ${t}`);
      assertEquals(rel.formacaoDefesa, esp.formacaoVista, `${rotulo} formação vista`);
      assertEquals(rel.margemErro, margemErro(c, esp.chance));
    } else {
      assertEquals(rel.forcaDefesaEstimada, null);
      assertEquals(rel.composicao, null);
    }
  }
  assert(sucessos > 15 && sucessos < REF.espionagem.length - 15, `sucessos: ${sucessos}`);
});

Deno.test("espionagem: margem de erro, emboscada escondida e recusas", () => {
  quase(margemErro(c, 0.3), c.espionagem.margem.apertado);
  quase(margemErro(c, c.espionagem.chanceMax), c.espionagem.margem.folgado);
  quase(margemErro(c, 0.725), (c.espionagem.margem.apertado + c.espionagem.margem.folgado) / 2);

  const caso = REF.espionagem[0];
  const semEspioes = { ...caso.espiao, tropas: { ...caso.espiao.tropas, [TIPO_ESPIAO]: 0 } };
  const r1 = espionar(c, semEspioes, caso.contexto, caso.alvo, null, sequencia([0, 0]));
  assert(!r1.ok && r1.motivo === "sem_espioes");
  const r2 = espionar(c, { ...caso.espiao, turnos: 0 }, caso.contexto, caso.alvo, null, sequencia([0, 0]));
  assert(!r2.ok && r2.motivo === "turnos_insuficientes");

  // com chance baixa, a emboscada aparece como "nenhuma"; com chance alta, aparece
  const comEspioes = (e: EstadoImperio, n: number) => ({ ...e, tropas: { ...e.tropas, [TIPO_ESPIAO]: n } });
  const alvo = comEspioes(caso.alvo, 100);
  const baixa = espionar(c, comEspioes(caso.espiao, 100), caso.contexto, alvo, "emboscada", sequencia([0, 0.5]));
  const alta = espionar(c, comEspioes(caso.espiao, 1e6), caso.contexto, alvo, "emboscada", sequencia([0, 0.5]));
  assert(baixa.ok && alta.ok);
  assert(baixa.relatorio.chance <= 0.8 && alta.relatorio.chance > 0.8);
  assertEquals(baixa.relatorio.formacaoDefesa, null);
  assertEquals(alta.relatorio.formacaoDefesa, "emboscada");
});

Deno.test(`custo da trégua igual ao simulador (${REF.tregua.length} casos)`, () => {
  for (const caso of REF.tregua) {
    const custo = custoTregua(c, caso.estado);
    quase(custo.ouro, caso.ouro);
    quase(custo.comida, caso.comida);
  }
});

Deno.test("trégua: proteção, recarga, limite por dia e custo", () => {
  const e = REF.tregua[0].estado;
  const livre: SituacaoTregua = { protegido: false, emTregua: false, horasDesdeFimUltima: null, treguasHoje: 0 };
  const motivo = (s: Partial<SituacaoTregua>, estado = e) => {
    const r = iniciarTregua(c, estado, { ...livre, ...s });
    return r.ok ? "ok" : r.motivo;
  };
  assertEquals(motivo({}), "ok");
  assertEquals(motivo({ protegido: true }), "protegido");
  assertEquals(motivo({ emTregua: true }), "em_tregua");
  assertEquals(motivo({ treguasHoje: c.tregua.usosPorDia }), "limite_diario");
  assertEquals(motivo({ horasDesdeFimUltima: c.tregua.recargaHoras - 1 }), "recarga");
  assertEquals(motivo({ horasDesdeFimUltima: c.tregua.recargaHoras }), "ok");
  assertEquals(motivo({}, { ...e, recursos: { ...e.recursos, ouro: 10 } }), "ouro_insuficiente");
  assertEquals(motivo({}, { ...e, recursos: { ...e.recursos, comida: 0 } }), "comida_insuficiente");
  const r = iniciarTregua(c, e, livre);
  assert(r.ok);
  assertEquals(r.duracaoHoras, c.tregua.duracaoHoras);
  quase(r.estado.recursos.ouro, e.recursos.ouro - r.custo.ouro);
  quase(r.estado.recursos.comida, e.recursos.comida - r.custo.comida);
  assertEquals(r.estado.turnos, e.turnos); // trégua não gasta turnos
});
