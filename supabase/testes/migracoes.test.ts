import { assert, assertEquals, assertMatch, assertRejects } from "@std/assert";
import { comoApp, criarBancoDeTeste, type Sql } from "./banco.ts";

const CONFIG = JSON.parse(Deno.readTextFileSync(new URL("../../game_config.json", import.meta.url)));

async function rejeita(p: Promise<unknown>, trecho: string): Promise<void> {
  const e = await assertRejects(() => p);
  assertMatch((e as Error).message, new RegExp(trecho), (e as Error).message);
}

/** Colunas obrigatórias de um império; os valores aqui são só dados de teste. */
function imperio(round: number, jogador: string, nome: string, extra: Record<string, unknown> = {}) {
  return {
    round_id: round,
    jogador_id: jogador,
    nome,
    civilizacao: "roma",
    terreno: "planicie",
    provincias: 20,
    provincias_max: 20,
    ouro: 2000,
    comida: 1500,
    pedra: 200,
    ferro: 200,
    populacao: 500,
    moral: 75,
    prestigio: 0,
    elo: 1200,
    turnos: 36,
    turnos_calculados_em: new Date(),
    protegido_ate: new Date(),
    ...extra,
  };
}

Deno.test("migrações do modelo de dados", async (t) => {
  const sql: Sql = await criarBancoDeTeste();
  try {
    let configId = 0, roundId = 0, impA = 0, impB = 0, impC = 0, acaoA = 0;
    const [ana, bia, caio] = ["ana", "bia", "caio"];
    const ids: Record<string, string> = {};

    await t.step("todas as migrações aplicam num banco vazio", () => {});

    await t.step("config: hash calculado no banco e conteúdo imutável", async () => {
      const [c] = await sql`
        insert into config_regras (versao, conteudo) values (${CONFIG._versao}, ${sql.json(CONFIG)})
        returning id, hash`;
      configId = Number(c.id);
      assertMatch(c.hash, /^[0-9a-f]{64}$/);
      await rejeita(
        sql`insert into config_regras (versao, conteudo) values ('copia', ${sql.json(CONFIG)})`,
        "duplicate key",
      );
      await rejeita(sql`update config_regras set versao = 'x' where id = ${configId}`, "só de inclusão");
      await rejeita(sql`delete from config_regras where id = ${configId}`, "só de inclusão");
    });

    await t.step("rounds: fim depois do início e só um ativo", async () => {
      await rejeita(
        sql`insert into rounds (nome, config_id, inicio, fim) values ('r', ${configId}, now(), now() - interval '1 day')`,
        "check constraint",
      );
      const [r] = await sql`
        insert into rounds (nome, config_id, inicio, fim, estado)
        values ('Alfa 1', ${configId}, now(), now() + interval '14 days', 'ativo') returning id`;
      roundId = Number(r.id);
      await rejeita(
        sql`insert into rounds (nome, config_id, inicio, fim, estado)
            values ('Alfa 2', ${configId}, now(), now() + interval '14 days', 'ativo')`,
        "rounds_um_ativo",
      );
    });

    await t.step("jogadores e impérios: unicidade e coerência", async () => {
      for (const nome of [ana, bia, caio]) {
        const [u] = await sql`insert into auth.users (email) values (${nome + "@teste"}) returning id`;
        ids[nome] = u.id;
        await sql`insert into jogadores (id, nome_exibicao) values (${u.id}, ${nome.toUpperCase() + "_"})`;
      }
      await rejeita(sql`insert into jogadores (id, nome_exibicao) values (${ids.ana}, 'xy')`, "check constraint");

      [impA, impB, impC] = await Promise.all(
        [[ana, "Reino do Leste"], [bia, "Tebas"], [caio, "Sardes"]].map(async ([j, n]) => {
          const [i] = await sql`insert into imperios ${sql(imperio(roundId, ids[j], n))} returning id`;
          return Number(i.id);
        }),
      );
      await rejeita(sql`insert into imperios ${sql(imperio(roundId, ids.ana, "Outro"))}`, "duplicate key");
      // nome único no round sem diferenciar maiúsculas
      const [u] = await sql`insert into auth.users (email) values ('d@teste') returning id`;
      await sql`insert into jogadores (id, nome_exibicao) values (${u.id}, 'Davi')`;
      await rejeita(sql`insert into imperios ${sql(imperio(roundId, u.id, "TEBAS"))}`, "imperios_nome_unico_no_round");
      await rejeita(
        sql`insert into imperios ${sql(imperio(roundId, u.id, "Mileto", { provincias: 30, provincias_max: 20 }))}`,
        "check constraint",
      );
      await rejeita(
        sql`insert into imperios ${sql(imperio(roundId, u.id, "Mileto", { turnos: -1 }))}`,
        "check constraint",
      );
      await rejeita(
        sql`insert into imperios ${sql(imperio(roundId, u.id, "Mileto", { comida: -1 }))}`,
        "check constraint",
      );
      // ouro pode ficar negativo (manutenção do exército)
      await sql`insert into imperios ${sql(imperio(roundId, u.id, "Mileto", { ouro: -10 }))}`;

      await sql`insert into imperio_construcoes ${
        sql([{ imperio_id: impA, tipo: "mina", quantidade: 2 }, { imperio_id: impB, tipo: "mina", quantidade: 1 }])
      }`;
      await sql`insert into imperio_tropas ${
        sql([{ imperio_id: impA, tipo: "infantaria", quantidade: 50 }, {
          imperio_id: impB,
          tipo: "espioes",
          quantidade: 10,
        }])
      }`;
      await rejeita(
        sql`insert into imperio_tropas (imperio_id, tipo, quantidade) values (${impC}, 'infantaria', -5)`,
        "check constraint",
      );
    });

    await t.step("ações: histórico só de inclusão, recusas registradas", async () => {
      const base = { round_id: roundId, imperio_id: impA, jogador_id: ids.ana, config_id: configId, tipo: "construir" };
      const [a] = await sql`insert into acoes ${
        sql({
          ...base,
          pedido: sql.json({ acao: "construir", tipo: "mercado", n: 5 }),
          aceita: true,
          resultado: sql.json({ custo: { ouro: 360 } }),
          turnos_gastos: 5,
          estado_antes: sql.json({ ouro: 2000 }),
          estado_depois: sql.json({ ouro: 1700 }),
        })
      } returning id`;
      acaoA = Number(a.id);
      await sql`insert into acoes ${
        sql({
          ...base,
          pedido: sql.json({ acao: "explorar", n: 999 }),
          aceita: false,
          resultado: sql.json({ motivo: "ouro_insuficiente" }),
          estado_antes: sql.json({ ouro: 1700 }),
        })
      }`;
      await rejeita(
        sql`insert into acoes ${
          sql({ ...base, pedido: sql.json({}), aceita: true, resultado: sql.json({}), estado_antes: sql.json({}) })
        }`,
        "check constraint",
      );
      await rejeita(sql`update acoes set aceita = false where id = ${acaoA}`, "só de inclusão");
      await rejeita(sql`delete from acoes where id = ${acaoA}`, "só de inclusão");
    });

    await t.step("batalhas: atacante diferente do defensor, só de inclusão", async () => {
      const b = {
        round_id: roundId,
        acao_id: acaoA,
        atacante_id: impA,
        defensor_id: impB,
        tipo: "invasao",
        razao: 1.3,
        atacante_venceu: true,
        perdas: sql.json({}),
        ganhos: sql.json({ provincias: 1 }),
        semente: 42,
        relatorio: sql.json({ razao: 1.3 }),
        defensor_antes: sql.json({}),
        defensor_depois: sql.json({}),
      };
      await rejeita(sql`insert into batalhas ${sql({ ...b, defensor_id: impA })}`, "check constraint");
      await sql`insert into batalhas ${sql(b)}`;
      await rejeita(sql`update batalhas set razao = 9`, "só de inclusão");
    });

    await t.step("impérios de treino não têm dono; espionagens só de inclusão", async () => {
      const [treino] = await sql`
        insert into imperios ${sql({ ...imperio(roundId, ids.ana, "Treino"), jogador_id: null, treino: true })}
        returning id`;
      await rejeita(
        sql`insert into imperios ${sql({ ...imperio(roundId, ids.ana, "Falso treino"), treino: true })}`,
        "check constraint",
      );
      await rejeita(
        sql`insert into imperios ${sql({ ...imperio(roundId, ids.ana, "Sem dono"), jogador_id: null })}`,
        "check constraint",
      );
      const e = {
        round_id: roundId,
        acao_id: acaoA,
        espiao_id: impA,
        alvo_id: impB,
        sucesso: true,
        relatorio: sql.json({ chance: 0.5 }),
        semente: 7,
      };
      await rejeita(sql`insert into espionagens ${sql({ ...e, alvo_id: impA })}`, "check constraint");
      await sql`insert into espionagens ${sql(e)}`;
      await rejeita(sql`update espionagens set sucesso = false`, "só de inclusão");
      await rejeita(sql`delete from espionagens`, "só de inclusão");
      // o império de treino não aparece para ninguém pelo app
      await comoApp(sql, ids.ana, async (tx) => {
        assertEquals((await tx`select count(*)::int as n from imperios where id = ${treino.id}`)[0].n, 0);
        assertEquals((await tx`select count(*)::int as n from espionagens`)[0].n, 1);
      });
      // o alvo não lê o relatório do espião
      await comoApp(sql, ids.bia, async (tx) => {
        assertEquals((await tx`select count(*)::int as n from espionagens`)[0].n, 0);
      });
      await sql`delete from imperios where id = ${treino.id}`;
    });

    await t.step("app logado vê só o que é seu", async () => {
      await comoApp(sql, ids.ana, async (tx) => {
        assertEquals((await tx`select id from imperios`).map((r) => Number(r.id)), [impA]);
        assertEquals((await tx`select imperio_id from imperio_construcoes`).map((r) => Number(r.imperio_id)), [impA]);
        assertEquals((await tx`select imperio_id from imperio_tropas`).map((r) => Number(r.imperio_id)), [impA]);
        assertEquals((await tx`select count(*)::int as n from acoes`)[0].n, 2);
        assertEquals((await tx`select id from jogadores`).map((r) => r.id), [ids.ana]);
        assertEquals((await tx`select count(*)::int as n from rounds`)[0].n, 1);
        assertEquals((await tx`select count(*)::int as n from config_regras`)[0].n, 1);
        assertEquals((await tx`select count(*)::int as n from batalhas`)[0].n, 1);
      });
      // defensor também vê a batalha; quem não participou, não
      await comoApp(sql, ids.bia, async (tx) => {
        assertEquals((await tx`select count(*)::int as n from batalhas`)[0].n, 1);
        assertEquals((await tx`select count(*)::int as n from acoes`)[0].n, 0);
      });
      await comoApp(sql, ids.caio, async (tx) => {
        assertEquals((await tx`select count(*)::int as n from batalhas`)[0].n, 0);
      });
    });

    await t.step("app não escreve em nada, nem nos próprios dados", async () => {
      const tentativas: [string, (tx: Sql) => Promise<unknown>][] = [
        ["update imperios", (tx) => tx`update imperios set ouro = 999999 where id = ${impA}`],
        ["insert imperios", (tx) => tx`insert into imperios ${tx(imperio(roundId, ids.ana, "Hack"))}`],
        ["delete imperios", (tx) => tx`delete from imperios where id = ${impA}`],
        ["update construcoes", (tx) => tx`update imperio_construcoes set quantidade = 999 where imperio_id = ${impA}`],
        ["insert tropas", (tx) => tx`insert into imperio_tropas values (${impA}, 'cavalaria', 9999)`],
        ["insert acoes", (tx) => tx`insert into acoes (round_id) values (${roundId})`],
        ["update jogadores", (tx) => tx`update jogadores set papel = 'admin' where id = ${ids.ana}`],
        ["insert config", (tx) => tx`insert into config_regras (versao, conteudo) values ('x', '{}')`],
        ["update rounds", (tx) => tx`update rounds set estado = 'encerrado'`],
        ["insert espionagens", (tx) => tx`insert into espionagens (round_id) values (${roundId})`],
      ];
      for (const [nome, f] of tentativas) {
        const e = await assertRejects(() => comoApp(sql, ids.ana, f));
        assertMatch((e as Error).message, /permission denied/, nome);
      }
      const [{ ouro }] = await sql`select ouro from imperios where id = ${impA}`;
      assertEquals(ouro, 2000);
    });

    await t.step("visitante sem login não lê nada", async () => {
      for (const tabela of ["imperios", "jogadores", "rounds", "config_regras", "acoes", "batalhas", "espionagens"]) {
        const n = await comoApp(sql, null, async (tx) => {
          try {
            return (await tx.unsafe(`select count(*)::int as n from ${tabela}`))[0].n;
          } catch {
            return 0;
          }
        });
        assertEquals(n, 0, tabela);
      }
    });

    await t.step("toda tabela do schema public tem RLS ligado", async () => {
      const sem = await sql`
        select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
        where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity`;
      assertEquals(sem.map((r) => r.relname), []);
    });

    assert(true);
  } finally {
    await sql.end();
  }
});
