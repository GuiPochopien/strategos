import { assert, assertEquals, assertNotEquals } from "@std/assert";
import {
  type AtaquePreparado,
  espacosPredefinicao,
  forcaAtaqueEstimada,
  formacaoAutomatica,
  formacaoDaCivilizacao,
  formacoesDisponiveis,
  minutosDeRetorno,
  type PedidoAtaque,
  prepararAtaque,
  type RecusaAtaque,
  requisitosAtendidos,
  resolverBatalha,
  separarMarcha,
  type SituacaoAtaque,
  tropasDaCivilizacao,
  tropasQueDefendem,
  validarPredefinicao,
} from "../src/combate.ts";
import { manutencao, provinciasLivres } from "../src/economia.ts";
import { encerraAoEspionar } from "../src/espionagem.ts";
import { soldados } from "../src/acoes.ts";
import { forcaExercito } from "../src/ranking.ts";
import type { Contexto, EstadoImperio } from "../src/estado.ts";
import { criarSorteio, SORTEIO_NEUTRO } from "../src/sorteio.ts";
import { configJogo, configJogoComFormacoesGerais, configSimulador, quase } from "./ajuda.ts";
import { type CasoBatalha, REF } from "./referencia.ts";

// regras da muralha fora do simulador desligadas (ver muralha.test.ts)
const c = configSimulador();

function preparar(caso: Omit<CasoBatalha, "esperado">): AtaquePreparado {
  const r = prepararAtaque(c, caso.atacante, caso.contexto, caso.defensor, caso.situacao, caso.pedido);
  if (!r.ok) throw new Error(`recusado: ${r.motivo} (${r.mensagem})`);
  return r;
}

function atacar(caso: Omit<CasoBatalha, "esperado">, sorteio = SORTEIO_NEUTRO) {
  return resolverBatalha(c, preparar(caso), caso.contexto, caso.defensor, caso.situacao, caso.pedido, sorteio);
}

function conferirLado(real: EstadoImperio, esperado: EstadoImperio, rotulo: string) {
  for (const k of ["provincias", "provinciasMax", "populacao", "moral", "turnos", "muralha"] as const) {
    quase(real[k], esperado[k], `${rotulo} ${k}`);
  }
  for (const [k, v] of Object.entries(esperado.recursos)) {
    quase(real.recursos[k as keyof typeof real.recursos], v, `${rotulo} ${k}`);
  }
  // O simulador guarda tropas fracionárias; aqui as perdas são arredondadas por tipo.
  for (const [k, v] of Object.entries(esperado.tropas)) {
    const diferenca = Math.abs((real.tropas[k] ?? 0) - v);
    if (diferenca > 0.5 + 1e-6) throw new Error(`${rotulo} tropas ${k}: esperado ${v}, obtido ${real.tropas[k]}`);
  }
  assertEquals(real.diaAcaoMilitar, esperado.diaAcaoMilitar, `${rotulo} diaAcaoMilitar`);
}

Deno.test(`batalhas sem ruído iguais ao simulador (${REF.batalhas.length} casos)`, () => {
  let vitorias = 0, invasoes = 0;
  for (const [n, caso] of REF.batalhas.entries()) {
    const rotulo = `caso ${n}`;
    const r = atacar(caso);
    const esp = caso.esperado;
    quase(r.relatorio.razao, esp.razao, `${rotulo} R`);
    assertEquals(r.relatorio.atacanteVenceu, esp.venceu, `${rotulo} vitória`);
    conferirLado(r.atacante, esp.atacante, `${rotulo} atacante`);
    conferirLado(r.defensor, esp.defensor, `${rotulo} defensor`);

    // Prestígio: o R do prêmio de vitória é limitado (decisão provisória); o simulador não limita.
    const excesso = esp.venceu ? c.prestigio.vitoriaPorR * Math.max(0, esp.razao - c.prestigio.vitoriaRMaximo) : 0;
    quase(r.atacante.prestigio, esp.atacante.prestigio - excesso, `${rotulo} prestígio atacante`);
    quase(r.defensor.prestigio, esp.defensor.prestigio, `${rotulo} prestígio defensor`);

    // Construções: o defensor perde como no simulador (±1 pelo arredondamento); metade passa ao atacante.
    for (const [tipo, v] of Object.entries(esp.defensor.construcoes)) {
      assert(Math.abs((r.defensor.construcoes[tipo] ?? 0) - v) <= 1, `${rotulo} construção ${tipo} do defensor`);
    }
    assert(provinciasLivres(r.defensor) >= 0, `${rotulo} construções além das províncias`);
    for (const [tipo, v] of Object.entries(esp.atacante.construcoes)) {
      assertEquals(r.atacante.construcoes[tipo] - (r.relatorio.ganhos.construcoesRecebidas[tipo] ?? 0), v);
    }
    for (const lado of ["atacante", "defensor"] as const) {
      quase(r.elo[lado].elo, esp.elo[lado].elo, `${rotulo} elo ${lado}`);
      assertEquals(r.elo[lado].batalhas, esp.elo[lado].batalhas);
    }
    if (esp.venceu) vitorias++;
    if (esp.venceu && caso.pedido.tipo === "invasao") invasoes++;
  }
  // os casos cobrem vitórias, derrotas e invasões com ganho
  assert(vitorias > 20 && vitorias < REF.batalhas.length - 20, `vitórias: ${vitorias}`);
  assert(invasoes > 10, `invasões vitoriosas: ${invasoes}`);
});

