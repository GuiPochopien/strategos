/**
 * Clima do dia (não existe no simulador; escolha do dono do projeto): um por dia do round, o mesmo para
 * todos, sorteado pela semente do round e pelo dia. Efeitos em `clima_do_dia` no config.
 */
import { assert, assertEquals, assertNotEquals, assertThrows } from "@std/assert";
import { climaDoDia, efeitoClima } from "../src/clima.ts";
import { forca, type PedidoAtaque, prepararAtaque, type SituacaoAtaque } from "../src/combate.ts";
import { carregarConfig, ErroConfig } from "../src/config.ts";
import { fatorProducao, producaoPorFonte, producaoTurno } from "../src/economia.ts";
import type { Contexto, EstadoImperio } from "../src/estado.ts";
import { SORTEIO_NEUTRO } from "../src/sorteio.ts";
import { config, configJson, quase } from "./ajuda.ts";

const c = config();
const CTX: Contexto = { horasDesdeEntrada: 120, medianaProvincias: 100, diaDoRound: 5 };

function imperio(extra: Partial<EstadoImperio> = {}): EstadoImperio {
  return {
    civilizacao: "roma",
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
    muralha: 10,
    desgasteDia: 5,
    diaAcaoMilitar: null,
    exercicios: null,
    ...extra,
  };
}

Deno.test("clima: o mesmo para a mesma semente e dia; todos aparecem, em proporções parecidas", () => {
  const nomes = Object.keys(c.climaDoDia);
  assertEquals(nomes, ["planicie", "floresta", "colina", "montanha"]);
  assertEquals(climaDoDia(c, 7, 3), climaDoDia(c, 7, 3));
  const conta: Record<string, number> = {};
  for (let dia = 0; dia < 4000; dia++) {
    const k = climaDoDia(c, 7, dia)!;
    conta[k] = (conta[k] ?? 0) + 1;
  }
  for (const n of nomes) assert(conta[n] > 850 && conta[n] < 1150, `${n}: ${conta[n]}`);
  // rounds diferentes têm sequências diferentes
  const seq = (s: number) => Array.from({ length: 14 }, (_, d) => climaDoDia(c, s, d)).join();
  assertNotEquals(seq(1), seq(2));
});

Deno.test("clima: sem climas no config, nenhum (e efeito neutro)", () => {
  const json = configJson();
  (json.clima_do_dia as Record<string, unknown>).climas = {};
  const sem = carregarConfig(json);
  assertEquals(climaDoDia(sem, 1, 0), null);
  assertEquals(efeitoClima(sem, "colina").defesa, 1);
});

Deno.test("clima: efeito desconhecido no config é erro", () => {
  const json = configJson();
  (json.clima_do_dia as Record<string, Record<string, unknown>>).climas.chuva = { voar: 2 };
  assertThrows(() => carregarConfig(json), ErroConfig, "efeito de clima desconhecido");
});

Deno.test("clima colina: minas produzem 50% mais (pedra e ferro), o resto igual", () => {
  const e = imperio();
  const normal = producaoTurno(c, e, CTX).liquida;
  const colina = producaoTurno(c, e, { ...CTX, clima: "colina" }).liquida;
  const minas = producaoPorFonte(c, e).mina;
  const { fator } = fatorProducao(c, e, CTX);
  for (const rec of ["pedra", "ferro"] as const) {
    assert(minas[rec] > 0);
    quase(colina[rec] - normal[rec], 0.5 * minas[rec] * fator, rec, 1e-6);
  }
  quase(colina.ouro, normal.ouro);
  quase(colina.comida, normal.comida);
});

const SITUACAO: SituacaoAtaque = {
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
  elo: { atacante: { elo: 1200, batalhas: 0 }, defensor: { elo: 1200, batalhas: 0 } },
};

Deno.test("clima montanha: o ataque gasta 1 turno a mais", () => {
  const pedido: PedidoAtaque = { tipo: "saque", tropas: { infantaria: 100 }, formacao: null };
  const turnos = (ctx: Contexto) => {
    const p = prepararAtaque(c, imperio(), ctx, imperio({ civilizacao: "egito" }), SITUACAO, pedido);
    if (!p.ok) throw new Error(p.mensagem);
    return p.turnosGastos;
  };
  assertEquals(turnos({ ...CTX, clima: "montanha" }), turnos(CTX) + 1);
  assertEquals(turnos({ ...CTX, clima: "planicie" }), turnos(CTX));
});

Deno.test("clima planície: cavalaria ataca 20% mais; floresta: defesa 10% mais", () => {
  const a = { estado: imperio(), tropas: { cavalaria: 100, infantaria: 100 } };
  const d = { estado: imperio({ civilizacao: "egito", terreno: "colina" }), tropas: { infantaria: 300 } };
  const info = { atacanteEspionouAlvo: true, defensorEspionouAtacante: false };
  const ataque = (clima: string | null, tropas: Record<string, number>) =>
    forca(c, "ataque", { ...a, tropas }, d, null, { ...info, clima }, SORTEIO_NEUTRO);
  quase(ataque("planicie", { cavalaria: 100 }), 1.2 * ataque(null, { cavalaria: 100 }), "cavalaria", 1e-6);
  quase(ataque("planicie", { infantaria: 100 }), ataque(null, { infantaria: 100 }), "infantaria", 1e-6);
  const defesa = (clima: string | null) => forca(c, "defesa", a, d, null, { ...info, clima }, SORTEIO_NEUTRO);
  quase(defesa("floresta"), 1.1 * defesa(null), "defesa", 1e-6);
  quase(defesa("montanha"), defesa(null), "montanha não muda a defesa", 1e-6);
});

Deno.test("terreno próprio desligado (divergência 25): o terreno sorteado do império não muda nada", () => {
  assertEquals(c.terrenoProprio, false);
  const comTerreno = carregarConfig({ ...configJson(), terreno_proprio: true });
  const minas = (cfg: typeof c, terreno: string) => producaoPorFonte(cfg, imperio({ terreno })).mina.pedra;
  // minas em colina: ×1,5 só com o terreno próprio
  quase(minas(comTerreno, "colina"), minas(comTerreno, "planicie") * 1.5, "colina com terreno próprio");
  quase(minas(c, "colina"), minas(c, "planicie"), "colina sem terreno próprio");
  // defesa da montanha: +25% só com o terreno próprio
  const a = { estado: imperio(), tropas: { infantaria: 100 } };
  const info = { atacanteEspionouAlvo: true, defensorEspionouAtacante: false, clima: null };
  const defesa = (cfg: typeof c, terreno: string) =>
    forca(cfg, "defesa", a, { estado: imperio({ terreno }), tropas: { infantaria: 300 } }, null, info, SORTEIO_NEUTRO);
  quase(defesa(comTerreno, "montanha"), defesa(comTerreno, "planicie") * 1.25, "montanha com terreno próprio");
  quase(defesa(c, "montanha"), defesa(c, "planicie"), "montanha sem terreno próprio");
});
