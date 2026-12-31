/**
 * Testes do tutorial no servidor: passos cumpridos conferidos no histórico, recompensas
 * entregues uma vez só e o pular, contra um Postgres local.
 */
import { assert, assertEquals, assertFalse, assertRejects } from "@std/assert";
import { criarBancoDeTeste, jsonModoAntigo, type Sql } from "./banco.ts";
import { criarHandler } from "../functions/_shared/http.ts";
import { ErroServico } from "../functions/_shared/erros.ts";
import { criarImperiosDeTreino } from "../../ferramentas/criar_treino.ts";

const CONFIG_JSON = { ...jsonModoAntigo(), tutorial_obrigatorio: true }; // o config atual desliga a trava (app sem tutorial)
const H = 3_600_000;
const T0 = new Date(Date.UTC(2026, 11, 1, 12));

// deno-lint-ignore no-explicit-any
type Json = any;

Deno.test("tutorial no servidor", async (t) => {
  const sql: Sql = await criarBancoDeTeste(2);
  let agora = new Date(T0.getTime() + 2 * H);
  const handler = criarHandler({
    sql,
    travaDoTutorial: true, // a trava está desligada no jogo (decisão 47); aqui ela continua conferida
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
  const previa = (u: string, corpo: unknown) => chamar("previa", u, corpo);
  const novoUsuario = async (email: string) =>
    (await sql`insert into auth.users (email) values (${email}) returning id`)[0].id as string;
  const passo = (estado: Json, nome: string) => estado.tutorial.passos.find((p: Json) => p.passo === nome);

  try {
    const [cfg] = await sql`
      insert into config_regras (versao, conteudo) values ('v0.3', ${sql.json(CONFIG_JSON)}) returning id`;
    const [round] = await sql`
      insert into rounds (nome, config_id, inicio, fim, estado)
      values ('Alfa 1', ${cfg.id}, ${T0}, ${new Date(T0.getTime() + 14 * 24 * H)}, 'ativo') returning id::text`;
    const [ana, bia] = [await novoUsuario("ana@teste"), await novoUsuario("bia@teste")];
    const anaId =
      (await chamar("entrar", ana, { nomeExibicao: "Ana", nomeImperio: "Reino do Leste", civilizacao: "roma" }))
        .imperioId as string;
    const [t12] = await criarImperiosDeTreino(sql, round.id, [12]);

    await t.step("estado: passos do config, nada cumprido nem recebido", async () => {
      const e = await chamar("estado", ana);
      assertEquals([e.tutorial.estratagemas, e.tutorial.obrigatorio], [0, true]);
      assertEquals(e.tutorial.passos.map((p: Json) => p.passo), CONFIG_JSON.tutorial.map((p: Json) => p.passo));
      for (const p of e.tutorial.passos) assertEquals([p.cumprido, p.recebido], [false, false]);
      assertEquals(passo(e, "governar_em_lote_5").requisito, { tipo: "governar_lote", n: 5 });
    });

    await t.step("recompensa automática: entra junto com a ação que cumpre o passo, uma vez só", async () => {
      assertEquals((await acao(ana, { acao: "tutorial", passo: "construir_mina" })).motivo, "nao_cumprido");
      assertEquals((await previa(ana, { acao: "construir", tipo: "mina", n: 1 })).tutorial, undefined); // a prévia não dá nada
      const r = await acao(ana, { acao: "construir", tipo: "mina", n: 1 });
      assert(r.ok);
      assertEquals(r.tutorial.passos, ["construir_mina"]);
      assertEquals(r.tutorial.recompensa.construcoes, { mina: 1 });
      assertFalse(r.tutorial.concluido);
      const depois = await chamar("estado", ana);
      assertEquals(depois.estado.construcoes.mina, 2);
      assertEquals([passo(depois, "construir_mina").cumprido, passo(depois, "construir_mina").recebido], [true, true]);
      assertEquals((await acao(ana, { acao: "tutorial", passo: "construir_mina" })).motivo, "ja_recebido");
      assertEquals((await acao(ana, { acao: "tutorial", passo: "voar" })).motivo, "passo_desconhecido");
      await assertRejects(() => acao(ana, { acao: "tutorial", passo: 7 }), Error, "400");
      const [h] = await sql`
        select count(*)::int as n from acoes where imperio_id = ${anaId} and tipo = 'tutorial' and aceita`;
      assertEquals(h.n, 1);
    });

    await t.step("obrigatório: só a ação do passo atual, em ordem", async () => {
      // fora do passo atual, nada (nem na prévia, nem governar)
      const recusa = await acao(ana, { acao: "explorar", n: 1 });
      assertEquals([recusa.ok, recusa.motivo, recusa.passo], [false, "tutorial", "construir_fazenda_e_mercado"]);
      assertEquals((await acao(ana, { acao: "governar", n: 5 })).motivo, "tutorial");
      assertEquals((await previa(ana, { acao: "construir", tipo: "casa", n: 1 })).motivo, "tutorial");
      assertEquals((await previa(ana, { acao: "treinar", tipo: "infantaria", n: 1 })).motivo, "tutorial");
      // no jogo a trava está desligada (decisão 47): o mesmo round, sem ela, não recusa nada pelo tutorial
      const semTrava = criarHandler({ sql, agora: () => agora, autenticar: (token) => Promise.resolve(token) });
      const r = await semTrava(
        new Request("http://local/jogo/previa", {
          method: "POST",
          headers: { "Content-Type": "application/json", Authorization: `Bearer ${ana}` },
          body: JSON.stringify({ acao: "imposto", n: 20 }),
        }),
      );
      const livre = await r.json();
      assertEquals([livre.ok, livre.motivo], [true, undefined]);
      assertEquals((await acao(ana, { acao: "tutorial", passo: "governar_em_lote_5" })).motivo, "fora_de_ordem");
      const fazenda = await acao(ana, { acao: "construir", tipo: "fazenda", n: 1 });
      assertEquals([fazenda.ok, fazenda.tutorial], [true, undefined]); // falta o mercado
      assertEquals((await acao(ana, { acao: "construir", tipo: "mercado", n: 1 })).tutorial.passos, [
        "construir_fazenda_e_mercado",
      ]);
      assertEquals((await acao(ana, { acao: "explorar", n: 1 })).tutorial.passos, ["explorar"]);
      assertEquals((await acao(ana, { acao: "governar", n: 4 })).tutorial, undefined); // só um lote de 5 conta
      assertEquals((await acao(ana, { acao: "governar", n: 5 })).tutorial.passos, ["governar_em_lote_5"]);
      const [h] = await sql`select count(*)::int as n from acoes where imperio_id = ${anaId} and tipo = 'explorar'`;
      assertEquals(h.n, 1); // a recusa do tutorial não chega a gravar no histórico
    });

    await t.step("etapa 2: espionar e atacar um império de treino com mais de um tipo de tropa", async () => {
      await sql`insert into imperio_tropas values (${anaId}, 'infantaria', 80), (${anaId}, 'arqueiros', 20),
                                                  (${anaId}, 'espioes', 20)`;
      await sql`update imperios set ouro = 20000, comida = 8000 where id = ${anaId}`;
      assertEquals((await acao(ana, { acao: "treinar", tipo: "infantaria", n: 5 })).tutorial.passos, [
        "treinar_tropas",
      ]);
      assertEquals(
        (await acao(ana, {
          acao: "predefinicao",
          posicao: 0,
          nome: "Defesa",
          papel: "defesa",
          tropas: { infantaria: 10 },
          formacao: "muralha_de_escudos",
        })).tutorial.passos,
        ["salvar_formacao"],
      );
      assertEquals((await acao(ana, { acao: "sabotar", alvo: t12 })).motivo, "tutorial");
      agora = new Date(T0.getTime() + 3 * H);
      assertEquals((await acao(ana, { acao: "espionar", alvo: t12 })).tutorial.passos, ["espionar_imperio_treino"]);
      // um tipo só não é composição: o passo do ataque fica cumprido, mas espera a vez
      const um = await acao(ana, { acao: "atacar", alvo: t12, tipo: "saque", tropas: { infantaria: 10 } });
      assertEquals([um.ok, um.tutorial], [true, undefined]);
      const e = await chamar("estado", ana);
      assertEquals([passo(e, "montar_composicao").cumprido, passo(e, "atacar_imperio_treino").cumprido], [false, true]);
      agora = new Date(T0.getTime() + 4 * H);
      const dois = await acao(ana, {
        acao: "atacar",
        alvo: t12,
        tipo: "saque",
        tropas: { infantaria: 10, arqueiros: 5 },
      });
      assertEquals(dois.tutorial.passos, ["montar_composicao", "atacar_imperio_treino"]); // os dois de uma vez
      assert(dois.tutorial.concluido);
      assertEquals(dois.tutorial.recompensa.estratagemas, 1);
      assertEquals((await chamar("estado", ana)).tutorial.estratagemas, 1);
      // tutorial acabou: tudo liberado, e nada mais é entregue
      const casa = await acao(ana, { acao: "construir", tipo: "casa", n: 1 });
      assertEquals([casa.ok, casa.tutorial], [true, undefined]);
    });

    await t.step("sem província livre, a recompensa espera; explorar abre espaço e ela entra", async () => {
      const eva = await novoUsuario("eva@teste");
      const evaId = (await chamar("entrar", eva, { nomeExibicao: "Eva", nomeImperio: "Mileto", civilizacao: "roma" }))
        .imperioId as string;
      await sql`update imperios set pedra = 5000 where id = ${evaId}`;
      const cheio = await acao(eva, { acao: "construir", tipo: "mina", n: 20 }); // todas as províncias
      assertEquals([cheio.ok, cheio.tutorial], [true, undefined]);
      const e = await chamar("estado", eva);
      assertEquals([passo(e, "construir_mina").cumprido, passo(e, "construir_mina").recebido], [true, false]);
      assertEquals((await acao(eva, { acao: "construir", tipo: "casa", n: 1 })).motivo, "tutorial");
      assertEquals((await acao(eva, { acao: "explorar", n: 1 })).tutorial.passos, ["construir_mina"]);
      assertEquals((await chamar("estado", eva)).estado.construcoes.mina, 21);
    });

    await t.step("obrigatório: um império novo faz o tutorial todo só com o que tem (sem governar)", async () => {
      const davi = await novoUsuario("davi@teste");
      await chamar("entrar", davi, { nomeExibicao: "Davi", nomeImperio: "Sardes", civilizacao: "persia" });
      const fazer = async (pedido: Json) => {
        const r = await acao(davi, pedido);
        assert(r.ok, `${JSON.stringify(pedido)}: ${r.mensagem}`);
      };
      await fazer({ acao: "construir", tipo: "mina", n: 1 });
      await fazer({ acao: "construir", tipo: "fazenda", n: 1 });
      await fazer({ acao: "construir", tipo: "mercado", n: 1 });
      await fazer({ acao: "explorar", n: 1 });
      await fazer({ acao: "governar", n: 5 });
      await fazer({ acao: "treinar", tipo: "infantaria", n: 1 });
      await fazer({
        acao: "predefinicao",
        posicao: 0,
        nome: "Defesa",
        papel: "defesa",
        tropas: { infantaria: 10 },
        formacao: "muralha_de_escudos",
      });
      await fazer({ acao: "espionar", alvo: t12 });
      await fazer({ acao: "treinar", tipo: "arqueiros", n: 5 });
      await fazer({ acao: "atacar", alvo: t12, tipo: "saque", tropas: { infantaria: 20, arqueiros: 5 } });
      const e = await chamar("estado", davi);
      assert(e.tutorial.passos.every((p: Json) => p.recebido), JSON.stringify(e.estado.recursos));
    });

    await t.step("pular: tudo o que falta de uma vez, marcado como pulado", async () => {
      await chamar("entrar", bia, { nomeExibicao: "Bia", nomeImperio: "Tebas", civilizacao: "egito" });
      const antes = await chamar("estado", bia);
      const r = await acao(bia, { acao: "pular_tutorial" });
      assert(r.ok);
      assertEquals(r.passos.length, CONFIG_JSON.tutorial.length);
      const e = await chamar("estado", bia);
      assertEquals(e.estado.construcoes, { mina: 1 });
      assertEquals(e.estado.tropas, { infantaria: 50, espioes: 10 });
      assertEquals(Math.floor(e.estado.recursos.comida), Math.floor(antes.estado.recursos.comida) + 300);
      assertEquals(e.estado.turnos, antes.estado.turnos + 2);
      assertEquals(e.tutorial.estratagemas, 1);
      for (const p of e.tutorial.passos) assertEquals([p.cumprido, p.recebido], [false, true]);
      const linhas = await sql`select pulado from imperio_tutorial where imperio_id = ${e.imperio.id}`;
      assert(linhas.every((l) => l.pulado));
      assertEquals((await acao(bia, { acao: "pular_tutorial" })).motivo, "tutorial_concluido");
      assert((await acao(bia, { acao: "construir", tipo: "casa", n: 1 })).ok); // pulou: tudo liberado
      // quem já recebeu parte pula só o resto
      const cris = await novoUsuario("cris@teste");
      await chamar("entrar", cris, { nomeExibicao: "Cris", nomeImperio: "Delfos", civilizacao: "roma" });
      assertEquals((await acao(cris, { acao: "construir", tipo: "mina", n: 1 })).tutorial.passos, ["construir_mina"]);
      const resto = await acao(cris, { acao: "pular_tutorial" });
      assertFalse(resto.passos.includes("construir_mina"));
      assertEquals((await chamar("estado", cris)).estado.construcoes.mina, 2); // a mina do passo já tinha vindo
      assertEquals((await acao(ana, { acao: "pular_tutorial" })).motivo, "tutorial_concluido"); // Ana fez tudo
    });
  } finally {
    await sql.end();
  }
});