// --- casos montados à mão ---

function imperio(civilizacao: string, extra: Partial<EstadoImperio> = {}): EstadoImperio {
  return {
    civilizacao,
    terreno: "floresta",
    provincias: 100,
    provinciasMax: 100,
    recursos: { ouro: 20000, comida: 5000, pedra: 1000, ferro: 1000 },
    populacao: 2000,
    moral: 80,
    prestigio: 100,
    construcoes: { mercado: 30, fazenda: 20, mina: 10, casa: 10 },
    tropas: { infantaria: 200, lanceiros: 100, arqueiros: 100, cavalaria: 50, cerco: 0, espioes: 20 },
    turnos: 50,
    bonusTardio: false,
    muralha: 5,
    desgasteDia: 5,
    diaAcaoMilitar: null,
    exercicios: null,
    ...extra,
  };
}

const CTX: Contexto = { horasDesdeEntrada: 120, medianaProvincias: 100, diaDoRound: 5 };

function situacao(extra: Partial<SituacaoAtaque> = {}): SituacaoAtaque {
  return {
    formacaoDefesa: "muralha_de_escudos",
    atacanteEspionouAlvo: true,
    defensorEspionouAtacante: false,
    horasDesdeAtaqueAoDefensor: null,
    horasDesdeInvasaoAoAlvo: null,
    ataquesSofridosHoje: 0,
    atacanteProtegido: false,
    atacanteEmTregua: false,
    defensorProtegido: false,
    defensorEmTregua: false,
    elo: { atacante: { elo: 1200, batalhas: 0 }, defensor: { elo: 1200, batalhas: 0 } },
    ...extra,
  };
}

function caso(
  atacante: EstadoImperio,
  defensor: EstadoImperio,
  pedido: Partial<PedidoAtaque> = {},
  sit: Partial<SituacaoAtaque> = {},
) {
  return {
    atacante,
    defensor,
    contexto: CTX,
    pedido: { tipo: "invasao" as const, tropas: { infantaria: 200, arqueiros: 100 }, formacao: "cunha", ...pedido },
    situacao: situacao(sit),
  };
}

function recusa(cs: ReturnType<typeof caso>): RecusaAtaque {
  const r = prepararAtaque(c, cs.atacante, cs.contexto, cs.defensor, cs.situacao, cs.pedido);
  assert(!r.ok, "deveria ser recusado");
  return r;
}

