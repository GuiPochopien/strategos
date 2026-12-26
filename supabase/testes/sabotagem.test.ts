/**
 * Testes da sabotagem no servidor (proteção, sucesso, falha, corte de produção e avisos ao
 * alvo), contra um Postgres local.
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

Deno.test("sabotagem no servidor", async (t) => {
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

    const sabotar = () => acao(ana, { acao: "sabotar", alvo: biaId });

    await t.step("quem está protegido não pode ser sabotado", async () => {
      await sql`insert into imperio_tropas values (${anaId}, 'espioes', 400)`;
      const r = await sabotar();
      assertFalse(r.ok);
      assertEquals(r.motivo, "alvo_protegido");
    });

    await t.step("a prévia diz só o custo", async () => {
      em(4 * 24 + 1); // a proteção de Bia acabou
      const r = await chamar("previa", ana, { acao: "sabotar", alvo: biaId });
      assert(r.ok);
      assertEquals(r.turnosGastos, CONFIG_JSON.acoes_turnos.sabotar);
      assertEquals(r.relatorio, undefined);
    });

    await t.step("sucesso: corta a produção do alvo, que não sabe quem foi", async () => {
      const antes = (await chamar("estado", bia)).derivados.producaoPorTurno.ouro;
      let r: Json = {};
      for (let i = 0; i < 20 && !r.relatorio?.sucesso; i++) r = await sabotar();
      assert(r.relatorio.sucesso);
      const horas = CONFIG_JSON.espionagem.sabotagem.duracao_horas;
      assertEquals(r.relatorio.sabotadaAte, new Date(agora.getTime() + horas * H).toISOString());

      const e = await chamar("estado", bia);
      assertEquals(e.sabotadaAte, r.relatorio.sabotadaAte);
      assert(e.derivados.producaoPorTurno.ouro < antes);

      const rel = await chamar("relatorios", bia);
      const sofrida = rel.sabotagensSofridas.find((s: Json) => s.sucesso);
      assertEquals(sofrida.sabotador, null);
      assertEquals(sofrida.sabotadaAte, r.relatorio.sabotadaAte);
      assert((await chamar("relatorios", ana)).sabotagens.some((s: Json) => s.sucesso));
      const n = (await chamar("noticias", bia)).noticias.find((x: Json) => x.tipo === "sabotagem_sofrida" && x.sucesso);
      assertEquals(n.sabotador, null);
      // quem sabotou vê a própria sabotagem nas notícias, com o resultado; o alvo não vê essa
      const daAna = (await chamar("noticias", ana)).noticias.find((x: Json) => x.tipo === "sabotagem_feita");
      assertEquals([daAna.alvo.id, daAna.sucesso, daAna.sabotadaAte], [biaId, true, r.relatorio.sabotadaAte]);
      assert(daAna.corteProducao > 0);
      assertFalse((await chamar("noticias", bia)).noticias.some((x: Json) => x.tipo === "sabotagem_feita"));
      assert((await chamar("ausencia", bia)).sabotagensSofridas.length > 0);

      // depois da duração, a produção volta
      em(4 * 24 + 1 + horas + 1);
      assertEquals((await chamar("estado", bia)).sabotadaAte, null);
    });

    await t.step("falha: perde espiões e o alvo fica sabendo quem tentou", async () => {
      await sql`insert into imperio_tropas values (${biaId}, 'espioes', 5000)`;
      await sql`update imperio_tropas set quantidade = 10 where imperio_id = ${anaId} and tipo = 'espioes'`;
      let r: Json = { relatorio: { sucesso: true } };
      for (let i = 0; i < 10 && r.relatorio.sucesso; i++) r = await sabotar();
      assertFalse(r.relatorio.sucesso);
      assertEquals(r.relatorio.sabotadaAte, null);
      assert(r.relatorio.espioesPerdidos > 0);
      const rel = await chamar("relatorios", bia);
      assert(rel.sabotagensSofridas.some((s: Json) => !s.sucesso && s.sabotador?.id === anaId));
      const n = (await chamar("noticias", bia)).noticias;
      assert(n.some((x: Json) => x.tipo === "sabotagem_sofrida" && !x.sucesso && x.sabotador?.id === anaId));
      // no histórico, com o estado antes e depois
      const [h] = await sql`select turnos_gastos from acoes where tipo = 'sabotar' and aceita order by id desc limit 1`;
      assertEquals(h.turnos_gastos, CONFIG_JSON.acoes_turnos.sabotar);
    });
  } finally {
    await sql.end();
  }
});
