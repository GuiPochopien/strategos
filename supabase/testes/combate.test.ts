/**
 * Testes do combate no servidor (alvos, ataque, espionagem, trégua, formação, relatórios)
 * contra um Postgres local, com o autenticador falso de servico.test.ts.
 */
import { assert, assertEquals, assertExists, assertFalse, assertNotEquals, assertRejects } from "@std/assert";
import { criarBancoDeTeste, jsonModoAntigo, type Sql } from "./banco.ts";
import { criarHandler } from "../functions/_shared/http.ts";
import { ErroServico } from "../functions/_shared/erros.ts";
import { criarImperiosDeTreino } from "../../ferramentas/criar_treino.ts";

// tutorial obrigatório desligado: aqui se testa o resto do jogo (o tutorial tem o próprio teste)
const BASE = jsonModoAntigo();
// as regras de antes da decisão 50 (treino não encerra a proteção; em trégua não se ataca): as novas têm teste próprio
const CONFIG_JSON = {
  ...BASE,
  tutorial_obrigatorio: false,
  espionagem: { ...BASE.espionagem, vale_contra_treino: false },
  tregua: { ...BASE.tregua, atacar_encerra: false },
};
const H = 3_600_000;
const T0 = new Date(Date.UTC(2026, 11, 1, 12));

// deno-lint-ignore no-explicit-any
type Json = any;