Deno.test("ataque recusado: pedido, alvo, proteção, trégua e limites", () => {
  const a = imperio("roma"), d = imperio("egito");
  const motivo = (p: Partial<PedidoAtaque>, s: Partial<SituacaoAtaque> = {}, alvo = d, atk = a) =>
    recusa(caso(atk, alvo, p, s)).motivo;
  assertEquals(motivo({ tropas: { espioes: 5 } }), "pedido_invalido");
  assertEquals(motivo({ tropas: { infantaria: 0 } }), "pedido_invalido");
  assertEquals(motivo({ tropas: { infantaria: 1.5 } }), "pedido_invalido");
  assertEquals(motivo({ tropas: { infantaria: 201 } }), "tropas_insuficientes");
  assertEquals(motivo({ tipo: "cerco" as "saque" }), "pedido_invalido");
  assertEquals(motivo({ formacao: "falange" }), "formacao_indisponivel"); // é da Macedônia
  assertEquals(motivo({ formacao: "emboscada" }), "formacao_indisponivel"); // só defesa
  // decisão 50: em trégua pode atacar (a trégua acaba); sem essa regra, recusa
  const semEncerrar = { ...c, tregua: { ...c.tregua, atacarEncerra: false } };
  const cs = caso(a, d, {}, { atacanteEmTregua: true });
  const r = prepararAtaque(semEncerrar, cs.atacante, cs.contexto, cs.defensor, cs.situacao, cs.pedido);
  assertEquals(r.ok ? null : r.motivo, "em_tregua");
  assertEquals(motivo({}, { defensorProtegido: true }), "alvo_protegido");
  assertEquals(motivo({}, { defensorEmTregua: true }), "alvo_em_tregua");
  assertEquals(motivo({}, {}, imperio("egito", { provincias: 49 })), "fora_do_alcance");
  assertEquals(motivo({}, {}, imperio("egito", { provincias: 201, provinciasMax: 201 })), "fora_do_alcance");
  assertEquals(motivo({}, { ataquesSofridosHoje: 3 }), "alvo_atacado_demais");
  assertEquals(motivo({}, { horasDesdeInvasaoAoAlvo: 23 }), "invasao_recente");
  assertEquals(motivo({}, {}, d, imperio("roma", { turnos: 2 })), "turnos_insuficientes");
  assertEquals(
    motivo(
      { formacao: "cunha" },
      {},
      d,
      imperio("roma", { recursos: { ouro: 100, comida: 5000, pedra: 0, ferro: 0 } }),
    ),
    "ouro_insuficiente",
  );
  assertEquals(
    motivo(
      { formacao: null },
      {},
      d,
      // só mercados (sem fazendas nem província livre): os turnos da marcha consomem a comida que havia
      imperio("roma", { construcoes: { mercado: 100 }, recursos: { ouro: 100, comida: 10, pedra: 0, ferro: 0 } }),
    ),
    "comida_insuficiente",
  );
  // saque logo depois de invadir é permitido; invasão depois de 24 h também
  assert(
    prepararAtaque(c, a, CTX, d, situacao({ horasDesdeInvasaoAoAlvo: 1 }), { ...caso(a, d).pedido, tipo: "saque" }).ok,
  );
  assert(prepararAtaque(c, a, CTX, d, situacao({ horasDesdeInvasaoAoAlvo: 24 }), caso(a, d).pedido).ok);
});

Deno.test("prévia do ataque: custo e turnos, sem depender da força do alvo", () => {
  const a = imperio("mongois");
  const fraco = imperio("egito", { tropas: { infantaria: 1 } });
  const forte = imperio("egito", { tropas: { infantaria: 5000, cavalaria: 900 }, muralha: 20 });
  const p1 = preparar(caso(a, fraco));
  const p2 = preparar(caso(a, forte));
  assertEquals(p1, p2);
  assertEquals(p1.turnosGastos, 2); // Mongóis atacam com 2 turnos
  assertEquals(p1.custo.ouro, 5 * 300); // cunha: 5 de ouro por soldado enviado
  quase(p1.custo.comida, 0.2 * 300);
  assertEquals(p1.atacante.turnos, a.turnos - 2);
  assertEquals(p1.encerraProtecao, false);
  assertEquals(preparar(caso(a, fraco, {}, { atacanteProtegido: true })).encerraProtecao, true);
  // decisão 50: os impérios de treino simulam jogadores, então atacar um também encerra a proteção
  assertEquals(
    preparar(caso(a, fraco, {}, { atacanteProtegido: true, defensorTreino: true })).encerraProtecao,
    true,
  );
  const emTregua = preparar(caso(a, fraco, {}, { atacanteEmTregua: true }));
  assertEquals([emTregua.encerraTregua, p1.encerraTregua], [true, false]);
  assertEquals(preparar(caso(imperio("roma"), fraco)).turnosGastos, c.acoesTurnos.atacar);
});

Deno.test("formações disponíveis por civilização e papel", () => {
  assertEquals(formacoesDisponiveis(c, "macedonia", "ataque").sort(), [
    "cunha",
    "falange",
    "flanco",
    "muralha_de_escudos",
  ]);
  assertEquals(formacoesDisponiveis(c, "roma", "defesa").sort(), ["emboscada", "muralha_de_escudos", "testudo"]);
  assertEquals(formacoesDisponiveis(c, "persia", "ataque").includes("imortais"), true);
  assertEquals(formacoesDisponiveis(c, "bizancio", "defesa").includes("fogo_grego"), true);
});

