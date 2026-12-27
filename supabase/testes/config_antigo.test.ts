/**
 * Round criado com um game_config.json antigo (antes das alianças e do fim do round): o servidor completa o config
 * gravado com os blocos que faltam, sem mudar os números gravados do round.
 */
import { assert, assertEquals } from "@std/assert";
import { criarBancoDeTeste, type Sql } from "./banco.ts";
import { criarHandler } from "../functions/_shared/http.ts";
import { ErroServico } from "../functions/_shared/erros.ts";
import { completarConfig } from "../functions/_shared/repositorio.ts";
import { BLOCOS_SO_EM_ROUND_NOVO, CONFIG_ATUAL } from "../functions/_shared/deps.ts";

const H = 3_600_000;
const T0 = new Date(Date.UTC(2026, 11, 1, 12));
// deno-lint-ignore no-explicit-any
type Json = any;

/** O config atual sem as partes que vieram depois (como estava gravado nos rounds de antes). */
function configAntigo(): Json {
  const c = JSON.parse(Deno.readTextFileSync(new URL("../../game_config.json", import.meta.url)));
  delete c.fim_do_round;
  delete c.aliancas.permissoes;
  delete c.aliancas.conselheiros_max;
  delete c.ranking.arrasado;
  // antes da economia pelo relógio (decisões 39 a 42): turnos, governar e o tutorial com o passo de governar
  for (const b of BLOCOS_SO_EM_ROUND_NOVO) delete c[b];
  const explorar = c.tutorial.findIndex((p: Json) => p.passo === "explorar");
  c.tutorial[explorar].recompensa = { turnos: 2 };
  c.tutorial.splice(explorar + 1, 0, { etapa: 1, passo: "governar_em_lote_5", recompensa: {} });
  c.tutorial_obrigatorio = false;
  c.turnos.por_hora = 7; // número próprio do round, que tem de ficar
  return c;
}

Deno.test("completarConfig: só acrescenta o que falta", () => {
  assertEquals(
    completarConfig({ a: 1, b: { c: 2, l: [1] }, g: 3 }, {
      a: 9,
      b: { c: 9, d: 3, l: [5, 6] },
      e: { f: 4 },
      g: { h: 5 },
    }),
    { a: 1, b: { c: 2, d: 3, l: [1] }, e: { f: 4 }, g: { h: 5 } },
  );
});

Deno.test("completarConfig: a economia pelo relógio não entra num round antigo", () => {
  const completo = completarConfig(configAntigo(), CONFIG_ATUAL) as Json;
  for (const b of BLOCOS_SO_EM_ROUND_NOVO) assertEquals(completo[b], undefined, b);
  // mas num round novo os blocos gravados ficam
  const novo = completarConfig(CONFIG_ATUAL, CONFIG_ATUAL) as Json;
  for (const b of BLOCOS_SO_EM_ROUND_NOVO) assert(novo[b], b);
});

Deno.test("round com config antigo continua jogável", async () => {
  const sql: Sql = await criarBancoDeTeste(2);
  const agora = new Date(T0.getTime() + 2 * H);
  const handler = criarHandler({
    sql,
    agora: () => agora,
    autenticar: async (token) => {
      if (!/^[0-9a-f-]{36}$/.test(token)) throw new ErroServico("nao_autenticado", 401, "token inválido");
      return await Promise.resolve(token);
    },
  });
  const chamar = async (rota: string, usuario: string, corpo?: unknown): Promise<Json> => {
    const r = await handler(
      new Request(`http://local/jogo/${rota}`, {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${usuario}` },
        body: corpo === undefined ? undefined : JSON.stringify(corpo),
      }),
    );
    const b = await r.json();
    if (r.status !== 200 && r.status !== 201) throw new Error(`${rota}: ${r.status} ${JSON.stringify(b)}`);
    return b;
  };
  try {
    const [cfg] = await sql`
      insert into config_regras (versao, conteudo) values ('v0.3', ${sql.json(configAntigo())}) returning id`;
    await sql`
      insert into rounds (nome, config_id, inicio, fim, estado)
      values ('Antigo', ${cfg.id}, ${T0}, ${new Date(T0.getTime() + 14 * 24 * H)}, 'ativo')`;
    const [u] = await sql`insert into auth.users (email) values ('ana@teste') returning id`;
    await chamar("entrar", u.id, { nomeExibicao: "Ana", nomeImperio: "Reino Ana", civilizacao: "roma" });
    const e = await chamar("estado", u.id);
    assert(e.estado.turnos > 0);
    // a economia antiga: governar continua valendo, sem economia pelo relógio nem energia
    assertEquals([e.derivados.economia, e.derivados.energia], [null, null]);
    const g = await chamar("acao", u.id, { acao: "governar", n: 3 });
    assert(g.ok, g.mensagem);
    assertEquals(g.turnosGastos, 3);
    await chamar("acao", u.id, { acao: "alianca", op: "criar", nome: "Velha Guarda", sigla: "VGD" });
    assertEquals((await chamar("alianca", u.id)).alianca.sigla, "VGD");
    assert(Array.isArray((await chamar("ranking", u.id)).arrasados.lista));
    assertEquals((await chamar("encerramento", u.id)).encerrado, null);
    // o número gravado do round continua valendo: 2 h com 7 turnos por hora
    const [{ conteudo }] = await sql`select conteudo from config_regras where id = ${cfg.id}`;
    assertEquals(conteudo.turnos.por_hora, 7);
  } finally {
    await sql.end();
  }
});
