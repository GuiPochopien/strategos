/**
 * Testes das alianças no servidor (decisão 35): criar, convidar, pedir, cargos, expulsar, espera ao sair, inimigas,
 * mural, aliados que não se atacam, espionagens divididas e notícias, contra um Postgres local.
 */
import { assert, assertEquals, assertFalse } from "@std/assert";
import { criarBancoDeTeste, jsonModoAntigo, type Sql } from "./banco.ts";
import { criarHandler } from "../functions/_shared/http.ts";
import { ErroServico } from "../functions/_shared/erros.ts";

const CONFIG_JSON = {
  ...jsonModoAntigo(),
  tutorial_obrigatorio: false,
};
const H = 3_600_000;
const T0 = new Date(Date.UTC(2026, 11, 1, 12));

// deno-lint-ignore no-explicit-any
type Json = any;

Deno.test("alianças no servidor", async (t) => {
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
  const assertRejectsRota = async (f: () => Promise<unknown>) => {
    let erro = "";
    try {
      await f();
    } catch (e) {
      erro = String(e);
    }
    assert(erro.includes("round_encerrado"), erro);
  };
  const al = (u: string, corpo: Record<string, unknown>) => chamar("acao", u, { acao: "alianca", ...corpo });
  const novoUsuario = async (email: string) =>
    (await sql`insert into auth.users (email) values (${email}) returning id`)[0].id as string;

  try {
    const [cfg] = await sql`
      insert into config_regras (versao, conteudo) values ('v0.3', ${sql.json(CONFIG_JSON)}) returning id`;
    await sql`
      insert into rounds (nome, config_id, inicio, fim, estado)
      values ('Alfa 1', ${cfg.id}, ${T0}, ${new Date(T0.getTime() + 14 * 24 * H)}, 'ativo')`;
    const nomes = ["Ana", "Bia", "Caio", "Davi"];
    const civs = ["roma", "egito", "esparta", "persia"];
    const u: string[] = [], id: string[] = [];
    for (let i = 0; i < 4; i++) {
      u.push(await novoUsuario(`${nomes[i]}@teste`));
      id.push(
        (await chamar("entrar", u[i], {
          nomeExibicao: nomes[i],
          nomeImperio: `Reino ${nomes[i]}`,
          civilizacao: civs[i],
        }))
          .imperioId,
      );
    }
    const [ana, bia, caio, davi] = u;
    const [anaId, biaId, caioId, daviId] = id;
    let legiao = "";

    await t.step("criar: nome e sigla conferidos; quem cria vira líder", async () => {
      const curta = await al(ana, { op: "criar", nome: "Le", sigla: "LEG" });
      assertEquals([curta.ok, curta.motivo], [false, "pedido_invalido"]);
      const previa = await chamar("previa", ana, { acao: "alianca", op: "criar", nome: "Legião", sigla: "leg" });
      assert(previa.ok);
      assertEquals((await chamar("alianca", ana)).alianca, null); // a prévia não grava
      const r = await al(ana, { op: "criar", nome: "Legião", sigla: "leg", descricao: "Pela glória" });
      assert(r.ok);
      assertEquals(r.alianca.sigla, "LEG");
      legiao = r.alianca.id;
      const p = await chamar("alianca", ana);
      assertEquals([p.alianca.cargo, p.alianca.descricao, p.alianca.membros.length], ["lider", "Pela glória", 1]);
      assert(p.alianca.permissoes.includes("dissolver"));
      assertEquals((await chamar("estado", ana)).alianca.sigla, "LEG");
      // sigla repetida é recusada
      const outra = await al(davi, { op: "criar", nome: "Outra", sigla: "LEG" });
      assertEquals(outra.motivo, "nome_em_uso");
      assert((await sql`select 1 from alianca_eventos where tipo = 'criar' and not aceita`).length > 0);
    });

    await t.step("convite: o líder convida, o convidado aceita e vira membro", async () => {
      const c = await al(ana, { op: "convidar", imperio: biaId });
      assert(c.ok);
      const p = await chamar("alianca", bia);
      assertEquals(p.convites.length, 1);
      assertEquals(p.convites[0].alianca.sigla, "LEG");
      assertEquals((await al(davi, { op: "responder", convite: c.convite, aceitar: true })).motivo, "sem_permissao");
      assert((await al(bia, { op: "responder", convite: c.convite, aceitar: true })).ok);
      const membros = (await chamar("alianca", ana)).alianca.membros;
      assertEquals(membros.map((m: Json) => m.cargo), ["lider", "membro"]);
      // decisão 50: o líder vê todos os impérios do round sem aliança (não só os de perto)
      const livres = (await chamar("alianca", ana)).alianca.semAlianca.map((i: Json) => i.id).sort();
      assertEquals(livres, [caioId, daviId].sort());
      assertEquals((await chamar("alianca", bia)).alianca.semAlianca, []); // membro não convida
      // membro não convida
      assertEquals((await al(bia, { op: "convidar", imperio: caioId })).motivo, "sem_permissao");
    });

    await t.step("pedido: o império pede, um conselheiro aceita", async () => {
      assert((await al(ana, { op: "cargo", imperio: biaId, cargo: "conselheiro" })).ok);
      // decisão 50: Domínio mínimo para pedir entrada (só o líder muda)
      assertEquals((await al(bia, { op: "minimo", dominio: 5 })).motivo, "sem_permissao");
      assert((await al(ana, { op: "minimo", dominio: 1_000_000 })).ok);
      const painelCaio = await chamar("alianca", caio);
      assertEquals(painelCaio.aliancas[0].dominioMinimo, 1_000_000);
      assert(painelCaio.meuDominio > 0);
      assertEquals((await al(caio, { op: "pedir", alianca: legiao })).motivo, "dominio_baixo");
      assert((await al(ana, { op: "minimo", dominio: 0 })).ok);
      const pd = await al(caio, { op: "pedir", alianca: legiao });
      assert(pd.ok);
      assertEquals((await chamar("alianca", bia)).alianca.pedidos.length, 1);
      assert((await al(bia, { op: "responder", convite: pd.convite, aceitar: true })).ok);
      assertEquals((await chamar("alianca", caio)).alianca.cargo, "membro");
      // o conselheiro não expulsa outro conselheiro nem muda cargos
      assertEquals((await al(bia, { op: "cargo", imperio: caioId, cargo: "conselheiro" })).motivo, "sem_permissao");
    });

    await t.step("aliados não se atacam, não se espionam nem se sabotam", async () => {
      em(4 * 24 + 1); // acabou a proteção de início
      await sql`insert into imperio_tropas values (${anaId}, 'espioes', 400) on conflict do nothing`;
      await sql`insert into imperio_tropas values (${anaId}, 'infantaria', 100) on conflict do nothing`;
      for (const pedido of [{ acao: "espionar", alvo: biaId }, { acao: "sabotar", alvo: biaId }]) {
        const r = await chamar("acao", ana, pedido);
        assertEquals([r.ok, r.motivo], [false, "aliado"]);
      }
      const ataque = await chamar("previa", ana, {
        acao: "atacar",
        alvo: biaId,
        tipo: "saque",
        tropas: { infantaria: 10 },
      });
      assertEquals(ataque.motivo, "aliado");
      const alvos = (await chamar("alvos", ana)).alvos;
      const b = alvos.find((x: Json) => x.id === biaId);
      assertEquals([b.sigla, b.aliado], ["LEG", true]);
      assertEquals(alvos.find((x: Json) => x.id === daviId).aliado, false);
    });

    await t.step("espionagens divididas: a de Ana aparece para Bia", async () => {
      let r: Json = {};
      for (let i = 0; i < 20 && !r.relatorio?.sucesso; i++) {
        r = await chamar("acao", ana, { acao: "espionar", alvo: daviId });
      }
      assert(r.relatorio?.sucesso);
      const daBia = (await chamar("alvos", bia)).alvos.find((x: Json) => x.id === daviId);
      assertEquals(daBia.espionagem.por, "Reino Ana");
      // decisão 50: o aliado vê só o resumo (a força da defesa), sem as tropas nem a formação
      assertEquals([daBia.espionagem.relatorio.resumo, daBia.espionagem.relatorio.composicao], [true, null]);
      assert(daBia.espionagem.relatorio.forcaDefesaEstimada !== null);
      const daAna = (await chamar("alvos", ana)).alvos.find((x: Json) => x.id === daviId);
      assertEquals(daAna.espionagem.por, null);
      assert(daAna.espionagem.relatorio.composicao !== null);
      // decisão 50: a espionagem feita entra no histórico de quem espionou
      const noticias = (await chamar("noticias", ana, { imperio: daviId })).noticias;
      assert(
        noticias.some((n: Json) => n.tipo === "espionagem_feita"),
        JSON.stringify(noticias.map((n: Json) => n.tipo)),
      );
      assertEquals((await chamar("alvos", davi)).alvos.find((x: Json) => x.id === anaId).espionagem, null);
    });

    await t.step("inimigas e prestígio extra; mural", async () => {
      const g = await al(davi, { op: "criar", nome: "Horda", sigla: "HRD" });
      assert(g.ok);
      assertEquals((await al(bia, { op: "inimigo", alianca: g.alianca.id, inimigo: true })).motivo, "sem_permissao");
      assert((await al(ana, { op: "inimigo", alianca: g.alianca.id, inimigo: true })).ok);
      assertEquals((await chamar("alianca", ana)).alianca.inimigos[0].sigla, "HRD");
      assertEquals((await chamar("alianca", davi)).alianca.inimigoDe[0].sigla, "LEG");
      assertFalse((await al(caio, { op: "mural", texto: "   " })).ok);
      assert((await al(caio, { op: "mural", texto: "Atacamos a Horda amanhã" })).ok);
      const mural = (await chamar("alianca", ana)).alianca.mural;
      assertEquals([mural[0].texto, mural[0].autor.id], ["Atacamos a Horda amanhã", caioId]);
      assertEquals((await chamar("alianca", davi)).alianca.mural.length, 0);

      const tipos = (await chamar("noticias", davi)).noticias.map((n: Json) => n.tipo);
      for (const tipo of ["alianca_criada", "alianca_entrada", "alianca_inimiga"]) assert(tipos.includes(tipo), tipo);
    });

    await t.step("batalha entre inimigas aparece nas notícias", async () => {
      await sql`update imperio_tropas set quantidade = 300 where imperio_id = ${anaId} and tipo = 'infantaria'`;
      const r = await chamar("acao", ana, {
        acao: "atacar",
        alvo: daviId,
        tipo: "saque",
        tropas: { infantaria: 300 },
      });
      assert(r.ok, JSON.stringify(r));
      assert(r.relatorio.contraInimigo);
      const n = (await chamar("noticias", bia)).noticias.find((x: Json) => x.tipo === "batalha");
      assertEquals([n.entreInimigos, n.atacante.sigla, n.defensor.sigla], [true, "LEG", "HRD"]);
    });

    await t.step("rankings: batalhas e alianças", async () => {
      const r = await chamar("ranking", bia);
      const [b] = await sql`select atacante_venceu, ganhos from batalhas where atacante_id = ${anaId}`;
      const g = b.ganhos;
      const daAna = (lista: Json[]) => lista.find((l: Json) => l.id === anaId);
      if (b.atacante_venceu) {
        assertEquals(daAna(r.saque.lista).valor, Math.floor(g.ouro + g.comida + g.pedra + g.ferro));
        assertEquals(r.defesas.lista.find((l: Json) => l.id === daviId).valor, 0);
      } else {
        assertEquals(r.defesas.lista.find((l: Json) => l.id === daviId).valor, 1);
      }
      assertEquals(daAna(r.dominio.lista).sigla, "LEG");
      for (const k of ["arrasados", "conquista"]) assert(Array.isArray(r[k].lista), k);
      // aliança: soma do Domínio dos membros
      const leg = r.aliancas.lista.find((a: Json) => a.sigla === "LEG");
      const membros = r.dominio.lista.filter((l: Json) => l.sigla === "LEG");
      assertEquals(leg.valor, membros.reduce((s: number, l: Json) => s + l.valor, 0));
      assertEquals([leg.membros, r.aliancas.voce.sigla], [3, "LEG"]);
      assert(r.aliancas.lista.some((a: Json) => a.sigla === "HRD"));
    });

    await t.step("expulsar, sair e esperar para entrar em outra", async () => {
      assertEquals((await al(bia, { op: "expulsar", imperio: anaId })).motivo, "sem_permissao");
      assert((await al(bia, { op: "expulsar", imperio: caioId })).ok);
      assertEquals((await chamar("estado", caio)).alianca, null);
      const espera = await al(caio, { op: "pedir", alianca: legiao });
      assertEquals(espera.motivo, "espera");
      assertEquals((await chamar("alianca", caio)).horasParaEntrar, CONFIG_JSON.aliancas.espera_apos_sair_horas);
      // o líder só sai depois de passar a liderança
      assertEquals((await al(ana, { op: "sair" })).motivo, "lider_sai");
      assert((await al(ana, { op: "lideranca", imperio: biaId })).ok);
      assertEquals((await chamar("alianca", bia)).alianca.cargo, "lider");
      assert((await al(ana, { op: "sair" })).ok);
      em(4 * 24 + 1 + CONFIG_JSON.aliancas.espera_apos_sair_horas + 1);
      assert((await al(caio, { op: "pedir", alianca: legiao })).ok);
    });

    await t.step("dissolver: todos saem e a sigla fica livre", async () => {
      assert((await al(bia, { op: "dissolver" })).ok);
      assertEquals((await chamar("estado", bia)).alianca, null);
      assertEquals((await chamar("alianca", caio)).pedidos.length, 0); // o pedido aberto foi cancelado
      em(4 * 24 + 1 + 2 * CONFIG_JSON.aliancas.espera_apos_sair_horas + 2);
      assert((await al(bia, { op: "criar", nome: "Nova Legião", sigla: "LEG" })).ok);
    });
    await t.step("fim do round: resultado com medalhas e o próximo round", async () => {
      assertEquals((await chamar("encerramento", ana)).encerrado, null); // o round ainda corre
      em(14 * 24 + 1);
      const fim = (await chamar("encerramento", ana)).encerrado;
      assertEquals(fim.round.nome, "Alfa 1");
      assertEquals(fim.imperio.id, anaId);
      const ouro = CONFIG_JSON.fim_do_round.medalhas[0];
      const primeiro = fim.rankings.dominio.lista[0];
      const m = fim.medalhas.find((x: Json) => x.ranking === "dominio" && x.posicao === 1);
      assertEquals([m.id, m.medalha, m.titulo, m.nome], [
        primeiro.id,
        ouro,
        CONFIG_JSON.fim_do_round.titulos.dominio,
        primeiro.nome,
      ]);
      // os impérios de treino ficam de fora do resultado
      assertFalse(fim.rankings.dominio.lista.some((l: Json) => l.treino));
      // sem medalha para quem tem zero
      assertFalse(fim.medalhas.some((x: Json) => x.valor <= 0));
      for (const x of fim.minhas) assert(x.id === anaId || x.ranking === "alianca");
      assert(fim.rankings.dominio.lista.length <= CONFIG_JSON.fim_do_round.mostrados_por_ranking);
      assertEquals(fim.proximo, null);
      // depois do fim, nada é aceito
      await assertRejectsRota(() => al(ana, { op: "mural", texto: "tarde demais" }));

      // o administrador abre o próximo round: o resultado continua e aponta para ele
      await sql`update rounds set estado = 'encerrado'`;
      await sql`
        insert into rounds (nome, config_id, inicio, fim, estado)
        select 'Alfa 2', config_id, ${agora}, ${new Date(agora.getTime() + 14 * 24 * H)}, 'ativo' from rounds limit 1`;
      const depois = (await chamar("encerramento", ana)).encerrado;
      assertEquals(depois.round.nome, "Alfa 1");
      assertEquals([depois.proximo.nome, depois.proximo.temImperio], ["Alfa 2", false]);
      assertEquals((await chamar("round", ana)).temImperio, false);
    });

    await t.step("banco sem a migração: o erro diz para rodar o db push", async () => {
      await sql`drop table alianca_membros cascade`;
      let erro = "";
      try {
        await chamar("encerramento", ana);
      } catch (e) {
        erro = String(e);
      }
      assert(erro.includes("banco_desatualizado") && erro.includes("db push"), erro);
    });
  } finally {
    await sql.end();
  }
});