Deno.test("cavalaria atacando em planície e carros de guerra", () => {
  const so = (civ: string, tropas: Record<string, number>, formacao: string | null, terreno: string) =>
    atacar(caso(imperio(civ), imperio("roma", { terreno }), { tropas, formacao })).relatorio.forcaAtaque;
  quase(
    so("roma", { cavalaria: 50 }, null, "planicie") / so("roma", { cavalaria: 50 }, null, "floresta"),
    c.combate.cavalariaAtacandoEmPlanicie,
  );
  quase(
    so("egito", { arqueiros: 100 }, "carros_de_guerra", "planicie") / so("egito", { arqueiros: 100 }, null, "planicie"),
    c.formacoes["carros_de_guerra"].efeitos["arqueiros_em_planicie"],
  );
});

Deno.test("invasão: metade das construções tomadas é destruída e o defensor guarda o mínimo", () => {
  const a = imperio("roma", { tropas: { infantaria: 200, arqueiros: 100 } });
  const d = imperio("egito", {
    tropas: { infantaria: 10 },
    construcoes: { mercado: 50, fazenda: 30, mina: 10, casa: 10 },
  });
  const r = atacar(caso(a, d));
  assert(r.relatorio.atacanteVenceu);
  const k = r.relatorio.ganhos.provincias;
  assertEquals(k, Math.floor(100 * c.combate.invasao.max)); // R alto: ganho no máximo
  assertEquals(r.defensor.provincias, 100 - k);
  assertEquals(r.atacante.provincias, 100 + k);
  assertEquals(provinciasLivres(r.defensor), 0); // estava todo construído
  for (const tipo of Object.keys(d.construcoes)) {
    const perdidas = d.construcoes[tipo] - r.defensor.construcoes[tipo];
    const recebidas = r.relatorio.ganhos.construcoesRecebidas[tipo] ?? 0;
    const destruidas = r.relatorio.ganhos.construcoesDestruidas[tipo] ?? 0;
    assertEquals(perdidas, recebidas + destruidas);
    assertEquals(recebidas, Math.floor(perdidas * (1 - c.combate.invasao.construcoesDestruidas)));
    assertEquals(r.atacante.construcoes[tipo], a.construcoes[tipo] + recebidas);
  }
  // alvo pequeno: não fica com menos que o mínimo de províncias
  const pequeno = imperio("egito", { provincias: 60, provinciasMax: 60, tropas: {}, construcoes: {} });
  const r2 = atacar(caso(imperio("roma", { provincias: 60 }), pequeno));
  assertEquals(r2.defensor.provincias, 60 - Math.floor(60 * c.combate.invasao.max));
  const minimo = imperio("egito", { provincias: 11, provinciasMax: 11, tropas: {}, construcoes: {} });
  const r3 = atacar(caso(imperio("roma", { provincias: 15 }), minimo));
  assertEquals(r3.defensor.provincias, c.combate.invasao.provinciasMinimasDefensor);
});

Deno.test("alvo sem soldados: vitória, prestígio limitado e ganhos reduzidos", () => {
  const vazio = imperio("egito", { tropas: { espioes: 5 } });
  const r = atacar(caso(imperio("roma"), vazio, { tipo: "saque" }));
  assert(r.relatorio.atacanteVenceu);
  assertEquals(r.relatorio.prestigio.atacante, c.prestigio.vitoriaPorR * c.prestigio.vitoriaRMaximo);
  quase(r.relatorio.ganhos.ouro, vazio.recursos.ouro * c.combate.saque.max);
  assertEquals(r.defensor.tropas.espioes, 5); // espiões não lutam
  // alvo atacado há pouco: metade; alvo com bônus tardio: fator do config
  const metade = atacar(caso(imperio("roma"), vazio, { tipo: "saque" }, { horasDesdeAtaqueAoDefensor: 2 }));
  quase(metade.relatorio.ganhos.ouro, r.relatorio.ganhos.ouro / 2);
  const tardio = atacar(caso(imperio("roma"), { ...vazio, bonusTardio: true }, { tipo: "saque" }));
  quase(tardio.relatorio.ganhos.ouro, r.relatorio.ganhos.ouro * c.combate.ganhosContraBonusTardio);
});

