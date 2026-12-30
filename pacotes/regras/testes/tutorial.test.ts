import { assert, assertEquals, assertFalse, assertThrows } from "@std/assert";
import { carregarConfig, ErroConfig } from "../src/config.ts";
import { provinciasLivres } from "../src/economia.ts";
import { criarImperio } from "../src/inicio.ts";
import {
  acaoPermitidaNoTutorial,
  aplicarRecompensa,
  passoAtual,
  passoCumprido,
  RESUMO_VAZIO,
  somarRecompensas,
} from "../src/tutorial.ts";
import { config, configJson } from "./ajuda.ts";

const c = config();
const novo = () => {
  const r = criarImperio(c, { civilizacao: "roma", terreno: "planicie", horasDesdeInicioRound: 1 });
  if (!r.ok) throw new Error(r.mensagem);
  return r.estado;
};

Deno.test("tutorial: passos e requisitos lidos do config, na ordem", () => {
  assertEquals(c.tutorial.map((p) => p.passo), [
    "construir_mina",
    "construir_fazenda_e_mercado",
    "explorar",
    "governar_em_lote_5",
    "treinar_tropas",
    "salvar_formacao",
    "espionar_imperio_treino",
    "montar_composicao",
    "atacar_imperio_treino",
  ]);
  assertEquals(c.tutorial[1].requisito, { tipo: "construir", construcoes: ["fazenda", "mercado"] });
  assertEquals(c.tutorial[3].requisito, { tipo: "governar_lote", n: 5 });
  assertEquals(c.tutorial[0].recompensa.construcoes, { mina: 1 });
  assertEquals(c.tutorial[5].recompensa.tropas, { espioes: 10 });
  assertEquals(c.tutorial[8].recompensa.estratagemas, 1);
});

Deno.test("tutorial: segue a ordem do config; o passo atual é o primeiro não recebido", () => {
  assertEquals(passoAtual(c, new Set())?.passo, "construir_mina");
  assertEquals(passoAtual(c, new Set(["construir_mina"]))?.passo, "construir_fazenda_e_mercado");
  // recebido fora de ordem (não acontece no servidor) não pula o passo que falta
  assertEquals(passoAtual(c, new Set(["explorar"]))?.passo, "construir_mina");
  assertEquals(passoAtual(c, new Set(c.tutorial.map((p) => p.passo))), undefined);
});

Deno.test("tutorial obrigatório: só a ação do passo atual (e receber e pular)", () => {
  // a trava existe nas regras, mas o config atual a desliga (o app está sem tutorial; as recompensas entram na criação)
  assertFalse(c.tutorialObrigatorio);
  const passo = (nome: string) => c.tutorial.find((p) => p.passo === nome)!;
  const pode = (nome: string, acao: string, tipo?: string, cumprido = false) =>
    acaoPermitidaNoTutorial(passo(nome), cumprido, acao, tipo);
  assert(pode("construir_mina", "construir", "mina"));
  assertFalse(pode("construir_mina", "construir", "mercado"));
  assertFalse(pode("construir_mina", "explorar"));
  assertFalse(pode("construir_mina", "governar"));
  assert(pode("governar_em_lote_5", "governar"));
  assert(pode("construir_mina", "pular_tutorial"));
  assert(pode("construir_fazenda_e_mercado", "construir", "mercado"));
  assertFalse(pode("treinar_tropas", "reforcar_muralha"));
  assert(pode("salvar_formacao", "formacao_defesa"));
  assertFalse(pode("espionar_imperio_treino", "sabotar"));
  assert(pode("montar_composicao", "treinar"));
  assertFalse(pode("atacar_imperio_treino", "treinar"));
  // cumprido: só receber (e governar, pular)
  assertFalse(pode("construir_mina", "construir", "mina", true));
  assert(pode("construir_mina", "tutorial", undefined, true));
  assertFalse(pode("construir_mina", "governar", undefined, true));
  assert(pode("construir_mina", "explorar", undefined, true)); // espaço para a mina da recompensa
  // sem passo atual (tutorial acabou), tudo vale
  assert(acaoPermitidaNoTutorial(undefined, false, "sabotar"));
});

