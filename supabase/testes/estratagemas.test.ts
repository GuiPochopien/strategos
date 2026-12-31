/**
 * Testes dos estratagemas no servidor (comprar com prestígio, usar e os efeitos no ataque,
 * na espionagem, na sabotagem e na manutenção), contra um Postgres local.
 */
import { assert, assertEquals, assertFalse } from "@std/assert";
import { criarBancoDeTeste, jsonModoAntigo, type Sql } from "./banco.ts";
import { criarHandler } from "../functions/_shared/http.ts";
import { ErroServico } from "../functions/_shared/erros.ts";

// tutorial obrigatório desligado: aqui se testa o resto do jogo (o tutorial tem o próprio teste)
const CONFIG_JSON = {
  ...jsonModoAntigo(),
  tutorial_obrigatorio: false,
};
const H = 3_600_000;
const T0 = new Date(Date.UTC(2026, 11, 1, 12));

// deno-lint-ignore no-explicit-any
type Json = any;

Deno.test("estratagemas no servidor", async (t) => {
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

    const usar = (u: string, tipo: string) => acao(u, { acao: "estratagema", tipo });
    const estrat = async (u: string) => (await chamar("estado", u)).estratagemas;

    await t.step("comprar com prestígio: prévia, recusa sem prestígio e compra", async () => {
      const custo = CONFIG_JSON.estratagemas.custo_prestigio;
      await sql`update imperios set prestigio = ${custo * 3 + 5} where id = ${anaId}`;
      const p = await chamar("previa", ana, { acao: "comprar_estratagema", n: 2 });
      assert(p.ok);
      assertEquals(p.custoPrestigio, 2 * custo);
      assertEquals((await estrat(ana)).disponiveis, 0);
      assertEquals((await acao(ana, { acao: "comprar_estratagema", n: 4 })).motivo, "prestigio_insuficiente");
      assert((await acao(ana, { acao: "comprar_estratagema", n: 3 })).ok);
      const e = await chamar("estado", ana);
      assertEquals(e.estratagemas.disponiveis, 3);
      assert(Math.abs(e.estado.prestigio - 5) < 1);
    });

    await t.step("usar: um de cada tipo por vez; sem estratagemas é recusado", async () => {
      assertEquals((await usar(bia, "fortificar")).motivo, "sem_estratagemas");
      assertEquals((await usar(ana, "cavalo")).motivo, "pedido_invalido");
      const f = await usar(ana, "celeiros_cheios");
      assert(f.ok);
      assertEquals(
        f.ate,
        new Date(agora.getTime() + CONFIG_JSON.estratagemas.celeiros_cheios.duracao_horas * H).toISOString(),
      );
      assertEquals((await usar(ana, "celeiros_cheios")).motivo, "ja_ativo");
      const e = await estrat(ana);
      assertEquals(e.disponiveis, 2);
      assertEquals(e.ativos.celeirosAte, f.ate);
      const [{ n }] = await sql`select count(*)::int as n from acoes where tipo = 'estratagema' and aceita`;
      assertEquals(n, 1);
    });

    await t.step("celeiros cheios: menos manutenção de comida enquanto dura", async () => {
      await sql`insert into imperio_tropas values (${anaId}, 'infantaria', 300)`;
      const com = (await chamar("estado", ana)).derivados.producaoPorTurno.comida;
      em(2 + 25);
      const sem = (await chamar("estado", ana)).derivados.producaoPorTurno.comida;
      assert(com > sem);
    });

    await t.step("espiões duplos: a próxima espionagem inimiga falha e o efeito acaba", async () => {
      em(4 * 24 + 1); // proteções acabaram
      await sql`update imperios set estratagemas = 1 where id = ${biaId}`;
      assert((await usar(bia, "espioes_duplos")).ok);
      await sql`insert into imperio_tropas values (${anaId}, 'espioes', 5000)`;
      const r = await acao(ana, { acao: "espionar", alvo: biaId });
      assertFalse(r.relatorio.sucesso);
      assertFalse((await estrat(bia)).ativos.espioesDuplos);
    });

    await t.step("marcha forçada gasta menos turnos e fortificar fortalece a defesa", async () => {
      await sql`update imperios set ouro = 20000, comida = 20000, turnos = 100 where id = ${anaId}`;
      const normal =
        (await chamar("previa", ana, { acao: "atacar", alvo: biaId, tipo: "saque", tropas: { infantaria: 10 } }))
          .turnosGastos;
      assert((await usar(ana, "marcha_forcada")).ok);
      const pedido = { acao: "atacar", alvo: biaId, tipo: "saque", tropas: { infantaria: 10 } };
      assertEquals(
        (await chamar("previa", ana, pedido)).turnosGastos,
        normal + CONFIG_JSON.estratagemas.marcha_forcada.turnos_ataque,
      );
      await sql`update imperios set estratagemas = 1 where id = ${biaId}`;
      assert((await usar(bia, "fortificar")).ok);
      const r = await acao(ana, pedido);
      assert(r.ok);
      assertEquals(r.turnosGastos, normal + CONFIG_JSON.estratagemas.marcha_forcada.turnos_ataque);
      assertFalse((await estrat(ana)).ativos.marchaForcada); // usada
      assert((await estrat(bia)).ativos.fortificadoAte !== null);
      assertEquals((await chamar("previa", ana, pedido)).turnosGastos, normal);
    });

    await t.step("no máximo 2 estratagemas nas últimas 24 horas, de qualquer tipo (decisão 48)", async () => {
      em(10 * 24);
      await sql`update imperios set estratagemas = 5 where id = ${anaId}`;
      assert((await usar(ana, "fortificar")).ok);
      em(10 * 24 + 1);
      assert((await usar(ana, "espioes_duplos")).ok);
      const e = await estrat(ana);
      assertEquals([e.usosPor24h, e.usadosEm24h, e.liberaEm], [
        2,
        2,
        new Date(T0.getTime() + 11 * 24 * H).toISOString(),
      ]);
      assertEquals((await usar(ana, "celeiros_cheios")).motivo, "limite_estratagemas");
      em(11 * 24 + 0.5); // o primeiro uso saiu da janela de 24 horas
      assert((await usar(ana, "celeiros_cheios")).ok);
    });
  } finally {
    await sql.end();
  }
});