Deno.test("imortais reduzem as perdas; fogo grego destrói parte do cerco", () => {
  const forte = imperio("roma", { tropas: { infantaria: 2000, lanceiros: 800 }, muralha: 20 });
  const comImortais = atacar(caso(imperio("persia"), forte, { tropas: { infantaria: 200 }, formacao: "imortais" }));
  const sem = atacar(caso(imperio("persia"), forte, { tropas: { infantaria: 200 }, formacao: null }));
  assert(!sem.relatorio.atacanteVenceu);
  assert(comImortais.relatorio.perdas.atacante.infantaria < sem.relatorio.perdas.atacante.infantaria);

  const a = imperio("roma", { tropas: { infantaria: 200, cerco: 40 } });
  const r = atacar(
    caso(a, imperio("bizancio"), { tropas: { infantaria: 200, cerco: 40 }, formacao: null }, {
      formacaoDefesa: "fogo_grego",
    }),
  );
  assert(
    r.relatorio.perdas.atacante.cerco >= Math.round(40 * c.formacoes["fogo_grego"].efeitos["destroi_cerco_inimigo"]),
  );
  assertEquals(r.atacante.tropas.cerco, 40 - r.relatorio.perdas.atacante.cerco);
  // formação de defesa que não é da civilização do defensor é ignorada
  const outra = atacar(caso(imperio("roma"), imperio("egito"), {}, { formacaoDefesa: "testudo" }));
  assertEquals(outra.relatorio.formacaoDefesa, null);
});

Deno.test("sorteio: mesma semente, mesmo resultado; o ruído fica perto da batalha sem ruído", () => {
  const cs = caso(imperio("roma"), imperio("egito"));
  const neutro = atacar(cs).relatorio.razao;
  assertEquals(atacar(cs, criarSorteio(42)), atacar(cs, criarSorteio(42)));
  assertNotEquals(atacar(cs, criarSorteio(42)).relatorio.razao, atacar(cs, criarSorteio(43)).relatorio.razao);
  const rs = Array.from({ length: 400 }, (_, i) => atacar(cs, criarSorteio(i)).relatorio.razao / neutro);
  const media = rs.reduce((s, x) => s + x, 0) / rs.length;
  quase(media, 1, "média do ruído", 0.02);
  // cada fator por tipo fica dentro do corte; o geral raramente passa de 4 desvios
  const limite = (1 + c.combate.ruidoPorTipo.corte) * (1 + 4 * c.combate.ruidoGeral.desvio);
  assert(rs.every((x) => x < limite * limite && x > 1 / (limite * limite)));

  const s = criarSorteio(7);
  const xs = Array.from({ length: 20000 }, () => s.normal(1));
  const m = xs.reduce((a, b) => a + b, 0) / xs.length;
  const dp = Math.sqrt(xs.reduce((a, b) => a + (b - m) ** 2, 0) / xs.length);
  quase(m, 0, "média normal", 0.03);
  quase(dp, 1, "desvio normal", 0.03);
});

Deno.test("força estimada do ataque: igual à da batalha quando o atacante sabe a composição", () => {
  let conferidos = 0;
  for (const [n, caso] of REF.batalhas.entries()) {
    // O terreno do alvo não é público (sem bônus de planície na estimativa); o fogo grego e a
    // retirada fingida dependem do que o atacante não sabe.
    if (caso.defensor.terreno === "planicie" || caso.situacao.formacaoDefesa === "fogo_grego") continue;
    if (caso.situacao.defensorEspionouAtacante) continue;
    const preparado = preparar(caso);
    const tipos = Object.keys(c.tropas).filter((t) => t !== "espioes");
    const total = tipos.reduce((s, t) => s + (caso.defensor.tropas[t] ?? 0), 0);
    const composicao = Object.fromEntries(
      tipos.map((t) => [t, total > 0 ? (caso.defensor.tropas[t] ?? 0) / total : 0]),
    );
    const estimada = forcaAtaqueEstimada(
      c,
      preparado,
      caso.pedido.formacao,
      composicao,
      caso.situacao.atacanteEspionouAlvo,
    );
    quase(estimada, atacar(caso).relatorio.forcaAtaque, `caso ${n}`);
    conferidos++;
  }
  assert(conferidos > 20, `poucos casos conferidos: ${conferidos}`);
});