Deno.test("combate no servidor", async (t) => {
  const sql: Sql = await criarBancoDeTeste(6);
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
  const previa = (u: string, corpo: unknown) => chamar("previa", u, corpo);
  const novoUsuario = async (email: string) =>
    (await sql`insert into auth.users (email) values (${email}) returning id`)[0].id as string;
  const imperio = async (id: string) => (await sql`select * from imperios where id = ${id}`)[0];
  const tropas = async (id: string) =>
    Object.fromEntries(
      (await sql`select tipo, quantidade from imperio_tropas where imperio_id = ${id}`).map((r) => [
        r.tipo,
        r.quantidade,
      ]),
    );
  /** Dá tropas e recursos a um império (dados de teste, gravados direto no banco). */
  const reforcar = async (id: string, q: Record<string, number>) => {
    for (const [tipo, quantidade] of Object.entries(q)) {
      await sql`
        insert into imperio_tropas values (${id}, ${tipo}, ${quantidade})
        on conflict (imperio_id, tipo) do update set quantidade = excluded.quantidade`;
    }
    await sql`update imperios set ouro = 20000, comida = 8000 where id = ${id}`;
  };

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
    const biaId = (await chamar("entrar", bia, { nomeExibicao: "Bia", nomeImperio: "Tebas", civilizacao: "egito" }))
      .imperioId as string;
    const [t12, t20, t45] = await criarImperiosDeTreino(sql, round.id, [12, 20, 45]);
    await reforcar(anaId, { infantaria: 150, arqueiros: 50, espioes: 12 });
    await reforcar(biaId, { infantaria: 120, lanceiros: 40, espioes: 3 });

    await t.step("alvos: só dados públicos, alcance e impérios de treino", async () => {
      const r = await chamar("alvos", ana);
      assertEquals(r.alcance, { min: 10, max: 40 });
      // no alcance: os mais perto no Domínio e os impérios de treino; o de 45 províncias fica de fora
      assertEquals(r.alvos.length, 3);
      const porId = Object.fromEntries(r.alvos.map((a: Json) => [a.id, a]));
      assertEquals(
        Object.keys(porId[t12]).sort(),
        [
          "civilizacao",
          "civilizacaoNome",
          "dominio",
          "dono",
          "elo",
          "emTregua",
          "espionagem",
          "forca",
          "id",
          "noAlcance",
          "nome",
          "prestigio",
          "aliado",
          "protegido",
          "provincias",
          "sigla",
          "treino",
        ].sort(),
      );
      assertEquals([porId[t12].treino, porId[t12].dono, porId[t12].protegido], [true, null, false]);
      assertEquals([porId[biaId].dono, porId[biaId].protegido], ["Bia", true]);
      assertEquals(porId[t45], undefined);
      assertEquals(porId[t12].noAlcance, true);
      // a força só como comparação, nunca o número
      assert(["mais_fraco", "parecido", "mais_forte"].includes(porId[t12].forca));
      // a busca acha pelo nome no round todo, também fora do alcance
      const busca = await chamar("alvos", ana, { busca: "treino 4" });
      assertEquals(busca.busca, "treino 4");
      assertEquals(busca.alvos.map((a: Json) => [a.id, a.noAlcance]), [[t45, false]]);
    });

    await t.step("predefinições: ataque e defesa separados, a da civilização; só a defesa em uso defende", async () => {
      const vazio = await chamar("estado", ana);
      // Roma: a testudo só defende, então o ataque ganha um espaço a mais no lugar do cartão travado
      assertEquals(vazio.predefinicoes, { ataque: [null, null, null], defesa: [null, null, null] }); // 2 + 1 (decisão 48)
      // decisão 34: a formação da civilização vale sozinha em qualquer defesa (se as tropas a atendem)
      assertEquals([vazio.defesaAtiva, vazio.formacaoDefesa], [null, "testudo"]);
      assertEquals(vazio.formacaoCivilizacao, { ataque: null, defesa: "testudo" }); // Roma: a testudo só defende
      assert(vazio.derivados.combate.formacoes.defesa.some((f: Json) => f.id === "testudo" && f.requisitos.infantaria));
      assertEquals(vazio.derivados.combate.turnosAtaque, CONFIG_JSON.acoes_turnos.atacar);
      // a montagem da civilização: toda a infantaria e só o que cabe das outras tropas
      assertEquals(vazio.tropasCivilizacao.defesa.infantaria, vazio.estado.tropas.infantaria);
      assertEquals(vazio.formacoesGerais, false);
      assert((await acao(ana, { acao: "formacao_defesa", posicao: "civilizacao" })).ok);
      let e = await chamar("estado", ana);
      assertEquals([e.defesaAtiva, e.formacaoDefesa], [-1, "testudo"]);
      assert((await acao(ana, { acao: "formacao_defesa", posicao: null })).ok);
      // a montagem é só de tropas: a formação que vier no pedido é ignorada
      const testudo = { acao: "predefinicao", posicao: 0, nome: "Testudo", papel: "defesa", formacao: "testudo" };
      assert((await acao(ana, { ...testudo, tropas: { infantaria: 30, arqueiros: 0 } })).ok);
      e = await chamar("estado", ana);
      // a primeira defesa salva passa a defender
      assertEquals([e.defesaAtiva, e.formacaoDefesa], [0, "testudo"]);
      assertEquals(e.predefinicoes.defesa[0], {
        nome: "Testudo",
        papel: "defesa",
        tropas: { infantaria: 30 },
        formacao: null,
      });
      const ataque = { acao: "predefinicao", posicao: 1, nome: "Rápido", papel: "ataque", tropas: { infantaria: 20 } };
      assert((await acao(ana, { ...ataque, formacao: null })).ok);
      assertEquals((await acao(ana, { ...ataque, posicao: 3 })).motivo, "pedido_invalido"); // 2 + 1 de ataque (posições 0 a 2)
      assertEquals((await acao(ana, { ...ataque, tropas: { espioes: 5 } })).motivo, "pedido_invalido");
      assertEquals((await acao(ana, { ...ataque, papel: "nenhum" })).motivo, "pedido_invalido");
      // decisão 49: só com o que há em casa
      const demais = { infantaria: e.estado.tropas.infantaria + 1 };
      assertEquals((await acao(ana, { ...ataque, tropas: demais })).motivo, "pedido_invalido");
      // escolher a defesa: só uma de defesa salva
      assertEquals((await acao(ana, { acao: "formacao_defesa", posicao: 1 })).motivo, "pedido_invalido");
      assert((await acao(ana, { acao: "formacao_defesa", posicao: null })).ok);
      e = await chamar("estado", ana);
      assertEquals([e.defesaAtiva, e.formacaoDefesa], [null, "testudo"]);
      assert((await acao(ana, { acao: "formacao_defesa", posicao: 0 })).ok);
      assert((await acao(ana, { acao: "predefinicao", papel: "ataque", posicao: 1, apagar: true })).ok);
      e = await chamar("estado", ana);
      assertEquals([e.predefinicoes.ataque[1], e.defesaAtiva], [null, 0]);
    });

    await t.step("ataque com proteção: alvo protegido recusado; atacar treino não encerra a proteção", async () => {
      em(10);
      const recusa = await previa(ana, { acao: "atacar", alvo: biaId, tipo: "saque", tropas: { infantaria: 10 } });
      assertEquals(recusa.motivo, "alvo_protegido");
      const p = await previa(ana, { acao: "atacar", alvo: t12, tipo: "invasao", tropas: { infantaria: 150 } });
      assert(p.ok);
      assertEquals(p.encerraProtecao, false); // império de treino: a proteção continua
      assertEquals(p.relatorio, undefined); // a prévia não mostra nada da batalha
      assertEquals(p.turnosGastos, CONFIG_JSON.acoes_turnos.atacar);
      // a força estimada do próprio ataque não depende do alvo (sem espionagem, nada se sabe dele)
      assert(p.forcaAtaqueEstimada > 0);
      const outro = await previa(ana, { acao: "atacar", alvo: t20, tipo: "invasao", tropas: { infantaria: 150 } });
      assertEquals(outro.forcaAtaqueEstimada, p.forcaAtaqueEstimada);
      // nada gravado pela prévia
      assertEquals((await sql`select count(*)::int as n from batalhas`)[0].n, 0);
    });

    let tropasAnaAntes: Record<string, number> = {};
    let voltaAna = "";
    await t.step("ataque confirmado: batalha gravada com semente, estados e ELO", async () => {
      const antesAna = await imperio(anaId), antesT = await imperio(t12);
      const tropasT = await tropas(t12);
      tropasAnaAntes = await tropas(anaId);
      const r = await acao(ana, {
        acao: "atacar",
        alvo: t12,
        tipo: "invasao",
        tropas: { infantaria: 150, arqueiros: 50 },
        formacao: "muralha_de_escudos", // pede 50% de infantaria
      });
      assert(r.ok, JSON.stringify(r));
      assertExists(r.relatorio);
      const [b] = await sql`select * from batalhas where id = ${r.batalhaId}`;
      assertEquals(Number(b.atacante_id), Number(anaId));
      assertEquals(b.razao, r.relatorio.razao);
      assertEquals(b.atacante_venceu, r.relatorio.atacanteVenceu);
      assert(Number(b.semente) >= 0);
      assertEquals(b.defensor_antes.estado.tropas, tropasT);

      const depoisAna = await imperio(anaId), depoisT = await imperio(t12);
      assert(depoisAna.protegido_ate > agora); // atacou treino: continua protegida
      assertEquals(depoisAna.provincias + depoisT.provincias, antesAna.provincias + antesT.provincias);
      assertEquals(depoisAna.n_batalhas, 1);
      assertEquals(depoisT.n_batalhas, 1);
      assert(depoisAna.elo !== antesAna.elo);
      for (const [tipo, n] of Object.entries(r.relatorio.perdas.defensor)) {
        assertEquals((await tropas(t12))[tipo], tropasT[tipo] - (n as number));
      }
      const [a] = await sql`select * from acoes where id = ${b.acao_id}`;
      assertEquals([a.tipo, a.aceita, a.turnos_gastos], ["atacar", true, CONFIG_JSON.acoes_turnos.atacar]);
      assertEquals(a.criado_em.getTime(), agora.getTime());

      const rel = await chamar("relatorios", ana);
      assertEquals(rel.batalhas.length, 1);
      assertEquals([rel.batalhas[0].papel, rel.batalhas[0].oponente.id], ["ataque", t12]);

      // os sobreviventes saem de casa e voltam em marcha: infantaria 20 min, contra treino pela metade
      assertEquals(
        r.minutosRetorno,
        CONFIG_JSON.combate.retorno.minutos.infantaria * CONFIG_JSON.combate.retorno.fator_treino,
      );
      assertEquals(new Date(r.voltaEm).getTime(), agora.getTime() + r.minutosRetorno * 60_000);
      voltaAna = r.voltaEm;
      const emCasa = await tropas(anaId);
      assertEquals(emCasa.infantaria, tropasAnaAntes.infantaria - 150);
      assertEquals(emCasa.arqueiros, tropasAnaAntes.arqueiros - 50);
      const [m] = await sql`select * from marchas where batalha_id = ${r.batalhaId}`;
      assertEquals(m.entregue, false);
      assertEquals(m.volta_em.getTime(), new Date(r.voltaEm).getTime());
      for (const tipo of ["infantaria", "arqueiros"]) {
        assertEquals(m.tropas[tipo] ?? 0, r.relatorio.enviadas[tipo] - (r.relatorio.perdas.atacante[tipo] ?? 0));
      }
    });

    await t.step("volta das tropas: fora de casa não atacam; chegam com o saque pelo relógio", async () => {
      const e = await chamar("estado", ana);
      assertEquals(e.marchas.length, 1);
      assertEquals([e.marchas[0].alvo.id, e.marchas[0].tipo, e.marchas[0].voltaEm], [t12, "invasao", voltaAna]);
      const [m] = await sql`select * from marchas where imperio_id = ${anaId}`;
      assertEquals(e.estado.tropasFora.infantaria, m.tropas.infantaria);
      // quem está em marcha não pode ser mandado de novo
      const emCasa = (await tropas(anaId)).infantaria;
      const p = await previa(ana, { acao: "atacar", alvo: t20, tipo: "saque", tropas: { infantaria: emCasa + 1 } });
      assertEquals(p.motivo, "tropas_insuficientes");

      // chegou: a leitura já mostra as tropas em casa, sem gravar nada
      agora = new Date(new Date(voltaAna).getTime() + 1000);
      const depois = await chamar("estado", ana);
      assertEquals(depois.marchas, []);
      assertEquals(depois.estado.tropas.infantaria, emCasa + m.tropas.infantaria);
      assertEquals((await tropas(anaId)).infantaria, emCasa);
      const aus = await chamar("ausencia", ana);
      assertEquals(aus.exercitosVoltaram.length, 1);
      assertEquals([aus.exercitosVoltaram[0].alvo.id, aus.exercitosVoltaram[0].tropas], [t12, m.tropas]);
      // a próxima ação grava a chegada uma vez só
      assert((await acao(ana, { acao: "governar", n: 1 })).ok);
      assertEquals((await tropas(anaId)).infantaria, emCasa + m.tropas.infantaria);
      assertEquals((await sql`select entregue from marchas where id = ${m.id}`)[0].entregue, true);
      assert((await acao(ana, { acao: "governar", n: 1 })).ok);
      assertEquals((await tropas(anaId)).infantaria, emCasa + m.tropas.infantaria);
    });

    await t.step("espionagem: a prévia só mostra o custo; sucesso aparece nos alvos", async () => {
      em(80); // proteções de início acabaram
      const p = await previa(ana, { acao: "espionar", alvo: t20 });
      assertEquals(p, {
        confirmada: false,
        pedido: { acao: "espionar", alvo: t20 },
        ok: true,
        turnosGastos: 1,
        encerraProtecao: false,
        encerraTregua: false,
      });
      const ataque = { acao: "atacar", alvo: t20, tipo: "saque", tropas: { infantaria: 10 }, formacao: null };
      const antes = (await previa(ana, ataque)).forcaAtaqueEstimada;
      let r: Json = null;
      for (let i = 0; i < 25 && !r?.relatorio?.sucesso; i++) r = await acao(ana, { acao: "espionar", alvo: t20 });
      assert(r.relatorio.sucesso, "a chance é alta; deveria ter acertado");
      const alvo = (await chamar("alvos", ana)).alvos.find((a: Json) => a.id === t20);
      assertEquals(alvo.espionagem.relatorio.forcaDefesaEstimada, r.relatorio.forcaDefesaEstimada);
      assertEquals(alvo.espionagem.relatorio.formacaoDefesa, null); // os carros do Egito só atacam (decisão 34)
      // com o relatório, a estimativa passa a contar a composição vista e a espionagem
      assertNotEquals((await previa(ana, ataque)).forcaAtaqueEstimada, antes);
      // depois da validade, o relatório some da lista
      em(80 + CONFIG_JSON.espionagem.validade_horas + 1);
      assertEquals((await chamar("alvos", ana)).alvos.find((a: Json) => a.id === t20).espionagem, null);
    });

    await t.step("espionagem que falha: espiões perdidos e o alvo fica sabendo", async () => {
      await sql`update imperio_tropas set quantidade = 600 where imperio_id = ${biaId} and tipo = 'espioes'`;
      let r: Json = null;
      for (let i = 0; i < 10 && (r === null || r.relatorio.sucesso); i++) {
        r = await acao(ana, { acao: "espionar", alvo: biaId });
      }
      assertFalse(r.relatorio.sucesso);
      assert(r.relatorio.espioesPerdidos > 0);
      assertEquals(r.relatorio.forcaDefesaEstimada, null);
      const sofridas = (await chamar("relatorios", bia)).espionagensSofridas;
      assert(sofridas.length >= 1);
      assertEquals(sofridas[0].espiao.id, anaId);
      // espionar sem espiões
      await sql`update imperio_tropas set quantidade = 0 where imperio_id = ${anaId} and tipo = 'espioes'`;
      assertEquals((await acao(ana, { acao: "espionar", alvo: biaId })).motivo, "sem_espioes");
    });

    await t.step("ataques simultâneos ao mesmo alvo rodam um depois do outro", async () => {
      await reforcar(anaId, { infantaria: 150 });
      const antes = await tropas(t20);
      const pedido = { acao: "atacar", alvo: t20, tipo: "saque", tropas: { infantaria: 20 } };
      const [ra, rb] = await Promise.all([acao(ana, pedido), acao(bia, pedido)]);
      assert(ra.ok && rb.ok);
      const depois = await tropas(t20);
      for (const tipo of Object.keys(antes)) {
        const perdas = (ra.relatorio.perdas.defensor[tipo] ?? 0) + (rb.relatorio.perdas.defensor[tipo] ?? 0);
        assertEquals(depois[tipo], antes[tipo] - perdas, tipo);
      }
      // o segundo viu o alvo atacado há pouco: ganhos pela metade
      const fatores = [ra.relatorio.ganhos.fator, rb.relatorio.ganhos.fator].sort();
      assertEquals(fatores, [0.5, 1]);
    });

    await t.step("ataques cruzados (A em B e B em A ao mesmo tempo) não travam", async () => {
      const [ra, rb] = await Promise.all([
        acao(ana, { acao: "atacar", alvo: biaId, tipo: "saque", tropas: { infantaria: 10 } }),
        acao(bia, { acao: "atacar", alvo: anaId, tipo: "saque", tropas: { infantaria: 10 } }),
      ]);
      assert(ra.ok && rb.ok);
    });

    await t.step("limite de ataques sofridos por dia", async () => {
      // t20 já sofreu 2 hoje; mais um cabe, o próximo não
      const pedido = { acao: "atacar", alvo: t20, tipo: "saque", tropas: { infantaria: 5 } };
      assert((await acao(ana, pedido)).ok);
      assertEquals((await acao(ana, pedido)).motivo, "alvo_atacado_demais");
      const [n] = await sql`select count(*)::int as n from acoes where tipo = 'atacar' and not aceita`;
      assert(n.n >= 1); // recusas também ficam no histórico
    });

    await t.step("trégua: custo, bloqueio de ataques, limite por dia e recarga", async () => {
      const inicio = 4 * 24 + 10; // dia 4 do round, às 10 h dele
      em(inicio);
      const p = await previa(bia, { acao: "tregua" });
      assert(p.ok);
      const r = await acao(bia, { acao: "tregua" });
      assert(r.ok);
      assertEquals(r.custo, p.custo);
      assertEquals((await chamar("estado", bia)).treguaAte, r.treguaAte);
      assertEquals(
        (await previa(ana, { acao: "atacar", alvo: biaId, tipo: "saque", tropas: { infantaria: 5 } })).motivo,
        "alvo_em_tregua",
      );
      assertEquals(
        (await previa(bia, { acao: "atacar", alvo: anaId, tipo: "saque", tropas: { infantaria: 5 } })).motivo,
        "em_tregua",
      );
      assertEquals((await previa(bia, { acao: "tregua" })).motivo, "em_tregua");
      em(inicio + CONFIG_JSON.tregua.duracao_horas + 1); // acabou, mesmo dia
      assertEquals((await previa(bia, { acao: "tregua" })).motivo, "limite_diario");
      em(5 * 24 + 1); // dia seguinte, mas a recarga ainda não terminou
      assertEquals((await previa(bia, { acao: "tregua" })).motivo, "recarga");
      em(inicio + CONFIG_JSON.tregua.duracao_horas + CONFIG_JSON.tregua.recarga_horas);
      assert((await previa(bia, { acao: "tregua" })).ok);
    });

    await t.step("espionar um jogador encerra a trégua de quem espiona; treino não", async () => {
      assert((await acao(bia, { acao: "tregua" })).ok);
      const fim = (await imperio(biaId)).tregua_ate;
      assert(fim > agora);
      const treino = await previa(bia, { acao: "espionar", alvo: t12 });
      assertEquals([treino.encerraProtecao, treino.encerraTregua], [false, false]);
      const p = await previa(bia, { acao: "espionar", alvo: anaId });
      assertEquals([p.encerraProtecao, p.encerraTregua], [false, true]);
      assertEquals((await imperio(biaId)).tregua_ate.getTime(), fim.getTime()); // a prévia não grava
      const r = await acao(bia, { acao: "espionar", alvo: anaId });
      assert(r.ok, JSON.stringify(r));
      assertEquals(r.encerraTregua, true);
      assertEquals((await imperio(biaId)).tregua_ate.getTime(), agora.getTime());
    });

    await t.step("pedidos inválidos e alvos de fora", async () => {
      const r1 = await acao(ana, { acao: "atacar", alvo: "abc", tipo: "saque", tropas: {} });
      assertEquals([r1.ok, r1.motivo], [false, "pedido_invalido"]);
      const r2 = await acao(ana, { acao: "atacar", alvo: anaId, tipo: "saque", tropas: { infantaria: 1 } });
      assertEquals(r2.motivo, "alvo_invalido");
      const r3 = await acao(ana, { acao: "atacar", alvo: "999999", tipo: "saque", tropas: { infantaria: 1 } });
      assertEquals(r3.motivo, "alvo_invalido");
      const r4 = await acao(ana, { acao: "atacar", alvo: t20, tipo: "saque", tropas: { espioes: 1 } });
      assertEquals(r4.motivo, "pedido_invalido");
      const n = (await sql`select count(*)::int as n from acoes where tipo in ('invalida', 'atacar') and not aceita`)[0]
        .n;
      assert(n >= 4);
    });

    await t.step("impérios de treino não entram na mediana de províncias", async () => {
      const estado = await chamar("estado", ana);
      assertExists(estado.derivados);
      const [m] = await sql`
        select percentile_cont(0.5) within group (order by provincias) as m from imperios where not treino`;
      assert(m.m < 45);
    });
    await t.step("ranking: Domínio e Estratego ordenados, com a posição do próprio império", async () => {
      const r = await chamar("ranking", ana);
      // os impérios de treino não ocupam posição em nenhum ranking (Pacote B)
      const n = (await sql`select count(*)::int as n from imperios where entrada_em <= ${agora} and not treino`)[0].n;
      assertEquals(r.total, n);
      assertEquals(r.round.nome, "Alfa 1");
      for (const aba of [r.dominio, r.estratego]) {
        assertEquals(aba.lista.map((l: Json) => l.posicao), aba.lista.map((_: Json, i: number) => i + 1));
        for (let i = 1; i < aba.lista.length; i++) assert(aba.lista[i - 1].valor >= aba.lista[i].valor);
        assertEquals([aba.voce.id, aba.voce.proprio], [anaId, true]);
        assertEquals(aba.lista.filter((l: Json) => l.proprio).length, 1);
        assert(Number.isInteger(aba.voce.valor));
      }
      // Estratego é o ELO guardado; impérios de treino ficam de fora
      for (const l of r.estratego.lista) {
        assertEquals(l.valor, Math.round((await imperio(l.id)).elo));
      }
      assertEquals(r.dominio.lista.find((l: Json) => l.id === t45), undefined);
      assertEquals(r.dominio.lista.find((l: Json) => l.id === biaId).dono, "Bia");
      // só totais, nunca as parcelas do domínio (força do exército, riqueza)
      assertEquals(Object.keys(r.dominio.voce).sort(), [
        "civilizacao",
        "civilizacaoNome",
        "dono",
        "id",
        "noAlcance",
        "nome",
        "posicao",
        "proprio",
        "sigla",
        "treino",
        "valor",
      ]);
      // rankings de batalha: os impérios de treino ficam de fora (e as batalhas contra eles não contam)
      for (const aba of [r.arrasados, r.defesas, r.saque, r.conquista, r.abatidos]) {
        assertFalse(aba.lista.some((l: Json) => l.treino));
      }
      assertEquals(r.saque.voce.valor, 0); // Ana só atacou impérios de treino
    });
    await t.step("notícias: batalhas, entradas e tréguas públicas; o resto só para o próprio império", async () => {
      const daAna = (await chamar("noticias", ana)).noticias as Json[];
      const daBia = (await chamar("noticias", bia)).noticias as Json[];
      // nada de antes da fundação do próprio império
      const [{ entrada }] = await sql`select entrada_em as entrada from imperios where id = ${biaId}`;
      assert(daBia.every((n) => n.em >= (entrada as Date).toISOString()));
      for (const lista of [daAna, daBia]) {
        for (let i = 1; i < lista.length; i++) assert(lista[i - 1].em >= lista[i].em);
      }
      const nBatalhas = (await sql`select count(*)::int as n from batalhas where criado_em <= ${agora}`)[0].n;
      assertEquals(daAna.filter((n) => n.tipo === "batalha").length, Math.min(nBatalhas, 30));
      // a invasão de Ana em t12: pública, com as províncias tomadas; o prestígio só para quem lutou
      const [b] = await sql`
        select id::text as id, relatorio from batalhas where atacante_id = ${anaId} and defensor_id = ${t12}
        order by id limit 1`;
      const paraAna = daAna.find((n) => n.id === `batalha-${b.id}`);
      const paraBia = daBia.find((n) => n.id === `batalha-${b.id}`);
      assertEquals([paraAna.papel, paraAna.prestigio], ["ataque", b.relatorio.prestigio.atacante]);
      assertEquals([paraBia.papel, paraBia.prestigio], [null, null]);
      assertEquals(paraBia.provinciasTomadas, b.relatorio.ganhos.provincias);
      assertEquals(paraBia.atacante.civilizacaoNome, "Roma");
      assertFalse("relatorio" in paraBia || "ganhos" in paraBia || "perdas" in paraBia);
      // a espionagem fracassada de Ana: só Bia (o alvo) fica sabendo
      assert(daBia.some((n) => n.tipo === "espionagem_sofrida" && n.espiao.id === anaId));
      assertFalse(daAna.some((n) => n.tipo === "espionagem_sofrida" && n.espiao.id === anaId));
      // quem espionou vê a própria falha, com a chance e os espiões perdidos
      assert(daAna.some((n) => n.tipo === "espionagem_falhou" && n.alvo.id === biaId && n.espioesPerdidos >= 0));
      assertFalse(daBia.some((n) => n.tipo === "espionagem_falhou"));
      // trégua e entrada são públicas; impérios de treino não "entram"
      assert(daAna.some((n) => n.tipo === "tregua" && n.imperio.id === biaId));
      assert(daAna.some((n) => n.tipo === "entrada" && n.imperio.id === biaId));
      assertFalse(daAna.some((n) => n.tipo === "entrada" && n.imperio.id === t12));

      // histórico de um império: só o que o envolve, mais as tentativas de quem olha contra ele (só ele vê)
      const historico = (await chamar("noticias", ana, { imperio: biaId })).noticias as Json[];
      assert(historico.length > 0);
      for (const n of historico) {
        const ids = n.tipo === "batalha"
          ? [n.atacante.id, n.defensor.id]
          : n.tipo === "espionagem_falhou" || n.tipo === "sabotagem_feita"
          ? [n.alvo.id]
          : [n.imperio?.id];
        assert(ids.includes(biaId), JSON.stringify(n));
      }
      assert(historico.some((n) => n.tipo === "espionagem_falhou"));
      const vistoPorOutro = (await chamar("noticias", bia, { imperio: biaId })).noticias as Json[];
      assertFalse(vistoPorOutro.some((n) => n.tipo === "espionagem_falhou" || n.tipo === "sabotagem_feita"));
      await assertRejects(() => chamar("noticias", ana, { imperio: "abc" }), Error, "400");
      await assertRejects(() => chamar("noticias", ana, { imperio: "999999" }), Error, "404");
    });
  } finally {
    await sql.end();
  }
});