Deno.test("tutorial: passo ou recompensa que o jogo não conhece é erro de config", () => {
  const passo = configJson();
  (passo.tutorial as { passo: string }[])[0].passo = "construir_castelo";
  assertThrows(() => carregarConfig(passo), ErroConfig, "construção desconhecida: castelo");
  const outro = configJson();
  (outro.tutorial as { passo: string }[])[2].passo = "dançar";
  assertThrows(() => carregarConfig(outro), ErroConfig, "não sabe conferir");
  const recompensa = configJson();
  (recompensa.tutorial as { recompensa: unknown }[])[1].recompensa = { diamantes: 3 };
  assertThrows(() => carregarConfig(recompensa), ErroConfig, "recompensa desconhecida");
});

Deno.test("tutorial: cada passo confere o histórico resumido", () => {
  const req = (passo: string) => c.tutorial.find((p) => p.passo === passo)!.requisito;
  assertFalse(passoCumprido(req("construir_fazenda_e_mercado"), { ...RESUMO_VAZIO, construidas: ["fazenda"] }));
  assert(passoCumprido(req("construir_fazenda_e_mercado"), { ...RESUMO_VAZIO, construidas: ["mercado", "fazenda"] }));
  assertFalse(passoCumprido(req("governar_em_lote_5"), { ...RESUMO_VAZIO, maiorLoteGovernar: 4 }));
  assert(passoCumprido(req("governar_em_lote_5"), { ...RESUMO_VAZIO, maiorLoteGovernar: 5 }));
  assertFalse(passoCumprido(req("montar_composicao"), { ...RESUMO_VAZIO, maiorComposicao: 1 }));
  assert(passoCumprido(req("montar_composicao"), { ...RESUMO_VAZIO, maiorComposicao: 2 }));
  for (const p of c.tutorial) assertFalse(passoCumprido(p.requisito, RESUMO_VAZIO), p.passo);
});

Deno.test("tutorial: recompensa soma ao estado; turnos param no máximo", () => {
  const e = novo();
  const r = aplicarRecompensa(c, e, somarRecompensas(c.tutorial.map((p) => p.recompensa)));
  assert(r.ok);
  assertEquals(r.estado.construcoes, { mina: 1 });
  assertEquals(r.estado.recursos.comida, e.recursos.comida + 300);
  assertEquals(r.estado.tropas, { infantaria: 50, espioes: 10 });
  assertEquals(r.estado.turnos, e.turnos + 2);
  assertEquals(r.estratagemas, 1);
  const cheio = aplicarRecompensa(c, { ...e, turnos: c.turnos.maximoAcumulado - 1 }, c.tutorial[2].recompensa);
  assert(cheio.ok);
  assertEquals(cheio.estado.turnos, c.turnos.maximoAcumulado);
});

Deno.test("tutorial: construção de presente precisa de província livre", () => {
  const e = novo();
  const lotado = { ...e, construcoes: { mercado: e.provincias } };
  assertEquals(provinciasLivres(lotado), 0);
  const r = aplicarRecompensa(c, lotado, c.tutorial[0].recompensa);
  assertEquals(r.ok ? null : r.motivo, "sem_provincia_livre");
});

Deno.test("tutorial pulado ≈ império inicial do simulador (que já vem com 2 minas e sem os 2 turnos)", () => {
  const r = aplicarRecompensa(c, novo(), somarRecompensas(c.tutorial.map((p) => p.recompensa)));
  assert(r.ok);
  // simulador: comida 1800, 50 de infantaria, 10 espiões
  assertEquals(r.estado.recursos.comida, 1800);
  assertEquals(r.estado.tropas.infantaria, 50);
  assertEquals(r.estado.tropas.espioes, 10);
});