Deno.test("força estimada do ataque: sem relatório, vantagem neutra; espionar conta", () => {
  const caso = REF.batalhas.find((b) => b.pedido.formacao === null && b.defensor.terreno !== "planicie")!;
  const preparado = preparar(caso);
  const semRelatorio = forcaAtaqueEstimada(c, preparado, null, null, false);
  assert(semRelatorio > 0);
  // Espionar antes deixa a estimativa maior (sem espionagem o ataque perde força pelo config).
  const espionado = forcaAtaqueEstimada(c, preparado, null, null, true);
  quase(semRelatorio, espionado * c.combate.infoSemEspionagem, "info sem espionagem");
});

Deno.test("estratagemas no ataque: marcha forçada gasta menos turnos; fortificar só soma na batalha", () => {
  const a = imperio("roma"), d = imperio("egito");
  const normal = prepararAtaque(c, a, CTX, d, situacao(), caso(a, d).pedido);
  const marcha = prepararAtaque(c, a, CTX, d, situacao({ marchaForcada: true }), caso(a, d).pedido);
  assert(normal.ok && marcha.ok);
  assertEquals(marcha.turnosGastos, normal.turnosGastos + c.estratagemas.marchaForcadaTurnos);

  const cs = caso(a, d);
  const p = preparar(cs);
  const semForte = resolverBatalha(c, p, CTX, d, cs.situacao, cs.pedido, SORTEIO_NEUTRO);
  const forte = resolverBatalha(c, p, CTX, d, situacao({ muralhaTemporariaDefensor: 3 }), cs.pedido, SORTEIO_NEUTRO);
  assert(forte.relatorio.forcaDefesa > semForte.relatorio.forcaDefesa);
  assertEquals(forte.defensor.muralha, semForte.defensor.muralha);
});

Deno.test("espionar ou sabotar encerra a proteção e a trégua de quem age, menos contra treino", () => {
  const ambos = { protegido: true, emTregua: true };
  assertEquals(encerraAoEspionar(c, ambos, false), { protecao: true, tregua: true });
  assertEquals(encerraAoEspionar(c, ambos, true), { protecao: true, tregua: true }); // decisão 50: treino simula jogador
  const semTreino = { ...c, espionagem: { ...c.espionagem, valeContraTreino: false } };
  assertEquals(encerraAoEspionar(semTreino, ambos, true), { protecao: false, tregua: false });
  assertEquals(encerraAoEspionar(c, { protegido: false, emTregua: true }, false), { protecao: false, tregua: true });
  const desligado = { ...c, espionagem: { ...c.espionagem, encerraProtecaoETregua: false } };
  assertEquals(encerraAoEspionar(desligado, ambos, false), { protecao: false, tregua: false });
});

Deno.test("volta das tropas: o mais lento manda; marcha forçada e treino encurtam", () => {
  const sem = { marchaForcada: false, alvoTreino: false };
  assertEquals(minutosDeRetorno(c, { cavalaria: 50 }, sem), 10);
  assertEquals(minutosDeRetorno(c, { cavalaria: 50, infantaria: 1 }, sem), 20);
  assertEquals(minutosDeRetorno(c, { cavalaria: 50, cerco: 2, arqueiros: 0 }, sem), 40);
  assertEquals(minutosDeRetorno(c, { cavalaria: 50, cerco: 0 }, sem), 10); // zero não conta
  assertEquals(minutosDeRetorno(c, { infantaria: 10 }, { marchaForcada: true, alvoTreino: false }), 15);
  assertEquals(minutosDeRetorno(c, { infantaria: 10 }, { marchaForcada: false, alvoTreino: true }), 10);
  assertEquals(minutosDeRetorno(c, { infantaria: 10 }, { marchaForcada: true, alvoTreino: true }), 7.5);
});

Deno.test("volta das tropas: sobreviventes e saque saem do império e voltam em marcha", () => {
  const a = imperio("roma"), d = imperio("egito", { tropas: { infantaria: 20 } });
  const cs = caso(a, d, { tipo: "saque" });
  const b = atacar(cs);
  assert(b.relatorio.atacanteVenceu, "o caso deveria vencer");
  const { atacante, marcha } = separarMarcha(c, b, { marchaForcada: false, alvoTreino: false });
  for (const [tipo, n] of Object.entries(b.relatorio.enviadas)) {
    const vivos = n - (b.relatorio.perdas.atacante[tipo] ?? 0);
    assertEquals(marcha.tropas[tipo] ?? 0, vivos);
    assertEquals(atacante.tropas[tipo], b.atacante.tropas[tipo] - vivos); // em casa, só o que não foi
    assertEquals(atacante.tropas[tipo], a.tropas[tipo] - n);
  }
  assert(marcha.saque.ouro > 0);
  for (const rec of ["ouro", "comida", "pedra", "ferro"] as const) {
    quase(marcha.saque[rec], b.relatorio.ganhos[rec]);
    quase(atacante.recursos[rec], b.atacante.recursos[rec] - b.relatorio.ganhos[rec]); // o saque chega depois
  }
  assertEquals(marcha.minutos, 20);
  assertEquals(atacante.provincias, b.atacante.provincias);
});

