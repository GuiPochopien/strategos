import { assert, assertEquals } from "@std/assert";
import { TIPO_ESPIAO } from "../src/config.ts";
import { producaoTurno } from "../src/economia.ts";
import { espionar } from "../src/espionagem.ts";
import type { Contexto } from "../src/estado.ts";
import { comprarEstratagemas, type EstratagemasAtivos, usarEstratagema } from "../src/estratagemas.ts";
import { criarImperio } from "../src/inicio.ts";
import { sabotar } from "../src/sabotagem.ts";
import type { Sorteio } from "../src/sorteio.ts";
import { config, quase } from "./ajuda.ts";

const c = config();
const ctx: Contexto = { horasDesdeEntrada: 100, medianaProvincias: 20, diaDoRound: 4 };
const novo = (espioes = 0) => {
  const r = criarImperio(c, { civilizacao: "roma", terreno: "planicie", horasDesdeInicioRound: 1 });
  if (!r.ok) throw new Error(r.mensagem);
  r.estado.tropas[TIPO_ESPIAO] = espioes;
  return r.estado;
};
const nenhum: EstratagemasAtivos = {
  marchaForcada: false,
  espioesDuplos: false,
  fortificadoAte: null,
  celeirosAte: null,
};
const sempreSucesso: Sorteio = { uniforme: () => 0, normal: () => 0 };
const H = 3_600_000;

Deno.test("estratagemas: comprar com prestígio", () => {
  const e = { ...novo(), prestigio: 120 };
  const r = comprarEstratagemas(c, e, 2);
  assert(r.ok);
  assertEquals(r.custoPrestigio, 2 * c.estratagemas.custoPrestigio);
  quase(r.estado.prestigio, 120 - 2 * c.estratagemas.custoPrestigio);
  const falta = comprarEstratagemas(c, e, 3);
  assertEquals(falta.ok ? null : falta.motivo, "prestigio_insuficiente");
  const invalido = comprarEstratagemas(c, e, 0);
  assertEquals(invalido.ok ? null : invalido.motivo, "pedido_invalido");
});

Deno.test("estratagemas: usar, um de cada tipo por vez, com duração do config", () => {
  const t0 = Date.UTC(2026, 11, 20);
  const f = usarEstratagema(c, nenhum, 1, "fortificar", t0);
  assert(f.ok);
  assertEquals(f.ativos.fortificadoAte, t0 + c.estratagemas.fortificar.duracaoHoras * H);
  const de_novo = usarEstratagema(c, f.ativos, 1, "fortificar", t0 + H);
  assertEquals(de_novo.ok ? null : de_novo.motivo, "ja_ativo");
  // passou a duração: pode usar outra vez
  assert(usarEstratagema(c, f.ativos, 1, "fortificar", t0 + 13 * H).ok);
  const m = usarEstratagema(c, nenhum, 1, "marcha_forcada", t0);
  assert(m.ok && m.ativos.marchaForcada && m.duracaoHoras === null);
  const sem = usarEstratagema(c, nenhum, 0, "celeiros_cheios", t0);
  assertEquals(sem.ok ? null : sem.motivo, "sem_estratagemas");
  // no máximo usos_por_24h (2) nas últimas 24 horas, de qualquer tipo (decisão 48)
  assert(usarEstratagema(c, nenhum, 3, "fortificar", t0, 1).ok);
  const limite = usarEstratagema(c, nenhum, 3, "fortificar", t0, 2);
  assertEquals(limite.ok ? null : limite.motivo, "limite_estratagemas");
  const x = usarEstratagema(c, nenhum, 1, "cavalo_de_troia", t0);
  assertEquals(x.ok ? null : x.motivo, "pedido_invalido");
});

Deno.test("estratagemas: celeiros cheios e espiões duplos", () => {
  const e = { ...novo(), tropas: { infantaria: 300 } };
  const normal = producaoTurno(c, e, ctx).liquida.comida;
  const cheios = producaoTurno(c, e, { ...ctx, celeirosCheios: true }).liquida.comida;
  const manut = 300 * c.tropas.infantaria.manutComida;
  quase(cheios - normal, -manut * c.estratagemas.celeirosCheios.manutencaoComida);

  const esp = espionar(c, novo(100), ctx, novo(0), null, sempreSucesso, true);
  assert(esp.ok && !esp.relatorio.sucesso && esp.relatorio.espioesPerdidos > 0);
  const sab = sabotar(c, novo(100), ctx, novo(0), sempreSucesso, true);
  assert(sab.ok && !sab.relatorio.sucesso);
});
