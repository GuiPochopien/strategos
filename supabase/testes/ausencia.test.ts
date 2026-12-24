/**
 * Testes do relatório de ausência no servidor (o que aconteceu desde a última ação),
 * contra um Postgres local.
 */
import { assert, assertEquals, assertFalse, assertRejects } from "@std/assert";
import { criarBancoDeTeste, type Sql } from "./banco.ts";
import { criarHandler } from "../functions/_shared/http.ts";
import { ErroServico } from "../functions/_shared/erros.ts";

// tutorial obrigatório desligado: aqui se testa o resto do jogo (o tutorial tem o próprio teste)
const CONFIG_JSON = {
  ...JSON.parse(Deno.readTextFileSync(new URL("../../game_config.json", import.meta.url))),
  tutorial_obrigatorio: false,
};
const H = 3_600_000;
const T0 = new Date(Date.UTC(2026, 11, 1, 12));

// deno-lint-ignore no-explicit-any
type Json = any;

Deno.test("relatório de ausência no servidor", async (t) => {
  const sql: Sql = await criarBancoDeTeste(2);
  let agora = new Date(T0.getTime() + 2 * H);
  const em = (horas: number) => (agora = new Date(T0.getTime() + horas * H));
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
  const acao = (u: string, corpo: unknown) => chamar("acao", u, corpo);
  const novoUsuario = async (email: string) =>
    (await sql`insert into auth.users (email) values (${email}) returning id`)[0].id as string;

  try {
    const [cfg] = await sql`
      insert into config_regras (versao, conteudo) values ('v0.3', ${sql.json(CONFIG_JSON)}) returning id`;
    await sql`
      insert into rounds (nome, config_id, inicio, fim, estado)
      values ('Alfa 1', ${cfg.id}, ${T0}, ${new Date(T0.getTime() + 14 * 24 * H)}, 'ativo')`;
    const [ana, bia] = [await novoUsuario("ana@teste"), await novoUsuario("bia@teste")];
    const anaId =
      (await chamar("entrar", ana, { nomeExibicao: "Ana", nomeImperio: "Reino do Leste", civilizacao: "roma" }))
        .imperioId as string;
    const biaId = (await chamar("entrar", bia, { nomeExibicao: "Bia", nomeImperio: "Tebas", civilizacao: "egito" }))
      .imperioId as string;

    await t.step("logo depois de agir, nada a contar", async () => {
      assert((await acao(bia, { acao: "governar", n: 30 })).ok);
      const r = await chamar("ausencia", bia);
      assertEquals(r.desde, agora.toISOString());
      assertEquals([r.turnos.ganhos, r.turnos.perdidos, r.ataques.length, r.espionagensSofridas.length], [0, 0, 0, 0]);
      assertEquals(r.desgaste.dias, 0);
      assertFalse(r.protecaoAcabou);
    });

    await t.step("dias depois: turnos, desgaste, ataques, espionagens e fim da proteção", async () => {
      const turnosBia = (await chamar("estado", bia)).estado.turnos;
      // a proteção de Bia acaba e Ana ataca e espiona
      em(4 * 24 + 1);
      await sql`insert into imperio_tropas values (${anaId}, 'infantaria', 100), (${anaId}, 'espioes', 3)`;
      await sql`insert into imperio_tropas values (${biaId}, 'espioes', 500)`;
      await sql`update imperios set ouro = 20000, comida = 8000, prestigio = 100 where id in (${anaId}, ${biaId})`;
      assert((await acao(ana, { acao: "atacar", alvo: biaId, tipo: "saque", tropas: { infantaria: 50 } })).ok);
      for (let i = 0; i < 10; i++) {
        const r = await acao(ana, { acao: "espionar", alvo: biaId });
        if (!r.relatorio.sucesso) break;
      }
      const falhas =
        (await sql`select count(*)::int as n from espionagens where alvo_id = ${biaId} and not sucesso`)[0].n;

      const r = await chamar("ausencia", bia);
      assertEquals(r.ataques.length, 1);
      assertEquals(r.ataques[0].atacante.id, anaId);
      assertEquals(r.espionagensSofridas.length, falhas);
      assert(r.protecaoAcabou);
      assertEquals(r.horas, 4 * 24 + 1 - 2); // desde o governar de Bia, 2 h depois do início
      // muito tempo fora: os turnos bateram no máximo e o resto se perdeu
      assertEquals(r.turnos.ganhos, CONFIG_JSON.turnos.maximo_acumulado - turnosBia);
      assert(r.turnos.perdidos > 0);
      // dias 1, 2 e 3 (o dia 0 não conta: Bia entrou depois que ele começou, como no simulador)
      assertEquals(r.desgaste.dias, 3);
      assert(r.desgaste.moral < 0);
    });

    await t.step("ao agir de novo, o relatório recomeça", async () => {
      assert((await acao(bia, { acao: "governar", n: 1 })).ok);
      const r = await chamar("ausencia", bia);
      assertEquals([r.ataques.length, r.espionagensSofridas.length, r.desgaste.dias], [0, 0, 0]);
      assertFalse(r.protecaoAcabou);
    });
  } finally {
    await sql.end();
  }
});