Deno.test("tropas em marcha pagam manutenção, contam no limite do exército e no ranking", () => {
  const a = imperio("roma");
  const fora = { ...a, tropas: { ...a.tropas, infantaria: 0 }, tropasFora: { infantaria: a.tropas.infantaria } };
  assertEquals(manutencao(c, fora).tropas, manutencao(c, a).tropas);
  assertEquals(soldados(fora), soldados(a));
  assertEquals(forcaExercito(c, fora), forcaExercito(c, a));
});

Deno.test("formações com requisitos: só valem com a fração mínima de cada tropa (decisão 31)", () => {
  const cj = configJogoComFormacoesGerais();
  const a = imperio("roma");
  const d = imperio("egito");
  // cunha pede 30% de cavalaria: sem cavalaria é recusada
  const sem = prepararAtaque(cj, a, CTX, d, situacao(), {
    tipo: "saque",
    tropas: { infantaria: 100 },
    formacao: "cunha",
  });
  assert(!sem.ok);
  assertEquals(sem.motivo, "formacao_indisponivel");
  assert(
    prepararAtaque(cj, a, CTX, d, situacao(), {
      tipo: "saque",
      tropas: { infantaria: 70, cavalaria: 30 },
      formacao: "cunha",
    }).ok,
  );
  assert(requisitosAtendidos(cj, "testudo", { infantaria: 60, arqueiros: 40 }));
  assert(!requisitosAtendidos(cj, "testudo", { infantaria: 59, arqueiros: 41 }));
});

Deno.test("predefinição de defesa: só as tropas dela lutam e morrem; as outras ficam intactas", () => {
  const a = imperio("roma");
  const d = imperio("egito");
  const pedido: PedidoAtaque = { tipo: "saque", tropas: { infantaria: 200, cavalaria: 50 }, formacao: null };
  const p = prepararAtaque(c, a, CTX, d, situacao({ formacaoDefesa: null }), pedido);
  assert(p.ok);
  const parcial = resolverBatalha(
    c,
    p,
    CTX,
    d,
    situacao({ formacaoDefesa: null, tropasDefesa: { lanceiros: 100 } }),
    pedido,
    SORTEIO_NEUTRO,
  );
  assertEquals(parcial.defensor.tropas.infantaria, 200); // não lutou
  assertEquals(parcial.defensor.tropas.arqueiros, 100);
  assert(parcial.defensor.tropas.lanceiros < 100);
  const todas = resolverBatalha(c, p, CTX, d, situacao({ formacaoDefesa: null }), pedido, SORTEIO_NEUTRO);
  assert(todas.defensor.tropas.infantaria < 200);
  assert(todas.relatorio.forcaDefesa > parcial.relatorio.forcaDefesa);
  // a formação de defesa não vale se as tropas que defendem não atendem aos requisitos dela
  assertEquals(tropasQueDefendem(c, d, { infantaria: 500 }).infantaria, 200);
});

Deno.test("validar predefinição: formação da civilização, papel, posição, requisitos e tropas", () => {
  const cj = configJogo();
  assertEquals(formacaoDaCivilizacao(cj, "roma", "defesa"), "testudo");
  assertEquals(formacaoDaCivilizacao(cj, "roma", "ataque"), null); // a testudo só defende
  assertEquals(formacaoDaCivilizacao(cj, "cartago", "ataque"), "mercenarios");
  const ok = {
    nome: "Muralha",
    papel: "defesa" as const,
    tropas: { infantaria: 60, arqueiros: 40 },
    formacao: "testudo",
  };
  assertEquals(validarPredefinicao(cj, "roma", 0, ok), null);
  assertEquals(validarPredefinicao(cj, "roma", 1, { ...ok, formacao: null }), null);
  assert(validarPredefinicao(cj, "roma", 0, { ...ok, tropas: { infantaria: 10, arqueiros: 40 } })); // < 60%
  assertEquals(validarPredefinicao(cj, "roma", 1, { ...ok, papel: "ataque", formacao: null }), null);
  assert(validarPredefinicao(cj, "roma", 1, { ...ok, papel: "ataque", formacao: "mercenarios" })); // de outra
  assertEquals(validarPredefinicao(cj, "roma", 2, ok), null); // o espaço a mais (decisão 48)
  assert(validarPredefinicao(cj, "roma", 3, ok)); // 3 de defesa
  assert(validarPredefinicao(cj, "roma", 1, { ...ok, formacao: null, tropas: { espioes: 5 } }));
});

