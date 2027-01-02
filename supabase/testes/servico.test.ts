/**
 * Testes do servidor (funções em supabase/functions/_shared) contra um Postgres local.
 * O login do Supabase é trocado por um autenticador falso: o token é o próprio id do usuário.
 */
import { assert, assertAlmostEquals, assertEquals, assertExists } from "@std/assert";
import { criarBancoDeTeste, jsonModoAntigo, type Sql } from "./banco.ts";
import { criarHandler } from "../functions/_shared/http.ts";
import { ErroServico } from "../functions/_shared/erros.ts";
import { carregarConfig, climaDoDia, executarLote, gastarTurnos, riquezaBruta } from "../functions/_shared/deps.ts";

// tutorial obrigatório desligado: aqui se testa o resto do jogo (o tutorial tem o próprio teste)
const CONFIG_JSON = {
  ...jsonModoAntigo(),
  tutorial_obrigatorio: false,
};
const CONFIG = carregarConfig(CONFIG_JSON);
const H = 3_600_000;
const T0 = new Date(Date.UTC(2026, 11, 1, 12));

// deno-lint-ignore no-explicit-any
type Json = any;

Deno.test("servidor do jogo (função jogo)", async (t) => {
  const sql: Sql = await criarBancoDeTeste(4);
  let agora = new Date(T0.getTime() + 2 * H);
  const handler = criarHandler({
    sql,
    agora: () => agora,
    autenticar: async (token) => {
      if (!/^[0-9a-f-]{36}$/.test(token)) throw new ErroServico("nao_autenticado", 401, "token inválido");
      return await Promise.resolve(token);
    },
  });
  const chamar = async (rota: string, usuario: string | null, corpo?: unknown): Promise<[number, Json]> => {
    const headers: Record<string, string> = { "Content-Type": "application/json" };
    if (usuario) headers.Authorization = `Bearer ${usuario}`;
    const r = await handler(
      new Request(`http://local/jogo/${rota}`, {
        method: "POST",
        headers,
        body: corpo === undefined ? undefined : JSON.stringify(corpo),
      }),
    );
    return [r.status, await r.json()];
  };
  const novoUsuario = async (email: string) =>
    (await sql`insert into auth.users (email) values (${email}) returning id`)[0].id as string;
  const linhaImperio = async (u: string) => (await sql`select * from imperios where jogador_id = ${u}`)[0];
  const acoesDe = async (u: string) => await sql`select * from acoes where jogador_id = ${u} order by id`;

  try {
    const [cfg] = await sql`insert into config_regras (versao, conteudo) values ('v0.3', ${
      sql.json(CONFIG_JSON)
    }) returning id`;
    const [round] = await sql`
      insert into rounds (nome, config_id, inicio, fim, estado)
      values ('Alfa 1', ${cfg.id}, ${T0}, ${new Date(T0.getTime() + 14 * 24 * H)}, 'ativo') returning id`;
    const ana = await novoUsuario("ana@teste");
    const bia = await novoUsuario("bia@teste");

    await t.step("sem login, método errado e rota desconhecida", async () => {
      assertEquals((await chamar("estado", null))[0], 401);
      assertEquals((await chamar("estado", "lixo"))[0], 401);
      const r = await handler(new Request("http://local/jogo/estado", { method: "GET" }));
      assertEquals(r.status, 405);
      await r.body?.cancel();
      assertEquals((await chamar("roubar", ana))[0], 404);
    });

    await t.step("sem império ainda", async () => {
      const [s, b] = await chamar("estado", ana);
      assertEquals([s, b.erro], [404, "sem_imperio"]);
    });

    await t.step("round: civilizações do config e se pode entrar", async () => {
      let [s, b] = await chamar("round", ana);
      assertEquals(s, 200);
      assertEquals([b.round.nome, b.jogador, b.temImperio, b.podeEntrar], ["Alfa 1", null, false, true]);
      assertEquals(b.civilizacoes.length, 9);
      assertEquals(b.civilizacoes.find((c: Json) => c.id === "cartago"), {
        id: "cartago",
        nome: "Cartago",
        bonus: { ouro_mercados: 1.12 },
        penalidade: { custo_tropas: 1.1 },
        custoAtaque: 3,
        formacoes: [{
          id: "mercenarios",
          civilizacao: "cartago",
          custoOuroPorSoldado: 10,
          efeitos: { ataque: 1.15 },
          requisitos: {},
          // os mercenários só atacam (não têm efeito na defesa)
          ataque: true,
          defesa: false,
        }],
      });
      // o custo do ataque já vem com a civilização (Mongóis atacam em 2 turnos no modo antigo)
      assertEquals(b.civilizacoes.find((c: Json) => c.id === "mongois").custoAtaque, 2);
      assertEquals(b.padroes, { muralhaNivelMaximo: 20, turnosAtaque: 3 });
      // depois do dia limite, ninguém entra
      const tarde = agora;
      agora = new Date(T0.getTime() + 21 * 24 * H);
      [s, b] = await chamar("round", ana);
      assertEquals(b.podeEntrar, false);
      agora = tarde;
    });

    await t.step("entrar: cria perfil e império com o início do config", async () => {
      let [s, b] = await chamar("entrar", ana, { nomeImperio: "Reino do Leste", civilizacao: "cartago" });
      assertEquals([s, b.erro], [400, "pedido_invalido"]); // falta nomeExibicao na primeira vez
      [s, b] = await chamar("entrar", ana, {
        nomeExibicao: "Ana",
        nomeImperio: "Reino do Leste",
        civilizacao: "cartago",
      });
      assertEquals(s, 201);
      assert(CONFIG.terrenos.includes(b.terreno));
      const i = await linhaImperio(ana);
      assertEquals([i.provincias, i.ouro, i.comida, i.turnos, i.moral], [20, 2000, 1500, 36, 75]);
      assertEquals(i.protegido_ate.getTime(), agora.getTime() + 72 * H);
      assertEquals((await acoesDe(ana)).map((a) => a.tipo), ["entrar"]);

      [s, b] = await chamar("entrar", ana, { nomeImperio: "Outro", civilizacao: "roma" });
      assertEquals([s, b.erro], [409, "ja_tem_imperio"]);
      [s, b] = await chamar("entrar", bia, { nomeExibicao: "ana", nomeImperio: "Tebas", civilizacao: "egito" });
      assertEquals([s, b.erro], [409, "nome_em_uso"]);
      [s, b] = await chamar("entrar", bia, {
        nomeExibicao: "Bia",
        nomeImperio: "REINO DO LESTE",
        civilizacao: "egito",
      });
      assertEquals([s, b.erro], [409, "nome_em_uso"]);
      [s, b] = await chamar("entrar", bia, { nomeExibicao: "Bia", nomeImperio: "Tebas", civilizacao: "atlantida" });
      assertEquals([s, b.erro], [400, "civilizacao_desconhecida"]);
      // nada ficou gravado pelas tentativas recusadas
      assertEquals((await sql`select count(*)::int as n from jogadores where id = ${bia}`)[0].n, 0);
      [s] = await chamar("entrar", bia, { nomeExibicao: "Bia", nomeImperio: "Tebas", civilizacao: "esparta" });
      const [, info] = await chamar("round", ana);
      assertEquals([info.jogador, info.temImperio, info.podeEntrar], [{ nomeExibicao: "Ana" }, true, false]);
      assertEquals(s, 201);
      assertEquals((await linhaImperio(bia)).moral, 90);
    });

    await t.step("estado: turnos pelo relógio e números derivados", async () => {
      agora = new Date(agora.getTime() + H + 10 * 60_000); // 1h10 depois de entrar
      const [s, b] = await chamar("estado", ana);
      assertEquals(s, 200);
      assertEquals(b.estado.turnos, 39);
      assertEquals([b.imperio.civilizacao, b.imperio.civilizacaoNome], ["cartago", "Cartago"]);
      assertEquals(b.derivados.msAteProximoTurno, 10 * 60_000);
      assertEquals(b.derivados.capacidadePopulacao, 500);
      assertEquals(b.derivados.provinciasLivres, 20);
      assertEquals(b.derivados.custoExplorar.ouro, 128); // inteiro, arredondado para baixo (128,26)
      assertEquals(b.derivados.custoConstruir, { ouro: 80, pedra: 10, turnos: 1 });
      assertEquals(b.derivados.moralMaximo, CONFIG.moral.maximo);
      assertEquals(b.derivados.riquezaPorTurno, riquezaBruta(CONFIG, b.estado));
      assertExists(b.round.inicio);
      assertEquals(b.exibir.recursos, { ouro: 2000, comida: 1500, pedra: 200, ferro: 200 });
      // ler o estado não grava nada
      assertEquals((await linhaImperio(ana)).turnos, 36);
    });

    await t.step("prévia mostra o custo e não grava", async () => {
      const [s, b] = await chamar("previa", ana, { acao: "construir", tipo: "mercado", n: 5 });
      assertEquals(s, 200);
      assertEquals([b.ok, b.confirmada, b.turnosGastos], [true, false, 5]);
      // cada construção encarece: ouro × (1 + 1% por construção) e pedra × (1 + 30%), de 0 a 4 já feitas
      // cada uma arredondada para baixo: ouro 80, 80, 81, 82, 83; pedra 10, 13, 16, 19, 22
      assertEquals(b.custo.ouro, 406);
      assertEquals(b.custo.pedra, 80);
      assertEquals((await linhaImperio(ana)).ouro, 2000);
      assertEquals((await acoesDe(ana)).length, 1);
    });

    await t.step("ação confirmada: grava o estado calculado pelas regras e registra o histórico", async () => {
      const pedido = { acao: "construir", tipo: "mercado", n: 5, custo: { ouro: -99999 }, turnos: 999 };
      const [s, b] = await chamar("acao", ana, pedido);
      assertEquals([s, b.ok, b.confirmada], [200, true, true]);

      // o mesmo cálculo feito direto pelo pacote de regras, a partir do estado inicial + 39 turnos
      const i0 = (await acoesDe(ana))[1].estado_antes;
      assertEquals(i0.estado.turnos, 39);
      const esperado = executarLote(CONFIG, i0.estado, {
        horasDesdeEntrada: 1 + 10 / 60,
        medianaProvincias: 20,
        diaDoRound: 0,
      }, {
        acao: "construir",
        tipo: "mercado",
        n: 5,
      });
      assert(esperado.ok);
      const i = await linhaImperio(ana);
      assertEquals(i.ouro, esperado.estado.recursos.ouro);
      assertEquals(i.populacao, esperado.estado.populacao);
      assertEquals(i.turnos, 34);
      assertEquals(i.turnos_calculados_em.getTime(), agora.getTime() - 10 * 60_000); // sobra de 10 min preservada
      const [{ quantidade }] =
        await sql`select quantidade from imperio_construcoes where imperio_id = ${i.id} and tipo = 'mercado'`;
      assertEquals(quantidade, 5);

      const a = (await acoesDe(ana))[1];
      assertEquals([a.tipo, a.aceita, a.turnos_gastos], ["construir", true, 5]);
      assertEquals(a.pedido, pedido); // o pedido fica registrado como chegou
      assertEquals(a.resultado.custo.ouro, 406); // mas o custo é o das regras
      assertEquals(a.estado_depois.estado.construcoes, { mercado: 5 });
    });

    await t.step("ação recusada fica no histórico e não muda o estado", async () => {
      // deixa Ana com pouco ouro (ajuste direto no banco, só para montar o cenário)
      await sql`update imperios set ouro = 50 where jogador_id = ${ana}`;
      const n = 3;
      const antes = await linhaImperio(ana);
      const [s, b] = await chamar("acao", ana, { acao: "explorar", n });
      assertEquals([s, b.ok, b.motivo], [200, false, "ouro_insuficiente"]);
      assertEquals(b.maximoPossivel, 0);
      const depois = await linhaImperio(ana);
      assertEquals([depois.ouro, depois.turnos, depois.provincias], [antes.ouro, antes.turnos, antes.provincias]);
      const a = (await acoesDe(ana)).at(-1)!;
      assertEquals([a.aceita, a.estado_depois, a.resultado.motivo], [false, null, "ouro_insuficiente"]);
    });

    await t.step("pedidos malformados são recusados e registrados", async () => {
      for (
        const p of [
          { acao: "governar", n: "5" },
          { acao: "governar", n: -3 },
          { acao: "governar", n: 1.5 },
          { acao: "construir", tipo: "templo", n: 1 },
          { acao: "atacar", n: 1 },
          [1, 2],
        ]
      ) {
        const [s, b] = await chamar("acao", ana, p);
        assertEquals([s, b.ok, b.motivo], [200, false, "pedido_invalido"], JSON.stringify(p));
      }
      const r = await handler(
        new Request("http://local/jogo/acao", {
          method: "POST",
          headers: { Authorization: `Bearer ${ana}` },
          body: "{x",
        }),
      );
      assertEquals(r.status, 400);
      await r.body?.cancel();
      const grande = await chamar("acao", ana, { acao: "governar", n: 1, lixo: "x".repeat(5000) });
      assertEquals(grande[0], 413);
    });

    await t.step("ação espera a trava do império e enxerga o estado deixado por quem a segurava", async () => {
      // Uma transação segura a linha da Bia (como faria outra ação ou um ataque) e,
      // antes de soltar, deixa a Bia com 5 turnos.
      let travou!: () => void, soltar!: () => void;
      const travado = new Promise<void>((r) => travou = r);
      const sinal = new Promise<void>((r) => soltar = r);
      const outra = sql.begin(async (tx) => {
        await tx`select id from imperios where jogador_id = ${bia} for update`;
        travou();
        await sinal;
        await tx`update imperios set turnos = 5, turnos_calculados_em = ${agora} where jogador_id = ${bia}`;
      });
      await travado;

      let terminou = false;
      const acao = chamar("acao", bia, { acao: "governar", n: 30 }).finally(() => terminou = true);
      await new Promise((r) => setTimeout(r, 300));
      assertEquals(terminou, false, "a ação deveria estar esperando a trava");
      soltar();
      await outra;

      const [s, b] = await acao;
      assertEquals([s, b.ok, b.motivo, b.maximoPossivel], [200, false, "turnos_insuficientes", 5]);
      assertEquals((await linhaImperio(bia)).turnos, 5);
      // a recusa diz quanto o pedido inteiro custaria (checklist do reteste): 30 turnos de governar
      assertEquals(b.custoPedido.turnos, 30);
    });

    await t.step("governar grava a produção calculada pelas regras", async () => {
      const inicial = (await acoesDe(bia))[0].estado_depois.estado;
      const [, b] = await chamar("acao", bia, { acao: "governar", n: 5 });
      assert(b.ok);
      const esperado = gastarTurnos(CONFIG, { ...inicial, turnos: 5 }, {
        horasDesdeEntrada: 1 + 10 / 60,
        medianaProvincias: 20,
        diaDoRound: 0,
      }, 5);
      assertEquals((await linhaImperio(bia)).comida, esperado.recursos.comida);
      assertEquals((await linhaImperio(bia)).turnos, 0);
    });

    await t.step("fase 2: treinar, exercício, muralha e desgaste pelo relógio", async () => {
      // Ana entrou 2 h depois do início: o desgaste do dia 0 não vale para ela.
      let i = await linhaImperio(ana);
      assertEquals(i.desgaste_dia, 1);
      await sql`update imperios set ouro = 5000, pedra = 1000, ferro = 1000, prestigio = 100 where id = ${i.id}`;

      agora = new Date(T0.getTime() + 2 * 24 * H + 5 * H); // dia 2 do round
      let [, b] = await chamar("estado", ana);
      // o dia 1 acabou: prestígio −3% na leitura, mas nada é gravado ainda
      assertEquals(b.estado.desgasteDia, 2);
      assertEquals(b.estado.prestigio, 100 * (1 + CONFIG.desgaste.prestigioPorDia));
      assertEquals((await linhaImperio(ana)).desgaste_dia, 1);
      // aviso da próxima virada (fim do dia 2, daqui a 19 h): prestígio −3%, moral −1 (sem ação militar)
      const d = b.derivados.desgaste;
      assertEquals([d.msAteVirada, d.muralha, d.moral], [19 * H, 0, -1]);
      assertAlmostEquals(d.prestigio, b.estado.prestigio * CONFIG.desgaste.prestigioPorDia, 1e-9);
      const m = b.derivados.militar;
      assertEquals(m.custoTreino.infantaria, { ouro: 30 * 1.1, comida: 0, pedra: 0, ferro: 5 }); // Cartago
      assertEquals([m.muralha.maximo, m.muralha.custoProximo.pedra, m.exercicio.restantesHoje], [20, 50, 1]);

      [, b] = await chamar("acao", ana, { acao: "treinar", tipo: "infantaria", n: 10 });
      assert(b.ok, b.mensagem);
      i = await linhaImperio(ana);
      assertEquals(i.desgaste_dia, 2); // gravado junto com a ação
      const tropas =
        await sql`select quantidade from imperio_tropas where imperio_id = ${i.id} and tipo = 'infantaria'`;
      assertEquals(tropas[0].quantidade, 10);

      [, b] = await chamar("acao", ana, { acao: "exercicio", n: 1 });
      assert(b.ok, b.mensagem);
      [, b] = await chamar("acao", ana, { acao: "exercicio", n: 1 });
      assertEquals([b.ok, b.motivo], [false, "limite_diario"]);
      i = await linhaImperio(ana);
      assertEquals([i.dia_acao_militar, i.exercicios_dia, i.exercicios_quantidade], [2, 2, 1]);

      [, b] = await chamar("acao", ana, { acao: "reforcar_muralha", n: 2 });
      assertEquals([b.ok, b.custo.pedra], [true, 50 + 100]);
      assertEquals((await linhaImperio(ana)).muralha, 2);

      [, b] = await chamar("acao", ana, { acao: "treinar", tipo: "dragoes", n: 1 });
      assertEquals([b.ok, b.motivo], [false, "pedido_invalido"]);
      // vários tipos de uma vez, sem "n" (o total sai das tropas)
      [, b] = await chamar("acao", ana, { acao: "treinar", tropas: { infantaria: 3, arqueiros: 2 } });
      assert(b.ok, b.mensagem);
      assertEquals(b.turnosGastos, 1);
      i = await linhaImperio(ana);
      const depois = await sql`select tipo, quantidade from imperio_tropas where imperio_id = ${i.id}`;
      const q = Object.fromEntries(depois.map((t) => [t.tipo, t.quantidade]));
      assertEquals([q.infantaria, q.arqueiros], [13, 2]);
      [, b] = await chamar("acao", ana, { acao: "treinar", tropas: { infantaria: 0 } });
      assertEquals([b.ok, b.motivo], [false, "pedido_invalido"]);

      agora = new Date(T0.getTime() + 4 * 24 * H + 1 * H); // dia 4: o dia 3 (ímpar) tira um nível
      [, b] = await chamar("estado", ana);
      assertEquals([b.estado.muralha, b.estado.desgasteDia, b.derivados.militar.exercicio.restantesHoje], [1, 4, 1]);
      [, b] = await chamar("acao", ana, { acao: "exercicio", n: 1 });
      assert(b.ok, b.mensagem);
      i = await linhaImperio(ana);
      assertEquals([i.muralha, i.desgaste_dia, i.exercicios_dia], [1, 4, 4]);
    });

    await t.step("clima do dia: só o de hoje (amanhã é surpresa), contado com o id do round e o dia", async () => {
      const [, b] = await chamar("estado", ana);
      const config = carregarConfig(CONFIG_JSON);
      const { dia } = b.derivados.clima;
      assertEquals(b.derivados.clima.hoje, climaDoDia(config, Number(b.round.id), dia));
      assertEquals(b.derivados.clima.amanha, undefined);
      assertEquals(Object.keys(b.derivados.clima.efeitos).sort(), Object.keys(config.climaDoDia).sort());
    });

    await t.step("imposto: muda a taxa sem gastar turnos, grava e mostra no estado", async () => {
      let [, b] = await chamar("estado", ana);
      assertEquals([b.derivados.imposto.taxa, b.derivados.imposto.minima, b.derivados.imposto.maxima], [
        0.15,
        0.05,
        0.4,
      ]);
      const turnos = b.estado.turnos;
      const somaOuro = (l: { valor: number }[]) => l.reduce((s, x) => s + x.valor, 0);
      // as linhas são frações; a produção do turno é a soma arredondada para baixo
      assertEquals(
        Math.floor(somaOuro(b.derivados.producaoDetalhada.linhas.ouro) + 1e-9),
        b.derivados.producaoPorTurno.ouro,
      );

      [, b] = await chamar("previa", ana, { acao: "imposto", n: 30 });
      assert(b.ok && typeof b.ouroPorTurnoDepois === "number");
      assertEquals((await linhaImperio(ana)).taxa, null); // a prévia não grava
      [, b] = await chamar("acao", ana, { acao: "imposto", n: 30 });
      assertEquals([b.ok, b.turnosGastos], [true, 0]);
      assertEquals((await linhaImperio(ana)).taxa, 0.3);
      [, b] = await chamar("estado", ana);
      assertEquals([b.derivados.imposto.taxa, b.estado.turnos], [0.3, turnos]);

      [, b] = await chamar("acao", ana, { acao: "imposto", n: 33 });
      assertEquals([b.ok, b.motivo], [false, "taxa_invalida"]);
      assertEquals((await acoesDe(ana)).at(-1)?.tipo, "imposto");
    });

    await t.step("round encerrado não aceita ações", async () => {
      agora = new Date(T0.getTime() + 15 * 24 * H);
      const [s, b] = await chamar("acao", ana, { acao: "governar", n: 1 });
      assertEquals([s, b.erro], [409, "round_encerrado"]);
    });

    assertExists(round);
  } finally {
    await sql.end();
  }
});