Deno.test("decisão 34: só a formação da civilização, que vale sozinha, e a montagem dela", () => {
  const cj = configJogo();
  // sem as formações gerais no jogo
  assertEquals(formacoesDisponiveis(cj, "roma", "defesa"), ["testudo"]);
  assertEquals(formacoesDisponiveis(cj, "roma", "ataque"), []);
  // vale sozinha quando as tropas atendem (testudo pede 60% de infantaria)
  assertEquals(formacaoAutomatica(cj, "roma", "defesa", { infantaria: 60, arqueiros: 40 }), "testudo");
  assertEquals(formacaoAutomatica(cj, "roma", "defesa", { infantaria: 50, arqueiros: 50 }), null);
  assertEquals(formacaoAutomatica(cj, "roma", "ataque", { infantaria: 100 }), null);
  // montagem da civilização: toda a infantaria e só o que cabe dos outros (100 / 0,6 − 100 = 66)
  assertEquals(tropasDaCivilizacao(cj, "roma", "defesa", { infantaria: 100, arqueiros: 100, cavalaria: 50 }), {
    infantaria: 100,
    arqueiros: 44,
    cavalaria: 22,
  });
  // já atende: vão todas; sem requisitos (Bizâncio): todas; sem a tropa pedida: todas (não vai valer)
  assertEquals(tropasDaCivilizacao(cj, "roma", "defesa", { infantaria: 90, arqueiros: 10 }), {
    infantaria: 90,
    arqueiros: 10,
  });
  assertEquals(tropasDaCivilizacao(cj, "bizancio", "defesa", { lanceiros: 5, espioes: 3 }), { lanceiros: 5 });
  assertEquals(tropasDaCivilizacao(cj, "roma", "defesa", { arqueiros: 10 }), { arqueiros: 10 });
});

Deno.test("decisão 35: vitória contra aliança inimiga dá prestígio extra", () => {
  const a = imperio("roma"), d = imperio("egito");
  const cs = caso(a, d);
  const p = preparar(cs);
  const normal = resolverBatalha(c, p, CTX, d, cs.situacao, cs.pedido, SORTEIO_NEUTRO);
  const inimigo = resolverBatalha(c, p, CTX, d, { ...cs.situacao, contraInimigo: true }, cs.pedido, SORTEIO_NEUTRO);
  if (normal.relatorio.atacanteVenceu) {
    quase(
      inimigo.relatorio.prestigio.atacante,
      normal.relatorio.prestigio.atacante * (1 + c.aliancas.prestigioExtraContraInimigo),
      "prestígio contra inimigo",
    );
  } else {
    assertEquals(inimigo.relatorio.prestigio, normal.relatorio.prestigio); // a derrota não muda
  }
});

Deno.test("espaços de composição: um a mais nos dois lados (a formação da civilização não tem cartão, decisão 48)", () => {
  const cj = configJogo();
  const base = cj.combate.predefinicoes;
  for (const civ of ["roma", "egito", "esparta"]) {
    assertEquals(espacosPredefinicao(cj, civ, "ataque"), base.ataque + 1);
    assertEquals(espacosPredefinicao(cj, civ, "defesa"), base.defesa + 1);
  }
  // a posição extra é aceita ao salvar; a seguinte, não
  const p = { papel: "ataque" as const, nome: "Extra", tropas: { infantaria: 10 }, formacao: null };
  assertEquals(validarPredefinicao(cj, "egito", base.ataque, p), null);
  assert(validarPredefinicao(cj, "egito", base.ataque + 1, p) !== null);
  // com formações gerais, nada muda
  const gerais = configJogoComFormacoesGerais();
  assertEquals(espacosPredefinicao(gerais, "roma", "ataque"), gerais.combate.predefinicoes.ataque);
});
